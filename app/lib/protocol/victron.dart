import 'dart:typed_data';
import 'package:pointycastle/export.dart';

/// Victron "Instant readout": the charger broadcasts an encrypted status every
/// second or so. No connection needed, so VictronConnect keeps working too.
/// Layout after the company id 0x02E1:
/// 0-1 prefix (0x10 ..), 2-3 model id, 4 record type (1 = solar charger),
/// 5-6 counter (LE), 7 first byte of the key, 8.. AES-128-CTR data.
const victronCompanyId = 0x02E1;

class VictronReading {
  VictronReading({required this.time, required this.state, required this.error, this.volts, this.amps,
      this.yieldTodayWh, this.pvWatts, this.loadAmps});
  final DateTime time;
  final int? state, error;
  final double? volts, amps, loadAmps;
  final int? yieldTodayWh, pvWatts;

  double get outWatts => (volts ?? 0) * (amps ?? 0);

  String get stateName => switch (state) {
        0 => 'Off', 1 => 'Low power', 2 => 'Fault', 3 => 'Bulk', 4 => 'Absorption', 5 => 'Float', 6 => 'Storage',
        7 => 'Equalize', 245 => 'Starting up', 246 => 'Repeated absorption', 247 => 'Auto equalize',
        252 => 'External control', null => 'Unknown', _ => 'State $state' };

  String get stateHelp => switch (state) {
        0 => 'Not charging: no usable sun, or charging is switched off.',
        3 => 'Charging with everything the panel can give.',
        4 => 'Almost full: voltage is held while the current drops.',
        5 => 'Full. The panel now covers what you use.',
        6 => 'Full and resting at a lower voltage.',
        2 => 'The charger stopped because of a fault.',
        _ => 'The charger is changing state.' };

  String? get errorText => victronErrorText(error);
}

String? victronErrorText(int? e) => switch (e) {
      null || 0 => null,
      1 => 'Battery temperature too high', 2 => 'Battery voltage too high',
      3 || 4 || 5 => 'Remote temperature sensor failed', 6 || 7 || 8 => 'Remote voltage sense failed',
      11 => 'Battery ripple voltage too high', 14 => 'Battery too cold to charge',
      17 => 'Charger too hot', 18 => 'Charger over-current', 20 => 'Bulk charging took too long',
      21 => 'Current sensor problem', 26 => 'Charger terminals too hot: check the screws',
      33 => 'Panel voltage too high: unplug the panel', 34 => 'Panel current too high',
      38 || 39 => 'Panel input shut down to protect the battery',
      _ => 'Victron error $e' };

enum VictronParseIssue { notSolar, missingKey, wrongKey, malformed }

class VictronParseException implements Exception {
  VictronParseException(this.issue);
  final VictronParseIssue issue;
  @override
  String toString() => 'Victron: ${issue.name}';
}

/// Accepts whatever VictronConnect copies ("Encryption key: 0df4..." too). Null when there is no key in it.
Uint8List? parseVictronKey(String text) {
  final m = RegExp(r'(?<![0-9a-fA-F])[0-9a-fA-F]{32}(?![0-9a-fA-F])').firstMatch(text.replaceAll(RegExp(r'[ \-]'), ' ').trim()) ??
      RegExp(r'^[0-9a-fA-F]{32}$').firstMatch(text.replaceAll(RegExp(r'[^0-9a-fA-F]'), ''));
  return m == null ? null : hexBytes(m[0]!);
}

Uint8List hexBytes(String s) =>
    Uint8List.fromList([for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

bool isVictronSolar(List<int> d) => d.length >= 12 && d[0] == 0x10 && d[4] == 0x01;

Uint8List victronDecrypt(Uint8List key, int iv, List<int> cipher) {
  final aes = AESEngine()..init(true, KeyParameter(key));
  final out = Uint8List(cipher.length);
  final block = Uint8List(16), stream = Uint8List(16);
  var counter = iv;
  for (var i = 0; i < cipher.length; i += 16) {
    block.fillRange(0, 16, 0);
    block[0] = counter & 0xff; block[1] = (counter >> 8) & 0xff; block[2] = (counter >> 16) & 0xff;
    aes.processBlock(block, 0, stream, 0);
    for (var j = 0; j < 16 && i + j < cipher.length; j++) { out[i + j] = cipher[i + j] ^ stream[j]; }
    counter++;
  }
  return out;
}

VictronReading parseVictron(List<int> d, Uint8List? key, DateTime now) {
  if (!isVictronSolar(d)) throw VictronParseException(VictronParseIssue.notSolar);
  if (key == null) throw VictronParseException(VictronParseIssue.missingKey);
  if (d[7] != key[0]) throw VictronParseException(VictronParseIssue.wrongKey);
  return parseVictronPlain(victronDecrypt(key, d[5] | d[6] << 8, d.sublist(8)), now);
}

VictronReading parseVictronPlain(Uint8List p, DateTime now) {
  if (p.length < 12) throw VictronParseException(VictronParseIssue.malformed);
  final b = ByteData.sublistView(p);
  final v = b.getInt16(2, Endian.little), a = b.getInt16(4, Endian.little);
  final y = b.getUint16(6, Endian.little), pv = b.getUint16(8, Endian.little);
  final load = b.getUint16(10, Endian.little) & 0x1ff;
  return VictronReading(
    time: now, state: p[0] == 0xff ? null : p[0], error: p[1] == 0xff ? null : p[1],
    volts: v == 0x7fff ? null : v / 100, amps: a == 0x7fff ? null : a / 10,
    yieldTodayWh: y == 0xffff ? null : y * 10, pvWatts: pv == 0xffff ? null : pv,
    loadAmps: load == 0x1ff ? null : load / 10);
}
