import 'dart:convert';
import 'dart:math';
import 'box.dart';
import 'rig.dart';
export 'box.dart';

/// Which solar panel and which battery may be connected to the box, and how.
///
/// Sources: Victron manuals 75/10-100/20 and 100/30-100/50 (limits, fuses, order: battery first, panel last),
/// ECO-WORTHY 12 V 100 Ah manual and data sheet (same model only, at most 4 in parallel, 50 A recommended charge).
/// Other makers give similar rules, but the manual of the user's own battery always wins.
/// Everything marked "own rule" is a cautious engineering rule, not a maker's number.
enum Verdict { yes, care, no }

/// Own rule: panels give more volts in frost. 0.3 % per degree from 25 down to -20 °C.
const coldFactor = 1.14;
/// Largest number on the label that is still safe in frost.
double maxLabelVolts(Charger c) => (c.maxVolts / coldFactor).floorToDouble();

/// Typical values, only a starting point. The label on the real panel always wins.
const typicalPanels = [
  PanelSpec('Camping 100 W', 100, 22, 5.8),
  PanelSpec('Folding 200 W', 200, 24, 10.5),
  PanelSpec('Balcony 440 W', 440, 39, 14),
  PanelSpec('House roof 400 W', 400, 37, 13.8),
  PanelSpec('Large 550 W', 550, 49.8, 14),
  PanelSpec('Small 20 W', 20, 21.6, 1.2),
];

/// Watts of several strings side by side at the best common voltage. Below its best voltage a panel gives its full current.
double parallelWatts(List<({double vmp, double voc, double imp})> s) {
  double at(double v) => s.fold(0.0, (sum, x) => sum + (v <= x.vmp ? x.imp : v >= x.voc ? 0 : x.imp * (x.voc - v) / (x.voc - x.vmp)));
  return s.isEmpty ? 0 : s.map((x) => x.vmp * at(x.vmp)).reduce(max);
}

/// Panels in a row share one current. A panel that cannot carry it is bypassed by its diodes.
({double vmp, double voc, double imp, double isc}) seriesOf(List<PanelSpec> p) {
  var best = (vmp: 0.0, voc: 0.0, imp: 0.0, isc: 0.0);
  final voc = p.fold(0.0, (s, x) => s + x.voc);
  for (final i in p.map((x) => x.imp)) {
    final ok = p.where((x) => x.imp >= i - .001), v = ok.fold(0.0, (s, x) => s + x.vmp);
    if (v * i > best.vmp * best.imp) best = (vmp: v, voc: voc, imp: i, isc: p.map((x) => x.isc).reduce(max));
  }
  return best;
}

class PanelOption {
  PanelOption(this.title, this.strings, this.newOnes, this.charger, this.box) { _judge(); }
  final String title;
  final List<List<PanelSpec>> strings; // each inner list is wired in a row, the lists are side by side
  final int newOnes;
  final Charger charger;
  final BoxSetup box;
  Verdict verdict = Verdict.yes;
  final why = <String>[];
  late final double voc, isc, panelWatts, amps;

  bool get usesOld => strings.expand((s) => s).any((p) => p.mine);
  int get count => strings.fold(0, (s, x) => s + x.length);
  double get labelWatts => strings.expand((s) => s).fold(0.0, (s, p) => s + p.watts);
  /// Into the battery. 0.85 = heat, dirt and cable losses, as in the forecast.
  double inBattery(double sun) => charger.pwm ? min(amps * sun * .85, charger.maxAmps) * box.chargeVolts : min(panelWatts * sun * .85, charger.maxAmps * box.chargeVolts);
  /// Panel watts the charger can really use: a PWM charger wastes the extra volts.
  double get usefulWatts => charger.pwm ? min(panelWatts, amps * box.chargeVolts) : panelWatts;
  /// The new wiring with every panel marked as owned, for the settings.
  List<List<PanelSpec>> get asBuilt => [for (final x in strings) [for (final p in x) p.asMine()]];

  void _set(Verdict v, String text) { if (v.index > verdict.index) verdict = v; why.add(text); }

  void _judge() {
    final s = [for (final x in strings) seriesOf(x)];
    voc = s.map((x) => x.voc).reduce(max);
    isc = s.fold(0.0, (a, x) => a + x.isc);
    amps = s.fold(0.0, (a, x) => a + x.imp);
    panelWatts = parallelWatts([for (final x in s) (vmp: x.vmp, voc: x.voc, imp: x.imp)]);
    final low = s.map((x) => x.voc).reduce(min), cold = voc * coldFactor;
    if (cold > charger.maxVolts) {
      _set(Verdict.no, voc > charger.maxVolts
          ? '${_v(voc)} V is more than the ${_v(charger.maxVolts)} V the ${charger.name} can take. It would destroy the charger.'
          : '${_v(voc)} V on the label becomes up to ${_v(cold)} V in frost. The ${charger.name} is destroyed above ${_v(charger.maxVolts)} V.');
    }
    final need = charger.pwm ? 14.4 * box.f + 2 : box.chargeVolts + 5;
    if (low < need) {
      _set(Verdict.no, '${_v(low)} V is too low for a ${box.volts} V battery. The charger needs a few volts more than the battery before it starts.');
    } else if (low < need / .9) {
      _set(Verdict.care, '${_v(low)} V is only just enough. On hot days the charger may not start.');
    }
    if (strings.length > 1 && (voc - low) / voc > .15) {
      _set(Verdict.no, 'Side by side needs nearly the same volts. ${_v(low)} V and ${_v(voc)} V are too far apart: the strong panel would push current back through the weak one.');
    } else if (strings.length > 1 && (voc - low) / voc > .05) {
      _set(Verdict.care, 'The volts differ (${_v(low)} and ${_v(voc)} V), so a little power is lost.');
    }
    for (final x in strings.where((x) => x.length > 1)) {
      final a = x.map((p) => p.imp).reduce(min), b = x.map((p) => p.imp).reduce(max);
      if (a / b < .85) _set(Verdict.care, 'In a row the weakest panel sets the current, so the stronger one is partly wasted.');
    }
    if (charger.pwm && low > 25 * box.f) {
      _set(Verdict.care, 'Your PWM charger cannot use the extra volts of this panel: it pulls it down to the battery\'s volts. An MPPT charger would get much more out of it.');
    }
    if (charger.pwm && isc > charger.maxAmps) {
      _set(Verdict.no, '${_v(isc)} A is more than the ${_v(charger.maxAmps)} A of your PWM charger. All panel current runs through it, so it can overheat.');
    } else if (isc > charger.maxIsc) {
      _set(Verdict.care, 'Together ${_v(isc)} A, more than the ${_v(charger.maxIsc)} A ${charger.victron ? 'Victron allows for mixed up + and −. The charger takes only what it needs, but swapped wires could destroy it' : 'of your charger. Most MPPT chargers take only what they need, but check its manual: some do not allow this'}. Measure + and − before you plug in.');
    }
    if (isc > 30 && strings.length > 1) {
      _set(Verdict.no, '${_v(isc)} A is too much for one pair of MC4 plugs and the cable to the box (about 30 A).');
    }
    if (strings.length > 2) {
      _set(Verdict.care, 'With three or more side by side, each panel needs its own fuse in the + cable. The size is on its label ("max. series fuse").');
    }
    if (verdict != Verdict.no && !charger.pwm && panelWatts * .85 > charger.maxAmps * box.chargeVolts * 1.05) {
      why.add('In full sun the ${charger.name} passes on ${(charger.maxAmps * box.chargeVolts).round()} W at most. That is safe. The extra panel power still helps under clouds and in winter.');
    }
    if (voc > 60) why.add('Over 60 V you can get a dangerous shock. Cover the panels while you plug.');
  }
}

/// All sensible ways to connect [n] new panels, best first.
List<PanelOption> panelOptions(PanelSpec p, {required BoxSetup box, int n = 1, bool withOld = true, Charger? charger}) {
  final c = charger ?? box.charger, many = n > 1, old = box.array, both = withOld && old.isNotEmpty;
  final mine = box.panels == 1 ? 'My panel' : 'My ${box.panels} panels', news = many ? 'the $n new ones' : 'the new one';
  PanelOption o(String t, List<List<PanelSpec>> s) => PanelOption(t, s, n, c, box);
  final out = <PanelOption>[
    if (!many) o('Only the new panel', [[p]]),
    if (many) o('Only the $n new panels, side by side', [for (var i = 0; i < n; i++) [p]]),
    if (many) o('Only the $n new panels, in a row', [[for (var i = 0; i < n; i++) p]]),
    if (n == 4) o('Only the 4 new panels, two rows of two', [[p, p], [p, p]]),
    if (both) o('$mine and $news, side by side', [...old, for (var i = 0; i < n; i++) [p]]),
    if (both && many) o('$mine beside a row of $n new ones', [...old, [for (var i = 0; i < n; i++) p]]),
    if (both && old.length == 1) o('$mine and $news, ${many ? 'all ' : ''}in a row', [[...old.first, for (var i = 0; i < n; i++) p]]),
  ];
  // Cloudy power first: the box is made for winter, and full sun is capped by the charger anyway.
  int score(PanelOption o) => o.verdict == Verdict.no ? 1 : 0;
  out.sort((a, b) {
    if (score(a) != score(b)) return score(a) - score(b);
    final d = b.inBattery(.2) - a.inBattery(.2);
    if (d.abs() > 3) return d > 0 ? 1 : -1;
    return a.verdict != b.verdict ? a.verdict.index - b.verdict.index : a.count - b.count;
  });
  return out;
}

/// Only the panels that are there already, to compare with. Also tells whether the present system is safe.
PanelOption? todayWith(BoxSetup box, [Charger? c]) => box.array.isEmpty ? null : PanelOption('My panels now', box.array, 0, c ?? box.charger, box);

/// The system as it is, for the 3D view.
Rig nowRig(BoxSetup box) => Rig(box.charger.name)..baseBox(box, box.charger, panelStep: 0)..panelToInlet(box);

/// A better option than the old panels alone?
bool worthIt(PanelOption o, BoxSetup box) { final t = todayWith(box, o.charger); return o.verdict != Verdict.no && (t == null || t.verdict == Verdict.no || o.inBattery(.2) > t.inBattery(.2) + 3); }

// ---------------------------------------------------------------- batteries

enum BatteryKind {
  same, lfp, lead, otherVolts, liion, station;
  String label(BoxSetup b) => switch (this) {
        same => 'Same as mine', lfp => 'Another LiFePO4, ${b.volts} V', lead => 'Lead battery, ${b.volts} V', otherVolts => b.volts == 12 ? '24 V, 36 V or 48 V' : '12 V, 36 V or 48 V', liion => 'Li-ion (not LiFePO4)', station => 'Power station' };
  String help(BoxSetup b) => switch (this) {
        same => '${b.batteryText}, ${_v(b.ah)} Ah, same brand and model', lfp => 'Label says LiFePO4 or ${_v(12.8 * b.f)} V, any brand or size', lead => 'Car, camper, AGM or gel${b.volts == 24 ? ', two 12 V in a row' : ''}',
        otherVolts => 'Any battery with other volts than your system', liion => 'Tool, e-bike or 18650 pack, label says 3.6 or 3.7 V per cell', station => 'EcoFlow, Jackery, Bluetti and others' };
}

enum BatteryUse {
  join('Join it to my battery'),
  swap('Use it in the box instead of mine'),
  charge('Charge it from the box');
  const BatteryUse(this.title);
  final String title;
}

class BatteryOption {
  BatteryOption(this.use, this.kind, this.ah, this.bmsA, this.verdict, this.why, this.usableWh, {this.count = 1});
  final BatteryUse use;
  final BatteryKind kind;
  final double ah, bmsA, usableWh;
  final Verdict verdict;
  final List<String> why;
  final int count; // new batteries
}

/// [count] = how many new ones.
List<BatteryOption> batteryOptions(BatteryKind k, {required BoxSetup box, required double ah, double bmsA = 100, int count = 1}) {
  BatteryOption o(BatteryUse u, Verdict v, List<String> why, [double wh = 0, int n = 1]) => BatteryOption(u, k, ah, bmsA, v, why, wh, count: n);
  final out = <BatteryOption>[], charger = box.charger, mineLfp = box.chem == Chem.lfp, all = box.batteries + count, lfpV = 12.8 * box.f;
  final lowAmps = 'The charger gives up to ${_v(charger.maxAmps)} A.';
  const mix = 'Battery makers forbid mixing brands, models or sizes side by side. One battery would push current into the other.';
  switch (k) {
    case BatteryKind.same:
      final wh = ah * box.cellVolts * (mineLfp ? 1 : .5);
      if (all > 4) {
        out.add(o(BatteryUse.join, Verdict.no, ['At most 4 batteries side by side, yours included. More do not share the current evenly.'], 0, count));
      } else {
        out.add(o(BatteryUse.join, mineLfp && box.mainFuse > 0 ? Verdict.yes : Verdict.care, [
          if (box.mainFuse <= 0) 'You entered no main fuse. Put one right at the + post of your battery first. Without it, a short circuit means fire.',
          'Same brand, same size, same volts: that is the only good way to join batteries. Check in the manual that the maker allows it.',
          if (!mineLfp) 'Lead batteries should also be about the same age. An old one drags the new one down.',
          'The energy adds up. The highest power stays the same, because the fuses and cables stay the same.',
          'Charge all of them to 100 % first, or a strong current flows between them.'], wh * all, count));
      }
      out.add(o(BatteryUse.swap, Verdict.yes, ['Fits without changing any setting. Use one, then the other.'], wh));
    case BatteryKind.lfp:
      final slow = charger.maxAmps > ah * .5, weak = bmsA < 50;
      out.add(o(BatteryUse.swap, slow || weak || !mineLfp ? Verdict.care : Verdict.yes, [
        mineLfp ? 'Same type and volts, so the charger setting stays on LiFePO4.' : 'Change the battery type of the charger to LiFePO4 first. The lead setting is wrong for it.',
        if (slow) '$lowAmps This battery should get ${(ah * .5).floor()} A at most: set that as maximum charge current.',
        if (weak) 'It gives only ${_v(bmsA)} A, about ${(bmsA * lfpV * .9 / 10).floor() * 10} W. Run small things only.',
        'It may have no protection against charging in frost. Keep it above 5 °C while charging.'], ah * lfpV));
      out.add(o(BatteryUse.join, Verdict.no, mineLfp ? [mix, 'Use them one after the other instead. You get the same energy.'] : ['Never join lead and LiFePO4. They need different volts, and a large current can flow between them.']));
    case BatteryKind.lead:
      final slow = charger.maxAmps > ah * .2;
      out.add(o(BatteryUse.swap, Verdict.care, [
        mineLfp ? 'Change the battery type of the charger first. LiFePO4 is the wrong setting for lead.' : 'Check the battery type in the charger: flooded, AGM and gel have different settings.',
        'Use only half of its energy, or it is damaged. Below about ${(12.0 * box.f).toStringAsFixed(1)} V at rest: stop.',
        'A lead battery can give off hydrogen gas while charging. Never charge it in a closed box, only in the open air or with fresh air.',
        if (slow) '$lowAmps This battery should get ${max(1, (ah * .2).floor())} A at most: set that as maximum charge current.',
        'A car starter battery wears out fast this way. Fine for an emergency.'], ah * 12 * box.f * .5));
      out.add(o(BatteryUse.join, Verdict.no, [mineLfp ? 'Never join lead and LiFePO4. They need different volts, and a large current can flow between them.' : mix]));
    case BatteryKind.otherVolts:
      out.add(o(BatteryUse.swap, Verdict.no, ['Your system is made for ${box.volts} V. Other volts can destroy the sockets, the inverter and everything plugged in, or it does not work at all.']));
      out.add(o(BatteryUse.join, Verdict.no, ['Different volts must never be joined. That is a short circuit: fire.']));
    case BatteryKind.liion:
      out.add(o(BatteryUse.swap, Verdict.no, ['Li-ion needs other charge volts than LiFePO4 and lead. ${box.volts == 12 ? 'A 3 cell pack is full at 12.6 V, but the charger goes up to 14 V or more. ' : ''}Overcharged Li-ion burns.']));
      out.add(o(BatteryUse.join, Verdict.no, ['Your battery would overcharge it: fire.']));
    case BatteryKind.station:
      out.add(o(BatteryUse.charge, box.volts == 12 ? Verdict.yes : Verdict.care, [
        if (box.volts == 24) 'Check at its input label that it takes 24 V. Many do, some only take 12 V.',
        'Plug its car cable into a ${box.volts} V socket. At most ${(120 * box.f).round()} W.', 'It takes the energy from your battery, so do it when the sun is strong or your battery is full.', 'It can also take a solar panel directly, if the panel volts are below the limit printed at its solar input.'], ah * lfpV));
      out.add(o(BatteryUse.join, Verdict.no, ['A power station has its own electronics. Never connect its output to your battery.']));
  }
  return out;
}

/// Are two batteries close enough to be joined? Own rule: 0.1 V at rest, and only after both were full.
({Verdict verdict, String text}) voltageCheck(double mine, double other, {double f = 1}) {
  final d = (mine - other).abs();
  if (other < 10 * f || other > 15 * f) return (verdict: Verdict.no, text: '${other.toStringAsFixed(2)} V is not a healthy ${(12 * f).round()} V battery. Do not join it.');
  if (d <= .1 * f + .0001) return (verdict: Verdict.yes, text: 'Only ${d.toStringAsFixed(2)} V apart. Good, if both were charged to 100 % and then rested for an hour.');
  return (verdict: Verdict.no, text: '${d.toStringAsFixed(2)} V apart. Do not join them yet. Charge both to 100 %, let them rest for an hour and measure again.');
}

// ---------------------------------------------------------------- how to connect it

Rig panelRig(PanelOption o) {
  final box = o.box;
  final r = Rig(o.charger.name), par = o.strings.length > 1, row = o.strings.any((s) => s.length > 1);
  r.baseBox(box, o.charger, panelStep: 6);
  final ids = <List<String>>[];
  var i = 0, mine = 0; final olds = o.strings.expand((s) => s).where((p) => p.mine).length, crowd = o.count > 4;
  for (final (si, s) in o.strings.indexed) {
    final l = <String>[];
    for (final p in s) {
      final old = p.mine; if (old) mine++;
      final id = 'panel$i'; i++;
      r.node(id, 'panel', old ? (olds == 1 ? 'My panel' : crowd ? 'My $mine' : 'My panel $mine') : crowd ? 'New' : 'New ${p.watts.round()} W', isNew: !old, step: old ? 0 : 2, group: si, w: p.watts);
      l.add(id);
    }
    ids.add(l);
  }
  for (final l in ids) { for (var k = 0; k + 1 < l.length; k++) { r.wire(l[k], '-', l[k + 1], '+', 'link', step: 3); } }
  if (par) {
    r.node('yp', 'y', 'Y plug +', isNew: true, step: 3, plus: true); r.node('yn', 'y', 'Y plug −', isNew: true, step: 3);
    for (final l in ids) { r.wire(l.first, '+', 'yp', 'in', '+', step: 3); r.wire(l.last, '-', 'yn', 'in', '-', step: 3); }
    r.wire('yp', 'out', 'inlet', '+', '+', step: 5); r.wire('yn', 'out', 'inlet', '-', '-', step: 5);
  } else {
    r.wire(ids.first.first, '+', 'inlet', '+', '+', step: 5); r.wire(ids.first.last, '-', 'inlet', '-', '-', step: 5);
  }
  final v = _v(o.voc), other = o.charger.name != box.charger.name;
  r.need.addAll([
    if (par) o.strings.length == 2 ? '1 pair of MC4 Y plugs (2 to 1)' : '1 pair of MC4 Y plugs (${o.strings.length} to 1)',
    if (o.strings.length > 2) '${o.strings.length} MC4 fuses, size from the panel label',
    if (!par && !row && !o.usesOld) 'Nothing extra if the panel has MC4 plugs',
    if (row) 'Nothing extra: MC4 plugs of neighbouring panels fit into each other',
    if (other) '${o.charger.fullName} with a ${o.charger.fuse} fuse and battery cable made for ${_v(o.charger.maxAmps)} A',
    if (box.haveSolar.isEmpty) '4 mm² solar cable from the panels to the charger, with plugs that fit',
    'Multimeter', 'Blanket or cardboard to cover the panels']);
  r.have.addAll(box.haveSolar);
  r.steps.addAll([
    RigStep(box.array.isEmpty ? 'Battery first' : 'Unplug the panel', box.array.isEmpty ? 'Charger and battery have to be connected already. The battery always comes before the panel.' : 'Cover the panel, then pull the ${box.solarPlug}. The battery stays connected. Never pull panel plugs apart in full sun while power flows.'),
    RigStep('Set up and cover the panels', 'Put the new ${o.newOnes == 1 ? 'panel' : 'panels'} in place and cover ${o.count == 1 ? 'it' : 'all of them'} with a blanket. Remove any micro inverter or optimizer box: only the bare panel cables go to the charger.${o.usesOld || box.array.isEmpty ? '' : ' Your old ${box.panels == 1 ? 'panel stays' : 'panels stay'} unplugged.'}'),
    if (par && row) const RigStep('Rows first, then side by side', 'In each row, plug − of one panel into + of the next. Then all free + cables go into the + Y plug and all free − cables into the − Y plug.')
    else if (par) const RigStep('Join them side by side', 'All + cables go into one Y plug, all − cables into the other. Side by side adds up the amps, the volts stay the same.')
    else if (row) const RigStep('Join them in a row', 'Plug − of the first panel into + of the next. One + and one − stay free at the ends. In a row adds up the volts, the amps stay the same.')
    else const RigStep('Find + and −', 'Look at the marks on the two panel cables. Do not trust the plug shape alone.'),
    RigStep('Measure before you plug in', 'Take the cover off for a moment. Multimeter on DC volts, red on +, black on −. It should show ${_v(o.voc * .85)} to ${_v(o.voc * 1.1)} V without a minus sign. Over ${_v(o.charger.maxVolts)} V: stop.'),
    RigStep('Connect the cable to the box', 'Cover the panels again. + to +, − to −, up to the ${box.solarPlug}. Measure once more at its end: + must be on the + side.'),
    RigStep('Plug into the box, last', 'Connect the ${box.solarPlug} and take the cover off. ${o.charger.victron ? 'The Now page should show sun within a minute' : 'The charger should show sun within a minute'}. About $v V open voltage, up to ${o.inBattery(1).round()} W into the battery.'),
  ]);
  if (other) r.note = 'This picture needs the ${o.charger.name}. You have the ${box.charger.name} today.';
  return r;
}

Rig batteryRig(BatteryOption o, BoxSetup box) {
  final c = box.charger, r = Rig(c.name), sun = box.array.isNotEmpty;
  final off = '${sun ? 'Unplug the ${box.solarPlug} first. Then' : 'First'} ${box.inverterW > 0 ? 'unplug the inverter and ' : ''}switch off the main switch, if you have one.';
  final on = '${sun ? 'Switch everything on, then plug in the ${box.solarPlug}, always last.' : 'Switch everything on.'}';
  if (o.use == BatteryUse.charge) {
    r.baseBox(box, c, panelStep: 0); r.panelToInlet(box);
    r.node('socket', 'socket', '${box.volts} V socket', step: 0); r.node('station', 'station', 'Power station', isNew: true, step: 1);
    r.wire('stud', 'out', 'socket', '+', '+', step: 0, label: 'switch + 15 A fuse'); r.wire('bat0', '-', 'socket', '-', '-', step: 0);
    r.wire('socket', 'plug', 'station', '+', 'cord', step: 2);
    r.need.add('Car charging cable of the power station');
    r.steps.addAll(const [
      RigStep('Check your battery', 'Only do this when the sun is strong or your battery is well charged.'),
      RigStep('Plug it into a socket of the box', 'Use its own car cable. Stay below the fuse of the socket, usually 10 A. If the power station lets you choose the input, start low.'),
      RigStep('Watch the Now page', 'Discharging shows what it takes from your battery. Unplug it when your reserve is reached.')]);
    return r;
  }
  if (o.use == BatteryUse.swap) {
    final lead = o.kind == BatteryKind.lead || (o.kind == BatteryKind.same && box.chem == Chem.lead), same = o.kind == BatteryKind.same;
    r.baseBox(box, c, panelStep: 7, battery: false); r.panelToInlet(box, step: 7);
    r.node('bat0', lead ? 'lead' : 'battery', '${o.ah.round()} Ah ${o.kind == BatteryKind.lead || (o.kind == BatteryKind.same && box.chem == Chem.lead) ? 'lead' : 'LiFePO4'}', isNew: true, step: 3);
    r.boxBatteryWires(step: 4, minusStep: 5);
    r.need.addAll(['Insulated spanner', 'Multimeter', if (o.kind == BatteryKind.lead) 'Clamps or bolts that fit its posts', if (box.mainFuse <= 0) 'Main fuse with holder, for the + post']);
    r.have.addAll([if (box.mainFuse > 0) '${box.mainFuseText} (moves over to the new battery)', 'All cables of the box']);
    r.steps.addAll([
      RigStep('Make the box dead', off),
      const RigStep('Take the old battery off', 'Undo − first, then +. Wrap the spanner with tape so it cannot touch both posts. Put a cap or tape on the old + post.'),
      RigStep('Check the new battery', lead ? 'Measure it: ${(12.0 * box.f).toStringAsFixed(1)} to ${(12.9 * box.f).toStringAsFixed(1)} V at rest is healthy. Leave it outside the closed box, in fresh air.' : 'Measure it: ${(12.8 * box.f).toStringAsFixed(1)} to ${(13.6 * box.f).toStringAsFixed(1)} V at rest is healthy. Do not charge it below 5 °C.'),
      RigStep('Connect + first', box.mainFuse > 0 ? 'Connect the main fuse to the new + post, exactly as it sat on the old one. The fuse always sits right at the battery.' : 'Put a main fuse right at the new + post, then the red cables behind it. You entered no main fuse: do not go on without one.'),
      const RigStep('Then connect −', 'All black cables go on the − post, the thickest at the bottom. A tiny spark is normal.'),
      RigStep('Set the charger', same ? 'Nothing to change: it is the same battery as before.' : '${c.settings}: ${lead ? 'choose the type on the label (AGM, gel or flooded)' : 'LiFePO4, ${box.volts} V'}.${c.maxAmps > o.ah * (lead ? .2 : .5) ? ' Set the maximum charge current to ${max(1, (o.ah * (lead ? .2 : .5)).floor())} A.' : ''}${sun ? ' Do this before the panel is plugged in.' : ''}'),
      RigStep(sun ? 'Switch on, panel last' : 'Switch on', '$on SolarOne can only read batteries with a supported Bluetooth module: without it, watch the volts.'),
    ]);
    return r;
  }
  // side by side
  r.baseBox(box, c, panelStep: 8); r.panelToInlet(box, step: 8);
  for (var i = 1; i <= o.count; i++) {
    r.node('bat$i', 'battery', o.count == 1 ? 'New battery' : 'New $i', isNew: true, step: 3);
    r.node('fa$i', 'fuse', '30 A', isNew: true, step: 5); r.node('fb$i', 'fuse', '30 A', isNew: true, step: 5);
    r.wire('bat0', '-', 'bat$i', '-', '-', step: 4);
    r.wire('stud', 'out', 'fa$i', 'a', '+', step: 5); r.wire('fa$i', 'b', 'fb$i', 'b', '+', step: 5); r.wire('fb$i', 'a', 'bat$i', '+', '+', step: 6);
  }
  r.need.addAll(['12 AWG (4 mm²) cable, red and black, same length, under 1 m${o.count > 1 ? ', one pair per battery' : ''}', '${2 * o.count} blade fuses 30 A', 'Ring terminals that fit the battery posts', 'Multimeter']);
  if (box.haveBattery.isEmpty) { r.need.add('${2 * o.count} inline fuse holders for 30 A'); } else if (o.count > 2) { r.need.add('${2 * o.count - 4} more inline fuse holders'); }
  if (box.mainFuse <= 0) r.need.insert(0, 'Main fuse with holder, for the + post of your battery');
  r.have.addAll(box.haveBattery);
  r.steps.addAll([
    const RigStep('Charge every battery to 100 %', 'One after the other in the box, or with a charger made for this type. This is the most important step.'),
    RigStep('Let them rest and measure', 'Wait an hour with nothing connected. The volts must be within ${(.1 * box.f).toStringAsFixed(1)} V of each other. Type the new value into the check on the page before.'),
    RigStep('Make the box dead', '$off Put the new battery right beside the box.'),
    const RigStep('Join − to −', 'Black cable from the − post of your battery to the − post of the new one.'),
    RigStep('Red cable at the box, fuses out', 'Take both 30 A fuses out of their holders. Red cable with one holder near each end: one end goes on the fused side of your main fuse${box.fuseLabel == null ? '' : ' (${box.fuseLabel})'}, where the charger is connected too. Tape the free end.'),
    const RigStep('Red cable at the new battery', 'Put the free red end on the new + post. The second holder sits close to that post, because both batteries can feed a short circuit.'),
    const RigStep('Put in the fuses', 'Fuse at your box first, then the one at the new battery. That closes the circuit. If a fuse blows, the batteries were not equally full: go back to step 1.'),
    RigStep(sun ? 'Switch on, panel last' : 'Switch on', '$on Then tell SolarOne how many batteries are joined, so the hours are right.'),
  ]);
  return r;
}

String _v(double x) => x >= 100 || (x - x.round()).abs() < .05 ? '${x.round()}' : x.toStringAsFixed(1);

// ---------------------------------------------------------------- the memory of checked gear

class Gear {
  Gear.panel(PanelSpec this.panel, {this.count = 1, this.note = ''}) : kind = null, ah = 0, bmsA = 0;
  Gear.battery(BatteryKind this.kind, {required this.ah, this.bmsA = 100, this.count = 1, this.note = ''}) : panel = null;
  final PanelSpec? panel;
  final BatteryKind? kind;
  final double ah, bmsA;
  final int count;
  final String note;
  String title(BoxSetup b) => '${count > 1 ? '$count × ' : ''}${panel != null ? panel!.name : '${kind!.label(b)}${kind == BatteryKind.station || kind == BatteryKind.otherVolts || kind == BatteryKind.liion ? '' : ', ${ah.round()} Ah'}'}';
  Verdict verdict(BoxSetup b) => panel != null
      ? panelOptions(panel!, box: b, n: count).first.verdict
      : batteryOptions(kind!, box: b, ah: ah, bmsA: bmsA, count: count).map((o) => o.verdict).reduce((a, b) => a.index < b.index ? a : b);
  Map<String, Object?> toJson() => {if (panel != null) 'p': panel!.toJson(), if (kind != null) 'k': kind!.name, 'ah': ah, 'b': bmsA, 'c': count};
  static Gear fromJson(Map<String, dynamic> j) => j['p'] != null
      ? Gear.panel(PanelSpec.fromJson(j['p'] as Map<String, dynamic>), count: (j['c'] as num).toInt())
      : Gear.battery(BatteryKind.values.byName(j['k'] as String), ah: (j['ah'] as num).toDouble(), bmsA: (j['b'] as num).toDouble(), count: (j['c'] as num).toInt());
}

String encodeGear(List<Gear> l) => jsonEncode([for (final g in l) g.toJson()]);
List<Gear> decodeGear(String? s) {
  if (s == null) return [];
  try { return [for (final j in jsonDecode(s) as List) Gear.fromJson(j as Map<String, dynamic>)]; } catch (_) { return []; }
}
