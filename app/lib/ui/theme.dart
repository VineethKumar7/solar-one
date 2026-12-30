import 'package:flutter/material.dart';

class Pal extends ThemeExtension<Pal> {
  const Pal({required this.sun, required this.bat, required this.load, required this.line, required this.mute, required this.warnBg});
  final Color sun, bat, load, line, mute, warnBg;
  static const light = Pal(sun: Color(0xFFB87400), bat: Color(0xFF0F7A61), load: Color(0xFFB9472F), line: Color(0xFFDCE3DF), mute: Color(0xFF586864), warnBg: Color(0xFFFBE9DF));
  static const dark = Pal(sun: Color(0xFFF6B73C), bat: Color(0xFF35C6A1), load: Color(0xFFF0846C), line: Color(0xFF2A3937), mute: Color(0xFF9DB0AB), warnBg: Color(0xFF3A231C));
  @override Pal copyWith() => this;
  @override Pal lerp(Pal? o, double t) => t < .5 ? this : o ?? this;
}

extension PalX on BuildContext {
  Pal get pal => Theme.of(this).extension<Pal>()!;
  ColorScheme get cs => Theme.of(this).colorScheme;
}

ThemeData solarTheme(Brightness b) {
  final dark = b == Brightness.dark, p = dark ? Pal.dark : Pal.light;
  final surface = dark ? const Color(0xFF0E1716) : const Color(0xFFF3F6F3), card = dark ? const Color(0xFF172322) : Colors.white, ink = dark ? const Color(0xFFEAF1EE) : const Color(0xFF14211F);
  final cs = ColorScheme.fromSeed(seedColor: const Color(0xFF0F7A61), brightness: b)
      .copyWith(primary: p.bat, surface: surface, onSurface: ink, surfaceContainerLow: card, surfaceContainer: card);
  return ThemeData(useMaterial3: true, brightness: b, colorScheme: cs, fontFamily: 'Plex', scaffoldBackgroundColor: surface, extensions: [p],
      appBarTheme: AppBarTheme(backgroundColor: surface, surfaceTintColor: Colors.transparent, titleTextStyle: TextStyle(fontFamily: 'PlexCond', fontWeight: FontWeight.w700, fontSize: 24, color: ink)),
      navigationBarTheme: NavigationBarThemeData(backgroundColor: card, surfaceTintColor: Colors.transparent, indicatorColor: p.bat.withValues(alpha: .2), height: 68),
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true));
}

const numStyle = TextStyle(fontFamily: 'PlexCond', fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]);

String watts(double? w) => w == null ? '–' : '${w.round()} W';
String energy(double wh) => wh.abs() >= 1000 ? '${(wh / 1000).toStringAsFixed(2)} kWh' : '${wh.round()} Wh';

class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.trailing, required this.child, this.color});
  final String? title;
  final Widget? trailing;
  final Widget child;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
      width: double.infinity, margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: color ?? context.cs.surfaceContainerLow, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [
          Expanded(child: Text(title!, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))), if (trailing != null) Flexible(child: Align(alignment: Alignment.centerRight, child: trailing))])),
        child]));
}

/// Label left, value right, with an optional explanation below.
class Line extends StatelessWidget {
  const Line(this.label, this.value, {super.key, this.help, this.color});
  final String label, value;
  final String? help;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label, style: TextStyle(color: context.pal.mute))), const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.right, style: numStyle.copyWith(fontSize: 17, color: color)))]),
        if (help != null) Padding(padding: const EdgeInsets.only(top: 2, right: 40), child: Text(help!, style: TextStyle(fontSize: 13, color: context.pal.mute)))]));
}

class Figures extends StatelessWidget {
  const Figures(this.items, {super.key});
  final List<(String, String, Color?)> items;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (v, l, c) in items) Expanded(child: Padding(padding: const EdgeInsets.only(right: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: numStyle.copyWith(fontSize: 25, color: c))),
          Text(l, style: TextStyle(fontSize: 13, color: context.pal.mute))])))]);
}
