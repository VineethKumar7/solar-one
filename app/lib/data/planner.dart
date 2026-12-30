import 'dart:convert';
import 'dart:math';

/// One thing you may want to run from the box.
class Device {
  const Device(this.name, this.watts, this.hours, {this.ac = false, this.count = 1, this.on = false, this.must = false});
  final String name;
  final double watts, hours; // hours per day
  final bool ac, on, must; // ac = through the inverter, must = keep this one when power gets short
  final int count;
  double get total => watts * count;

  Device copyWith({String? name, double? watts, double? hours, bool? ac, int? count, bool? on, bool? must}) =>
      Device(name ?? this.name, watts ?? this.watts, hours ?? this.hours, ac: ac ?? this.ac, count: count ?? this.count, on: on ?? this.on, must: must ?? this.must);

  /// What it takes out of the battery on one day, including the inverter's losses.
  double get dayWh => (ac ? total / inverterEfficiency + inverterIdleW : total) * hours;

  Map<String, Object> toJson() => {'n': name, 'w': watts, 'h': hours, 'ac': ac, 'c': count, 'on': on, 'm': must};
  static Device fromJson(Map<String, dynamic> j) => Device(j['n'] as String, (j['w'] as num).toDouble(), (j['h'] as num).toDouble(),
      ac: j['ac'] == true, count: (j['c'] as num?)?.toInt() ?? 1, on: j['on'] == true, must: j['m'] == true);
}

const inverterEfficiency = .9, inverterIdleW = 10.0;
/// The 12 V and USB sockets of the box have 10 A fuses.
const socketMaxW = 120.0;

String encodeDevices(List<Device> l) => jsonEncode([for (final d in l) d.toJson()]);
List<Device>? decodeDevices(String? s) {
  if (s == null) return null;
  try { return [for (final j in jsonDecode(s) as List) Device.fromJson(j as Map<String, dynamic>)]; } catch (_) { return null; }
}

const starterDevices = [
  Device('Phone', 15, 1.5, must: true, on: true),
  Device('LED lamp', 10, 5, must: true, on: true),
  Device('Radio', 5, 3, must: true, on: true),
  Device('Laptop', 65, 2, ac: true),
  Device('Router', 12, 24, ac: true),
  Device('Heated blanket (12 V)', 45, 3),
  Device('Rice cooker', 400, .5, ac: true),
  Device('Kettle', 1000, .1, ac: true),
];

/// Typical values to start from. All of them can be changed after adding.
const catalogue = [
  Device('Phone', 15, 1.5), Device('Tablet', 20, 2), Device('Power bank', 18, 3), Device('LED lamp', 10, 5), Device('Radio', 5, 3),
  Device('Walkie-talkie charger', 5, 3), Device('USB fan', 5, 6), Device('Heated blanket (12 V)', 45, 3), Device('12 V cool box', 45, 10),
  Device('Laptop', 65, 2, ac: true), Device('Router', 12, 24, ac: true), Device('TV', 80, 2, ac: true), Device('Monitor', 25, 4, ac: true),
  Device('Small fridge', 70, 8, ac: true), Device('Gas heating (pump and control)', 80, 8, ac: true), Device('Rice cooker', 400, .5, ac: true),
  Device('Kettle', 1000, .1, ac: true), Device('Microwave', 1000, .1, ac: true),
];

/// Ready-made plans: name -> hours per day for each device.
const readyPlans = <String, List<Device>>{
  'Blackout': [Device('Phone', 15, 1.5, must: true), Device('LED lamp', 10, 5, must: true), Device('Radio', 5, 3, must: true)],
  'Cold night': [Device('Phone', 15, 1.5, must: true), Device('LED lamp', 10, 3, must: true), Device('Heated blanket (12 V)', 45, 6, must: true)],
  'Work': [Device('Phone', 15, 1.5, must: true), Device('Laptop', 65, 5, ac: true, must: true), Device('Router', 12, 8, ac: true), Device('LED lamp', 10, 4)],
  'Cooking': [Device('Rice cooker', 400, .5, ac: true, must: true), Device('Kettle', 1000, .1, ac: true), Device('LED lamp', 10, 3)],
};

/// Switches on exactly the devices of [plan]. Your own watts stay; hours and priority come from the plan.
List<Device> usePlan(List<Device> mine, List<Device> plan) {
  final out = [for (final d in mine) d.copyWith(on: false)];
  for (final p in plan) {
    final i = out.indexWhere((d) => d.name == p.name);
    if (i < 0) { out.add(p.copyWith(on: true)); } else { out[i] = out[i].copyWith(on: true, hours: p.hours, must: p.must); }
  }
  return out;
}

double dayNeed(Iterable<Device> l) => l.where((d) => d.on).fold(0.0, (s, d) => s + d.dayWh);

class Outlook {
  Outlook(this.devices, {required this.remainingWh, required this.capacityWh, required int reserve, required this.sunWh, required this.target, required this.inverterMaxW})
      : availableWh = max(0, remainingWh - capacityWh * reserve / 100);
  final List<Device> devices;
  final double remainingWh, capacityWh, availableWh, sunWh, inverterMaxW;
  final int target;

  List<Device> get active => [for (final d in devices) if (d.on) d];
  late final double needWh = dayNeed(devices);
  /// Infinite when the sun brings as much as is used.
  late final double days = needWh <= sunWh ? double.infinity : availableWh / (needWh - sunWh);
  bool get enough => days >= target;
  double get acW => active.where((d) => d.ac).fold(0.0, (s, d) => s + d.total);
  double get batteryW => active.fold(0.0, (s, d) => s + (d.ac ? d.total / inverterEfficiency : d.total)) + (acW > 0 ? inverterIdleW : 0);
  /// Everything switched on at once, without sun.
  double get allOnHours => batteryW == 0 ? double.infinity : availableWh / batteryW;
  List<Device> get tooBig => [for (final d in active) if (d.ac ? d.watts > inverterMaxW : d.watts > socketMaxW) d];
  bool get notTogether => tooBig.isEmpty && acW > inverterMaxW;
  Device? get biggest => active.isEmpty ? null : active.reduce((a, b) => a.dayWh >= b.dayWh ? a : b);
  int get endPercent => (100 * (remainingWh - max(0, needWh - sunWh) * target) / capacityWh).clamp(0, 100).round();

  /// Shorter hours that reach the target. First the devices that are not a must, and only then the musts.
  List<Device> fitted() {
    if (enough) return devices;
    final budget = availableWh / target + sunWh;
    List<Device> cut(double musts, double others) => [for (final d in devices) !d.on ? d : _shorter(d, d.must ? musts : others)];
    double best(List<Device> Function(double) f) {
      var lo = 0.0, hi = 1.0;
      for (var i = 0; i < 30; i++) { final m = (lo + hi) / 2; if (dayNeed(f(m)) <= budget) { lo = m; } else { hi = m; } }
      return lo;
    }
    return dayNeed(cut(1, 0)) <= budget ? cut(1, best((x) => cut(1, x))) : cut(best((x) => cut(x, 0)), 0);
  }

  static Device _shorter(Device d, double f) {
    if (f >= 1) return d;
    final h = (d.hours * f * 12 + 1e-9).floor() / 12; // whole 5 minutes, always rounded down
    return h <= 0 ? d.copyWith(on: false) : d.copyWith(hours: h);
  }
}

/// "65", "65 W", or what a power supply says: "19 V 3.42 A", "5V x 2A", "12*1,5".
double? parseWatts(String s) {
  final t = s.toLowerCase().replaceAll(',', '.').trim();
  final one = RegExp(r'^(\d+(?:\.\d+)?)\s*w?$').firstMatch(t);
  final two = RegExp(r'^(\d+(?:\.\d+)?)\s*v?\s*[x*×/ ]?\s*(\d+(?:\.\d+)?)\s*(m?a)?$').firstMatch(t);
  double? w;
  if (one != null) {
    w = double.parse(one[1]!);
  } else if (two != null && RegExp(r'[vax*×]').hasMatch(t)) {
    w = double.parse(two[1]!) * double.parse(two[2]!) / (two[3] == 'ma' ? 1000 : 1);
  }
  return w == null || w <= 0 || w > 5000 ? null : w;
}

String daysText(double d) => d > 60 ? 'over 2 months' : d >= 1 && d < 1.1 ? '1 day' : d >= 9.95 ? '${d.floor()} days' : '${((d * 10 + 1e-9).floor() / 10).toStringAsFixed(1)} days';
String dayHours(double h) => h >= 24 ? 'all day' : h < 1 ? '${(h * 60).round()} min a day' : '${(h * 60).round() % 60 == 0 ? '${h.round()} h' : '${(h * 60).round() ~/ 60} h ${(h * 60).round() % 60} min'} a day';
