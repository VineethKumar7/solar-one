import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:solar_one/data/analytics.dart';
import 'package:solar_one/protocol/battery.dart';
import 'package:solar_one/protocol/victron.dart';

final now = DateTime(2026, 12, 30, 12);
List<int> crc(List<int> d) { final c = crc16Modbus(d); return [...d, c & 0xff, c >> 8]; }
List<int> jbd(int cmd, List<int> data) {
  final body = [0, data.length, ...data];
  final k = (0x10000 - body.fold<int>(0, (a, b) => a + b)) & 0xffff;
  return [0xdd, cmd, ...body, k >> 8, k & 0xff, 0x77];
}

void main() {
  group('Victron', () {
    // Real broadcast of a MPPT 75/15, published in the victron-ble project's tests.
    final adv = hexBytes('100242a0016207adceb37b605d7e0ee21b24df5c');
    final key = hexBytes('adeccb947395801a4dd45a2eaa44bf17');
    test('decrypts a real 75/15 broadcast', () {
      final r = parseVictron(adv, key, now);
      expect([r.state, r.volts, r.amps, r.yieldTodayWh, r.pvWatts, r.loadAmps], [4, 13.88, 1.4, 30, 19, 0.0]);
      expect(r.stateName, 'Absorption');
    });
    test('wrong or missing key is reported, not shown as data', () {
      final bad = Uint8List.fromList(key)..[0] = 1;
      expect(() => parseVictron(adv, bad, now), throwsA(isA<VictronParseException>().having((e) => e.issue, 'issue', VictronParseIssue.wrongKey)));
      expect(() => parseVictron(adv, null, now), throwsA(isA<VictronParseException>().having((e) => e.issue, 'issue', VictronParseIssue.missingKey)));
    });
    test('"not available" values stay empty', () {
      final r = parseVictronPlain(hexBytes('0300fb09650032000901ffff31bc45ad'), now);
      expect([r.amps, r.pvWatts, r.loadAmps], [10.1, 265, null]);
    });
    test('reads the key out of pasted text', () {
      const k = 'adeccb947395801a4dd45a2eaa44bf17';
      expect(parseVictronKey(' $k\n'), key);
      expect(parseVictronKey('MAC: f0508edb4094\nEncryption key: $k'), key);
      expect(parseVictronKey('ad ec cb 94 73 95 80 1a 4d d4 5a 2e aa 44 bf 17'), key);
      expect(parseVictronKey('123456'), isNull);
    });
  });

  group('ECO-WORTHY', () {
    void u16(List<int> d, int p, int v) { d[p] = (v >> 8) & 0xff; d[p + 1] = v & 0xff; }
    (List<int>, List<int>) frames({int amps = -1234}) {
      final a = List.filled(60, 0)..[0] = 0xa1, b = List.filled(96, 0)..[0] = 0xa2;
      u16(a, 16, 72); u16(a, 18, 100); u16(a, 20, 1328); u16(a, 22, amps); u16(a, 26, 10000);
      u16(b, 14, 4); for (var i = 0; i < 4; i++) { u16(b, 16 + 2 * i, 3318 + i * 2); }
      u16(b, 80, 2); u16(b, 82, 85); u16(b, 84, -20);
      return (a, b);
    }
    void check(BatteryReading? r) {
      expect(r, isNotNull);
      expect([r!.soc, r.health, r.volts, r.amps, r.capacityAh, r.remainingAh], [72, 100, 13.28, -12.34, 100, 72]);
      expect(r.cells, [3.318, 3.320, 3.322, 3.324]);
      expect(r.cellSpreadMv, closeTo(6, 0.001));
      expect(r.temps, [8.5, -2.0]);
    }
    test('request commands carry the right checksum', () {
      for (final q in EcoWorthyDecoder().requests) { expect(crc(q.sublist(0, 16)), anyOf([equals(q), equals([...q.sublist(0, 16), q[17], q[16]])])); }
    });
    test('version 1 frames', () {
      final (a, b) = frames(); final d = EcoWorthyDecoder();
      expect(d.add(crc(a), now), isNull);
      check(d.add(crc(b), now));
    });
    test('version 2 frames: address in front, 0.1 A steps', () {
      final (a, b) = frames(amps: -123); final d = EcoWorthyDecoder();
      List<int> v2(List<int> f, int t) => crc([1, 2, 3, 4, 5, 6, t, 0, ...f.sublist(10)]);
      d.add(v2(a, 0xa1), now);
      final r = d.add(v2(b, 0xa2), now)!;
      expect([r.soc, r.amps, r.volts], [72, -12.3, 13.28]);
    });
    test('split packets are joined, damaged ones dropped', () {
      final (a, b) = frames(); final d = EcoWorthyDecoder();
      final f = crc(a);
      expect(d.add(f.sublist(0, 20), now), isNull);
      expect(d.add(f.sublist(20), now), isNull);
      final broken = crc(b)..[30] ^= 0xff;
      expect(d.add(broken, now), isNull);
      check(d.add(crc(b), now));
    });
  });

  test('JBD battery, answer split in 20-byte packets', () {
    final d = JbdDecoder();
    expect(d.add(jbd(4, [0x0c, 0xf6, 0x0c, 0xf8, 0x0c, 0xf7, 0x0c, 0xf6]), now), isNull);
    final f = jbd(3, [5, 0x30, 0xfe, 0x0c, 0x1c, 0x20, 0x27, 0x10, 0, 12, 0, 0, 0, 0, 0, 0, 0, 0, 0x20, 72, 3, 4, 1, 0x0b, 0x01]);
    expect(d.add(f.sublist(0, 20), now), isNull);
    final r = d.add(f.sublist(20), now)!;
    expect([r.volts, r.amps, r.soc, r.cycles, r.chargeOn, r.dischargeOn, r.temps.single], [13.28, -5.0, 72, 12, true, true, 8.6]);
    expect(r.cells, [3.318, 3.32, 3.319, 3.318]);
    expect(d.add(f..[6] ^= 1, now), isNull);
  });

  group('Analytics', () {
    Sample s(int min, {double pv = 0, double? out, double bat = 0, int? y, int soc = 50, int? st, double v = 13.4}) => Sample(
        t: DateTime(2026, 12, 30, 0, min).millisecondsSinceEpoch, pvW: pv, outW: out ?? pv, batW: bat, yieldWh: y, soc: soc, state: st, batV: v);
    test('one hour: solar, used, battery', () {
      final d = summarize(now, [for (var i = 0; i <= 60; i++) s(i, pv: 100, bat: 40)]);
      expect(d.solarWh, closeTo(100, .01)); expect(d.usedWh, closeTo(60, .01)); expect(d.chargedWh, closeTo(40, .01));
      expect(d.loggedMin, closeTo(60, .01));
    });
    test("yesterday's counter after midnight is not counted again", () {
      final before = s(0, y: 340);
      final d = summarize(now, [s(1, y: 340), s(2, y: 340), s(500, y: 0), s(501, y: 10, pv: 5), s(900, y: 120, pv: 5)], before: before);
      expect(d.solarWh, 120);
      expect(summarize(now, [s(1, y: 340), s(500, y: 0), s(900, y: 120, pv: 5)]).solarWh, 120);
    });
    test('gaps are not filled in', () => expect(summarize(now, [s(0, pv: 100), s(60, pv: 100)]).solarWh, 0));
    test('15 A limit is noticed', () {
      final d = summarize(now, [s(0, pv: 205, st: 3), s(1, pv: 205, st: 3), s(2, pv: 100, st: 3), s(3)]);
      expect(d.limitedMin, closeTo(2, .01));
    });
    test('time left', () {
      expect(hoursLeft(amps: -10, remainingAh: 60, capacityAh: 100, reserve: 10), 5);
      expect(hoursLeft(amps: 10, remainingAh: 60, capacityAh: 100), 4);
      expect(hoursLeft(amps: .1, remainingAh: 60, capacityAh: 100), isNull);
      expect(hoursText(1.999), '2 h 00');
    });
    test('planner', () {
      final k = plan(acW: 1000, dcW: 0, hours: .1, remainingWh: 896, capacityWh: 1280, reserve: 10, inverterMaxW: 1000);
      expect(k.dcWatts, closeTo(1121, 1)); expect(k.fits, isTrue);
      expect(plan(acW: 1000, dcW: 0, hours: 1, remainingWh: 896, capacityWh: 1280, reserve: 10, inverterMaxW: 1000).fits, isFalse);
      expect(plan(acW: 1000, dcW: 0, hours: .1, remainingWh: 896, capacityWh: 1280, reserve: 10, inverterMaxW: 550).overLimit, isTrue);
    });
    test('forecast respects the charger limit', () {
      final f = forecastHour(1000, panelW: 405, chargerMaxA: 15);
      expect(f.wh, closeTo(201, .1)); expect(f.lostWh, closeTo(143.25, .1));
    });
  });
}
