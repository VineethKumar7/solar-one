import 'package:flutter/material.dart';
import 'ble/link.dart';
import 'data/app_state.dart';
import 'data/store.dart';
import 'ui/connect.dart';
import 'ui/pages.dart';
import 'ui/plan.dart';
import 'ui/setup.dart';
import 'ui/system.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final a = AppState(await Store.open(), BleLink());
  await a.init();
  runApp(SolarOneApp(a));
}

class SolarOneApp extends StatelessWidget {
  const SolarOneApp(this.a, {super.key, this.mode = ThemeMode.system});
  final AppState a;
  final ThemeMode mode;
  @override
  Widget build(BuildContext context) => MaterialApp(title: 'SolarOne', debugShowCheckedModeBanner: false, theme: solarTheme(Brightness.light), darkTheme: solarTheme(Brightness.dark), themeMode: mode, home: Shell(a));
}

class Shell extends StatefulWidget {
  const Shell(this.a, {super.key});
  final AppState a;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    return ListenableBuilder(listenable: a, builder: (context, _) => a.askSystem ? WelcomePage(a) : Scaffold(
        appBar: AppBar(title: const Text('SolarOne'), actions: [
          if (a.demo) Padding(padding: const EdgeInsets.only(right: 4), child: ActionChip(label: const Text('Demo · stop'), onPressed: () => a.setDemo(false)))
          else if (!a.configured && !a.hasSystem) TextButton(onPressed: () => a.setDemo(true), child: const Text('Try demo')),
          IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SettingsPage(a))))]),
        body: SafeArea(child: switch (tab) { 0 => NowPage(a), 1 => SolarPage(a), 2 => BatteryPage(a), 3 => HistoryPage(a), 4 => PlanPage(a), _ => ConnectPage(a) }),
        bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i), destinations: const [
          NavigationDestination(icon: Icon(Icons.bolt_outlined), selectedIcon: Icon(Icons.bolt), label: 'Now'),
          NavigationDestination(icon: Icon(Icons.wb_sunny_outlined), selectedIcon: Icon(Icons.wb_sunny), label: 'Solar'),
          NavigationDestination(icon: Icon(Icons.battery_5_bar_outlined), selectedIcon: Icon(Icons.battery_5_bar), label: 'Battery'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'History'),
          NavigationDestination(icon: Icon(Icons.checklist_outlined), selectedIcon: Icon(Icons.checklist), label: 'Plan'),
          NavigationDestination(icon: Icon(Icons.cable_outlined), selectedIcon: Icon(Icons.cable), label: 'Connect')])));
  }
}
