import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/compat.dart';
import '../data/rig.dart';
import 'model3d.dart';
import 'pages.dart' show pageList;
import 'rig_drawing.dart';
import 'system.dart';
import 'theme.dart';

(IconData, String, Color) verdictLook(BuildContext c, Verdict v) => switch (v) {
      Verdict.yes => (Icons.check_circle, 'Fits', c.pal.bat),
      Verdict.care => (Icons.error, 'With care', c.pal.sun),
      Verdict.no => (Icons.cancel, 'Do not connect', c.pal.load),
    };

void _open(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => w));

class ConnectPage extends StatelessWidget {
  const ConnectPage(this.a, {super.key});
  final AppState a;

  @override
  Widget build(BuildContext context) {
    if (!a.hasSystem) {
      return pageList([Panel(title: 'First: what do you have?', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('What fits depends on your battery, charger and panels. Answer four short questions once.'), const SizedBox(height: 12), FilledButton(onPressed: () => openSystem(context, a), child: const Text('Describe my system'))]))]);
    }
    final p = context.pal, box = a.box, c = box.charger, gear = decodeGear(a.setting('gear')), today = todayWith(box), low = ((c.pwm ? 14.4 * box.f + 2 : box.chargeVolts + 5) / .9).ceil();
    void remove(int i) => a.set('gear', encodeGear([for (final (j, g) in gear.indexed) if (j != i) g]));
    return pageList([
      Panel(title: 'I have something new', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Check it before you plug it in. You get a clear answer and every step in pictures. Works without internet.'), const SizedBox(height: 12),
        _Big(Icons.solar_power_outlined, 'Solar panel', 'Any size or brand', () => _open(context, PanelCheckPage(a))), const SizedBox(height: 8),
        _Big(Icons.battery_charging_full, 'Battery', 'Same, other brand, lead, power station', () => _open(context, BatteryCheckPage(a)))])),
      Panel(title: 'What fits my box', child: Column(children: [
        Line('Panel volts (Voc)', '$low to ${maxLabelVolts(c).round()} V', help: 'The open circuit voltage on the label. For panels in a row, add them up.'),
        Line('Panel watts', c.pwm ? 'Up to ${_n(c.maxAmps)} A' : 'Any', help: c.pwm ? 'A PWM charger passes the panel current straight on, so the short circuit current must stay below ${_n(c.maxAmps)} A.' : 'The ${c.name} charger takes what it can, about ${(c.maxAmps * box.chargeVolts).round()} W. ${c.victron ? 'A bigger panel does no harm.' : 'Check in its manual that bigger panels are allowed.'}'),
        Line('Battery', '${box.volts} V ${box.chemName}', help: 'Side by side only with the same brand and model. Others one after the other.'),
        Line('Never', '${box.volts == 12 ? '24 V' : '12 V'}, Li-ion', color: p.load, help: 'Also never join ${box.chem == Chem.lfp ? 'lead' : 'LiFePO4'} with your battery.')])),
      if (gear.isNotEmpty) Panel(title: 'Checked gear', child: Column(children: [
        for (final (i, g) in gear.indexed) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(verdictLook(context, g.verdict(box)).$1, color: verdictLook(context, g.verdict(box)).$3), title: Text(g.title(box)), subtitle: Text(verdictLook(context, g.verdict(box)).$2),
            onTap: () => _open(context, g.panel != null ? PanelCheckPage(a, start: g) : BatteryCheckPage(a, start: g)), trailing: IconButton(tooltip: 'Remove', icon: const Icon(Icons.close), onPressed: () => remove(i)))])),
      Panel(title: 'My box', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Panels: ${box.arrayText}. Charger: ${c.name}. Battery: ${box.batteries == 1 ? '' : '${box.batteries} × '}${box.batteryText}, ${_n(box.ah)} Ah.'),
        if (today != null && today.verdict != Verdict.yes) for (final t in today.why) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t, style: TextStyle(color: today.verdict == Verdict.no ? p.load : p.sun, fontWeight: FontWeight.w600))),
        if (box.mainFuse <= 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('No main fuse. Put one right at the + of the battery.', style: TextStyle(color: p.load, fontWeight: FontWeight.w600))),
        if (!a.demo) TextButton(onPressed: () => openSystem(context, a), child: const Text('Change my system')), const SizedBox(height: 10),
        _Big(Icons.view_in_ar, 'See it in 3D', a.ownModel && !a.demo ? 'Every part and every wire' : 'How the parts are connected', () => _open(context, BoxModelPage(a)))])),
      Panel(title: 'Always', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final t in <String>['Connect: battery first, panel last.', 'Disconnect: panel first, battery last. The main switch does not stop the charger.', 'Measure + and − with the multimeter before every first plug-in.', 'A fuse sits right next to every battery +.', if (box.chem == Chem.lfp) 'Do not charge below 0 °C.'])
          Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.chevron_right, size: 20, color: p.mute), const SizedBox(width: 4), Expanded(child: Text(t))]))])),
      Text('This check knows only what you typed in. The manuals of your own parts always win.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.mute)),
    ]);
  }
}

class _Big extends StatelessWidget {
  const _Big(this.icon, this.title, this.sub, this.onTap);
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: context.pal.bat.withValues(alpha: .12), borderRadius: BorderRadius.circular(12), child: InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [Icon(icon, size: 30, color: context.pal.bat), const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)), Text(sub, style: TextStyle(fontSize: 13, color: context.pal.mute))])), Icon(Icons.chevron_right, color: context.pal.mute)]))));
}

/// One way to connect it: verdict, reasons and the way to the pictures.
class OptionCard extends StatelessWidget {
  const OptionCard({super.key, required this.title, required this.verdict, required this.why, this.figures, this.onShow, this.best = false});
  final String title;
  final Verdict verdict;
  final List<String> why;
  final Widget? figures;
  final VoidCallback? onShow;
  final bool best;
  @override
  Widget build(BuildContext context) {
    final (icon, word, color) = verdictLook(context, verdict);
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon, color: color), const SizedBox(width: 8), Expanded(child: Text(best ? '$word · best choice' : word, style: TextStyle(color: color, fontWeight: FontWeight.w600)))]),
      const SizedBox(height: 4), Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      if (figures != null) Padding(padding: const EdgeInsets.only(top: 10), child: figures!),
      for (final t in why) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t)),
      if (onShow != null) Padding(padding: const EdgeInsets.only(top: 12), child: FilledButton.icon(onPressed: onShow, icon: const Icon(Icons.view_in_ar), label: const Text('Show me how')))]));
  }
}

double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));
String _n(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

Widget _count(String label, int n, int most, ValueChanged<int> set) => Row(children: [Expanded(child: Text(label)),
      IconButton(tooltip: 'One less', onPressed: n < 2 ? null : () => set(n - 1), icon: const Icon(Icons.remove)), Text('$n', style: numStyle.copyWith(fontSize: 20)), IconButton(tooltip: 'One more', onPressed: n >= most ? null : () => set(n + 1), icon: const Icon(Icons.add))]);

Widget _field(TextEditingController c, String label, String unit, VoidCallback changed, {String? help}) => TextField(controller: c, onChanged: (_) => changed(), keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label, suffixText: unit, helperText: help, helperMaxLines: 3));

Widget _save(BuildContext context, AppState a, Gear g) => OutlinedButton.icon(onPressed: () async {
      final m = ScaffoldMessenger.of(context), l = decodeGear(a.setting('gear'));
      await a.set('gear', encodeGear([...l.where((x) => x.title(a.box) != g.title(a.box)), g]));
      m..hideCurrentSnackBar()..showSnackBar(const SnackBar(content: Text('Saved under Checked gear')));
    }, icon: const Icon(Icons.bookmark_add_outlined), label: const Text('Remember this'));

class PanelCheckPage extends StatefulWidget {
  const PanelCheckPage(this.a, {super.key, this.start});
  final AppState a;
  final Gear? start;
  @override
  State<PanelCheckPage> createState() => _PanelCheckPageState();
}

class _PanelCheckPageState extends State<PanelCheckPage> {
  late final p0 = widget.start?.panel;
  late final w = TextEditingController(text: p0 == null ? '' : _n(p0!.watts)), voc = TextEditingController(text: p0 == null ? '' : _n(p0!.voc)), isc = TextEditingController(text: p0?.iscLabel == null ? '' : _n(p0!.iscLabel!));
  late int n = widget.start?.count ?? 1;
  late final BoxSetup box = widget.a.box;
  late Charger c = box.charger;
  bool withOld = true;
  final _answer = GlobalKey();
  void _toAnswer() => WidgetsBinding.instance.addPostFrameCallback((_) { final c = _answer.currentContext; if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350)); });
  @override
  void dispose() { w.dispose(); voc.dispose(); isc.dispose(); super.dispose(); }
  void _changed() => setState(() {});

  PanelSpec? get spec {
    final x = _parse(w.text), v = _parse(voc.text), i = _parse(isc.text);
    if (x == null || v == null || x <= 0 || v <= 0) return null;
    return PanelSpec('${_n(x)} W panel, ${_n(v)} V', x, v, i != null && i > 0 ? i : null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, s = spec, bad = s?.problem, mine = box.charger, old = box.array.isNotEmpty;
    final l = s == null || bad != null ? const <PanelOption>[] : panelOptions(s, box: box, n: n, withOld: withOld, charger: c);
    final now = todayWith(box, c), ok = l.where((o) => o.verdict != Verdict.no).toList(), no = l.where((o) => o.verdict == Verdict.no).toList();
    final gain = ok.isNotEmpty && old && withOld && !worthIt(ok.first, box);
    Widget card(PanelOption o, {bool best = false}) => OptionCard(title: o.title, verdict: o.verdict, why: o.why, best: best,
        figures: o.verdict == Verdict.no ? null : Figures([('${o.inBattery(1).round()} W', 'full sun', p.sun), ('${o.inBattery(.2).round()} W', 'cloudy', p.sun), ('${o.voc.toStringAsFixed(0)} V', 'open voltage', null)]),
        onShow: o.verdict == Verdict.no ? null : () => _open(context, RigPage(widget.a, panelRig(o), o.title, done: widget.a.demo ? null : ('Panels: ${o.labelWatts.round()} W, charger ${c.name}', {'array': encodeArray(o.asBuilt), 'charger': jsonEncode(c.toJson())}))));
    return Scaffold(appBar: AppBar(title: const Text('New solar panel')), body: SafeArea(child: pageList([
      Panel(title: 'What does the label say?', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, children: [for (final x in [if (old) box.array.first.first.named('Same as mine, ${_n(box.array.first.first.watts)} W'), ...typicalPanels]) ActionChip(label: Text(x.name), onPressed: () { w.text = _n(x.watts); voc.text = _n(x.voc); isc.text = x.iscLabel == null ? '' : _n(x.iscLabel!); FocusScope.of(context).unfocus(); _changed(); _toAnswer(); })]),
        Padding(padding: const EdgeInsets.only(top: 4, bottom: 14), child: Text('Typical values to start with. The label of your panel always wins.', style: TextStyle(fontSize: 13, color: p.mute))),
        _field(w, 'Power (Pmax)', 'W', _changed), const SizedBox(height: 14),
        _field(voc, 'Open circuit voltage (Voc)', 'V', _changed, help: 'The most important number. No label? Put the panel in the sun and measure it with the multimeter.'), const SizedBox(height: 14),
        _field(isc, 'Short circuit current (Isc)', 'A', _changed, help: 'Leave it empty if you do not know it.'), const SizedBox(height: 8),
        _count('How many of them', n, 4, (x) => setState(() => n = x)),
        if (old) SwitchListTile(contentPadding: EdgeInsets.zero, title: Text('Use it with ${box.myPanels}'), value: withOld, onChanged: (v) => setState(() => withOld = v)),
        const SizedBox(height: 4), const Text('Solar charger'), const SizedBox(height: 4),
        Wrap(spacing: 8, children: [for (final x in [if (!chargers.any((k) => k.name == mine.name)) mine, ...chargers]) ChoiceChip(showCheckmark: false, label: Text(x.name == mine.name ? '${x.name} (mine)' : x.name), selected: c.name == x.name, onSelected: (_) => setState(() => c = x))])])),
      if (bad != null) Panel(color: p.warnBg, child: Text(bad))
      else if (s == null) const Panel(child: Text('Enter watts and volts, or tap a typical panel.'))
      else ...[
        Panel(key: _answer, color: ok.isEmpty ? p.warnBg : null, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ok.isEmpty ? 'Does not fit this charger' : gain ? 'It fits, but does not help' : ok.first.verdict == Verdict.care ? 'Yes, with care' : 'Yes, you can use it', style: numStyle.copyWith(fontSize: 30, height: 1.1, color: ok.isEmpty ? p.load : ok.first.verdict == Verdict.care ? p.sun : p.bat)), const SizedBox(height: 6),
          Text(ok.isEmpty ? 'Look at the reasons below, or try a bigger charger above.'
              : gain ? '${box.panels == 1 ? 'Your panel alone gives' : 'Your panels alone give'} as much or more. Keep the new one as a spare or for a second box.'
              : 'Best: ${ok.first.title.toLowerCase()}.${now == null ? '' : ' ${box.panels == 1 ? 'Your panel alone gives' : 'Your panels alone give'} ${now.inBattery(1).round()} W in full sun and ${now.inBattery(.2).round()} W on a cloudy day.'}'),
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 10), child: _save(context, widget.a, Gear.panel(s, count: n))))])),
        for (final (i, o) in ok.indexed) card(o, best: i == 0 && !gain),
        for (final o in no) card(o),
        Text('Watts are estimates with 15 % losses.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.mute))]])));
  }
}

class BatteryCheckPage extends StatefulWidget {
  const BatteryCheckPage(this.a, {super.key, this.start});
  final AppState a;
  final Gear? start;
  @override
  State<BatteryCheckPage> createState() => _BatteryCheckPageState();
}

class _BatteryCheckPageState extends State<BatteryCheckPage> {
  late BatteryKind? k = widget.start?.kind;
  late int n = widget.start?.count ?? 1;
  late final ah = TextEditingController(text: _n(widget.start?.ah ?? 100)), bms = TextEditingController(text: _n(widget.start?.bmsA ?? 100)), mine = TextEditingController(), other = TextEditingController();
  @override
  void dispose() { ah.dispose(); bms.dispose(); mine.dispose(); other.dispose(); super.dispose(); }
  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final p = context.pal, a = widget.a, box = a.box, k = this.k, size = k == BatteryKind.same ? box.ah : _parse(ah.text) ?? 0, amps = _parse(bms.text) ?? 0;
    final needsSize = k == BatteryKind.lfp || k == BatteryKind.lead;
    final l = k == null || (needsSize && (size <= 0 || amps <= 0)) ? const <BatteryOption>[] : batteryOptions(k, box: box, ah: size, bmsA: amps, count: k == BatteryKind.same ? n : 1);
    final live = a.battery?.volts, m = _parse(mine.text) ?? live, o2 = _parse(other.text), check = m != null && o2 != null ? voltageCheck(m, o2, f: box.f) : null;
    return Scaffold(appBar: AppBar(title: const Text('New battery')), body: SafeArea(child: pageList([
      Panel(title: 'What is it?', child: RadioGroup<BatteryKind>(groupValue: k, onChanged: (x) => setState(() => this.k = x), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final x in BatteryKind.values) RadioListTile<BatteryKind>(contentPadding: EdgeInsets.zero, value: x, title: Text(x.label(box)), subtitle: Text(x.help(box))),
        if (k == BatteryKind.same) _count('How many new ones', n, 4, (x) => setState(() => n = x)),
        if (needsSize) Padding(padding: const EdgeInsets.only(top: 8), child: _field(ah, 'Size', 'Ah', _changed)),
        if (k == BatteryKind.lfp) Padding(padding: const EdgeInsets.only(top: 14), child: _field(bms, 'Highest output current', 'A', _changed, help: 'On the label as BMS or max. discharge current.'))]))),
      if (k == null) const Panel(child: Text('Pick the type. Not sure? Read the label. Without a label, do not connect it.')),
      for (final (i, o) in l.indexed) OptionCard(title: o.use.title, verdict: o.verdict, why: o.why, best: i == 0 && o.verdict != Verdict.no,
          figures: o.usableWh <= 0 ? null : Figures([(energy(o.usableWh), o.use == BatteryUse.join ? 'together when full' : 'usable when full', p.bat), ('${(o.usableWh / 50).round()} h', 'with 50 W running', null)]),
          onShow: o.verdict == Verdict.no ? null : () => _open(context, RigPage(a, batteryRig(o, box), o.use.title, done: o.use == BatteryUse.join && !a.demo ? ('${o.count + box.batteries} equal batteries side by side', {'batteryCount': '${o.count + box.batteries}'}) : null))),
      if (k == BatteryKind.same && l.first.verdict != Verdict.no) Panel(title: 'Before you join them: volts', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _field(mine, 'My battery', 'V', _changed, help: live == null ? 'Measure it at the posts.' : 'Empty = the live value, ${live.toStringAsFixed(2)} V.'), const SizedBox(height: 14),
        _field(other, 'New battery', 'V', _changed, help: 'Measured with the multimeter, nothing connected.'),
        if (check != null) Padding(padding: const EdgeInsets.only(top: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(verdictLook(context, check.verdict).$1, color: verdictLook(context, check.verdict).$3), const SizedBox(width: 8), Expanded(child: Text(check.text))]))])),
      if (l.isNotEmpty) Align(alignment: Alignment.centerLeft, child: _save(context, a, Gear.battery(k!, ah: size, bmsA: amps, count: k == BatteryKind.same ? n : 1))),
    ])));
  }
}

/// The pictures: 3D or drawing on top, one step at a time below.
class RigPage extends StatefulWidget {
  const RigPage(this.a, this.rig, this.title, {super.key, this.done});
  final AppState a;
  final Rig rig;
  final String title;
  /// What changes in the settings once it is really built.
  final (String, Map<String, String>)? done;
  @override
  State<RigPage> createState() => _RigPageState();
}

class _RigPageState extends State<RigPage> {
  int step = 0; // 0 = the finished picture
  bool flat = false;
  Rig get rig => widget.rig;

  Future<void> _built() async {
    final (text, values) = widget.done!;
    final m = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(scrollable: true, title: const Text('Is it really connected?'), content: Text('SolarOne will then count with: $text. You can change it back in Settings.'),
        actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Not yet')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Yes, it is built'))]));
    if (yes != true) return;
    for (final e in values.entries) { await widget.a.set(e.key, e.value); }
    m.showSnackBar(SnackBar(content: Text('Saved: $text')));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, last = rig.steps.length, s = step == 0 ? null : rig.steps[step - 1];
    Widget list(String title, List<String> l, IconData icon, Color col) => Padding(padding: const EdgeInsets.only(top: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      for (final t in l) Padding(padding: const EdgeInsets.only(top: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 19, color: col), const SizedBox(width: 8), Expanded(child: Text(t))]))]));
    return Scaffold(
        appBar: AppBar(title: const Text('How to connect it'), actions: [IconButton(tooltip: flat ? 'Show in 3D' : 'Show as drawing', icon: Icon(flat ? Icons.view_in_ar : Icons.schema_outlined), onPressed: () => setState(() => flat = !flat))]),
        body: SafeArea(child: Column(children: [
          Container(width: double.infinity, color: p.warnBg, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Text(rig.note ?? 'A plan, not your box as it is now. Orange = new.', style: const TextStyle(fontSize: 13))),
          Expanded(flex: 11, child: IndexedStack(index: flat ? 1 : 0, sizing: StackFit.expand, children: [Rig3D(rig, step), Padding(padding: const EdgeInsets.all(8), child: RigDrawing(rig, step))])),
          Expanded(flex: 9, child: Container(width: double.infinity, color: context.cs.surfaceContainerLow, child: Column(children: [
            Expanded(child: ListView(key: ValueKey(step), padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), children: [
              Text(s == null ? widget.title : 'Step $step of $last', style: s == null ? const TextStyle(fontSize: 18, fontWeight: FontWeight.w600) : TextStyle(color: p.mute)),
              if (s != null) ...[const SizedBox(height: 2), Text(s.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)), const SizedBox(height: 6), Text(s.text, style: const TextStyle(fontSize: 16)),
                if (step == last && widget.done != null) Padding(padding: const EdgeInsets.only(top: 12), child: Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: _built, child: const Text('I have built it like this'))))]
              else ...[const SizedBox(height: 4), Text('This is the finished picture. Get the parts, then go step by step.', style: TextStyle(color: p.mute)),
                if (rig.need.isNotEmpty) list('You need', rig.need, Icons.shopping_basket_outlined, p.sun), if (rig.have.isNotEmpty) list('You already have', rig.have, Icons.check, p.bat)]])),
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: Row(children: [
              if (step > 0) ...[Expanded(flex: 2, child: OutlinedButton(onPressed: () => setState(() => step--), child: const Text('Back', maxLines: 1))), const SizedBox(width: 12)],
              Expanded(flex: 3, child: FilledButton(onPressed: () { if (step == last) { Navigator.pop(context); } else { setState(() => step++); } }, child: Text(step == 0 ? 'Start' : step == last ? 'Done' : 'Next step')))]))])))])));
  }
}
