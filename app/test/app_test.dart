import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_one/ble/link.dart';
import 'package:solar_one/data/analytics.dart';
import 'package:solar_one/data/app_state.dart';
import 'package:solar_one/data/compat.dart';
import 'package:solar_one/data/private_box.dart';
import 'package:solar_one/data/store.dart';
import 'package:solar_one/main.dart';
import 'package:solar_one/protocol/battery.dart';
import 'package:solar_one/protocol/victron.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final noon = DateTime(2026, 12, 30, 12);
BatteryReading bat({double amps = -5, int soc = 60, List<double> cells = const [3.3, 3.3], double temp = 15, DateTime? at}) =>
    BatteryReading(time: at ?? noon, volts: 13.2, amps: amps, soc: soc, capacityAh: 100, remainingAh: soc.toDouble(), cells: cells, temps: [temp]);
VictronReading vic({double amps = 10, int? error = 0, DateTime? at}) => VictronReading(time: at ?? noon, state: 3, error: error, volts: 13.4, amps: amps, pvWatts: 140, yieldTodayWh: 100);

class SilentLink extends BleLink {
  @override
  Future<void> start() async {}
}

void main() {
  late Store store;
  setUpAll(() async { TestWidgetsFlutterBinding.ensureInitialized(); sqfliteFfiInit(); databaseFactory = databaseFactoryFfiNoIsolate; });
  setUp(() async => store = await Store.open(path: inMemoryDatabasePath));
  tearDown(() => store.db.close());

  test('database: samples and settings come back unchanged', () async {
    await store.addSample(Sample(t: noon.millisecondsSinceEpoch, pvW: 100, batW: 40, outW: 97, soc: 60, yieldWh: 120));
    final r = await store.between(DateTime(2026, 12, 30), DateTime(2026, 12, 31));
    expect(r.single.loadW, 57);
    await store.set('price', '0.4'); await store.set('price', '0.31');
    expect((await store.settings())['price'], '0.31');
  });

  test('live: load = charger minus battery, and old values disappear', () async {
    var now = noon;
    final a = AppState(store, SilentLink(), clock: () => now, private: const PrivateBox({}, false));
    await a.init();
    a.link.onVictron!(vic()); a.link.onBattery!(bat(amps: 4));
    expect(a.loadW, closeTo(134 - 52.8, .01));
    now = noon.add(const Duration(minutes: 1));
    expect([a.victron, a.battery, a.loadW, a.pvW], [null, null, null, null]);
    a.dispose();
  });

  test('small sun power the battery cannot see is not booked as device use', () async {
    final a = AppState(store, SilentLink(), clock: () => noon, private: const PrivateBox({}, false));
    await a.init();
    a.link.onVictron!(vic(amps: .8)); a.link.onBattery!(bat(amps: 0)); // values measured on a real box
    expect(a.loadW, 0); expect(a.batW, closeTo(10.72, .01)); expect(a.blind, isTrue); expect(a.timeLeft, isNotNull);
    expect(a.current(noon).loadW, 0); expect(a.current(noon).flowW, closeTo(10.72, .01));
    a.link.onVictron!(vic(amps: 5)); expect(a.loadW, 67); // clearly more than the meter's blind zone: real use
    a.link.onBattery!(bat(amps: -3)); a.link.onVictron!(vic(amps: 0)); expect(a.loadW, closeTo(39.6, .01)); expect(a.batW, closeTo(-39.6, .01));
    a.dispose();
  });

  test('two equal batteries side by side count double, the volts do not', () async {
    await store.set('batteryCount', '2');
    final a = AppState(store, SilentLink(), clock: () => noon, private: const PrivateBox({}, false));
    await a.init();
    a.link.onVictron!(vic(amps: 0)); a.link.onBattery!(bat(amps: -3, soc: 60));
    expect(a.capacityAh, 200); expect(a.remainingAh, 120); expect(a.loadW, closeTo(79.2, .01)); expect(a.current(noon).loadW, closeTo(79.2, .01));
    expect(a.timeLeft, closeTo((120 - 30) / 6, .01));
    a.dispose();
  });

  test('without the charger no load is invented', () async {
    await store.set('victronId', 'F0'); 
    final a = AppState(store, SilentLink(), clock: () => noon, private: const PrivateBox({}, false));
    await a.init();
    a.link.onBattery!(bat());
    expect(a.loadW, isNull);
    expect(a.current(noon).batW, isNull);
    a.dispose();
  });

  test('alerts', () {
    List<String> ids(BatteryReading? b, [VictronReading? v, double? load]) => [for (final x in AppState.alertsFor(b, v, reserve: 15, loadW: load, inverterMaxW: 1000)) x.$1];
    expect(ids(bat(), vic(), 80), isEmpty);
    expect(ids(bat(soc: 12)), ['low']);
    expect(ids(bat(soc: 12, amps: 5)), isEmpty);
    expect(ids(bat(amps: 5, temp: 0)), ['cold']);
    expect(ids(bat(cells: [3.3, 3.4])), ['cells']);
    expect(ids(bat(cells: [3.3, 3.5], soc: 99)), isEmpty);
    expect(ids(null, vic(error: 17)), ['victron']);
    expect(ids(bat(), vic(), 1400), ['load']);
  });

  test('a silent charger scan is replaced, slower after a few tries', () {
    bool q(int heard, int scan, int tries) => BleLink.quietTooLong(sinceHeard: Duration(seconds: heard), sinceScan: Duration(seconds: scan), tries: tries);
    expect(q(2, 400, 0), isFalse); expect(q(15, 5, 0), isFalse); expect(q(15, 13, 0), isTrue);
    expect(q(100, 60, 4), isFalse); expect(q(400, 181, 4), isTrue);
  });

  test('forecast answer is read per day', () {
    final f = AppState.parseForecast('{"hourly":{"time":["2026-12-30T11:00","2026-12-30T12:00","2026-12-31T12:00"],"global_tilted_irradiance":[200,1000,null]}}', panelW: 405, chargerMaxA: 15);
    expect(f.length, 2);
    expect(f.first.wh, closeTo(68.85 + 201, .1));
    expect(f.last.wh, 0);
  });

  test('alerts without an inverter: no made-up limit', () {
    expect(AppState.alertsFor(null, null, reserve: 15, loadW: 300, inverterMaxW: 0), isEmpty);
  });

  test('a fresh install knows nothing, private values only fill gaps', () async {
    final a = AppState(store, SilentLink(), clock: () => noon, private: const PrivateBox({}, false));
    await a.init();
    expect(a.askSystem, isTrue); expect(a.panelW, 0); expect(a.lat, isNull);
    await a.set('forecast', '1'); await a.loadForecast(); expect(a.forecastError, contains('location'));
    a.dispose();
    await store.set('capacityAh', '200');
    final b = AppState(store, SilentLink(), clock: () => noon, private: PrivateBox({'capacityAh': '100', ...BoxSetup(charger: chargers[1], array: const [[PanelSpec('p', 300, 40)]]).toSettings()..remove('capacityAh')}, false));
    await b.init();
    expect(b.askSystem, isFalse); expect(b.box.ah, 200); expect(b.panelW, 300);
    b.dispose();
  });

  testWidgets('first start asks for the system and uses the answers', (t) async {
    t.view.physicalSize = const Size(360, 740); t.view.devicePixelRatio = 1; t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(() { t.view.reset(); t.platformDispatcher.clearAllTestValues(); });
    final a = AppState(store, SilentLink(), clock: () => noon);
    await t.pumpWidget(SolarOneApp(a));
    Future<void> go() async { for (var i = 0; i < 8; i++) { await t.pump(const Duration(milliseconds: 80)); } expect(t.takeException(), isNull); }
    final list = find.byType(Scrollable);
    Future<void> tap(String x) async { final f = find.text(x); await t.scrollUntilVisible(f, 120, scrollable: list.first); await go(); await t.ensureVisible(f.first); await go(); await t.tap(f.first); await go(); }
    Future<void> type(String label, String v) async { final f = find.widgetWithText(TextField, label); await t.scrollUntilVisible(f, 120, scrollable: list.first); await t.ensureVisible(f); await go(); await t.enterText(f, v); await go(); }
    Future<void> next() async { await t.tap(find.text('Next')); await go(); }
    await tap('Describe my system');
    await next(); expect(find.text('Pick the volts of your battery.'), findsOneWidget);
    await tap('24 V'); await tap('Lead, AGM, gel'); await next(); expect(find.text('Enter the size in Ah.'), findsOneWidget);
    await type('Size of one battery', '120'); await next();
    await tap('Another charger'); await tap('PWM'); await type('Highest panel volts', '55'); await type('Highest charge current', '30'); await next();
    await type('Power (Pmax)', '330'); await type('Open circuit voltage (Voc)', '45,5'); await next(); // typed but not added: still counts
    await tap('No or not sure'); await tap('No'); await next();
    expect(find.text('Is this right?'), findsOneWidget); expect(find.text('Missing'), findsOneWidget);
    await t.tap(find.text('Save')); await go();
    expect(a.askSystem, isFalse); expect((a.box.volts, a.box.chem, a.box.ah, a.box.mainFuse, a.box.inverterW), (24, Chem.lead, 120.0, 0.0, 0.0));
    expect((a.box.charger.pwm, a.box.charger.maxVolts, a.panelW, a.chargerMaxA), (true, 55.0, 330.0, 30.0));
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Connect'))); await go();
    await tap('See it in 3D'); await t.tap(find.byTooltip('Show as drawing')); await go();
    await t.pumpWidget(const SizedBox()); a.dispose();
  });

  for (final (size, scale) in [(const Size(360, 740), 1.0), (const Size(360, 740), 1.4)]) {
    testWidgets('every page fits ${size.width.round()} px at text size $scale', (t) async {
      t.view.physicalSize = size; t.view.devicePixelRatio = 1; t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(() { t.view.reset(); t.platformDispatcher.clearAllTestValues(); });
      final a = AppState(store, SilentLink(), clock: () => noon, private: const PrivateBox({}, false));
      await t.pumpWidget(SolarOneApp(a));
      expect(find.text('What does your solar system look like?'), findsOneWidget);
      await t.ensureVisible(find.text('Try the demo')); await t.pump(); await t.tap(find.text('Try the demo')); await t.pump();
      for (final tab in ['Now', 'Solar', 'Battery', 'Plan', 'History', 'Connect']) {
        await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
        for (var i = 0; i < 6; i++) { await t.pump(const Duration(milliseconds: 80)); }
        expect(t.takeException(), isNull, reason: tab);
        await t.drag(find.byType(ListView).first, const Offset(0, -900)); await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull, reason: '$tab scrolled');
      }
      // Connect: check a panel and a battery, walk through every step, 3D placeholder and drawing
      Future<void> go() async { for (var i = 0; i < 8; i++) { await t.pump(const Duration(milliseconds: 80)); } final e = t.takeException(); expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : null); }
      Future<void> tapText(String x) async { final f = find.text(x); await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first); await go(); await t.tap(f.first); await go(); }
      for (final (kind, pick) in [('Solar panel', 'Same as mine, 400 W'), ('Battery', 'Same as mine')]) {
        await t.drag(find.byType(ListView).first, const Offset(0, 3000)); await go();
        await t.tap(find.descendant(of: find.byType(ListView), matching: find.text(kind)).first); await go();
        await t.tap(find.text(pick)); await go();
        await tapText('Show me how');
        await t.tap(find.byTooltip('Show as drawing')); await go(); await t.tap(find.text('Start')); await go();
        while (find.text('Next step').evaluate().isNotEmpty) { await t.tap(find.text('Next step')); await go(); }
        await t.tap(find.text('Done')); await go(); await t.pageBack(); await go();
      }
      await t.tap(find.byTooltip('Settings')); for (var i = 0; i < 6; i++) { await t.pump(const Duration(milliseconds: 100)); }
      expect(find.text('Keep recording in the background'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox()); a.dispose();
    });
  }
}
