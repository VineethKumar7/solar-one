import 'dart:math';
import '../protocol/battery.dart';
import '../protocol/victron.dart';
import 'analytics.dart';

/// Made-up but plausible box, clearly marked as a demo in the app. Nothing of it is stored.
class DemoBox {
  final _r = Random(7);
  double ah = 71;
  double yieldWh = 180;

  static double sun(DateTime t, double cloud) {
    final h = t.hour + t.minute / 60;
    return h < 8.3 || h > 16.4 ? 0 : pow(sin((h - 8.3) / 8.1 * pi), 1.4) * 330 * cloud;
  }

  static double use(DateTime t, int seed) {
    final h = t.hour + t.minute / 60;
    var w = 9.0;
    if (h > 9 && h < 13.5) w += 58;
    if (h > 17.5 && h < 23) w += 34;
    if (h > 19 && h < 19.12 && seed.isEven) w += 900;
    return w;
  }

  List<Sample> day(DateTime day, {DateTime? until}) {
    final rnd = Random(day.day * 31 + day.month), cloud = .25 + rnd.nextDouble() * .75;
    var soc = 48 + rnd.nextInt(30).toDouble(), y = 0.0;
    final out = <Sample>[];
    for (var m = 0; m < 1440; m += 2) {
      final t = day.add(Duration(minutes: m));
      if (until != null && t.isAfter(until)) break;
      final raw = sun(t, cloud) * (.85 + rnd.nextDouble() * .15), full = soc >= 99.5;
      final load = use(t, day.day), pv = min(full ? min(raw, load) : raw, 203.0).toDouble(), o = pv * .97;
      y += pv / 30;
      final b = o - load;
      soc = (soc + b / 30 / 1280 * 100).clamp(12, 100).toDouble();
      out.add(Sample(t: t.millisecondsSinceEpoch, pvW: pv, outW: o, state: pv < 1 ? 0 : full ? 5 : 3, yieldWh: (y / 10).floor() * 10,
          batW: b, soc: soc.round(), batV: 13.0 + soc / 250 + b / 2500, temp: 9 + 4 * sin(m / 1440 * pi), spread: 5 + rnd.nextInt(5).toDouble()));
    }
    return out;
  }

  (VictronReading, BatteryReading) live(DateTime now) {
    final pv = 146 + 8 * sin(now.second / 60 * 2 * pi) + _r.nextInt(3), load = 62 + 3 * sin(now.second / 17);
    final v = 13.32 + ah / 1000, a = pv * .97 / v, ba = (pv * .97 - load) / v;
    ah = min(100, ah + ba / 3600);
    yieldWh += pv / 3600;
    return (
      VictronReading(time: now, state: 3, error: 0, volts: v + .04, amps: a, yieldTodayWh: (yieldWh / 10).floor() * 10, pvWatts: pv.round(), loadAmps: 0),
      BatteryReading(time: now, volts: v, amps: ba, soc: ah.round(), health: 100, capacityAh: 100, remainingAh: ah, cycles: 14,
          cells: [3.341, 3.344, 3.339, 3.343], temps: [11.5, 12.0], chargeOn: true, dischargeOn: true)
    );
  }
}
