import 'dart:math';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../data/analytics.dart';
import 'theme.dart';

double _nice(double m) {
  if (m <= 0) return 50;
  final e = pow(10, (log(m) / ln10).floor()).toDouble();
  for (final k in [1, 1.2, 1.6, 2, 2.4, 3, 4, 5, 6, 8, 10]) { if (k * e >= m) return k * e; }
  return m;
}

Widget legend(BuildContext context, List<(Color, String)> items) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Wrap(spacing: 16, runSpacing: 4, children: [
      for (final (c, l) in items) Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 11, height: 11, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 6), Text(l, style: const TextStyle(fontSize: 13))])]));

/// 10-minute averages; a gap in the data stays a gap in the line.
List<FlSpot> bucket(List<Sample> s, double? Function(Sample) f) {
  final sum = <int, (double, int)>{};
  for (final x in s) {
    final v = f(x);
    if (v == null) continue;
    final k = (x.time.hour * 60 + x.time.minute) ~/ 10, o = sum[k] ?? (0.0, 0);
    sum[k] = (o.$1 + v, o.$2 + 1);
  }
  final out = <FlSpot>[];
  int? last;
  for (final k in sum.keys.toList()..sort()) {
    if (last != null && k > last + 1) out.add(FlSpot.nullSpot);
    out.add(FlSpot(k / 6, sum[k]!.$1 / sum[k]!.$2));
    last = k;
  }
  return out;
}

class DayChart extends StatelessWidget {
  const DayChart(this.samples, {super.key, required this.lines, required this.unit, this.fixedMax, this.minY = 0});
  final List<Sample> samples;
  final List<(String, Color, double? Function(Sample))> lines;
  final String unit;
  final double? fixedMax;
  final double minY;
  @override
  Widget build(BuildContext context) {
    final p = context.pal, data = [for (final l in lines) bucket(samples, l.$3)];
    final top = fixedMax ?? _nice(data.expand((x) => x).where((e) => e.isNotNull()).fold(0.0, (a, e) => max(a, e.y)));
    final small = TextStyle(fontSize: 12, color: p.mute);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (lines.length > 1) legend(context, [for (final l in lines) (l.$2, l.$1)]),
      SizedBox(height: 190, child: LineChart(duration: Duration.zero, LineChartData(minX: 0, maxX: 24, minY: minY, maxY: top,
          gridData: FlGridData(drawVerticalLine: false, horizontalInterval: (top - minY) / 4, getDrawingHorizontalLine: (_) => FlLine(color: p.line, strokeWidth: 1)),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(topTitles: const AxisTitles(), rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 44, interval: (top - minY) / 2, getTitlesWidget: (v, m) => SideTitleWidget(meta: m, child: Text('${v.round()}', style: small)))),
              bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 24, interval: 6, getTitlesWidget: (v, m) => SideTitleWidget(meta: m, fitInside: SideTitleFitInsideData.fromTitleMeta(m), child: Text('${v.round()}:00', style: small))))),
          lineTouchData: LineTouchData(touchTooltipData: LineTouchTooltipData(fitInsideHorizontally: true, fitInsideVertically: true, getTooltipColor: (_) => context.cs.inverseSurface,
              getTooltipItems: (spots) => [for (final (i, s) in spots.indexed) LineTooltipItem(
                  '${i == 0 ? '${s.x.floor()}:${((s.x % 1) * 60).round().toString().padLeft(2, '0')}\n' : ''}${lines[s.barIndex].$1} ${s.y.round()} $unit', TextStyle(color: context.cs.onInverseSurface, fontSize: 13))])),
          lineBarsData: [for (final (i, l) in lines.indexed) LineChartBarData(spots: data[i], color: l.$2, barWidth: 2.2, dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: i == 0, color: l.$2.withValues(alpha: .14)))])))]);
  }
}

class DaysChart extends StatelessWidget {
  const DaysChart(this.days, {super.key, required this.onTap});
  final List<DaySummary> days;
  final void Function(DateTime) onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.pal, top = _nice(days.fold(0.0, (a, d) => max(a, max(d.solarWh, d.usedWh)))), many = days.length > 10;
    final small = TextStyle(fontSize: 12, color: p.mute);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      legend(context, [(p.sun, 'Solar'), (p.load, 'Used')]),
      SizedBox(height: 200, child: BarChart(duration: Duration.zero, BarChartData(maxY: top, alignment: BarChartAlignment.spaceBetween,
          gridData: FlGridData(drawVerticalLine: false, horizontalInterval: top / 4, getDrawingHorizontalLine: (_) => FlLine(color: p.line, strokeWidth: 1)), borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(topTitles: const AxisTitles(), rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 44, interval: top / 2, getTitlesWidget: (v, m) => SideTitleWidget(meta: m, child: Text('${v.round()}', style: small)))),
              bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 24, getTitlesWidget: (v, m) {
                final i = v.round(), d = days[i].day;
                if (many && (days.length - 1 - i) % 7 != 0) return const SizedBox();
                return SideTitleWidget(meta: m, fitInside: SideTitleFitInsideData.fromTitleMeta(m, distanceFromEdge: 0), child: Text(many ? '${d.day}.${d.month}.' : weekday(d), style: small));
              }))),
          barTouchData: BarTouchData(touchCallback: (e, r) { if (e is FlTapUpEvent && r?.spot != null) onTap(days[r!.spot!.touchedBarGroupIndex].day); },
              touchTooltipData: BarTouchTooltipData(fitInsideHorizontally: true, fitInsideVertically: true, getTooltipColor: (_) => context.cs.inverseSurface,
                  getTooltipItem: (g, gi, r, ri) => BarTooltipItem('${dateText(days[gi].day)}\nSolar ${energy(days[gi].solarWh)}\nUsed ${energy(days[gi].usedWh)}', TextStyle(color: context.cs.onInverseSurface, fontSize: 13)))),
          barGroups: [for (final (i, d) in days.indexed) BarChartGroupData(x: i, barsSpace: 1.5, barRods: [
            for (final (v, c) in [(d.solarWh, p.sun), (d.usedWh, p.load)]) BarChartRodData(toY: v, color: c, width: many ? 3 : 11, borderRadius: const BorderRadius.vertical(top: Radius.circular(2)))])])))]);
  }
}

String weekday(DateTime d) => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1];
String dateText(DateTime d) => '${weekday(d)} ${d.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]}';
