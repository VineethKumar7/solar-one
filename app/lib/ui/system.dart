import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/compat.dart';
import 'connect.dart' show verdictLook;
import 'pages.dart' show pageList;
import 'setup.dart' show openSetup;
import 'theme.dart';

void openSystem(BuildContext c, AppState a) => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => SystemPage(a)));

/// First start: nothing is assumed about the user's system.
class WelcomePage extends StatelessWidget {
  const WelcomePage(this.a, {super.key});
  final AppState a;
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('SolarOne')), body: SafeArea(child: pageList([
        Panel(title: 'What does your solar system look like?', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Four short questions: battery, charger, panels, fuse. SolarOne uses the answers to calculate and to tell you what is safe to connect.'), const SizedBox(height: 8),
          Text('Have the labels ready. Your answers stay on this phone.', style: TextStyle(color: context.pal.mute)), const SizedBox(height: 16),
          FilledButton(onPressed: () => openSystem(context, a), child: const Text('Describe my system')), const SizedBox(height: 8),
          OutlinedButton(onPressed: () => a.setDemo(true), child: const Text('Try the demo')),
          TextButton(onPressed: () => a.set('later', '1'), child: const Text('Later'))]))])));
}

double? _p(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));
String _n(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

class SystemPage extends StatefulWidget {
  const SystemPage(this.a, {super.key});
  final AppState a;
  @override
  State<SystemPage> createState() => _SystemPageState();
}

class _SystemPageState extends State<SystemPage> {
  late final AppState a = widget.a;
  late final bool known = a.hasSystem;
  late final BoxSetup old = a.box;
  int step = 0;
  String? error;
  late int? volts = known ? old.volts : null;
  late Chem? chem = known ? old.chem : null;
  late int batteries = old.batteries;
  late Charger? charger = known && old.charger.victron ? old.charger : null;
  late bool other = known && !old.charger.victron, pwm = old.charger.pwm;
  late List<List<PanelSpec>> array = [...old.array];
  int inRow = 1;
  late bool? fuse = known ? old.mainFuse > 0 : null, inverter = known ? old.inverterW > 0 : null;
  TextEditingController _c(double v) => TextEditingController(text: v > 0 ? _n(v) : '');
  late final name = TextEditingController(text: old.batteryName), ah = _c(known ? old.ah : 0), cv = _c(other ? old.charger.maxVolts : 0), ca = _c(other ? old.charger.maxAmps : 0),
      ci = _c(other && old.charger.maxIsc != old.charger.maxAmps ? old.charger.maxIsc : 0), pw = TextEditingController(), pv = TextEditingController(), pi = TextEditingController(), fa = _c(old.mainFuse), iw = _c(old.inverterW);
  @override
  void dispose() { for (final c in [name, ah, cv, ca, ci, pw, pv, pi, fa, iw]) { c.dispose(); } super.dispose(); }

  Charger? get _charger {
    if (!other) return charger;
    final v = _p(cv), x = _p(ca), i = _p(ci);
    return v == null || x == null || v <= 0 || x <= 0 ? null : Charger.other(volts: v, amps: x, isc: i != null && i > 0 ? i : null, pwm: pwm);
  }
  BoxSetup get box => BoxSetup(volts: volts!, chem: chem!, charger: _charger!, array: array, batteryName: name.text.trim(), ah: _p(ah)!, batteries: batteries, mainFuse: fuse! ? _p(fa)! : 0, inverterW: inverter! ? _p(iw)! : 0,
      solarPlug: old.solarPlug, fuseLabel: old.fuseLabel, haveSolar: old.haveSolar, haveBattery: old.haveBattery);

  /// Takes the panel in the fields into the list. False = something is missing.
  bool _addPanel() {
    final w = _p(pw), v = _p(pv), i = _p(pi);
    if (w == null || v == null) { setState(() => error = 'A panel needs watts and open circuit volts.'); return false; }
    final s = PanelSpec('${_n(w)} W panel, ${_n(v)} V', w, v, i != null && i > 0 ? i : null, true);
    if (s.problem != null) { setState(() => error = s.problem); return false; }
    setState(() { array = [...array, [for (var k = 0; k < inRow; k++) s]]; inRow = 1; error = null; pw.clear(); pv.clear(); pi.clear(); });
    return true;
  }

  String? _missing() {
    bool bad(TextEditingController c) => (_p(c) ?? 0) <= 0;
    return switch (step) {
      0 => volts == null ? 'Pick the volts of your battery.' : chem == null ? 'Pick the battery type.' : bad(ah) ? 'Enter the size in Ah.' : null,
      1 => _charger == null ? other ? 'Enter volts and amps of the charger.' : 'Pick your charger.' : null,
      3 => fuse == null ? 'Answer the fuse question.' : fuse! && bad(fa) ? 'Enter the amps of the fuse.' : inverter == null ? 'Answer the inverter question.' : inverter! && bad(iw) ? 'Enter the watts of the inverter.' : null,
      _ => null,
    };
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (step == 2 && [pw, pv, pi].any((c) => c.text.trim().isNotEmpty) && !_addPanel()) return;
    final e = _missing();
    setState(() { error = e; if (e == null) step++; });
  }

  Future<void> _save() async {
    final nav = Navigator.of(context), victron = box.charger.victron;
    await a.saveBox(box);
    if (!mounted) return;
    if (!known && !a.configured && victron) { nav.pop(); openSetup(nav.context, a); } else { nav.pop(); }
  }

  Widget _f(TextEditingController c, String label, String unit, {String? help}) => Padding(padding: const EdgeInsets.only(top: 14), child: TextField(controller: c, onChanged: (_) => setState(() {}), keyboardType: unit.isEmpty ? TextInputType.text : const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, suffixText: unit.isEmpty ? null : unit, helperText: help, helperMaxLines: 4)));
  Widget _chips<T>(List<(T, String)> l, T? now, ValueChanged<T> set) => Wrap(spacing: 8, children: [for (final (v, t) in l) ChoiceChip(showCheckmark: false, label: Text(t), selected: v == now, onSelected: (_) => setState(() { set(v); error = null; }))]);
  Widget _q(String t, [String? help]) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: const TextStyle(fontWeight: FontWeight.w600)), if (help != null) Text(help, style: TextStyle(fontSize: 13, color: context.pal.mute))]));
  Widget _count(String label, int n, int most, ValueChanged<int> set) => Row(children: [Expanded(child: Text(label)),
        IconButton(tooltip: 'One less', onPressed: n < 2 ? null : () => setState(() => set(n - 1)), icon: const Icon(Icons.remove)), Text('$n', style: numStyle.copyWith(fontSize: 20)), IconButton(tooltip: 'One more', onPressed: n >= most ? null : () => setState(() => set(n + 1)), icon: const Icon(Icons.add))]);

  List<Widget> _battery() => [
        _q('Volts', 'On the label. 12.8 V counts as 12 V, 25.6 V as 24 V.'), _chips([(12, '12 V'), (24, '24 V')], volts, (v) => volts = v),
        _q('Type'), _chips([(Chem.lfp, 'LiFePO4'), (Chem.lead, 'Lead, AGM, gel')], chem, (v) => chem = v),
        Text('36 V, 48 V and other lithium types are not supported.', style: TextStyle(fontSize: 13, color: context.pal.mute)),
        _f(ah, 'Size of one battery', 'Ah'), const SizedBox(height: 6), _count('Equal batteries side by side', batteries, 4, (n) => batteries = n),
        _f(name, 'Brand (optional)', '', help: 'Only used as a name.')];

  List<Widget> _chargerQ() => [
        _q('Victron SmartSolar', 'The two numbers are printed on the front.'),
        Wrap(spacing: 8, children: [for (final c in chargers) ChoiceChip(showCheckmark: false, label: Text(c.name), selected: !other && charger?.name == c.name, onSelected: (_) => setState(() { charger = c; other = false; error = null; })),
          ChoiceChip(showCheckmark: false, label: const Text('Another charger'), selected: other, onSelected: (_) => setState(() { other = true; error = null; }))]),
        if (other) ...[
          _q('Kind'), _chips([(false, 'MPPT'), (true, 'PWM')], pwm, (v) => pwm = v),
          _f(cv, 'Highest panel volts', 'V', help: 'In the manual as max. PV or solar input voltage.'), _f(ca, 'Highest charge current', 'A'),
          _f(ci, 'Highest panel short circuit current', 'A', help: 'Leave it empty if the manual does not say.'),
          Padding(padding: const EdgeInsets.only(top: 10), child: Text('SolarOne can only read Victron chargers live. The checks, plans and pictures work with any charger.', style: TextStyle(color: context.pal.mute)))]];

  List<Widget> _panels() => [
        if (array.isEmpty) const Text('No panel yet? Just go on.'),
        for (final (i, s) in array.indexed) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.solar_power_outlined, color: context.pal.sun), title: Text(s.length == 1 ? '${_n(s.first.watts)} W' : '${s.map((p) => _n(p.watts)).join(' + ')} W in a row'),
            subtitle: Text('${i > 0 ? 'Side by side with the one above, ' : ''}${_n(s.fold(0.0, (x, p) => x + p.voc))} V open'), trailing: IconButton(tooltip: 'Remove', icon: const Icon(Icons.close), onPressed: () => setState(() => array = [...array]..removeAt(i)))),
        _q(array.isEmpty ? 'Your panel' : 'One more, side by side', 'Typical values to start with. The label on the back always wins.'),
        Wrap(spacing: 8, children: [for (final x in typicalPanels) ActionChip(label: Text(x.name), onPressed: () { pw.text = _n(x.watts); pv.text = _n(x.voc); pi.text = _n(x.iscLabel!); FocusScope.of(context).unfocus(); setState(() => error = null); })]),
        _f(pw, 'Power (Pmax)', 'W'), _f(pv, 'Open circuit voltage (Voc)', 'V'), _f(pi, 'Short circuit current (Isc)', 'A', help: 'Leave it empty if you do not know it.'), const SizedBox(height: 6),
        _count('Same panels in a row (+ to −)', inRow, 6, (n) => inRow = n),
        Text('In a row: the + of one goes into the − of the next. Side by side: all + together, all − together.', style: TextStyle(fontSize: 13, color: context.pal.mute)), const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: _addPanel, icon: const Icon(Icons.add), label: const Text('Add to my panels'))];

  List<Widget> _safety() => [
        _q('Is there a main fuse at the + of the battery?', 'It sits right at the battery, before everything else.'), _chips([(true, 'Yes'), (false, 'No or not sure')], fuse, (v) => fuse = v),
        if (fuse == true) _f(fa, 'Main fuse', 'A', help: 'The number printed on the fuse.'),
        if (fuse == false) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Please add one. Without it a short circuit can start a fire.', style: TextStyle(color: context.pal.load, fontWeight: FontWeight.w600))),
        _q('Do you have an inverter for 230 V or 120 V?'), _chips([(true, 'Yes'), (false, 'No')], inverter, (v) => inverter = v),
        if (inverter == true) _f(iw, 'Inverter, continuous power', 'W', help: 'Or less, if your fuse or cable allows less.')];

  List<Widget> _summary() {
    final b = box, t = todayWith(b);
    return [
      Line('Battery', '${b.batteries > 1 ? '${b.batteries} × ' : ''}${b.volts} V, ${_n(b.ah)} Ah ${b.chemName}'), Line('Charger', b.charger.fullName), Line('Panels', b.arrayText),
      Line('Main fuse', b.mainFuse > 0 ? '${_n(b.mainFuse)} A' : 'Missing', color: b.mainFuse > 0 ? null : context.pal.load), Line('Inverter', b.inverterW > 0 ? '${_n(b.inverterW)} W' : 'None'),
      if (t != null) Padding(padding: const EdgeInsets.only(top: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(verdictLook(context, t.verdict).$1, color: verdictLook(context, t.verdict).$3), const SizedBox(width: 8), Expanded(child: Text(switch (t.verdict) { Verdict.yes => 'Panels and charger fit together', Verdict.care => 'Panels and charger: take care', Verdict.no => 'Unplug the panel: it does not fit this charger' }, style: const TextStyle(fontWeight: FontWeight.w600)))]),
        for (final w in t.why) Padding(padding: const EdgeInsets.only(top: 6), child: Text(w))])),
      const SizedBox(height: 10), Text('Please compare it with the labels once more. A wrong number here means a wrong answer later.', style: TextStyle(color: context.pal.mute))];
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Battery', 'Solar charger', 'Solar panels', 'Fuse and inverter', 'Is this right?'];
    return PopScope(canPop: step == 0, onPopInvokedWithResult: (did, _) { if (!did) setState(() { step--; error = null; }); }, child: Scaffold(
        appBar: AppBar(title: const Text('My system')),
        body: SafeArea(child: Column(children: [
          LinearProgressIndicator(value: (step + 1) / titles.length),
          Expanded(child: ListView(key: ValueKey(step), padding: const EdgeInsets.all(16), children: [Panel(title: titles[step], child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: switch (step) { 0 => _battery(), 1 => _chargerQ(), 2 => _panels(), 3 => _safety(), _ => _summary() }))])),
          if (error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Text(error!, style: TextStyle(color: context.pal.load, fontWeight: FontWeight.w600))),
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: Row(children: [
            if (step > 0) ...[Expanded(flex: 2, child: OutlinedButton(onPressed: () => setState(() { step--; error = null; }), child: const Text('Back', maxLines: 1))), const SizedBox(width: 12)],
            Expanded(flex: 3, child: FilledButton(onPressed: step == 4 ? _save : _next, child: Text(step == 4 ? 'Save' : 'Next')))]))]))));
  }
}
