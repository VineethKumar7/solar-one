import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/app_state.dart';
import '../protocol/victron.dart';
import 'system.dart';
import 'theme.dart';

void openSetup(BuildContext c, AppState a) => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => SetupPage(a)));

class SetupPage extends StatefulWidget {
  const SetupPage(this.a, {super.key});
  final AppState a;
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  AppState get a => widget.a;
  final key = TextEditingController();
  String? keyError;
  @override
  void initState() { super.initState(); if (a.demo) a.setDemo(false); a.startLink().then((_) => a.link.openSetup(true)); }
  @override
  void dispose() { a.link.openSetup(false); key.dispose(); super.dispose(); }

  Future<void> saveKey() async {
    if (parseVictronKey(key.text) == null) { setState(() => keyError = 'A key has 32 characters: 0-9 and a-f.'); return; }
    await a.set('victronKey', key.text); key.clear();
    if (mounted) setState(() => keyError = null);
  }

  Widget pick(bool victron) {
    if (victron && a.hasSystem && !a.box.charger.victron) return const Text('Only Victron chargers can be read. Yours is another brand, so there is nothing to do here.');
    final chosen = victron ? a.victronId : a.batteryId, name = victron ? a.victronName : a.batteryName;
    if (chosen != null) return ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.check_circle, color: context.pal.bat), title: Text(name ?? chosen), subtitle: Text(chosen),
        trailing: TextButton(onPressed: () async { await a.set(victron ? 'victronId' : 'batteryId', null); if (victron) await a.set('victronKey', null); await a.link.openSetup(true); }, child: const Text('Change')));
    final l = a.link.found.values.where((d) => d.isVictron == victron).toList()..sort((x, y) => y.rssi - x.rssi);
    if (l.isEmpty) return Row(children: [const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), const SizedBox(width: 12), Expanded(child: Text(a.link.adapterOn ? 'Looking… stand next to the box.' : 'Turn on Bluetooth first.'))]);
    return Column(children: [for (final d in l) ListTile(contentPadding: EdgeInsets.zero, title: Text(d.name), subtitle: Text('${d.id} · ${d.rssi > -65 ? 'very close' : d.rssi > -80 ? 'near' : 'far away'}'),
        trailing: FilledButton(onPressed: () async { await a.set(victron ? 'victronName' : 'batteryName', d.name); await a.set(victron ? 'victronId' : 'batteryId', d.id); await a.startLink(); }, child: const Text('Use')))]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Set up')), body: ListenableBuilder(listenable: a, builder: (context, _) => ListView(padding: const EdgeInsets.all(16), children: [
        Panel(title: '1. Solar charger', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          pick(true),
          if (a.victronId != null) ...[const Divider(height: 24),
            if (a.hasKey) Row(children: [Expanded(child: Text(a.victron != null ? 'Receiving: ${a.victron!.stateName}, ${watts(a.pvW)}' : a.link.victronIssue == VictronParseIssue.wrongKey ? 'This key does not fit the charger.' : 'Key saved. Waiting for the first signal…')), TextButton(onPressed: () => a.set('victronKey', null), child: const Text('New key'))])
            else ...[
              const Text('The charger encrypts what it sends. Get its key once:'), const SizedBox(height: 6),
              const Text('1. Open VictronConnect and tap your charger\n2. Tap the gear, then ⋮, then Product info\n3. Turn on Instant readout via Bluetooth\n4. Tap Show at the encryption data and copy the key\n5. Paste it here'), const SizedBox(height: 12),
              TextField(controller: key, autocorrect: false, decoration: InputDecoration(labelText: 'Encryption key', errorText: keyError, suffixIcon: IconButton(tooltip: 'Paste', icon: const Icon(Icons.content_paste), onPressed: () async { final c = await Clipboard.getData('text/plain'); if (c?.text != null) { key.text = c!.text!.trim(); await saveKey(); } }))), const SizedBox(height: 10),
              FilledButton(onPressed: saveKey, child: const Text('Save key'))]]])),
        Panel(title: '2. Battery', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          pick(false),
          if (a.batteryId != null) Text(a.battery != null ? 'Connected: ${a.battery!.soc} %, ${a.battery!.volts.toStringAsFixed(2)} V' : a.link.batteryIssue ?? 'Connecting…')
          else Padding(padding: const EdgeInsets.only(top: 8), child: Text('Works with ECO-WORTHY batteries and others with a JBD (Xiaoxiang) Bluetooth module. Close the maker\'s app first: the battery talks to only one app at a time. No such battery? Leave this out.', style: TextStyle(color: context.pal.mute)))])),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))])));
}

class SettingsPage extends StatelessWidget {
  const SettingsPage(this.a, {super.key});
  final AppState a;
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Settings')), body: ListenableBuilder(listenable: a, builder: (context, _) {
        Widget num(String label, String k, double? v0, String unit, {double min = 0, double max = 100000}) { final v = v0 ?? 0; return ListTile(contentPadding: EdgeInsets.zero, title: Text(label),
            trailing: Text(v0 == null ? 'Not set' : '${v == v.roundToDouble() ? v.round() : v} $unit', style: numStyle.copyWith(fontSize: 17)), onTap: () async {
              final c = TextEditingController(text: v0 == null ? '' : '${v == v.roundToDouble() ? v.round() : v}');
              final r = await showDialog<String>(context: context, builder: (d) => AlertDialog(title: Text(label), content: TextField(controller: c, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: InputDecoration(suffixText: unit)),
                  actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save'))]));
              final x = double.tryParse((r ?? '').replaceAll(',', '.'));
              if (x != null && x >= min && x <= max) { await a.set(k, '$x'); if (a.forecastOn && const ['lat', 'lon', 'tilt', 'azimuth'].contains(k)) await a.loadForecast(); }
            }); }
        return ListView(padding: const EdgeInsets.all(16), children: [
          Panel(title: 'Devices', trailing: TextButton(onPressed: () => openSetup(context, a), child: const Text('Set up')), child: Column(children: [
            Line('Solar charger', a.victronName ?? 'Not set up'), Line('Battery', a.batteryName ?? 'Not set up')])),
          Panel(child: Column(children: [
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Keep recording in the background'), subtitle: const Text('Needed for a complete history and for alerts. Shows a small notification.'), value: a.background, onChanged: (v) => a.set('background', v ? '1' : '0')),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Solar forecast'), subtitle: const Text('Asks open-meteo.com. Everything else works without internet.'), value: a.forecastOn, onChanged: (v) => a.set('forecast', v ? '1' : '0')),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Demo box'), subtitle: const Text('Try the app with made-up values. Nothing is recorded.'), value: a.demo, onChanged: a.setDemo)])),
          Panel(title: 'My system', trailing: a.demo ? null : TextButton(onPressed: () => openSystem(context, a), child: Text(a.hasSystem ? 'Change' : 'Describe')), child: Column(children: [
            if (!a.hasSystem) const Text('Not described yet. SolarOne needs it for the checks and the forecast.')
            else ...[Line('Panels', a.box.arrayText), Line('Solar charger', a.box.charger.name), Line('Battery', '${a.box.batteries > 1 ? '${a.box.batteries} × ' : ''}${a.box.volts} V, ${a.box.ah.round()} Ah'),
              Line('Main fuse', a.box.mainFuse > 0 ? '${a.box.mainFuse.round()} A' : 'Missing', color: a.box.mainFuse > 0 ? null : context.pal.load), Line('Inverter', a.box.inverterW > 0 ? '${a.box.inverterW.round()} W' : 'None')],
            num('Keep in reserve', 'reserve', a.reserve.toDouble(), '%', max: 90), num('Electricity price', 'price', a.price, '€/kWh')])),
          if (a.forecastOn) Panel(title: 'Panel position', child: Column(children: [
            num('Tilt (90 = upright)', 'tilt', a.tilt, '°', max: 90), num('Direction (0 south, 90 west, -90 east)', 'azimuth', a.azimuth, '°', min: -180, max: 180), num('Latitude', 'lat', a.lat, '°', min: -90, max: 90), num('Longitude', 'lon', a.lon, '°', min: -180, max: 180)])),
          Text('SolarOne only reads from your devices. Your data stays on this phone.', textAlign: TextAlign.center, style: TextStyle(color: context.pal.mute))]);
      }));
}
