import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../ble/link.dart';
import '../protocol/battery.dart';
import '../protocol/victron.dart';
import 'analytics.dart';
import 'compat.dart';
import 'demo.dart';
import 'private_box.dart';
import 'store.dart';

class ForecastDay {
  ForecastDay(this.day, this.wh, this.lostWh, this.hours);
  final DateTime day;
  final double wh, lostWh;
  final List<double> hours;
}

class AppState extends ChangeNotifier {
  AppState(this.store, this.link, {this.clock = DateTime.now, this.private});
  final Store store;
  final BleLink link;
  final DateTime Function() clock;
  final PrivateBox? private; // null = look into assets/private
  static const _native = MethodChannel('solar_one/native');

  Map<String, String> _kv = {};
  VictronReading? _v;
  BatteryReading? _b;
  bool demo = false;
  DemoBox _demo = DemoBox();
  Timer? _tick;
  DateTime _saved = DateTime(2000);
  final _alerted = <String, DateTime>{};
  String _notice = '';
  List<ForecastDay>? forecast;
  String? forecastError;

  // ---- settings
  double _d(String k, double def) => double.tryParse(_kv[k] ?? '') ?? def;
  /// The user's own system. Before the setup is done it is an empty 12 V system: check [hasSystem].
  BoxSetup get box => demo ? demoSystem : _box ??= BoxSetup.read((k) => _kv[k]);
  BoxSetup? _box;
  static const demoSystem = BoxSetup(array: [[PanelSpec('400 W panel, 37 V', 400, 37, 13.8, true)]], mainFuse: 50, inverterW: 1000);
  bool get hasSystem => demo || _kv['charger'] != null;
  bool get askSystem => !hasSystem && _kv['later'] == null;
  /// The builder's own 3D model exists and shows this system.
  bool ownModel = false;
  Future<void> saveBox(BoxSetup b) async { for (final e in b.toSettings().entries) { await set(e.key, e.value); } if (forecastOn) await loadForecast(); }
  double get panelW => box.panelW;
  double get chargerMaxA => box.charger.maxAmps;
  double get capacityAhSetting => box.ah;
  /// Equal batteries joined side by side. Only one is heard over Bluetooth, the others are counted as doing the same.
  int get batteryCount => box.batteries;
  double get inverterMaxW => box.inverterW; // 0 = no inverter
  double get price => _d('price', 0.35);
  int get reserve => _d('reserve', 15).round();
  double? get lat => double.tryParse(_kv['lat'] ?? '');
  double? get lon => double.tryParse(_kv['lon'] ?? '');
  double get tilt => _d('tilt', 35);
  double get azimuth => _d('azimuth', 0);
  bool get background => _kv['background'] != '0';
  bool get forecastOn => _kv['forecast'] == '1';
  String? get victronId => _kv['victronId'];
  String? get batteryId => _kv['batteryId'];
  String? get victronName => _kv['victronName'];
  String? get batteryName => _kv['batteryName'];
  String? setting(String k) => _kv[k];
  bool get hasKey => _kv['victronKey'] != null;
  bool get configured => victronId != null || batteryId != null;

  // ---- live values: old readings are dropped instead of shown as if they were current
  static const fresh = Duration(seconds: 45);
  VictronReading? get victron => _v != null && clock().difference(_v!.time) < fresh ? _v : null;
  BatteryReading? get battery => _b != null && clock().difference(_b!.time) < fresh ? _b : null;
  DateTime? get lastHeard => [_v?.time, _b?.time].nonNulls.fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
  double? get pvW => victron?.pvWatts?.toDouble();
  bool get _chargerMissing => victronId != null && victron == null && !demo;
  double? get batW => battery == null ? null : _chargerMissing ? battery!.watts * batteryCount : batteryFlow(outW: victron?.outWatts ?? 0, batW: battery!.watts * batteryCount, volts: battery!.volts);
  /// True while the current is too small for the battery's own meter.
  bool get blind => battery != null && meterBlind(batW: battery!.watts, volts: battery!.volts);
  double? get loadW {
    final b = battery;
    if (b == null || _chargerMissing) return null; // without the charger the sum would be wrong
    return deviceWatts(outW: victron?.outWatts ?? 0, batW: b.watts * batteryCount, volts: b.volts);
  }
  double get capacityAh => ((_b?.capacityAh ?? 0) > 1 ? _b!.capacityAh! : capacityAhSetting) * batteryCount;
  double get remainingAh => _b?.remainingAh != null ? _b!.remainingAh! * batteryCount : capacityAh * (_b?.soc ?? 0) / 100;
  double get remainingWh => remainingAh * box.cellVolts;
  double get capacityWh => capacityAh * box.cellVolts;
  double? get timeLeft => battery == null ? null : hoursLeft(amps: batW! / battery!.volts, remainingAh: remainingAh, capacityAh: capacityAh, reserve: reserve);
  bool get limitedNow => victron != null && victron!.state == 3 && (victron!.amps ?? 0) >= chargerMaxA * .97;

  Future<void> init() async {
    _kv = await store.settings();
    final mine = private ?? await PrivateBox.load();
    ownModel = mine.model;
    for (final e in mine.settings.entries) { if (!_kv.containsKey(e.key)) { _kv[e.key] = e.value; await store.set(e.key, e.value); } }
    link.onVictron = (v) { if (!demo) _v = v; };
    link.onBattery = (b) { if (!demo) _b = b; };
    link.addListener(notifyListeners);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    await _applyDevices();
    if (configured) unawaited(startLink());
    if (forecastOn) unawaited(loadForecast());
  }

  Future<void> _applyDevices() => link.useDevices(victron: victronId, batteryDevice: batteryId,
      key: _kv['victronKey'] == null ? null : parseVictronKey(_kv['victronKey']!));

  Future<void> startLink() async {
    try { await _native.invokeMethod('permissions'); } catch (_) {}
    await link.start();
    if (background && configured) await _service(true);
  }

  Future<void> _service(bool on) async {
    try { await _native.invokeMethod(on ? 'startService' : 'stopService', {'text': _notice.isEmpty ? 'Listening to your box' : _notice}); } catch (_) {}
  }

  Future<void> set(String k, String? v) async {
    _box = null;
    if (v == null) { _kv.remove(k); await store.unset(k); } else { _kv[k] = v; await store.set(k, v); }
    if (const ['victronId', 'batteryId', 'victronKey'].contains(k)) await _applyDevices();
    if (k == 'background') await _service(background && configured);
    if (k == 'forecast') { forecast = null; if (forecastOn) unawaited(loadForecast()); }
    notifyListeners();
  }

  void setDemo(bool on) {
    demo = on; _v = null; _b = null; _demo = DemoBox();
    if (on) _demoStep();
    notifyListeners();
  }

  void _demoStep() { final (v, b) = _demo.live(clock()); _v = v; _b = b; }

  void _onTick() {
    if (demo) { _demoStep(); notifyListeners(); return; }
    final now = clock();
    if (now.difference(_saved) >= const Duration(seconds: 30) && (victron != null || battery != null)) {
      _saved = now;
      unawaited(store.addSample(current(now)));
      _checkAlerts();
      _updateNotice();
    }
    notifyListeners();
  }

  Sample current(DateTime now) {
    final v = victron, b = battery;
    return Sample(t: now.millisecondsSinceEpoch, pvW: v?.pvWatts?.toDouble(), outW: v?.outWatts, state: v?.state,
        yieldWh: v?.yieldTodayWh, batW: loadW == null || b == null ? null : b.watts * batteryCount, soc: b?.soc, batV: b?.volts ?? v?.volts, temp: b?.coldest, spread: b?.cellSpreadMv);
  }

  void _updateNotice() {
    final t = [if (battery != null) '${battery!.soc} %', if (pvW != null) 'sun ${pvW!.round()} W', if (loadW != null) 'use ${loadW!.round()} W'].join(' · ');
    if (t == _notice || !background) return;
    _notice = t;
    _native.invokeMethod('updateService', {'text': t}).catchError((_) => null);
  }

  // ---- alerts
  static List<(String, String, String)> alertsFor(BatteryReading? b, VictronReading? v, {required int reserve, required double? loadW, required double inverterMaxW}) => [
        if (v?.errorText != null) ('victron', 'Solar charger: ${v!.errorText}', 'Error ${v.error}. Look at the charger before you use the box again.'),
        if (b != null) ...[
          if (b.problem != 0) ('bms', 'The battery reports a protection', 'Code 0x${b.problem.toRadixString(16).toUpperCase()}. Open the Battery page for the details.'),
          if (b.soc <= reserve && b.amps < .2) ('low', 'Battery at ${b.soc} %', 'You wanted to keep $reserve %. Unplug something or wait for sun.'),
          if ((b.coldest ?? 20) < 2 && b.amps > .5) ('cold', 'Charging a cold battery (${b.coldest!.toStringAsFixed(0)} °C)', 'LiFePO4 is damaged by charging below 0 °C. Unplug the panel or warm the box.'),
          if ((b.hottest ?? 20) > 50) ('hot', 'Battery at ${b.hottest!.toStringAsFixed(0)} °C', 'Reduce the load and open the lid.'),
          // Near full the cells always drift apart, so only the flat part of the curve counts.
          if ((b.cellSpreadMv ?? 0) > 60 && b.soc < 95 && b.soc > 15) ('cells', 'Cells are ${b.cellSpreadMv!.round()} mV apart', 'Charge to 100 % and let it rest there for a few hours, so the battery can balance.'),
        ],
        if (loadW != null && inverterMaxW > 0 && loadW > inverterMaxW / .9 + 40) ('load', 'Using ${loadW.round()} W', 'That is more than your ${inverterMaxW.round()} W limit.'),
      ];
  List<(String, String, String)> get alerts => alertsFor(battery, victron, reserve: reserve, loadW: loadW, inverterMaxW: inverterMaxW);

  void _checkAlerts() {
    for (final (id, title, body) in alerts) {
      final last = _alerted[id];
      if (last != null && clock().difference(last) < const Duration(hours: 6)) continue;
      _alerted[id] = clock();
      unawaited(store.addEvent(id, title, body));
      _native.invokeMethod('alert', {'id': id, 'title': title, 'text': body}).catchError((_) => null);
    }
  }

  // ---- history
  DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
  final _past = <DateTime, DaySummary>{};

  Future<List<Sample>> samplesOf(DateTime day) async =>
      demo ? _demo.day(day, until: clock()) : store.between(day, DateTime(day.year, day.month, day.day + 1));

  Future<DaySummary> summaryOf(DateTime day) async {
    final today = day == dayOf(clock());
    if (!demo && !today && _past[day] != null) return _past[day]!;
    final s = summarize(day, await samplesOf(day), before: demo ? null : await store.lastYieldBefore(day), chargerMaxA: chargerMaxA);
    if (!demo && !today) _past[day] = s;
    return s;
  }

  Future<List<DaySummary>> lastDays(int n) async {
    final t = dayOf(clock());
    return [for (var i = n - 1; i >= 0; i--) await summaryOf(DateTime(t.year, t.month, t.day - i))];
  }

  /// The last charge that was heard, also from before the app was restarted.
  Future<({int soc, DateTime at})?> lastSoc() async {
    if (demo) return null;
    final s = await store.lastSoc();
    return s == null ? null : (soc: s.soc!, at: s.time);
  }

  /// Sun per day over the last week. Today is left out because it is not over; null until a day was recorded.
  Future<double?> averageSun() async {
    final d = (await lastDays(8)).where((d) => d.day != dayOf(clock()) && (d.loggedMin > 0 || d.solarWh > 0)).toList();
    return d.isEmpty ? null : d.fold(0.0, (s, x) => s + x.solarWh) / d.length;
  }

  Future<String?> exportCsv() async {
    final rows = demo ? _demo.day(dayOf(clock()), until: clock()) : await store.between(DateTime(2020), DateTime(2100));
    final csv = StringBuffer('time,solar_w,charger_out_w,battery_w,used_w,soc_percent,battery_v,temp_c,cell_spread_mv,yield_today_wh,charger_state\n');
    for (final s in rows) {
      csv.writeln([s.time.toIso8601String(), s.pvW, s.outW, s.batW, s.loadW, s.soc, s.batV, s.temp, s.spread, s.yieldWh, s.state]
          .map((x) => x is double ? x.toStringAsFixed(2) : x ?? '').join(','));
    }
    return _native.invokeMethod<String>('saveCsv', {'name': 'solarone-${clock().toIso8601String().substring(0, 10)}${demo ? '-demo' : ''}.csv', 'text': csv.toString()});
  }

  // ---- forecast (optional, needs internet: sends only the rounded position and panel angle to open-meteo.com)
  Future<void> loadForecast() async {
    forecastError = lat == null || lon == null ? 'Enter your location in Settings first.' : panelW <= 0 ? 'Add your panels in Settings first.' : null;
    if (forecastError != null) { forecast = null; notifyListeners(); return; }
    try {
      final r = await http.get(Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': lat!.toStringAsFixed(1), 'longitude': lon!.toStringAsFixed(1), 'hourly': 'global_tilted_irradiance',
        'tilt': '${tilt.round()}', 'azimuth': '${azimuth.round()}', 'timezone': 'auto', 'forecast_days': '4'})).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception('status ${r.statusCode}');
      forecast = parseForecast(r.body, panelW: todayWith(box)!.usefulWatts, chargerMaxA: chargerMaxA, volts: box.chargeVolts);
    } catch (e) {
      debugPrint('forecast: $e');
      forecastError = 'No forecast right now. Check the internet connection.';
    }
    notifyListeners();
  }

  static List<ForecastDay> parseForecast(String body, {required double panelW, required double chargerMaxA, double volts = 13.4}) {
    final h = (jsonDecode(body) as Map)['hourly'] as Map, times = h['time'] as List, w = h['global_tilted_irradiance'] as List;
    final days = <DateTime, ({double wh, double lost, List<double> hours})>{};
    for (var i = 0; i < times.length; i++) {
      final t = DateTime.parse(times[i] as String), d = DateTime(t.year, t.month, t.day);
      final f = forecastHour((w[i] as num?)?.toDouble() ?? 0, panelW: panelW, chargerMaxA: chargerMaxA, volts: volts), o = days[d];
      days[d] = (wh: (o?.wh ?? 0) + f.wh, lost: (o?.lost ?? 0) + f.lostWh, hours: [...?o?.hours, f.wh]);
    }
    return [for (final e in days.entries) ForecastDay(e.key, e.value.wh, e.value.lost, e.value.hours)];
  }

  @override
  void dispose() { _tick?.cancel(); link.removeListener(notifyListeners); super.dispose(); }
}
