// Renders the pages with the demo box: flutter test --update-goldens tool/shots_test.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_one/ble/link.dart';
import 'package:solar_one/data/app_state.dart';
import 'package:solar_one/data/store.dart';
import 'package:solar_one/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit(); databaseFactory = databaseFactoryFfiNoIsolate;
    Future<void> font(String f, List<String> files) async { final l = FontLoader(f); for (final x in files) { l.addFont(File(x).readAsBytes().then((b) => ByteData.sublistView(b))); } await l.load(); }
    await font('Plex', [for (final w in [400, 500, 600]) 'assets/fonts/IBMPlexSans-$w.ttf']);
    await font('PlexCond', [for (final w in [500, 600, 700]) 'assets/fonts/IBMPlexSansCondensed-$w.ttf']);
    await font('MaterialIcons', ['${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  });
  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('shots ${mode.name}', (t) async {
      t.view.physicalSize = const Size(400 * 1.5, 1250 * 1.5); t.view.devicePixelRatio = 1.5;
      final a = AppState(await Store.open(path: inMemoryDatabasePath), BleLink(), clock: () => DateTime(2026, 12, 30, 14, 20, 15));
      a.setDemo(true);
      await t.pumpWidget(SolarOneApp(a, mode: mode));
      Future<void> settle() async { for (var i = 0; i < 8; i++) { await t.pump(const Duration(milliseconds: 80)); } }
      for (final tab in ['Now', 'Solar', 'Battery', 'History', 'Plan']) {
        await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab))); await settle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${mode.name}_$tab.png'));
        if (tab == 'Plan') {
          await t.tap(find.text('Work')); await settle(); await t.tap(find.widgetWithText(ChoiceChip, '7')); await settle();
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${mode.name}_PlanShort.png'));
          await t.tap(find.text('Router')); await settle(); await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${mode.name}_PlanEdit.png'));
        }
        if (tab == 'History') { await t.tap(find.text('30 days')); await settle(); await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${mode.name}_Month.png')); }
      }
      await t.pumpWidget(const SizedBox()); a.dispose();
    });
  }
}
