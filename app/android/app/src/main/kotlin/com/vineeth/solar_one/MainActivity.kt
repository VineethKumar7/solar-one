package com.vineeth.solar_one

import android.Manifest
import android.app.Application
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** The Flutter engine belongs to the app, not to the screen, so logging goes on when the window is closed. */
class SolarApp : Application() {
    var activity: MainActivity? = null

    fun engine(): FlutterEngine = FlutterEngineCache.getInstance().get("main") ?: FlutterEngine(this).also { e ->
        MethodChannel(e.dartExecutor.binaryMessenger, "solar_one/native").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "permissions" -> activity?.ask { result.success(null) } ?: result.success(null)
                    "startService" -> {
                        if (canConnect()) startForegroundService(Intent(this, LogService::class.java).putExtra("text", call.argument<String>("text")))
                        result.success(null)
                    }
                    "updateService" -> { if (LogService.running) LogService.show(this, call.argument<String>("text") ?: ""); result.success(null) }
                    "stopService" -> { stopService(Intent(this, LogService::class.java)); result.success(null) }
                    "alert" -> { LogService.alert(this, call.argument("id")!!, call.argument("title")!!, call.argument("text")!!); result.success(null) }
                    "saveCsv" -> result.success(saveCsv(call.argument("name")!!, call.argument("text")!!))
                    else -> result.notImplemented()
                }
            } catch (ex: Exception) { result.error("native", ex.message, null) }
        }
        e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put("main", e)
    }

    private fun canConnect() = Build.VERSION.SDK_INT < 31 ||
        checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    private fun saveCsv(name: String, text: String): String {
        if (Build.VERSION.SDK_INT < 29) {
            val f = java.io.File(getExternalFilesDir(null), name); f.writeText(text); return f.path
        }
        val v = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name); put(MediaStore.Downloads.MIME_TYPE, "text/csv")
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v)!!
        contentResolver.openOutputStream(uri)!!.use { it.write(text.toByteArray()) }
        return "Downloads/$name"
    }
}

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = (application as SolarApp).also { it.activity = this }.engine()
    override fun shouldDestroyEngineWithHost() = false
    override fun onDestroy() { (application as SolarApp).let { if (it.activity === this) it.activity = null }; super.onDestroy() }

    private var asked: (() -> Unit)? = null

    /** Asks for everything at once and answers only when the dialog is closed, so the Bluetooth start does not collide with it. */
    fun ask(done: () -> Unit) {
        val want = when {
            Build.VERSION.SDK_INT >= 33 -> listOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.POST_NOTIFICATIONS)
            Build.VERSION.SDK_INT >= 31 -> listOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
            else -> listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (want.isEmpty() || asked != null) { done(); return }
        asked = done
        requestPermissions(want.toTypedArray(), 77)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 77) { asked?.invoke(); asked = null }
    }
}
