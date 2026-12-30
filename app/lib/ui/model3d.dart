import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../data/app_state.dart';
import '../data/compat.dart' show nowRig;
import '../data/rig.dart';
import 'rig_drawing.dart';
import 'theme.dart';

/// A page from the app's own assets (three.js). It never loads anything from the internet.
class ModelView extends StatefulWidget {
  const ModelView(this.asset, {super.key, required this.script, this.onReady});
  final String asset;
  /// Runs after loading and again whenever it changes.
  final String script;
  final String? onReady;
  @override
  State<ModelView> createState() => _ModelViewState();
}

class _ModelViewState extends State<ModelView> {
  WebViewController? c;
  bool ready = false, failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (c != null || WebViewPlatform.instance == null) return; // no web view in tests
    c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(context.cs.surface)
      ..setNavigationDelegate(NavigationDelegate(
          onNavigationRequest: (r) => r.url.startsWith('file:///android_asset/') ? NavigationDecision.navigate : NavigationDecision.prevent,
          onPageFinished: (_) { ready = true; if (widget.onReady != null) run(widget.onReady!); run(widget.script); if (mounted) setState(() {}); },
          onWebResourceError: (e) { if ((e.isForMainFrame ?? false) && mounted) setState(() => failed = true); }))
      ..loadFlutterAsset(widget.asset);
  }

  void run(String js) => c?.runJavaScript(js).catchError((Object e) { debugPrint('model: $e'); if (mounted) setState(() => failed = true); });

  @override
  void didUpdateWidget(ModelView old) { super.didUpdateWidget(old); if (ready && old.script != widget.script) run(widget.script); }

  @override
  Widget build(BuildContext context) => c == null || failed
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(failed ? 'The 3D view does not work on this phone. The drawing shows the same.' : '3D view', textAlign: TextAlign.center, style: TextStyle(color: context.pal.mute))))
      : Stack(children: [WebViewWidget(controller: c!), if (!ready) const Center(child: CircularProgressIndicator())]);
}

class Rig3D extends StatelessWidget {
  const Rig3D(this.rig, this.step, {super.key});
  final Rig rig;
  final int step;
  @override
  Widget build(BuildContext context) => ModelView('assets/model/connect/index.html',
      onReady: 'setRig(${jsonEncode(rig.toJson())}, ${Theme.of(context).brightness == Brightness.dark})', script: 'setStep($step)');
}

/// The present system: from the answers in the setup, or the builder's own detailed model.
class BoxModelPage extends StatefulWidget {
  const BoxModelPage(this.a, {super.key});
  final AppState a;
  @override
  State<BoxModelPage> createState() => _BoxModelPageState();
}

class _BoxModelPageState extends State<BoxModelPage> {
  bool flat = false;
  late final rig = nowRig(widget.a.box);
  @override
  Widget build(BuildContext context) => widget.a.ownModel && !widget.a.demo ? _own(context, widget.a) : Scaffold(
      appBar: AppBar(title: const Text('My box in 3D'), actions: [IconButton(tooltip: flat ? 'Show in 3D' : 'Show as drawing', icon: Icon(flat ? Icons.view_in_ar : Icons.schema_outlined), onPressed: () => setState(() => flat = !flat))]),
      body: SafeArea(child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Drawn from your answers, not from your real cables. The dots only show the direction.', style: TextStyle(color: context.pal.mute))),
        Expanded(child: IndexedStack(index: flat ? 1 : 0, sizing: StackFit.expand, children: [Rig3D(rig, 0), Padding(padding: const EdgeInsets.all(8), child: RigDrawing(rig, 0))]))])));

  Widget _own(BuildContext context, AppState a) => Scaffold(
      appBar: AppBar(title: const Text('My box in 3D')),
      body: SafeArea(child: ListenableBuilder(listenable: a, builder: (context, _) {
        final pv = a.pvW, out = a.victron?.outWatts;
        return Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(pv == null ? 'No signal from the box. The picture shows how it is wired.' : pv < 1 ? 'No sun power right now.' : 'The dots show the measured sun power: ${pv.round()} W${a.demo ? ' (demo)' : ''}.', style: TextStyle(color: context.pal.mute))),
          Expanded(child: ModelView('assets/private/model.html',
              onReady: "document.documentElement.dataset.theme='${Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light'}'",
              script: 'solarBoxLive(${pv == null || pv < 1 ? 'null' : jsonEncode({'pv': pv.round(), 'chg': (out ?? pv).round()})})'))]);
      })));
}
