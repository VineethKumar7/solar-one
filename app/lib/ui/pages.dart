import 'package:flutter/material.dart';
import '../ble/link.dart';
import '../data/analytics.dart';
import '../data/app_state.dart';
import '../protocol/victron.dart';
import 'charts.dart';
import 'flow.dart';
import 'setup.dart';
import 'theme.dart';

Widget pageList(List<Widget> children) => ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: children);

Widget alertList(BuildContext context, AppState a) => Column(children: [
      for (final (_, title, body) in a.alerts) Panel(color: context.pal.warnBg, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.warning_amber_rounded, color: context.pal.load), const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 2), Text(body)]))]))]);

/// Why a value is missing, in words, with the button that fixes it.
class LinkNotes extends StatelessWidget {
  const LinkNotes(this.a, {super.key});
  final AppState a;
  @override
  Widget build(BuildContext context) {
    if (a.demo) return const SizedBox();
    final notes = <(String, bool)>[];
    if (!a.configured && a.hasSystem && !a.box.charger.victron) {
      notes.add(('Your charger cannot be read over Bluetooth. A supported battery can: ECO-WORTHY or JBD. Connect and Plan work without both.', true));
    } else if (!a.configured) {
      notes.add(('Connect the solar charger and the battery to see your box here.', true));
    } else if (!a.link.adapterOn) {
      notes.add(('Bluetooth is off. Turn it on to hear the box.', false));
    } else {
      if (a.victronId == null && a.box.charger.victron) {
        notes.add(('The solar charger is not set up yet.', true));
      } else if (a.victronId == null) {
        // another brand: nothing to hear
      } else if (!a.hasKey || a.link.victronIssue == VictronParseIssue.missingKey) {
        notes.add(('The charger is there, but its key is missing.', true));
      } else if (a.link.victronIssue == VictronParseIssue.wrongKey) {
        notes.add(('The key does not fit this charger. A new charger PIN also makes a new key. Copy it again from VictronConnect.', true));
      } else if (a.victron == null) {
        notes.add(('Waiting for the solar charger. It has to be within a few metres, with Instant readout switched on.', false));
      }
      if (a.batteryId == null) {
        notes.add(('The battery is not set up yet.', true));
      } else if (a.battery == null) {
        notes.add((a.link.batteryIssue ?? (a.link.battery == LinkState.connecting ? 'Connecting to the battery…' : 'Waiting for the battery.'), false));
      }
    }
    return Column(children: [for (final (t, setup) in notes) Panel(child: Row(children: [
      Expanded(child: Text(t)), if (setup) Padding(padding: const EdgeInsets.only(left: 12), child: FilledButton(onPressed: () => openSetup(context, a), child: const Text('Set up')))]))]);
  }
}

class NowPage extends StatelessWidget {
  const NowPage(this.a, {super.key});
  final AppState a;
  @override
  Widget build(BuildContext context) {
    final b = a.battery, v = a.victron, left = a.timeLeft, w = a.batW;
    final center = b == null ? 'No battery signal' : left == null ? 'Resting' : w! > 0 ? '${a.blind ? 'about ' : ''}+${w.round()} W\nfull in ${hoursText(left)}' : '−${w.abs().round()} W\n${hoursText(left)} left';
    return pageList([
      alertList(context, a), LinkNotes(a),
      Panel(child: EnergyFlow(pv: a.pvW, bat: w, load: a.loadW, soc: b?.soc, center: center,
          pvNote: v == null ? 'No signal' : a.limitedNow ? 'At the charger\'s limit' : v.stateName, loadNote: a.loadW == null ? 'Needs both devices' : a.loadW == 0 ? 'No use measured' : 'Sockets and inverter')),
      if (b != null) Panel(title: 'Battery right now', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Figures([(watts(w! > 0 ? w : 0), 'charging', context.pal.bat), (watts(w < 0 ? -w : 0), 'discharging', context.pal.load), ('${b.amps.toStringAsFixed(1)} A', 'battery meter', null)]),
        if (a.blind) Padding(padding: const EdgeInsets.only(top: 8), child: Text('The battery cannot measure less than about 1 A (${a.box.chargeVolts.round()} W).${w > 0 ? ' The charging value comes from the solar charger.' : ' A small device can be running unseen.'}', style: TextStyle(fontSize: 13, color: context.pal.mute)))])),
      Panel(title: 'Today', child: TodayFigures(a)),
      if (a.limitedNow) Panel(title: 'Charger at its limit', child: Text('The charger passes on ${a.chargerMaxA.round()} A at most, and it is there now. The panel may be able to give more. History shows how often this happens.')),
      if (b != null && b.soc >= 97 && (v?.state == 5 || v?.state == 4)) const Panel(title: 'Battery full: free power', child: Text('The panel could give more than the box takes. A good moment to charge laptops and power banks.')),
    ]);
  }
}

class TodayFigures extends StatefulWidget {
  const TodayFigures(this.a, {super.key});
  final AppState a;
  @override
  State<TodayFigures> createState() => _TodayFiguresState();
}

class _TodayFiguresState extends State<TodayFigures> {
  DaySummary? d;
  DateTime _at = DateTime(2000);
  bool? _demo;
  void _load() {
    final a = widget.a, now = a.clock();
    if (_demo == a.demo && now.difference(_at).inSeconds.abs() < 30) return;
    _at = now; _demo = a.demo;
    a.summaryOf(a.dayOf(now)).then((x) { if (mounted) setState(() => d = x); });
  }
  @override
  Widget build(BuildContext context) {
    _load();
    final p = context.pal, solar = d?.solarWh ?? 0;
    return Figures([(energy(solar), 'from the sun', p.sun), (energy(d?.usedWh ?? 0), 'used', p.load), ('${(solar / 1000 * widget.a.price).toStringAsFixed(2)} €', 'worth', null)]);
  }
}

class SolarPage extends StatelessWidget {
  const SolarPage(this.a, {super.key});
  final AppState a;
  @override
  Widget build(BuildContext context) {
    final v = a.victron, p = context.pal;
    String n(double? x, String u, [int d = 1]) => x == null ? '–' : '${x.toStringAsFixed(d)} $u';
    return pageList([
      LinkNotes(a),
      Panel(title: 'Solar charger', trailing: Text(a.demo ? 'Demo' : a.victronName ?? '', style: TextStyle(fontSize: 13, color: p.mute)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(watts(a.pvW), style: numStyle.copyWith(fontSize: 52, color: p.sun, height: 1.1)),
        if (a.panelW > 0) ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(minHeight: 9, value: ((a.pvW ?? 0) / a.panelW).clamp(0, 1), color: p.sun, backgroundColor: p.line)),
        if (a.panelW > 0) Padding(padding: const EdgeInsets.only(top: 6, bottom: 6), child: Text('${((a.pvW ?? 0) / a.panelW * 100).round()} % of your ${a.panelW.round()} W of panels', style: TextStyle(fontSize: 13, color: p.mute))),
        Line('State', v?.stateName ?? '–', help: v?.stateHelp),
        Line('To the battery side', '${n(v?.volts, 'V', 2)} · ${n(v?.amps, 'A')}', help: a.limitedNow ? 'This is the most a ${a.chargerMaxA.round()} A charger can do.' : null),
        Line('Made today', v?.yieldTodayWh == null ? '–' : energy(v!.yieldTodayWh!.toDouble()), help: 'Counted by the charger itself, in steps of 10 Wh.'),
        if (v?.loadAmps != null) Line('Load terminals', n(v!.loadAmps, 'A')),
        Line('Error', v == null ? '–' : v.errorText ?? 'None', color: v?.errorText != null ? p.load : null)])),
      ForecastPanel(a),
      Panel(title: 'Changing charger settings', child: Text('Charge voltages, battery type and firmware updates stay in VictronConnect. SolarOne only reads, so it cannot misconfigure your charger.', style: TextStyle(color: p.mute))),
    ]);
  }
}

class ForecastPanel extends StatelessWidget {
  const ForecastPanel(this.a, {super.key});
  final AppState a;
  @override
  Widget build(BuildContext context) {
    final p = context.pal, f = a.forecast;
    if (!a.forecastOn) {
      return Panel(title: 'Solar forecast', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('See how much sun the next days should bring. This asks open-meteo.com for the weather and sends your rough position (about 10 km) and the panel angle.'), const SizedBox(height: 10),
        OutlinedButton(onPressed: () => a.set('forecast', '1'), child: const Text('Turn on forecast'))]));
    }
    return Panel(title: 'Solar forecast', trailing: IconButton(tooltip: 'Refresh', visualDensity: VisualDensity.compact, onPressed: a.loadForecast, icon: const Icon(Icons.refresh)),
        child: a.forecastError != null ? Text(a.forecastError!) : f == null ? const LinearProgressIndicator() : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final d in f) Line(d.day == a.dayOf(a.clock()) ? 'Today' : dateText(d.day), '≈ ${energy(d.wh)}', help: d.lostWh > 50 ? '${energy(d.lostWh)} more with a bigger charger' : null, color: p.sun),
          Text('An estimate for open sky. Shade from houses or the balcony is not included.', style: TextStyle(fontSize: 13, color: p.mute))]));
  }
}

class BatteryPage extends StatelessWidget {
  const BatteryPage(this.a, {super.key});
  final AppState a;
  @override
  Widget build(BuildContext context) {
    final b = a.battery, p = context.pal;
    final hi = b == null || b.cells.isEmpty ? 0.0 : b.cells.reduce((x, y) => x > y ? x : y), lo = b == null || b.cells.isEmpty ? 0.0 : b.cells.reduce((x, y) => x < y ? x : y);
    final spread = b?.cellSpreadMv;
    return pageList([
      LinkNotes(a),
      Panel(title: 'Battery', trailing: Text(a.demo ? 'Demo' : a.batteryName ?? '', style: TextStyle(fontSize: 13, color: p.mute)), child: Column(children: [
        Figures([(b == null ? '–' : '${b.soc} %', 'charge', p.bat), (b == null ? '–' : energy(a.remainingWh), 'left inside', null), (b == null ? '–' : '${b.volts.toStringAsFixed(2)} V', 'voltage', null)]),
        const SizedBox(height: 8),
        Line('Current', b == null ? '–' : '${b.amps > 0 ? '+' : ''}${b.amps.toStringAsFixed(1)} A', help: b == null ? null : a.blind ? 'Under about 1 A the battery\'s meter shows 0.' : b.amps > .2 ? 'Charging' : b.amps < -.2 ? 'Discharging' : 'Resting'),
        if (b?.health != null && b!.health! > 0 && b.health! <= 100) Line('Health', '${b.health} %'),
        Line('Capacity', '${a.capacityAh.toStringAsFixed(0)} Ah', help: a.batteryCount > 1 ? '${a.batteryCount} batteries side by side. This page hears one of them and counts the others as equal.' : null),
        if (b?.cycles != null) Line('Charge cycles', '${b!.cycles}', help: 'LiFePO4 batteries are made for thousands of cycles.'),
        for (final (i, t) in (b?.temps ?? const <double>[]).indexed) Line('Temperature ${i + 1}', '${t.toStringAsFixed(1)} °C', color: t < 2 || t > 50 ? p.load : null),
        if (b?.chargeOn != null) Line('Charging allowed', b!.chargeOn! ? 'Yes' : 'No, blocked by the battery', color: b.chargeOn! ? null : p.load),
        if (b?.dischargeOn != null) Line('Output', b!.dischargeOn! ? 'On' : 'Off, blocked by the battery', color: b.dischargeOn! ? null : p.load),
        Line('Protection', b == null ? '–' : b.problem == 0 ? 'None' : 'Code 0x${b.problem.toRadixString(16).toUpperCase()}', color: (b?.problem ?? 0) != 0 ? p.load : null)])),
      Panel(title: 'Cells', trailing: spread == null ? null : Text('${spread.round()} mV apart', style: numStyle.copyWith(fontSize: 16, color: spread > 60 ? p.load : p.bat)), child: b == null || b.cells.isEmpty
          ? const Text('The four cells show up here once the battery is connected.')
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (i, c) in b.cells.indexed) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
                SizedBox(width: 22, child: Text('${i + 1}', style: TextStyle(color: p.mute))),
                Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(minHeight: 9, value: ((c - 2.5) / 1.15).clamp(0, 1), color: p.bat, backgroundColor: p.line))),
                Padding(padding: const EdgeInsets.only(left: 12), child: Text('${c.toStringAsFixed(3)} V', style: numStyle.copyWith(fontSize: 16))),
                SizedBox(width: 24, child: hi - lo < .002 ? null : c == hi ? Icon(Icons.arrow_drop_up, color: p.sun) : c == lo ? Icon(Icons.arrow_drop_down, color: p.load) : null)])),
              const SizedBox(height: 6),
              Text(b.soc >= 95 ? 'Near full, cells drift apart for a while. That is normal.' : (spread ?? 0) > 60 ? 'That is a lot. Charge to 100 % and let it rest there for a few hours.' : 'Well balanced.', style: TextStyle(color: p.mute))])),
    ]);
  }
}

class HistoryPage extends StatefulWidget {
  const HistoryPage(this.a, {super.key});
  final AppState a;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  int range = 1;
  late DateTime day = widget.a.dayOf(widget.a.clock());
  List<Sample>? samples;
  List<DaySummary>? days;
  bool? _demo;

  Future<void> load() async {
    final a = widget.a, r = range, d = day;
    _demo = a.demo;
    final s = r == 1 ? await a.samplesOf(d) : null, x = r == 1 ? [await a.summaryOf(d)] : await a.lastDays(r);
    if (mounted && r == range && d == day) setState(() { samples = s; days = x; });
  }
  @override
  void initState() { super.initState(); load(); }
  void go(int r, DateTime d) { setState(() { range = r; day = d; samples = null; days = null; }); load(); }

  @override
  Widget build(BuildContext context) {
    final a = widget.a, p = context.pal, today = a.dayOf(a.clock());
    if (_demo != a.demo) { _demo = a.demo; WidgetsBinding.instance.addPostFrameCallback((_) => load()); }
    final ds = days, t = ds == null ? null : Totals(ds);
    return pageList([
      SegmentedButton<int>(showSelectedIcon: false, segments: const [ButtonSegment(value: 1, label: Text('Day')), ButtonSegment(value: 7, label: Text('Week')), ButtonSegment(value: 30, label: Text('30 days'))],
          selected: {range}, onSelectionChanged: (s) => go(s.first, today)),
      if (range == 1) Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton(tooltip: 'Day before', onPressed: () => go(1, DateTime(day.year, day.month, day.day - 1)), icon: const Icon(Icons.chevron_left)),
        Text(day == today ? 'Today' : dateText(day), style: const TextStyle(fontWeight: FontWeight.w600)),
        IconButton(tooltip: 'Next day', onPressed: day == today ? null : () => go(1, DateTime(day.year, day.month, day.day + 1)), icon: const Icon(Icons.chevron_right))]) else const SizedBox(height: 12),
      if (ds == null || t == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
      else if (t.activeDays == 0) Panel(child: Text(range == 1 ? 'Nothing recorded on this day. SolarOne records while it can hear the box.' : 'Nothing recorded yet. Leave SolarOne running near the box and the first day appears here.'))
      else ...[
        Panel(child: Figures([(energy(t.solarWh), 'from the sun', p.sun), (energy(t.usedWh), 'used', p.load), ('${(t.solarWh / 1000 * a.price).toStringAsFixed(2)} €', 'worth', null)])),
        if (range == 1 && samples != null) ...[
          Panel(title: 'Power', child: DayChart(samples!, unit: 'W', lines: [('Solar', p.sun, (s) => s.pvW), ('Used', p.load, (s) => s.loadW)])),
          Panel(title: 'Battery charge', child: DayChart(samples!, unit: '%', fixedMax: 100, lines: [('Charge', p.bat, (s) => s.soc?.toDouble())])),
          Panel(title: 'Details', child: Column(children: [
            Line('Into the battery', energy(ds.first.chargedWh)), Line('Out of the battery', energy(ds.first.dischargedWh)),
            Line('Strongest sun', watts(ds.first.peakPv)), Line('Highest use', watts(ds.first.peakLoad)),
            if (ds.first.socMin != null) Line('Battery between', '${ds.first.socMin} % and ${ds.first.socMax} %'),
            if (ds.first.tempMin != null) Line('Coldest battery', '${ds.first.tempMin!.toStringAsFixed(1)} °C'),
            Line('Recorded', hoursText(ds.first.loggedMin / 60), help: 'Solar energy comes from the charger\'s own counter. "Used" only covers the recorded time.')]))]
        else if (range > 1) ...[
          Panel(title: 'Solar and use per day', child: DaysChart(ds, onTap: (d) => go(1, d))),
          Panel(title: 'What stands out', child: Column(children: [
            if (t.best != null) Line('Best day', '${dateText(t.best!.day)} · ${energy(t.best!.solarWh)}'),
            Line('Average per day', energy(t.solarWh / t.activeDays)),
            Line('Battery reached full', '${t.fullDays} of ${t.activeDays} days'),
            Line('Battery cycles used', (t.dischargedWh / a.capacityWh).toStringAsFixed(1)),
            Line('CO2 avoided', '${(t.solarWh / 1000 * .36).toStringAsFixed(1)} kg', help: 'With about 360 g per kWh, a typical value for Germany. Your grid may differ.')]))],
        Panel(title: 'Is the ${a.chargerMaxA.round()} A charger too small?', child: Text(t.limitedMin < 1 ? 'It never hit its limit in this period.'
            : 'It was at its limit for ${hoursText(t.limitedMin / 60)}. During that time the panel could probably have given more, up to ${a.panelW.round()} W. If this happens on many days, a 100/30 pays off.')),
        OutlinedButton.icon(onPressed: () async {
          final m = ScaffoldMessenger.of(context);
          try { final f = await a.exportCsv(); m.showSnackBar(SnackBar(content: Text('Saved to $f'))); } catch (_) { m.showSnackBar(const SnackBar(content: Text('The file could not be saved.'))); }
        }, icon: const Icon(Icons.download), label: const Text('Export all data as CSV'))],
    ]);
  }
}
