// Pictures of the Connect pages: flutter test --update-goldens tool/shots_connect_test.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_one/ble/link.dart';
import 'package:solar_one/data/app_state.dart';
import 'package:solar_one/data/compat.dart';
import 'package:solar_one/data/store.dart';
import 'package:solar_one/data/private_box.dart';
import 'package:solar_one/ui/connect.dart';
import 'package:solar_one/ui/system.dart';
import 'package:solar_one/ui/rig_drawing.dart';
import 'package:solar_one/ui/theme.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit(); databaseFactory = databaseFactoryFfiNoIsolate;
    Future<void> font(String f, List<String> files) async { final l = FontLoader(f); for (final x in files) { l.addFont(File(x).readAsBytes().then((b) => ByteData.sublistView(b))); } await l.load(); }
    await font('Plex', [for (final w in [400, 500, 600]) 'assets/fonts/IBMPlexSans-$w.ttf']);
    await font('PlexCond', [for (final w in [500, 600, 700]) 'assets/fonts/IBMPlexSansCondensed-$w.ttf']);
    await font('MaterialIcons', ['${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  });
  testWidgets('connect', (t) async {
    final a = AppState(await Store.open(path: inMemoryDatabasePath), BleLink(), clock: () => DateTime(2026, 12, 30, 14, 20, 15), private: const PrivateBox({}, false))..demo = true;
    final box = AppState.demoSystem;
    BatteryOption b(BatteryKind k, BatteryUse u, [int n = 1]) => batteryOptions(k, ah: 100, count: n, box: box).firstWhere((o) => o.use == u);
    PanelOption o(int p, int n, String s) => panelOptions(typicalPanels[p], n: n, box: box).firstWhere((o) => o.title.contains(s));
    Future<void> shot(String name, Widget w, Size s, ThemeMode m) async {
      t.view.physicalSize = s * 1.5; t.view.devicePixelRatio = 1.5;
      await t.pumpWidget(MaterialApp(key: UniqueKey(), debugShowCheckedModeBanner: false, theme: solarTheme(Brightness.light), darkTheme: solarTheme(Brightness.dark), themeMode: m, home: w));
      for (var i = 0; i < 5; i++) { await t.pump(const Duration(milliseconds: 100)); }
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
    }
    await shot('system', SystemPage(a), const Size(400, 900), ThemeMode.light);
    await shot('welcome', WelcomePage(a), const Size(400, 500), ThemeMode.light);
    await shot('connect_page', Scaffold(body: ConnectPage(a)), const Size(400, 1150), ThemeMode.dark);
    await shot('connect_panel', PanelCheckPage(a, start: Gear.panel(typicalPanels.first)), const Size(400, 2300), ThemeMode.light);
    await shot('connect_battery', BatteryCheckPage(a, start: Gear.battery(BatteryKind.lead, ah: 60)), const Size(400, 1500), ThemeMode.dark);
    final rigs = [panelRig(o(0, 1, 'side by side')), panelRig(o(1, 2, 'beside a row')), panelRig(o(1, 2, 'Only the 2 new panels, in a row')), batteryRig(b(BatteryKind.same, BatteryUse.join), box), batteryRig(b(BatteryKind.same, BatteryUse.join, 3), box), batteryRig(b(BatteryKind.lead, BatteryUse.swap), box), batteryRig(b(BatteryKind.station, BatteryUse.charge), box)];
    for (final m in [ThemeMode.light, ThemeMode.dark]) {
      await shot('connect_drawings_${m.name}', Scaffold(body: Wrap(children: [for (final (i, r) in rigs.indexed) SizedBox(width: 360, height: 500, child: RigDrawing(r, i == 0 ? 3 : 0))])), const Size(1440, 1000), m);
    }
    await t.pumpWidget(const SizedBox()); a.dispose();
  });
}
