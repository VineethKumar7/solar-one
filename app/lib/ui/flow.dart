import 'dart:math';
import 'package:flutter/material.dart';
import 'theme.dart';

/// The hero: sun on top, your devices below, the battery in the middle as a ring. Dots run along the wires,
/// faster with more power, in the direction the energy really goes.
class EnergyFlow extends StatefulWidget {
  const EnergyFlow({super.key, this.pv, this.bat, this.load, this.soc, required this.center, required this.pvNote, required this.loadNote});
  final double? pv, bat, load;
  final int? soc;
  final String center, pvNote, loadNote;
  @override
  State<EnergyFlow> createState() => _EnergyFlowState();
}

class _EnergyFlowState extends State<EnergyFlow> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1000));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.of(context).disableAnimations ? _c.stop() : _c.repeat();
  }
  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final p = context.pal, w = widget;
    Widget side(IconData i, Color c, double? v, String name, String note) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, color: c, size: 26), const SizedBox(width: 10),
          Text(watts(v), style: numStyle.copyWith(fontSize: 32, color: c)), const SizedBox(width: 10),
          Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w600)), Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.mute))]))]);
    return Column(children: [
      side(Icons.wb_sunny_rounded, p.sun, w.pv, 'Sun', w.pvNote),
      const SizedBox(height: 4),
      SizedBox(height: 310, width: double.infinity, child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _FlowPainter(_c, w.pv ?? 0, w.load ?? 0, w.soc, p)))),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(w.soc == null ? '–' : '${w.soc} %', style: numStyle.copyWith(fontSize: 54, height: 1)),
          const SizedBox(height: 4),
          SizedBox(width: 128, child: Text(w.center, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.mute, height: 1.25)))])])),
      const SizedBox(height: 4),
      side(Icons.power_rounded, p.load, w.load, 'Your devices', w.loadNote)]);
  }
}

class _FlowPainter extends CustomPainter {
  _FlowPainter(this.t, this.pv, this.load, this.soc, this.p) : super(repaint: t);
  final Animation<double> t;
  final double pv, load;
  final int? soc;
  final Pal p;

  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero);
    const r = 96.0;
    final base = Paint()..style = PaintingStyle.stroke..strokeWidth = 13..strokeCap = StrokeCap.round..color = p.line;
    c.drawCircle(m, r, base);
    if (soc != null) {
      c.drawArc(Rect.fromCircle(center: m, radius: r), -pi / 2, 2 * pi * soc!.clamp(1, 100) / 100, false, base..color = soc! <= 15 ? p.load : p.bat);
    }
    void wire(double y0, double y1, double w, Color col) {
      final line = Paint()..strokeWidth = 3..strokeCap = StrokeCap.round..color = w > 1 ? col.withValues(alpha: .35) : p.line;
      c.drawLine(Offset(m.dx, y0), Offset(m.dx, y1), line);
      if (w <= 1) return;
      final speed = 14 + min(w, 1000) / 12, len = (y1 - y0).abs(), gap = 13.0, off = (t.value * 1000 * speed) % gap;
      for (var d = off; d < len; d += gap) { c.drawCircle(Offset(m.dx, y0 + (y1 > y0 ? d : -d)), 3.6, Paint()..color = col); }
    }
    wire(4, m.dy - r - 9, pv, p.sun);
    wire(m.dy + r + 9, s.height - 4, load, p.load);
  }

  @override
  bool shouldRepaint(_FlowPainter o) => o.pv != pv || o.load != load || o.soc != soc || o.p != p;
}
