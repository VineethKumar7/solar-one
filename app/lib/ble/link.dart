import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../protocol/battery.dart';
import '../protocol/victron.dart';

class FoundDevice {
  FoundDevice(this.id, this.name, this.rssi, {required this.isVictron});
  final String id, name;
  final int rssi;
  final bool isVictron;
}

enum LinkState { off, searching, connecting, live }

/// Talks to both devices. Read only: it never changes a setting on the charger or the battery.
class BleLink extends ChangeNotifier {
  void Function(VictronReading)? onVictron;
  void Function(BatteryReading)? onBattery;

  String? victronId, batteryId;
  Uint8List? victronKey;

  bool adapterOn = false, running = false, setupScan = false;
  VictronParseIssue? victronIssue;
  String? batteryIssue;
  LinkState battery = LinkState.off;
  final Map<String, FoundDevice> found = {};

  final _subs = <StreamSubscription>[];
  StreamSubscription? _notify, _conn;
  Timer? _rescan, _retry, _poll, _watch;
  BluetoothDevice? _dev;
  DateTime _lastBattery = DateTime(2000);
  bool _connecting = false;
  int _fails = 0;
  DateTime _heard = DateTime(2000), _scanAt = DateTime(2000);
  int _scanKind = 0, _quietTries = 0;

  /// A precaution, in case Android's filtered scan stalls.
  /// A quiet scan is replaced by the next kind (address, Victron maker id, everything), quickly at first and
  /// later every 3 minutes, because the box may simply be out of range.
  static bool quietTooLong({required Duration sinceHeard, required Duration sinceScan, required int tries}) {
    final wait = tries < 4 ? const Duration(seconds: 12) : const Duration(minutes: 3);
    return sinceHeard > const Duration(seconds: 12) && sinceScan > wait;
  }

  void _watchScan() {
    if (!running || !adapterOn || setupScan || victronId == null) return;
    final now = DateTime.now();
    if (!quietTooLong(sinceHeard: now.difference(_heard), sinceScan: now.difference(_scanAt), tries: _quietTries)) return;
    _quietTries++; _scanKind = (_scanKind + 1) % 3;
    debugPrint('charger quiet, scan kind $_scanKind');
    unawaited(_scan());
  }

  static final _services = [Guid('fff0'), Guid('ff00')];

  Future<void> start() async {
    if (running) return;
    running = true;
    FlutterBluePlus.setLogLevel(LogLevel.warning);
    _subs.add(FlutterBluePlus.onScanResults.listen((l) { for (final r in l) { _onScan(r); } }, onError: (Object e) => debugPrint('scan: $e')));
    _subs.add(FlutterBluePlus.adapterState.listen((s) {
      adapterOn = s == BluetoothAdapterState.on;
      if (adapterOn) { _scan(); _connect(); } else { battery = LinkState.off; }
      notifyListeners();
    }));
    // Android quietly weakens a scan that runs for 30 minutes, so start a fresh one before that.
    _rescan = Timer.periodic(const Duration(minutes: 9), (_) => _scan());
    _watch = Timer.periodic(const Duration(seconds: 4), (_) => _watchScan());
  }

  Future<void> stop() async {
    running = false;
    for (final s in _subs) { await s.cancel(); }
    _subs.clear();
    _rescan?.cancel(); _watch?.cancel(); _retry?.cancel();
    await _drop();
    try { await FlutterBluePlus.stopScan(); } catch (_) {}
  }

  Future<void> openSetup(bool on) async {
    setupScan = on;
    if (on) found.clear();
    await _scan();
  }

  Future<void> useDevices({String? victron, String? batteryDevice, Uint8List? key}) async {
    final changed = batteryDevice != batteryId;
    victronId = victron; batteryId = batteryDevice; victronKey = key; victronIssue = null;
    if (changed) { await _drop(); _fails = 0; }
    if (running && adapterOn) { await _scan(); unawaited(_connect()); }
    notifyListeners();
  }

  Future<void> _scan() async {
    if (!running || !adapterOn) return;
    try {
      // Known charger: a filtered scan, which Android keeps running with the screen off. Setup: listen to everything.
      final only = !setupScan && victronId != null;
      if (!setupScan && victronId == null) { await FlutterBluePlus.stopScan(); return; }
      _scanAt = DateTime.now();
      await FlutterBluePlus.startScan(
        withRemoteIds: only && _scanKind == 0 ? [victronId!] : const [],
        withMsd: only && _scanKind == 1 ? [MsdFilter(victronCompanyId, data: const [0x10])] : const [],
        continuousUpdates: true, androidCheckLocationServices: false,
        androidScanMode: setupScan ? AndroidScanMode.lowLatency : AndroidScanMode.balanced);
    } catch (e) { debugPrint('startScan: $e'); }
  }

  void _onScan(ScanResult r) {
    final id = r.device.remoteId.str, msd = r.advertisementData.manufacturerData[victronCompanyId];
    if (setupScan) {
      final name = r.advertisementData.advName.isNotEmpty ? r.advertisementData.advName : r.device.platformName;
      final solar = msd != null && isVictronSolar(msd);
      final up = name.toUpperCase();
      final bat = up.contains('ECO') || up.startsWith('DCHOUSE') || up.startsWith('BW') || up.startsWith('BATT') || id.startsWith('A5:C2:37') ||
          r.advertisementData.serviceUuids.any(_services.contains);
      if (solar || msd != null || bat) {
        found[id] = FoundDevice(id, name.isEmpty ? id : name, r.rssi, isVictron: msd != null);
        notifyListeners();
      }
    }
    if (id == victronId && msd != null) {
      _heard = DateTime.now(); _quietTries = 0;
      try {
        final v = parseVictron(msd, victronKey, DateTime.now());
        victronIssue = null;
        onVictron?.call(v);
      } on VictronParseException catch (e) {
        if (e.issue != VictronParseIssue.notSolar && victronIssue != e.issue) { victronIssue = e.issue; notifyListeners(); }
      }
    }
  }

  Future<void> _connect() async {
    if (!running || !adapterOn || batteryId == null || _connecting || battery == LinkState.live) return;
    _connecting = true;
    battery = LinkState.connecting;
    notifyListeners();
    final want = batteryId!;
    try {
      final d = _dev = BluetoothDevice.fromId(want);
      await d.connect(timeout: const Duration(seconds: 20), mtu: null);
      try { await d.requestMtu(247); } catch (_) {}
      final services = await d.discoverServices();
      final (dec, svc) = _pick(services) ?? (throw StateError('unknown battery type'));
      BluetoothCharacteristic ch(String u) => svc.characteristics.firstWhere((c) => c.characteristicUuid == Guid(u));
      final rx = ch(dec.notifyChar), tx = ch(dec.writeChar);
      _notify = rx.onValueReceived.listen((v) {
        final r = dec.add(v, DateTime.now());
        if (r == null) return;
        _lastBattery = r.time;
        if (battery != LinkState.live) { battery = LinkState.live; batteryIssue = null; _fails = 0; notifyListeners(); }
        onBattery?.call(r);
      });
      await rx.setNotifyValue(true);
      _conn = d.connectionState.listen((s) { if (s == BluetoothConnectionState.disconnected) _lost('Connection lost'); });
      Future<void> ask() async {
        for (final q in dec.requests) {
          await tx.write(q, withoutResponse: !tx.properties.write);
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
      _lastBattery = DateTime.now();
      await ask();
      _poll = Timer.periodic(dec.pollEvery, (_) async {
        final quiet = DateTime.now().difference(_lastBattery);
        if (quiet > const Duration(seconds: 60)) { _lost('The battery stopped answering'); return; }
        if (dec is JbdDecoder || quiet >= dec.pollEvery) { try { await ask(); } catch (_) {} }
      });
    } catch (e) {
      debugPrint('battery: $e');
      _connecting = false;
      _lost(e is StateError ? 'This battery type is not known yet' : 'Could not connect. Is the ECO-WORTHY app still open? Only one app can be connected.');
      return;
    }
    _connecting = false;
    if (want != batteryId) await _drop();
  }

  static (BatteryDecoder, BluetoothService)? _pick(List<BluetoothService> services) {
    for (final BatteryDecoder d in [EcoWorthyDecoder(), JbdDecoder()]) {
      for (final s in services) {
        final chars = s.characteristics.map((c) => c.characteristicUuid).toSet();
        if (s.serviceUuid == Guid(d.service) && chars.contains(Guid(d.notifyChar)) && chars.contains(Guid(d.writeChar))) return (d, s);
      }
    }
    return null;
  }

  void _lost(String why) {
    if (_connecting) return;
    batteryIssue = why;
    unawaited(_drop());
    if (!running || !adapterOn) return;
    battery = LinkState.searching;
    _fails++;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: _fails < 5 ? 8 : 45), _connect);
    notifyListeners();
  }

  Future<void> _drop() async {
    _poll?.cancel();
    final d = _dev; _dev = null;
    await _conn?.cancel(); await _notify?.cancel();
    _conn = _notify = null;
    battery = LinkState.off;
    try { await d?.disconnect(); } catch (_) {}
  }
}
