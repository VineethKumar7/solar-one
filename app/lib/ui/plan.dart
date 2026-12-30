import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/analytics.dart';
import '../data/app_state.dart';
import '../data/planner.dart';
import 'charts.dart' show dateText;
import 'pages.dart' show pageList;
import 'theme.dart';

class PlanPage extends StatefulWidget {
  const PlanPage(this.a, {super.key});
  final AppState a;
  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  AppState get a => widget.a;
  late List<Device> devices = decodeDevices(a.setting('planDevices')) ?? [...starterDevices];
  late Map<String, List<Device>> own = _readOwn(a.setting('planOwn'));
  late int target = int.tryParse(a.setting('planTarget') ?? '') ?? 3;
  late String sun = a.setting('planSun') ?? 'none';
  int? manualSoc;
  ({int soc, DateTime at})? last;
  double? average;
  bool? _demo;

  static Map<String, List<Device>> _readOwn(String? s) {
    try { return {for (final e in (jsonDecode(s ?? '{}') as Map<String, dynamic>).entries) e.key: decodeDevices(e.value as String) ?? []}; } catch (_) { return {}; }
  }

  void _load() {
    if (_demo == a.demo) return;
    _demo = a.demo;
    a.lastSoc().then((x) { if (mounted) setState(() => last = x); });
    a.averageSun().then((x) { if (mounted) setState(() => average = x); });
  }

  void save(List<Device> l) { setState(() => devices = l); a.set('planDevices', encodeDevices(l)); }
  void replace(int i, Device? d) => save([for (final (j, x) in devices.indexed) if (j != i) x else ?d]);
  void saveOwn() => a.set('planOwn', jsonEncode({for (final e in own.entries) e.key: encodeDevices(e.value)}));

  void changed(List<Device> l, String text) {
    final before = devices;
    save(l);
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(text), action: SnackBarAction(label: 'Undo', onPressed: () { if (mounted) save(before); })));
  }

  Future<String?> ask(String title, {String start = '', String? unit, String? help, bool number = false}) => showDialog<String>(context: context, builder: (_) => _Ask(title, start, unit, help, number));

  Future<void> editDevice(int? i, Device d) async {
    final r = await showModalBottomSheet<(bool, Device)>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => DeviceSheet(a, d, isNew: i == null));
    if (r == null || !mounted) return;
    if (!r.$1) { changed([for (final (j, x) in devices.indexed) if (j != i) x], '${d.name} removed'); return; }
    if (i == null) { save([...devices, r.$2]); } else { replace(i, r.$2); }
  }

  Future<void> addDevice() async {
    final d = await showModalBottomSheet<Device>(context: context, isScrollControlled: true, useSafeArea: true, builder: (c) => DraggableScrollableSheet(expand: false, initialChildSize: .85, maxChildSize: .95, builder: (c, s) => ListView(controller: s, padding: const EdgeInsets.all(16), children: [
      const Text('Add a device', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)), const SizedBox(height: 12),
      FilledButton.icon(onPressed: () => Navigator.pop(c, const Device('', 0, 1, on: true)), icon: const Icon(Icons.add), label: const Text('My own device')), const SizedBox(height: 8),
      Text('Or start from a typical one. You can change the watts next.', style: TextStyle(color: c.pal.mute)),
      for (final x in catalogue) ListTile(contentPadding: EdgeInsets.zero, title: Text(x.name), subtitle: Text(x.ac ? 'Inverter' : '12 V or USB'), trailing: Text('${x.watts.round()} W', style: numStyle.copyWith(fontSize: 17)), onTap: () => Navigator.pop(c, x.copyWith(on: true)))])));
    if (d != null && mounted) await editDevice(null, d);
  }

  @override
  Widget build(BuildContext context) {
    _load();
    final p = context.pal, live = a.battery;
    final soc = manualSoc ?? live?.soc ?? last?.soc;
    final startWh = manualSoc == null && live != null ? a.remainingWh : a.capacityWh * (soc ?? 0) / 100;
    final tomorrow = a.forecast != null && a.forecast!.length > 1 ? a.forecast![1].wh : null;
    // Unknown sun counts as no sun: in an emergency the answer has to be on the safe side.
    final sunWh = switch (sun) { 'average' => average ?? 0, 'forecast' => tomorrow ?? 0, 'none' => 0.0, _ => double.tryParse(sun) ?? 0 };
    final o = Outlook(devices, remainingWh: startWh, capacityWh: a.capacityWh, reserve: a.reserve, sunWh: sunWh, target: target, inverterMaxW: a.inverterMaxW);
    return pageList([
      _answer(context, o, soc),
      Panel(title: 'It has to last', trailing: Text(target == 1 ? '1 day' : '$target days', style: numStyle.copyWith(fontSize: 18)), child: Wrap(spacing: 8, children: [
        for (final d in [1, 2, 3, 5, 7, 14]) ChoiceChip(showCheckmark: false, label: Text('$d'), selected: target == d, onSelected: (_) { setState(() => target = d); a.set('planTarget', '$d'); })])),
      Panel(title: 'What to run', trailing: TextButton.icon(onPressed: addDevice, icon: const Icon(Icons.add), label: const Text('Add')), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, children: [
          for (final e in readyPlans.entries) ActionChip(label: Text(e.key), onPressed: () => changed(usePlan(devices, e.value), '${e.key} plan is on')),
          for (final e in own.entries) InputChip(label: Text(e.key), onPressed: () => changed(usePlan(devices, e.value), '${e.key} is on'), deleteButtonTooltipMessage: 'Delete plan', onDeleted: () { setState(() => own.remove(e.key)); saveOwn(); })]),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('Tap a device to change it. % = share of a full battery each day.', style: TextStyle(fontSize: 13, color: p.mute))),
        for (final (i, d) in devices.indexed) _row(context, i, d),
        if (o.active.isNotEmpty) TextButton.icon(onPressed: () async {
          final n = (await ask('Name of this plan', help: 'Saves the devices that are switched on, with their hours.'))?.trim();
          if (n == null || n.isEmpty || !mounted) return;
          setState(() => own[n] = o.active); saveOwn();
        }, icon: const Icon(Icons.bookmark_add_outlined), label: const Text('Save as my plan'))])),
      Panel(title: 'Counting on', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(onTap: () async {
          final x = int.tryParse(await ask('Battery charge', start: '${soc ?? ''}', unit: '%', number: true) ?? '');
          if (x != null && x >= 0 && x <= 100 && mounted) setState(() => manualSoc = x);
        }, child: Line('Battery at the start', soc == null ? 'Tap to enter' : '$soc %', help: manualSoc != null ? 'Entered by you. Tap to change.' : live != null ? 'Live from the battery. Tap to try another value.' : last != null ? 'No signal now. Last heard ${dateText(last!.at)}, ${TimeOfDay.fromDateTime(last!.at).format(context)}.' : 'No battery signal yet.')),
        if (manualSoc != null) TextButton(onPressed: () => setState(() => manualSoc = null), child: const Text('Use the battery\'s own value')),
        const SizedBox(height: 8), Text('Sun per day', style: TextStyle(color: p.mute)), const SizedBox(height: 4),
        Wrap(spacing: 8, children: [
          for (final (k, label) in [('none', 'No sun'), if (average != null) ('average', 'Like last week · ${energy(average!)}'), if (tomorrow != null) ('forecast', 'Like tomorrow · ${energy(tomorrow)}')])
            ChoiceChip(showCheckmark: false, label: Text(label), selected: sun == k, onSelected: (_) => _sun(k)),
          ChoiceChip(showCheckmark: false, label: Text(double.tryParse(sun) == null ? 'Own value' : 'Own value · ${energy(sunWh)}'), selected: double.tryParse(sun) != null, onSelected: (_) async {
            final x = double.tryParse((await ask('Sun per day', start: double.tryParse(sun) == null ? '' : sun, unit: 'Wh', number: true, help: 'The Solar page shows what the panel made today.') ?? '').replaceAll(',', '.'));
            if (x != null && x >= 0 && x <= 5000 && mounted) _sun('$x');
          })]),
        const SizedBox(height: 6), Text('For an emergency, plan with no sun. ${a.reserve} % of the battery always stays in reserve.', style: TextStyle(fontSize: 13, color: p.mute))])),
    ]);
  }

  void _sun(String k) { setState(() => sun = k); a.set('planSun', k); }

  Widget _row(BuildContext context, int i, Device d) {
    final p = context.pal;
    return InkWell(onTap: () => editDevice(i, d), child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
      Checkbox(value: d.on, onChanged: (x) => replace(i, d.copyWith(on: x))),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [TextSpan(text: d.count > 1 ? '${d.count} × ${d.name}' : d.name), if (d.must) WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(left: 5), child: Icon(Icons.star, size: 15, color: p.sun, semanticLabel: 'Must run')))]), style: const TextStyle(fontSize: 16)),
        Text('${_num(d.watts)} W · ${dayHours(d.hours)}', style: TextStyle(fontSize: 13, color: p.mute))])),
      const SizedBox(width: 8),
      Text('${(d.dayWh / a.capacityWh * 100).toStringAsFixed(d.dayWh / a.capacityWh < .0995 ? 1 : 0)} %', style: numStyle.copyWith(fontSize: 17, color: d.on ? p.load : p.mute)),
      Icon(Icons.chevron_right, color: p.mute)])));
  }

  Widget _answer(BuildContext context, Outlook o, int? soc) {
    final p = context.pal;
    if (o.active.isEmpty) return const Panel(title: 'What do you need to run?', child: Text('Switch on devices below, or tap a ready plan like Blackout.'));
    if (soc == null) return const Panel(title: 'How full is the battery?', child: Text('There is no battery signal yet. Enter the charge under "Counting on" to get an answer.'));
    final big = o.tooBig, ok = o.enough && big.isEmpty, days = target == 1 ? '1 day' : '$target days';
    final fit = o.enough ? null : o.fitted();
    final cuts = <String>[if (fit != null) for (final (i, d) in devices.indexed) if (d.on && !fit[i].on) '${d.name}: leave it off' else if (d.on && fit[i].hours < d.hours) '${d.name}: ${dayHours(fit[i].hours)} instead of ${dayHours(d.hours)}'];
    return Panel(color: ok ? null : p.warnBg, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(o.days.isInfinite ? 'The sun covers it' : o.days < 1 ? 'Less than one day' : daysText(o.days), style: numStyle.copyWith(fontSize: 36, height: 1.1, color: o.enough ? p.bat : p.load)),
      const SizedBox(height: 6),
      Text(o.days.isInfinite ? 'As long as each day brings ${energy(o.sunWh)} of sun.'
          : o.enough ? 'Enough for $days. The battery would then be at about ${o.endPercent} %.'
          : o.days < 1 ? 'The battery covers only ${(o.days * 100).floor()} % of one day like this.' : 'Not enough for $days.'),
      for (final d in big) Padding(padding: const EdgeInsets.only(top: 8), child: Text(d.ac && o.inverterMaxW <= 0 ? '${d.name} needs an inverter, and you entered none.' : d.ac ? '${d.name} needs ${_num(d.watts)} W. Your inverter or fuse allows ${o.inverterMaxW.round()} W.' : '${d.name} needs ${_num(d.watts)} W. A 12 V socket allows about ${socketMaxW.round()} W.', style: TextStyle(color: p.load, fontWeight: FontWeight.w600))),
      if (o.notTogether) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Do not run all inverter devices at once: together ${o.acW.round()} W, and ${o.inverterMaxW.round()} W is the limit.', style: const TextStyle(fontWeight: FontWeight.w600))),
      if (fit != null && cuts.isNotEmpty) ...[
        const SizedBox(height: 12), Text('To reach $days:', style: const TextStyle(fontWeight: FontWeight.w600)),
        for (final c in cuts) Padding(padding: const EdgeInsets.only(top: 3), child: Text(c)),
        const SizedBox(height: 10), FilledButton(onPressed: () => changed(fit, 'Plan shortened'), child: const Text('Make it fit'))],
      const SizedBox(height: 14),
      Figures([(energy(o.needWh), 'needed per day', p.load), (energy(o.availableWh), 'usable now', p.bat), (hoursText(o.allOnHours), 'with all on at once', null)]),
      if (o.active.length > 1) Padding(padding: const EdgeInsets.only(top: 10), child: Text('${o.biggest!.name} takes the most: ${(o.biggest!.dayWh / o.needWh * 100).round()} % of each day.', style: TextStyle(fontSize: 13, color: p.mute)))]));
  }
}

String _num(double w) => w == w.roundToDouble() ? '${w.round()}' : w.toStringAsFixed(1);

class _Ask extends StatefulWidget {
  const _Ask(this.title, this.start, this.unit, this.help, this.number);
  final String title, start;
  final String? unit, help;
  final bool number;
  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  late final c = TextEditingController(text: widget.start);
  @override
  void dispose() { c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(scrollable: true, title: Text(widget.title),
      content: TextField(controller: c, autofocus: true, keyboardType: widget.number ? const TextInputType.numberWithOptions(decimal: true) : null, decoration: InputDecoration(suffixText: widget.unit, helperText: widget.help, helperMaxLines: 3), onSubmitted: (x) => Navigator.pop(context, x)),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Save'))]);
}

/// Add or change one device. Pops (true, device) to save and (false, device) to remove.
class DeviceSheet extends StatefulWidget {
  const DeviceSheet(this.a, this.d, {super.key, required this.isNew});
  final AppState a;
  final Device d;
  final bool isNew;
  @override
  State<DeviceSheet> createState() => _DeviceSheetState();
}

class _DeviceSheetState extends State<DeviceSheet> {
  static const steps = [1 / 12, 1 / 6, .25, .5, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0, 16.0, 24.0];
  late Device d = widget.d;
  late final name = TextEditingController(text: d.name), w = TextEditingController(text: d.watts > 0 ? _num(d.watts) : '');
  String? nameError, wattError;
  double? before; // use of the box before the device was plugged in
  Timer? _t;
  @override
  void dispose() { _t?.cancel(); name.dispose(); w.dispose(); super.dispose(); }

  void bump(int by) { final x = parseWatts(w.text) ?? 0; w.text = _num((x + by).clamp(1, 5000).toDouble()); setState(() => wattError = null); }
  int get step { final x = parseWatts(w.text) ?? 0; return x < 30 ? 1 : x < 200 ? 5 : 50; }

  void save() {
    final x = parseWatts(w.text), n = name.text.trim();
    setState(() { nameError = n.isEmpty ? 'Give it a name.' : null; wattError = x == null ? 'Enter watts (65) or volts and amps (19 V 3.4 A).' : null; });
    if (x != null && n.isNotEmpty) Navigator.pop(context, (true, d.copyWith(name: n, watts: x)));
  }

  Widget measure(BuildContext context) {
    final now = widget.a.loadW;
    if (before == null) {
      return OutlinedButton.icon(onPressed: now == null ? null : () { setState(() => before = now); _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {})); }, icon: const Icon(Icons.speed), label: Text(now == null ? 'Measure (needs charger and battery signal)' : 'Measure it with the box'));
    }
    final small = widget.a.blind; // the battery's meter reads 0: any result would be a guess
    final diff = now == null || small ? 0.0 : (now - before!) * (d.ac ? inverterEfficiency : 1);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Switch the device on now and wait about 20 seconds. Works from about 25 W.${d.ac ? ' The inverter has to be running already.' : ''}'),
      Row(children: [Expanded(child: Text(now == null ? 'No signal' : small ? 'Too small to measure' : '${diff < 1 ? 0 : diff.round()} W', style: numStyle.copyWith(fontSize: 26, color: context.pal.load))),
        TextButton(onPressed: () { _t?.cancel(); setState(() => before = null); }, child: const Text('Cancel')),
        FilledButton(onPressed: diff < 1 ? null : () { _t?.cancel(); w.text = '${diff.round()}'; setState(() { before = null; wattError = null; }); }, child: const Text('Use this'))])]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    var at = 0;
    for (final (i, s) in steps.indexed) { if ((s - d.hours).abs() < (steps[at] - d.hours).abs()) at = i; }
    final x = parseWatts(w.text), day = x == null ? null : d.copyWith(watts: x).dayWh;
    return SingleChildScrollView(padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(widget.isNew ? 'New device' : 'Change device', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)), const SizedBox(height: 16),
      TextField(controller: name, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: 'Name', errorText: nameError)), const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconButton.filledTonal(tooltip: 'Less watts', onPressed: () => bump(-step), icon: const Icon(Icons.remove)), const SizedBox(width: 8),
        Expanded(child: TextField(controller: w, onChanged: (_) => setState(() => wattError = null), decoration: InputDecoration(labelText: 'Watts', suffixText: 'W', errorText: wattError, errorMaxLines: 3, helperMaxLines: 3,
            helperText: x != null && double.tryParse(w.text.replaceAll(',', '.')) == null ? '= ${_num(x)} W' : 'From the label. Only volts and amps there? Type 19 V 3.4 A.'))), const SizedBox(width: 8),
        IconButton.filledTonal(tooltip: 'More watts', onPressed: () => bump(step), icon: const Icon(Icons.add))]),
      const SizedBox(height: 10), measure(context), const SizedBox(height: 14),
      SegmentedButton<bool>(showSelectedIcon: false, segments: const [ButtonSegment(value: false, label: Text('12 V or USB')), ButtonSegment(value: true, label: Text('Inverter'))], selected: {d.ac}, onSelectionChanged: (s) => setState(() { d = d.copyWith(ac: s.first); before = null; _t?.cancel(); })),
      const SizedBox(height: 14),
      Text('Runs ${dayHours(d.hours)}', style: const TextStyle(fontWeight: FontWeight.w600)),
      Slider(max: steps.length - 1.0, divisions: steps.length - 1, value: at.toDouble(), onChanged: (v) => setState(() => d = d.copyWith(hours: steps[v.round()]))),
      Row(children: [const Expanded(child: Text('How many')), IconButton(tooltip: 'One less', onPressed: d.count < 2 ? null : () => setState(() => d = d.copyWith(count: d.count - 1)), icon: const Icon(Icons.remove)), Text('${d.count}', style: numStyle.copyWith(fontSize: 20)), IconButton(tooltip: 'One more', onPressed: d.count > 19 ? null : () => setState(() => d = d.copyWith(count: d.count + 1)), icon: const Icon(Icons.add))]),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Must run'), subtitle: const Text('Shortened last when power gets short.'), value: d.must, onChanged: (v) => setState(() => d = d.copyWith(must: v))),
      if (day != null) Text('Takes ${energy(day)} a day, ${(day / widget.a.capacityWh * 100).toStringAsFixed(1)} % of a full battery.', style: TextStyle(color: p.mute)), const SizedBox(height: 14),
      Row(children: [if (!widget.isNew) TextButton(onPressed: () => Navigator.pop(context, (false, widget.d)), child: Text('Remove', style: TextStyle(color: p.load))), const Spacer(), FilledButton(onPressed: save, child: Text(widget.isNew ? 'Add' : 'Save'))])]));
  }
}
