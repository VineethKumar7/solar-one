import 'package:flutter_test/flutter_test.dart';
import 'package:solar_one/data/compat.dart';
import 'package:flutter/material.dart' show ColorScheme;
import 'package:solar_one/data/rig.dart';
import 'package:solar_one/ui/rig_drawing.dart';
import 'package:solar_one/ui/theme.dart';

PanelOption opt(List<PanelOption> l, String t) => l.firstWhere((o) => o.title.contains(t));
Charger ch(String n) => chargers.firstWhere((c) => c.name == n);
final c15 = ch('75/15'), c30 = ch('100/30');
const own = PanelSpec('mine', 405, 37.2, 13.76, true), twin = PanelSpec('twin', 405, 37.2, 13.76), camping = PanelSpec('camping', 100, 22, 5.8);
final box = BoxSetup(charger: c15, array: const [[own]], mainFuse: 50, inverterW: 1000);
/// Systems other people may have.
final boxes = [
  box,
  BoxSetup(charger: c30, array: const [[own], [own]], mainFuse: 100, batteries: 2),
  BoxSetup(volts: 24, charger: ch('100/20'), array: const [[own, own]], chem: Chem.lead, ah: 120),
  BoxSetup(charger: Charger.other(volts: 55, amps: 30, pwm: true), array: const [[camping], [camping], [camping]], mainFuse: 40),
  BoxSetup(charger: Charger.other(volts: 150, amps: 60)),
];

void checkRig(Rig r) {
  final ids = {for (final n in r.nodes) n.id};
  expect(ids.length, r.nodes.length, reason: 'ids are unique');
  for (final w in r.wires) {
    expect(ids, containsAll([w.a, w.b]));
    expect(w.step, lessThanOrEqualTo(r.steps.length));
    // A wire may not hang on a part that is not there yet.
    expect(w.step, greaterThanOrEqualTo(r[w.a].step), reason: '${w.a} -> ${w.b}');
    expect(w.step, greaterThanOrEqualTo(r[w.b].step), reason: '${w.a} -> ${w.b}');
  }
  for (final n in r.nodes) { expect(r.wires.any((w) => w.a == n.id || w.b == n.id), isTrue, reason: '${n.id} is connected'); }
}

/// Follows + and - through the plugs: the two must never meet.
void checkNoShort(Rig r) {
  final parent = <String, String>{};
  String find(String x) { while (parent[x] != null && parent[x] != x) { x = parent[x]!; } return x; }
  void join(String a, String b) { final x = find(a), y = find(b); if (x != y) parent[x] = y; }
  String port(String id, String p) => switch (r[id].kind) { 'y' || 'fuse' || 'stud' => id, 'inlet' => '$id:${p[0]}', _ => '$id:$p' };
  for (final w in r.wires) { join(port(w.a, w.ap), port(w.b, w.bp)); }
  for (final n in r.nodes) {
    if (n.kind == 'panel' || n.kind == 'battery' || n.kind == 'lead') expect(find('${n.id}:+') == find('${n.id}:-'), isFalse, reason: '${n.id} is shorted');
  }
  expect(find('inlet:+') == find('inlet:-'), isFalse);
}

/// In the drawing every wire ends at its parts, stays on the page and only battery - wires may run below both ends.
void checkDrawing(Rig r) {
  final d = RigPainter(r, 0, Pal.light, const ColorScheme.light());
  for (final w in r.wires) {
    final pts = d.route(w), ys = [pts.first.dy, pts.last.dy]..sort(), name = '${w.a} ${w.ap} -> ${w.b} ${w.bp}';
    expect(pts.length, greaterThan(1));
    for (final p in pts) {
      expect(p.dx, inInclusiveRange(0, RigPainter.w), reason: name); expect(p.dy, inInclusiveRange(0, RigPainter.h), reason: name);
      if (!(w.color == '-' && (r[w.b].id.startsWith('bat') || r[w.b].kind == 'socket')) && w.color != 'link') expect(p.dy, inInclusiveRange(ys.first - 15, ys.last + 15), reason: name);
    }
    for (var i = 1; i < pts.length; i++) { expect((pts[i].dx - pts[i - 1].dx).abs() < .01 || (pts[i].dy - pts[i - 1].dy).abs() < .01, isTrue, reason: '$name is not straight'); }
  }
}

void main() {
  test('my own panel: the estimate matches the data sheet and the 75/15 limit', () {
    expect(own.vmp, closeTo(31.26, .3)); expect(own.imp, closeTo(12.96, .1));
    expect(const PanelSpec('x', 405, 37.2).isc, closeTo(13.76, .4));
    expect(todayWith(box)!.inBattery(1), 201); expect(todayWith(box)!.verdict, Verdict.yes);
    expect(todayWith(box, c30)!.inBattery(1), closeTo(344, 3));
  });

  test('a second 405 W panel: side by side with care, never in a row on the 75/15', () {
    final l = panelOptions(twin, box: box, charger: c15);
    expect(opt(l, 'new one, side by side').verdict, Verdict.care);
    final row = opt(l, 'in a row');
    expect(row.voc, closeTo(74.4, .01)); expect(row.verdict, Verdict.no); // 74.4 V looks fine but frost makes 85 V
    expect(l.first.title, contains('side by side'));
    expect(l.first.inBattery(.2), closeTo(2 * todayWith(box)!.inBattery(.2), 1));
    expect(l.first.inBattery(1), 201);
    expect(opt(panelOptions(twin, box: box, charger: c30), 'in a row').verdict, Verdict.yes);
  });

  test('a 100 W camping panel must not sit beside the 405 W panel', () {
    final l = panelOptions(camping, box: box, charger: c15);
    expect(opt(l, 'side by side').verdict, Verdict.no);
    expect(opt(l, 'Only').verdict, Verdict.yes);
    final row = opt(l, 'in a row'); expect(row.verdict, Verdict.care); expect(row.voc, closeTo(59.2, .01));
    expect(worthIt(row, box), isFalse); // the small panel holds the big one back
    expect(opt(panelOptions(camping, box: box, n: 2, charger: c15), 'Only the 2 new panels, in a row').verdict, Verdict.yes);
  });

  test('limits', () {
    expect(PanelOption('', [[const PanelSpec('thin film', 100, 88)]], 1, c15, box).verdict, Verdict.no);
    expect(PanelOption('', [[const PanelSpec('70 V', 300, 70)]], 1, c15, box).verdict, Verdict.no);
    expect(PanelOption('', [[const PanelSpec('65 V', 300, 65)]], 1, c15, box).verdict, Verdict.yes);
    expect(maxLabelVolts(c15), 65); expect(maxLabelVolts(c30), 87);
    expect(PanelOption('', [[const PanelSpec('6 V', 10, 7)]], 1, c15, box).verdict, Verdict.no);
    expect(PanelOption('', [[const PanelSpec('low', 50, 19)]], 1, c15, box).verdict, Verdict.care);
    expect(opt(panelOptions(const PanelSpec('big', 550, 49.8, 14), box: box, charger: c15), 'Only').verdict, Verdict.yes); // 550 W, 49.8 V: allowed, capped
    expect(opt(panelOptions(twin, box: box, n: 3, charger: c15), 'Only the 3 new panels, side').verdict, Verdict.no);
    expect(const PanelSpec('typo', 405, 13.76, 37.2).problem, isNull); // swapped values give the same product...
    expect(PanelOption('', [[const PanelSpec('typo', 405, 13.76, 37.2)]], 1, c15, box).verdict, Verdict.no); // ...but are refused
    expect(const PanelSpec('typo', 405, 37.2, 3).problem, isNotNull);
  });

  test('batteries', () {
    Verdict v(BatteryKind k, BatteryUse u, {double ah = 100, int n = 1}) => batteryOptions(k, box: box, ah: ah, count: n).firstWhere((o) => o.use == u).verdict;
    expect(v(BatteryKind.same, BatteryUse.join), Verdict.yes);
    expect(v(BatteryKind.same, BatteryUse.join, n: 3), Verdict.yes); expect(v(BatteryKind.same, BatteryUse.join, n: 4), Verdict.no);
    for (final k in BatteryKind.values.where((k) => k != BatteryKind.same)) { expect(v(k, BatteryUse.join), Verdict.no, reason: k.name); }
    expect(v(BatteryKind.lfp, BatteryUse.swap), Verdict.yes); expect(v(BatteryKind.lfp, BatteryUse.swap, ah: 20), Verdict.care);
    expect(v(BatteryKind.lead, BatteryUse.swap), Verdict.care);
    expect(v(BatteryKind.otherVolts, BatteryUse.swap), Verdict.no); expect(v(BatteryKind.liion, BatteryUse.swap), Verdict.no);
    expect(voltageCheck(13.31, 13.35).verdict, Verdict.yes); expect(voltageCheck(13.3, 13.0).verdict, Verdict.no); expect(voltageCheck(13.3, 26).verdict, Verdict.no);
  });

  test('every picture: all parts connected, in the right order, no short circuit', () {
    var n = 0;
    void look(Rig r) { checkRig(r); checkNoShort(r); checkDrawing(r); n++; }
    for (final b in boxes) {
      look(nowRig(b));
      for (final c in [b.charger, ...chargers]) {
        for (final p in typicalPanels) {
          for (var i = 1; i <= 4; i++) {
            for (final o in panelOptions(p, box: b, n: i, charger: c)) { final r = panelRig(o); look(r); expect(r.nodes.where((x) => x.kind == 'panel').length, o.count); }
          }
        }
      }
      for (final k in BatteryKind.values) {
        for (var i = 1; i <= 3; i++) {
          for (final o in batteryOptions(k, box: b, ah: 100, count: i).where((o) => o.verdict != Verdict.no)) { look(batteryRig(o, b)); }
        }
      }
    }
    expect(n, greaterThan(300));
  });

  test('checked gear survives saving', () {
    final l = decodeGear(encodeGear([Gear.panel(typicalPanels.first, count: 2), Gear.battery(BatteryKind.lead, ah: 60)]));
    expect([for (final g in l) g.title(box)], ['2 × Camping 100 W', 'Lead battery, 12 V, 60 Ah']);
    expect(l.last.verdict(box), Verdict.care); expect(decodeGear('broken'), isEmpty);
  });

  test('a described system survives saving, broken values do not crash', () {
    for (final b in boxes) {
      final m = b.toSettings(), r = BoxSetup.read((k) => m[k]);
      expect(r.toSettings(), m); expect(r.panelW, b.panelW); expect(r.array.expand((s) => s).every((p) => p.mine), isTrue);
    }
    expect(BoxSetup.read((_) => 'junk').array, isEmpty); expect(BoxSetup.read((_) => null).panelW, 0);
  });

  test('24 V needs more panel volts and other settings', () {
    final b = boxes[2];
    expect(opt(panelOptions(camping, box: b), 'Only').verdict, Verdict.no); // fine at 12 V
    expect(opt(panelOptions(camping, box: b, n: 2), 'in a row').verdict, Verdict.yes);
    expect(todayWith(b)!.inBattery(1), closeTo(20 * 26.8, .1));
    expect(voltageCheck(26.4, 26.5, f: 2).verdict, Verdict.yes); expect(voltageCheck(26.4, 13.2, f: 2).verdict, Verdict.no);
    final l = batteryOptions(BatteryKind.lfp, box: b, ah: 100);
    expect(l.first.why.first, contains('LiFePO4 first')); expect(l.last.verdict, Verdict.no);
    expect(batteryOptions(BatteryKind.same, box: b, ah: 120).first.why.first, contains('no main fuse'));
  });

  test('PWM: the panel current counts, extra volts are lost', () {
    final b = BoxSetup(charger: Charger.other(volts: 55, amps: 20, pwm: true));
    final big = opt(panelOptions(twin, box: b), 'Only');
    expect(big.verdict, Verdict.care); expect(big.inBattery(1), closeTo(12.93 * .85 * 13.4, 1)); expect(big.usefulWatts, lessThan(180));
    expect(opt(panelOptions(twin, box: b, n: 2), 'side by side').verdict, Verdict.no); // 27.5 A through a 20 A charger
  });

  test('batteries already joined count towards the four', () {
    expect(batteryOptions(BatteryKind.same, box: boxes[1], ah: 100, count: 2).first.verdict, Verdict.yes);
    expect(batteryOptions(BatteryKind.same, box: boxes[1], ah: 100, count: 3).first.verdict, Verdict.no);
  });
}
