import 'dart:math';

/// The battery's meter shows exactly 0 for small currents: seen on the real box, 11 W (0.8 A) of sun read as 0.0 A.
const meterBlindA = 1.0;
bool meterBlind({required double batW, required double volts}) => volts > 5 && (batW / volts).abs() < .05;

/// Power into (+) or out of (-) the battery. When its meter reads 0 and the charger gives less than the meter can see,
/// that power goes into the battery. It must not be booked as used by devices.
double batteryFlow({required double outW, required double batW, required double volts}) =>
    meterBlind(batW: batW, volts: volts) && outW < meterBlindA * volts ? outW : batW;

/// What sockets and inverter take. Two meters never agree exactly, so a few watts of difference are nothing.
double deviceWatts({required double outW, required double batW, required double volts}) {
  final w = outW - batteryFlow(outW: outW, batW: batW, volts: volts);
  return w < 5 ? 0 : w;
}

/// One stored moment (every 30 s). Null = that device was not heard.
class Sample {
  const Sample({required this.t, this.pvW, this.outW, this.state, this.yieldWh, this.batW, this.soc, this.batV, this.temp, this.spread});
  final int t; // ms
  final double? pvW, outW, batW, batV, temp, spread;
  final int? state, yieldWh, soc;
  DateTime get time => DateTime.fromMillisecondsSinceEpoch(t);
  /// What the sockets and inverter take: charger output minus what goes into the battery.
  double? get loadW => batW == null ? null : deviceWatts(outW: outW ?? 0, batW: batW!, volts: batV ?? 13.2);
  double? get flowW => batW == null ? null : batteryFlow(outW: outW ?? 0, batW: batW!, volts: batV ?? 13.2);

  Map<String, Object?> toRow() => {'t': t, 'pvW': pvW, 'outW': outW, 'state': state, 'yieldWh': yieldWh, 'batW': batW,
        'soc': soc, 'batV': batV, 'temp': temp, 'spread': spread};
  static Sample fromRow(Map<String, Object?> r) {
    double? d(String k) => (r[k] as num?)?.toDouble();
    return Sample(t: r['t'] as int, pvW: d('pvW'), outW: d('outW'), state: r['state'] as int?, yieldWh: r['yieldWh'] as int?,
        batW: d('batW'), soc: r['soc'] as int?, batV: d('batV'), temp: d('temp'), spread: d('spread'));
  }
}

class DaySummary {
  DaySummary(this.day);
  final DateTime day;
  double solarWh = 0, usedWh = 0, chargedWh = 0, dischargedWh = 0, peakPv = 0, peakLoad = 0;
  double limitedMin = 0, loggedMin = 0, maxSpread = 0;
  int? socMin, socMax;
  bool reachedFull = false;
  double? tempMin, tempMax;
}

/// Gaps longer than this are not filled in: the app was off, we do not guess.
const maxGap = Duration(minutes: 5);

/// The Victron counts its own daily yield (10 Wh steps), also while the phone is away, so its increases win over
/// our own sum. [before] = the last sample of the day before, so yesterday's counter is not counted again.
DaySummary summarize(DateTime day, List<Sample> samples, {Sample? before, double chargerMaxA = 15}) {
  final s = DaySummary(day);
  int? lastYield = before?.yieldWh;
  double yieldWh = 0, integral = 0;
  var sawYield = false;
  for (var i = 0; i < samples.length; i++) {
    final a = samples[i];
    if (a.yieldWh != null) {
      final y = a.yieldWh!;
      if (lastYield == null) {
        if ((a.pvW ?? 0) > 0) yieldWh += y;
      } else {
        yieldWh += y >= lastYield ? y - lastYield : y;
      }
      lastYield = y;
      sawYield = true;
    }
    if (a.pvW != null) s.peakPv = max(s.peakPv, a.pvW!);
    if (a.loadW != null) s.peakLoad = max(s.peakLoad, a.loadW!);
    if (a.soc != null) {
      s.socMin = min(s.socMin ?? 100, a.soc!);
      s.socMax = max(s.socMax ?? 0, a.soc!);
      if (a.soc! >= 99) s.reachedFull = true;
    }
    if (a.spread != null) s.maxSpread = max(s.maxSpread, a.spread!);
    if (a.temp != null) { s.tempMin = min(s.tempMin ?? 999, a.temp!); s.tempMax = max(s.tempMax ?? -999, a.temp!); }
    if (i + 1 == samples.length) break;
    final ms = samples[i + 1].t - a.t;
    if (ms <= 0 || ms > maxGap.inMilliseconds) continue;
    final h = ms / 3600000;
    s.loggedMin += h * 60;
    integral += (a.pvW ?? 0) * h;
    s.usedWh += (a.loadW ?? 0) * h;
    final b = a.flowW ?? 0;
    if (b > 0) { s.chargedWh += b * h; } else { s.dischargedWh -= b * h; }
    if (isLimited(a, chargerMaxA)) s.limitedMin += h * 60;
  }
  s.solarWh = sawYield ? max(yieldWh, integral) : integral;
  return s;
}

/// Bulk charging at the charger's top current = the panel could give more, the 75/15 can't pass it on.
bool isLimited(Sample a, double chargerMaxA) =>
    a.state == 3 && a.outW != null && a.batV != null && a.batV! > 5 && a.outW! / a.batV! >= chargerMaxA * 0.97;

class Totals {
  Totals(List<DaySummary> days) {
    for (final d in days) {
      solarWh += d.solarWh; usedWh += d.usedWh; dischargedWh += d.dischargedWh; chargedWh += d.chargedWh;
      limitedMin += d.limitedMin;
      if (d.reachedFull) fullDays++;
      if (d.solarWh > 0 && (best == null || d.solarWh > best!.solarWh)) best = d;
      if (d.solarWh > 0 || d.loggedMin > 0) activeDays++;
    }
  }
  double solarWh = 0, usedWh = 0, dischargedWh = 0, chargedWh = 0, limitedMin = 0;
  int fullDays = 0, activeDays = 0;
  DaySummary? best;
}

/// Hours until empty (down to [reserve] %) or full. Null when the battery is resting.
double? hoursLeft({required double amps, required double remainingAh, required double capacityAh, int reserve = 0}) {
  if (amps.abs() < 0.2) return null;
  return amps > 0 ? max(0, capacityAh - remainingAh) / amps : max(0, remainingAh - capacityAh * reserve / 100) / -amps;
}

String hoursText(double h) {
  if (h > 99) return 'over 4 days';
  final m = (h * 60).round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}';
}

class PlanResult {
  PlanResult({required this.dcWatts, required this.hours, required this.neededWh, required this.availableWh, required this.overLimit});
  final double dcWatts, hours, neededWh, availableWh;
  final bool overLimit;
  bool get fits => neededWh <= availableWh && !overLimit;
}

/// Can the box run these loads for [hours]? AC goes through the inverter: about 90 % efficient plus 10 W for itself.
PlanResult plan({required double acW, required double dcW, required double hours, required double remainingWh,
    required double capacityWh, required int reserve, required double inverterMaxW, double solarW = 0}) {
  final dc = (acW > 0 ? acW / 0.9 + 10 : 0) + dcW;
  final available = max(0.0, remainingWh - capacityWh * reserve / 100);
  final net = max(0.0, dc - solarW);
  return PlanResult(dcWatts: dc, hours: net == 0 ? double.infinity : available / net, neededWh: net * hours,
      availableWh: available, overLimit: acW > inverterMaxW);
}

/// Solar guess for one hour of sunlight on the tilted panel (W/m2), with the charger's limit applied.
({double wh, double lostWh}) forecastHour(double wm2, {required double panelW, required double chargerMaxA, double volts = 13.4}) {
  final raw = max(0.0, wm2) / 1000 * panelW * 0.85;
  final got = min(raw, chargerMaxA * volts);
  return (wh: got, lostWh: raw - got);
}
