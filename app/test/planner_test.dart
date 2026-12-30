import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_one/ble/link.dart';
import 'package:solar_one/data/app_state.dart';
import 'package:solar_one/data/analytics.dart';
import 'package:solar_one/data/planner.dart';
import 'package:solar_one/data/store.dart';
import 'package:solar_one/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class SilentLink extends BleLink { @override Future<void> start() async {} }
Outlook look(List<Device> d, {double left = 640, double sun = 0, int target = 3, double maxW = 1000}) =>
    Outlook(d, remainingWh: left, capacityWh: 1280, reserve: 15, sunWh: sun, target: target, inverterMaxW: maxW);

void main() {
  const lamp = Device('Lamp', 10, 5, on: true, must: true), laptop = Device('Laptop', 65, 2, ac: true, on: true);
  test('need per day includes the inverter', () {
    expect(lamp.dayWh, 50); expect(laptop.dayWh, closeTo((65 / .9 + 10) * 2, .01));
    expect(dayNeed([lamp, laptop.copyWith(on: false)]), 50);
    expect(lamp.copyWith(count: 3).dayWh, 150);
  });
  test('days, sun and reserve', () {
    expect(look([lamp]).days, closeTo((640 - 192) / 50, .01));
    expect(look([lamp], sun: 25).days, closeTo(448 / 25, .01));
    expect(look([lamp], sun: 60).days, double.infinity);
    expect(look([lamp], left: 100).days, 0);
    expect(look([lamp]).endPercent, 38);
  });
  test('make it fit: musts stay, others are cut, target is reached', () {
    final o = look([lamp, laptop.copyWith(hours: 5)]), f = o.fitted();
    expect(o.enough, isFalse); expect(f[0].hours, 5); expect(f[1].hours, inInclusiveRange(.5, 1.99));
    expect(look(f).enough, isTrue);
    final g = look([lamp.copyWith(hours: 24), laptop], target: 7).fitted();
    expect(g[1].on, isFalse); expect(g[0].hours, lessThan(24)); expect(look(g, target: 7).enough, isTrue);
    expect(look([lamp, laptop], left: 0).fitted().every((d) => !d.on), isTrue);
  });
  test('limits', () {
    const kettle = Device('Kettle', 900, .1, ac: true, on: true);
    expect(look([kettle], maxW: 550).tooBig.single.name, 'Kettle');
    expect(look([kettle, laptop.copyWith(count: 2)]).notTogether, isTrue);
    expect(look([const Device('Pump', 200, 1, on: true)]).tooBig, isNotEmpty);
  });
  test('watts from labels', () {
    for (final (s, w) in [('65', 65.0), ('65 W', 65.0), ('19 V 3.4 A', 64.6), ('5V x 2A', 10.0), ('12*1,5', 18.0), ('5 V 500 mA', 2.5), ('19V/3.42A', 64.98), ('7,5', 7.5)]) {
      expect(parseWatts(s), closeTo(w, .001), reason: s);
    }
    for (final s in ['', 'abc', '0', '-5', '99999', '6 5']) { expect(parseWatts(s), isNull, reason: s); }
  });
  test('saving devices and plans', () {
    expect(encodeDevices(decodeDevices(encodeDevices(starterDevices))!), encodeDevices(starterDevices));
    expect(decodeDevices('broken'), isNull);
    final l = usePlan([const Device('Phone', 9, 8), laptop], readyPlans['Blackout']!);
    expect(l.first.watts, 9); expect(l.first.hours, 1.5); expect(l[1].on, isFalse); expect(l.where((d) => d.on).length, 3);
  });

  group('page', () {
    late Store store; late AppState a;
    final noon = DateTime(2026, 12, 30, 12);
    setUpAll(() { sqfliteFfiInit(); databaseFactory = databaseFactoryFfiNoIsolate; });
    Future<void> settle(WidgetTester t) async { for (var i = 0; i < 8; i++) { await t.pump(const Duration(milliseconds: 80)); } }
    Future<void> open(WidgetTester t, {double scale = 1, bool demo = true, Size size = const Size(360, 2400)}) async {
      t.view.physicalSize = size; t.view.devicePixelRatio = 1; t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(() { t.view.reset(); t.platformDispatcher.clearAllTestValues(); });
      store = await Store.open(path: inMemoryDatabasePath);
      if (!demo) await store.addSample(Sample(t: noon.subtract(const Duration(hours: 3)).millisecondsSinceEpoch, soc: 46));
      a = AppState(store, SilentLink(), clock: () => noon);
      if (demo) { a.setDemo(true); } else { await a.set('later', '1'); }
      await t.pumpWidget(SolarOneApp(a)); await t.tap(find.text('Plan')); await settle(t);
    }
    Future<void> close(WidgetTester t) async { await t.pumpWidget(const SizedBox()); a.dispose(); await store.db.close(); }

    testWidgets('add an own device, change it, remove it, undo', (t) async {
      await open(t);
      await t.tap(find.text('Add')); await settle(t); await t.tap(find.text('My own device')); await settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'Add')); await settle(t);
      expect(find.text('Give it a name.'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'Name'), 'CPAP'); await t.enterText(find.widgetWithText(TextField, 'Watts'), '12 V 3 A'); await settle(t);
      expect(find.text('= 36 W'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Add')); await settle(t);
      expect(find.textContaining('36 W · 1 h a day'), findsOneWidget);
      expect(decodeDevices((await store.settings())['planDevices'])!.last.name, 'CPAP');
      await t.tap(find.text('CPAP')); await settle(t); await t.tap(find.byTooltip('More watts')); await t.tap(find.text('Save')); await settle(t);
      expect(find.textContaining('41 W'), findsOneWidget);
      await t.tap(find.text('CPAP')); await settle(t); await t.tap(find.text('Remove')); await settle(t);
      expect(find.text('CPAP'), findsNothing);
      await t.tap(find.text('Undo')); await settle(t);
      expect(find.text('CPAP'), findsOneWidget); expect(t.takeException(), isNull);
      await close(t);
    });
    testWidgets('make it fit reaches the target', (t) async {
      await open(t);
      await t.tap(find.text('Work')); await settle(t); await t.tap(find.widgetWithText(ChoiceChip, '7')); await settle(t);
      expect(find.text('Not enough for 7 days.'), findsOneWidget);
      await t.tap(find.text('Make it fit')); await settle(t);
      expect(find.textContaining('Enough for 7 days.'), findsOneWidget); expect(t.takeException(), isNull);
      await close(t);
    });
    testWidgets('no signal: last heard charge, not a full battery', (t) async {
      await open(t, demo: false);
      expect(find.text('46 %'), findsOneWidget); expect(find.textContaining('Last heard'), findsOneWidget);
      await close(t);
    });
    testWidgets('fits a small screen with large text', (t) async {
      await open(t, scale: 1.4, size: const Size(360, 740));
      await t.drag(find.byType(ListView).first, const Offset(0, -700)); await settle(t);
      await t.scrollUntilVisible(find.text('Laptop'), 100, scrollable: find.byType(Scrollable).first); await settle(t);
      await t.tap(find.text('Laptop')); await settle(t);
      expect(find.text('Change device'), findsOneWidget); expect(t.takeException(), isNull);
      await close(t);
    });
  });
}
