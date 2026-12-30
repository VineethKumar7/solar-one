import 'dart:convert';

/// The user's own system, as entered in the setup. Every check, drawing and step list is made from this,
/// nothing in the code assumes one particular box.
class Charger {
  const Charger(this.name, this.maxVolts, this.maxIsc, this.maxAmps, this.fuse, {this.victron = true, this.pwm = false});
  final String name, fuse;
  final double maxVolts, maxIsc, maxAmps; // panel side volts and short circuit amps, battery side amps
  final bool victron;
  final bool pwm; // PWM: no conversion, the panel is pulled down to the battery's volts
  String get fullName => victron ? 'Victron $name' : name;
  /// The words for "change a setting of the charger".
  String get settings => victron ? 'VictronConnect, gear, Battery preset' : 'Battery type in the settings of your charger';
  Map<String, Object?> toJson() => {'n': name, 'v': maxVolts, 'i': maxIsc, 'a': maxAmps, 'f': fuse, 'vic': victron, 'pwm': pwm};
  static Charger fromJson(Map<String, dynamic> j) => Charger(j['n'] as String, (j['v'] as num).toDouble(), (j['i'] as num).toDouble(), (j['a'] as num).toDouble(), j['f'] as String, victron: j['vic'] == true, pwm: j['pwm'] == true);
  /// Another brand. Fuse: the next common size above 1.25 x the charge current.
  static Charger other({required double volts, required double amps, double? isc, bool pwm = false}) =>
      Charger('${pwm ? 'PWM' : 'MPPT'} ${_n(volts)} V ${_n(amps)} A', volts, isc ?? amps, amps, '${const [5, 10, 15, 20, 25, 30, 40, 50, 60, 80, 100, 125, 150].firstWhere((x) => x >= amps * 1.25, orElse: () => (amps * 1.25).ceil())} A', victron: false, pwm: pwm);
}

/// Limits and fuses from the Victron manuals.
const chargers = [
  Charger('75/10', 75, 10, 10, '15 A'),
  Charger('75/15', 75, 15, 15, '20 A'),
  Charger('100/15', 100, 15, 15, '20 A'),
  Charger('100/20', 100, 20, 20, '30 A'),
  Charger('100/30', 100, 35, 30, '40 A'),
  Charger('100/50', 100, 60, 50, '60 A'),
];

class PanelSpec {
  const PanelSpec(this.name, this.watts, this.voc, [this.iscLabel, this.mine = false]);
  final String name;
  final double watts, voc;
  final double? iscLabel;
  final bool mine; // already part of the system
  /// Typical silicon panel when the label has no short circuit current.
  double get isc => iscLabel ?? watts / (voc * .78);
  double get imp => isc * .94;
  double get vmp { final v = watts / imp; return v < voc * .92 ? v : voc * .92; }
  PanelSpec named(String n) => PanelSpec(n, watts, voc, iscLabel);
  PanelSpec asMine() => PanelSpec(name, watts, voc, iscLabel, true);
  String? get problem {
    if (watts <= 0 || voc <= 0) return 'Enter watts and volts.';
    if (iscLabel == null) return null;
    final fill = watts / (voc * iscLabel!);
    return fill > .9 || fill < .4 ? 'These numbers do not fit together. Voc is the higher voltage on the label, Isc the higher current.' : null;
  }
  Map<String, Object?> toJson() => {'n': name, 'w': watts, 'v': voc, 'i': iscLabel};
  static PanelSpec fromJson(Map<String, dynamic> j, {bool mine = false}) => PanelSpec(j['n'] as String, (j['w'] as num).toDouble(), (j['v'] as num).toDouble(), (j['i'] as num?)?.toDouble(), mine);
}

enum Chem { lfp, lead }

class BoxSetup {
  const BoxSetup({this.volts = 12, this.charger = const Charger('75/15', 75, 15, 15, '20 A'), this.array = const [], this.chem = Chem.lfp, this.batteryName = '', this.ah = 100, this.batteries = 1,
      this.mainFuse = 0, this.inverterW = 0, this.solarPlug = 'solar plug', this.fuseLabel, this.haveSolar = const [], this.haveBattery = const []});
  final int volts; // 12 or 24
  final Charger charger;
  final List<List<PanelSpec>> array; // each inner list is wired in a row, the lists are side by side
  final Chem chem;
  final String batteryName;
  final double ah; // one battery
  final int batteries; // equal ones side by side
  final double mainFuse, inverterW; // 0 = none
  final String solarPlug;
  final String? fuseLabel;
  final List<String> haveSolar, haveBattery; // parts already lying around

  double get f => volts / 12;
  double get chargeVolts => 13.4 * f;
  double get cellVolts => (chem == Chem.lfp ? 12.8 : 12) * f; // to turn Ah into Wh
  double get panelW => array.expand((s) => s).fold(0.0, (a, p) => a + p.watts);
  int get panels => array.fold(0, (a, s) => a + s.length);
  String get chemName => chem == Chem.lfp ? 'LiFePO4' : 'lead';
  String get batteryText => batteryName.isEmpty ? '$volts V $chemName' : batteryName;
  String get mainFuseText => fuseLabel ?? (mainFuse > 0 ? 'Main fuse ${_n(mainFuse)} A' : 'Main fuse MISSING');
  String get arrayText => array.isEmpty ? 'No panel yet' : [for (final s in array) s.length == 1 ? '${_n(s.first.watts)} W' : '${s.map((p) => _n(p.watts)).join(' + ')} W in a row'].join(' + ') + (array.length > 1 ? ', side by side' : '');
  String get myPanels => panels == 1 ? 'my ${_n(panelW)} W panel' : 'my $panels panels';

  Map<String, String> toSettings() => {'array': encodeArray(array), 'charger': jsonEncode(charger.toJson()), 'systemV': '$volts', 'chem': chem.name, 'batteryLabel': batteryName, 'capacityAh': '$ah', 'batteryCount': '$batteries', 'mainFuse': '$mainFuse', 'inverterMaxW': '$inverterW'};

  /// [get] looks a setting up. Broken or missing values fall back to an empty 12 V system.
  static BoxSetup read(String? Function(String) get) {
    double d(String k, double def) => double.tryParse(get(k) ?? '') ?? def;
    List<String> l(String k) { try { return (jsonDecode(get(k) ?? '[]') as List).cast<String>(); } catch (_) { return const []; } }
    Charger c;
    try { c = Charger.fromJson(jsonDecode(get('charger') ?? '') as Map<String, dynamic>); } catch (_) { c = const BoxSetup().charger; }
    return BoxSetup(volts: d('systemV', 12) >= 20 ? 24 : 12, charger: c, array: decodeArray(get('array')), chem: get('chem') == 'lead' ? Chem.lead : Chem.lfp, batteryName: get('batteryLabel') ?? '', ah: d('capacityAh', 100),
        batteries: d('batteryCount', 1).round().clamp(1, 4), mainFuse: d('mainFuse', 0), inverterW: d('inverterMaxW', 0), solarPlug: get('solarPlug') ?? 'solar plug', fuseLabel: get('fuseLabel'), haveSolar: l('haveSolar'), haveBattery: l('haveBattery'));
  }
}

String encodeArray(List<List<PanelSpec>> a) => jsonEncode([for (final s in a) [for (final p in s) p.toJson()]]);
List<List<PanelSpec>> decodeArray(String? s) {
  if (s == null) return const [];
  try { return [for (final r in jsonDecode(s) as List) [for (final p in r as List) PanelSpec.fromJson(p as Map<String, dynamic>, mine: true)]]; } catch (_) { return const []; }
}

String _n(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
