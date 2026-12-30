import 'dart:math';
import 'dart:typed_data';

/// One battery status. Positive current = charging.
class BatteryReading {
  BatteryReading({required this.time, required this.volts, required this.amps, required this.soc, this.health,
      this.capacityAh, this.remainingAh, this.cells = const [], this.temps = const [], this.problem = 0, this.cycles,
      this.chargeOn, this.dischargeOn});
  final DateTime time;
  final double volts, amps;
  final int soc;
  final int? health, cycles;
  final double? capacityAh, remainingAh;
  final List<double> cells, temps;
  final int problem;
  final bool? chargeOn, dischargeOn;

  double get watts => volts * amps;
  double? get cellSpreadMv => cells.length < 2 ? null : (cells.reduce(max) - cells.reduce(min)) * 1000;
  double? get coldest => temps.isEmpty ? null : temps.reduce(min);
  double? get hottest => temps.isEmpty ? null : temps.reduce(max);
}

/// Feeds on raw Bluetooth packets and returns a reading when one is complete.
abstract class BatteryDecoder {
  String get service;
  String get notifyChar;
  String get writeChar;
  /// Requests to send at the start and again when the battery goes quiet.
  List<List<int>> get requests;
  Duration get pollEvery;
  BatteryReading? add(List<int> packet, DateTime now);
}

int crc16Modbus(List<int> d) {
  var c = 0xffff;
  for (final b in d) {
    c ^= b;
    for (var i = 0; i < 8; i++) { c = (c & 1) != 0 ? (c >> 1) ^ 0xa001 : c >> 1; }
  }
  return c;
}

/// ECO-WORTHY's own BMS (service fff0). It pushes two frames, A1 (status) and A2 (cells),
/// each closed by a Modbus CRC. Newer firmware puts the 6-byte address in front and uses 0.1 A steps.
class EcoWorthyDecoder implements BatteryDecoder {
  @override String get service => 'fff0';
  @override String get notifyChar => 'fff1';
  @override String get writeChar => 'fff2';
  @override Duration get pollEvery => const Duration(seconds: 15);
  @override
  List<List<int>> get requests => const [
        [0xff, 8, 2, 0, 0x0b, 1, 0, 0x64, 1, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x00, 0x2d],
        [0xff, 8, 2, 0, 0x0b, 1, 0, 0x14, 1, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x65, 0xef],
      ];

  final List<int> _buf = [];
  Uint8List? _a1, _a2;
  bool _tenths = false;

  static bool _crcOk(List<int> d) {
    if (d.length < 20) return false;
    final c = crc16Modbus(d.sublist(0, d.length - 2));
    return d[d.length - 2] == (c & 0xff) && d.last == c >> 8;
  }

  @override
  BatteryReading? add(List<int> packet, DateTime now) {
    if (_crcOk(packet)) { _buf.clear(); return _frame(packet, now); }
    _buf.addAll(packet); // a frame split over several packets
    if (_crcOk(_buf)) { final f = List.of(_buf); _buf.clear(); return _frame(f, now); }
    if (_buf.length > 400) _buf.clear();
    return null;
  }

  BatteryReading? _frame(List<int> f, DateTime now) {
    // Bring both versions to the same positions: v2 = 6 address bytes, then the type, two bytes shorter header.
    final v1 = f[0] == 0xa1 || f[0] == 0xa2;
    final type = v1 ? f[0] : f[6];
    if (type != 0xa1 && type != 0xa2) return null;
    final d = Uint8List.fromList(v1 ? f : [0, 0, ...f]);
    if (type == 0xa1) { _a1 = d; _tenths = !v1; } else { _a2 = d; }
    final a1 = _a1, a2 = _a2;
    if (a1 == null || a2 == null || a1.length < 53 || a2.length < 82) return null;
    _a1 = _a2 = null;
    final s = ByteData.sublistView(a1), c = ByteData.sublistView(a2);
    final nCells = min(c.getUint16(14), 32), nTemps = min(c.getUint16(80), 8);
    final soc = s.getUint16(16), cap = s.getUint16(26) / 100;
    if (soc > 100) return null;
    return BatteryReading(
      time: now, soc: soc, health: s.getUint16(18), volts: s.getUint16(20) / 100,
      amps: s.getInt16(22) / (_tenths ? 10 : 100), capacityAh: cap, remainingAh: cap * soc / 100, problem: s.getUint16(51),
      cells: [for (var i = 0; i < nCells && 18 + 2 * i <= 80; i++) c.getUint16(16 + 2 * i) / 1000],
      temps: [for (var i = 0; i < nTemps && 84 + 2 * i <= a2.length - 2; i++) c.getInt16(82 + 2 * i) / 10]);
  }
}

/// JBD / Xiaoxiang BMS (service ff00), also sold inside ECO-WORTHY batteries. Request and answer.
class JbdDecoder implements BatteryDecoder {
  @override String get service => 'ff00';
  @override String get notifyChar => 'ff01';
  @override String get writeChar => 'ff02';
  @override Duration get pollEvery => const Duration(seconds: 5);
  @override
  List<List<int>> get requests => const [
        [0xdd, 0xa5, 3, 0, 0xff, 0xfd, 0x77],
        [0xdd, 0xa5, 4, 0, 0xff, 0xfc, 0x77],
      ];

  final List<int> _buf = [];
  List<double> _cells = const [];

  @override
  BatteryReading? add(List<int> packet, DateTime now) {
    _buf.addAll(packet);
    BatteryReading? out;
    while (true) {
      final start = _buf.indexOf(0xdd);
      if (start < 0) { _buf.clear(); return out; }
      if (start > 0) _buf.removeRange(0, start);
      if (_buf.length < 4) return out;
      final len = _buf[3], total = len + 7;
      if (_buf.length < total) return out;
      final f = _buf.sublist(0, total);
      final sum = f.sublist(2, 4 + len).fold<int>(0, (a, b) => a + b);
      if (f.last != 0x77 || ((0x10000 - sum) & 0xffff) != (f[4 + len] << 8 | f[5 + len])) { _buf.removeAt(0); continue; }
      _buf.removeRange(0, total);
      if (f[2] != 0) continue;
      out = _frame(f[1], Uint8List.fromList(f.sublist(4, 4 + len)), now) ?? out;
    }
  }

  BatteryReading? _frame(int cmd, Uint8List d, DateTime now) {
    final b = ByteData.sublistView(d);
    if (cmd == 4) { _cells = [for (var i = 0; i + 1 < d.length; i += 2) b.getUint16(i) / 1000]; return null; }
    if (cmd != 3 || d.length < 23) return null;
    final fet = d[20], nT = d[22];
    return BatteryReading(
      time: now, volts: b.getUint16(0) / 100, amps: b.getInt16(2) / 100, remainingAh: b.getUint16(4) / 100,
      capacityAh: b.getUint16(6) / 100, cycles: b.getUint16(8), problem: b.getUint16(16), soc: min(d[19], 100),
      chargeOn: fet & 1 != 0, dischargeOn: fet & 2 != 0, cells: _cells,
      temps: [for (var i = 0; i < nT && 24 + 2 * i < d.length; i++) (b.getUint16(23 + 2 * i) - 2731) / 10]);
  }
}
