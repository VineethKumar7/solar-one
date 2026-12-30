package com.vineeth.solar_one

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/** Keeps the app alive while it listens to the box, and shows charge and power in the notification bar. */
class LogService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val n = build(this, intent?.getStringExtra("text") ?: "Listening to your box")
        if (Build.VERSION.SDK_INT >= 29) startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE) else startForeground(1, n)
        running = true
        return START_NOT_STICKY
    }

    override fun onDestroy() { running = false; super.onDestroy() }

    companion object {
        var running = false
        private fun manager(c: Context) = (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).also {
            it.createNotificationChannel(NotificationChannel("live", "Live values", NotificationManager.IMPORTANCE_LOW))
            it.createNotificationChannel(NotificationChannel("alerts", "Alerts", NotificationManager.IMPORTANCE_HIGH))
        }
        private fun open(c: Context) = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        private fun build(c: Context, text: String): Notification {
            manager(c)
            return Notification.Builder(c, "live").setSmallIcon(R.drawable.ic_stat).setContentTitle("SolarOne").setContentText(text)
                .setOngoing(true).setOnlyAlertOnce(true).setContentIntent(open(c)).build()
        }
        fun show(c: Context, text: String) = manager(c).notify(1, build(c, text))
        fun alert(c: Context, id: String, title: String, text: String) = manager(c).notify(100 + (id.hashCode() and 0xffff),
            Notification.Builder(c, "alerts").setSmallIcon(R.drawable.ic_stat).setContentTitle(title).setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text)).setAutoCancel(true).setContentIntent(open(c)).build())
    }
}
