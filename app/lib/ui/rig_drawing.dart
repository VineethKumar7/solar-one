import 'dart:math';
import 'package:flutter/material.dart';
import '../data/rig.dart';
import 'theme.dart';

/// Flat wiring drawing of a Rig, for when the 3D view is too much or does not work.
class RigDrawing extends StatelessWidget {
  const RigDrawing(this.rig, this.step, {super.key});
  final Rig rig;
  final int step;
  @override
  Widget build(BuildContext context) => Semantics(label: 'Wiring drawing', child: FittedBox(child: SizedBox(width: RigPainter.w, height: RigPainter.h,
      child: CustomPaint(painter: RigPainter(rig, step, context.pal, context.cs)))));
}

class RigPainter extends CustomPainter {
  RigPainter(this.rig, this.step, this.pal, this.cs);
  static const w = 360.0, h = 500.0, _top = 395.0, _bottom = 455.0;
  final Rig rig;
  final int step;
  final Pal pal;
  final ColorScheme cs;
  static const _red = Color(0xFFD93A3A), _new = Color(0xFFE8871E);

  late final _panels = rig.nodes.where((n) => n.kind == 'panel').toList();
  late final _bats = rig.nodes.where((n) => n.id.startsWith('bat')).toList();
  bool get _beside => _bats.length > 1 || rig.nodes.any((n) => n.kind == 'socket');
  double get _panelCell => min(118, 348 / _panels.length);
  double _panelX(int i) => w / 2 + (i - (_panels.length - 1) / 2) * _panelCell;
  double get _batCell => _beside ? 348 / max(2, _bats.length) : 150;
  double _batX(int i) => _beside ? 6 + _batCell * (i + .5) : 130;
  double get _batHalf => _batCell / 2 - 11;
  double get _studX => _batX(0) - _batHalf + 16;

  Rect _rect(RigNode n) {
    Rect at(double x, double y, double ww, double hh) => Rect.fromCenter(center: Offset(x, y), width: ww, height: hh);
    return switch (n.kind) {
      'panel' => at(_panelX(_panels.indexOf(n)), 42, _panelCell - 14, 66),
      'y' => at(n.plus ? 105 : 255, 148, 66, 24),
      'inlet' => at(w / 2, 202, 96, 26),
      'charger' => at(w / 2, 262, 190, 34),
      'stud' => at(_studX, 362, 14, 14),
      'socket' => at(270, 362, 92, 26),
      'station' => at(270, 432, 112, 50),
      'fuse' => n.id == 'cf' ? at(_studX, 316, 14, 26)
          : n.id.startsWith('fa') ? at(_studX + 42, _channel(n.id), 26, 12) : at(_batX(int.parse(n.id.substring(2))) - _batHalf + 16, 374, 14, 24),
      _ => at(_batX(_bats.indexOf(n)), (_top + _bottom) / 2, _batHalf * 2, _bottom - _top),
    };
  }

  double _channel(String id) => 362 - (int.parse(id.substring(2)) - 1) * 16;

  Offset _port(RigNode n, String p, {int slot = 0, int slots = 1}) {
    final r = _rect(n), plus = p.startsWith('+') || p.endsWith('+');
    return switch (n.kind) {
      'panel' => Offset(r.center.dx + (plus ? -1 : 1) * r.width * .27, r.bottom),
      'y' => p == 'out' ? r.bottomCenter : Offset(r.center.dx + (slots == 1 ? 0 : (slot / (slots - 1) - .5) * 48), r.top),
      'inlet' => Offset(r.center.dx + (plus ? -22 : 22), p.length > 1 ? r.bottom : r.top),
      'charger' => switch (p) { 'pv+' => Offset(r.center.dx - 22, r.top), 'pv-' => Offset(r.center.dx + 22, r.top), 'bat+' => Offset(r.left + 14, r.bottom), _ => Offset(r.right - 14, r.bottom) },
      'stud' => p == 'in' ? r.bottomCenter : r.topCenter,
      'fuse' => n.id.startsWith('fa') ? (p == 'a' ? r.centerLeft : r.centerRight) : (n.id == 'cf') == (p == 'a') ? r.topCenter : r.bottomCenter,
      'socket' => p == 'plug' ? r.bottomCenter : p == '+' ? r.centerLeft : r.centerRight,
      'station' => r.topCenter,
      _ => plus ? Offset(r.left + 16, r.top) : Offset(r.right - 16, r.bottom),
    };
  }

  /// Corners of one wire. Horizontal runs get their own height so that + and − never lie on each other.
  List<Offset> route(RigWire x) {
    final a = rig[x.a], b = rig[x.b], into = rig.wires.where((q) => q.b == x.b && q.bp == x.bp).toList();
    final p = _port(a, x.ap), q = _port(b, x.bp, slot: into.indexOf(x), slots: into.length);
    List<Offset> via(double y) => [p, Offset(p.dx, y), Offset(q.dx, y), q];
    if (x.color == 'link') return via(90);
    if (a.kind == 'panel') return via(x.color == '+' ? (b.kind == 'y' ? 96.0 + 14 * into.indexOf(x) / max(1, into.length - 1) : 150) : (b.kind == 'y' ? 130.0 - 14 * into.indexOf(x) / max(1, into.length - 1) : 166));
    if (a.kind == 'inlet') return [p, q];
    if (a.kind == 'y') return via(x.color == '+' ? 174 : 180);
    if (a.kind == 'charger' && x.color == '+') return via(291);
    if (a.kind == 'charger') { final side = _rect(b).right + 6, y = _bottom + 10; return [p, Offset(p.dx, 296), Offset(side, 296), Offset(side, y), Offset(q.dx, y), q]; }
    if (a.kind == 'stud' && b.kind == 'fuse') { final s = _rect(a).centerRight; return s.dy == q.dy ? [s, q] : [_rect(a).topRight, Offset(s.dx + 5, _rect(a).top), Offset(s.dx + 5, q.dy), q]; }
    if (a.kind == 'stud' && b.kind == 'socket') return [_rect(a).centerRight, q];
    if (a.kind == 'fuse' && b.kind == 'fuse' && a.id != 'cf') return [p, Offset(q.dx, p.dy), q];
    if (x.color == '-' && b.kind == 'socket') { const y = _bottom + 18; return [p, Offset(p.dx, y), const Offset(348, y), Offset(348, q.dy), q]; }
    if (x.color == '-') return via(_bottom + 16 + 6.0 * (_bats.indexOf(b) - 1));
    return p.dx == q.dx ? [p, q] : via((p.dy + q.dy) / 2);
  }

  void _text(Canvas c, String s, Offset at, {double size = 11, Color? color, double maxW = 120, bool bold = false, bool left = false}) {
    final t = TextPainter(text: TextSpan(text: s, style: TextStyle(fontFamily: 'Plex', fontSize: size, height: 1.15, fontWeight: bold ? FontWeight.w600 : FontWeight.w500, color: color ?? cs.onSurface)),
        textAlign: TextAlign.center, textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: maxW);
    t.paint(c, at - Offset(left ? 0 : t.width / 2, t.height / 2));
  }

  @override
  void paint(Canvas c, Size size) {
    final all = step == 0, black = cs.brightness == Brightness.dark ? const Color(0xFFB4C2BE) : const Color(0xFF14211F);
    for (final fresh in [false, true]) { // the wires of this step on top
      for (final x in rig.wires) {
        final now = !all && x.step == step; if (now != fresh) continue;
        final pts = route(x), path = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (final q in pts.skip(1)) { path.lineTo(q.dx, q.dy); }
        final later = !all && x.step > step, col = switch (x.color) { '+' => _red, '-' => black, 'link' => const Color(0xFF9A6238), _ => pal.mute };
        Paint line(Color k, double s) => Paint()..color = k..strokeWidth = s..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;
        if (now) c.drawPath(path, line(_new.withValues(alpha: .45), 8));
        c.drawPath(path, line(later ? col.withValues(alpha: .16) : col, 2.6));
      }
    }
    for (final n in rig.nodes) {
      final r = _rect(n), later = !all && n.step > step, o = later ? .3 : 1.0;
      Color f(Color k) => k.withValues(alpha: k.a * o);
      final rr = RRect.fromRectAndRadius(r, Radius.circular(n.kind == 'fuse' || n.kind == 'stud' ? 3 : 7));
      final fill = switch (n.kind) { 'panel' => const Color(0xFF1C3354), 'charger' => const Color(0xFF1F5FA8), 'fuse' => const Color(0xFFF2C230), 'stud' => const Color(0xFF9A6238), 'y' => n.plus ? _red : const Color(0xFF37423F), 'inlet' => const Color(0xFF8E2424), _ => const Color(0xFF37423F) };
      c.drawRRect(rr, Paint()..color = Color.alphaBlend(f(fill), cs.surface));
      if (n.isNew) c.drawRRect(rr, Paint()..color = f(_new)..style = PaintingStyle.stroke..strokeWidth = 2.5);
      final ink = f(Colors.white);
      if (n.kind == 'fuse') { _text(c, n.label, n.id.startsWith('fa') ? r.center - const Offset(0, 0) : r.centerRight + const Offset(5, 0), size: n.id.startsWith('fa') ? 8.5 : 10.5, left: !n.id.startsWith('fa'), color: n.id.startsWith('fa') ? f(Colors.black) : f(cs.onSurface)); continue; }
      if (n.kind == 'stud') { _text(c, n.label.replaceFirst('Main fuse ', 'Main fuse\n').replaceFirst(', ', '\n'), r.centerLeft + (_studX > 45 ? const Offset(-30, 0) : const Offset(38, 20)), size: 9.5, color: f(cs.onSurface), maxW: 60); continue; }
      final battery = n.id.startsWith('bat');
      _text(c, n.label, r.center, color: ink, maxW: r.width - (battery ? 26 : 8), bold: true, size: r.width < 80 ? 9.5 : 11);
      if (battery || n.kind == 'panel') {
        final p = _port(n, '+'), m = _port(n, '-');
        _text(c, '+', p + const Offset(0, 0) + Offset(0, battery ? 8 : -8), size: 15, bold: true, color: f(const Color(0xFFFF8A80)));
        _text(c, '−', m + const Offset(0, -8), size: 15, bold: true, color: ink);
      }
    }
  }

  @override
  bool shouldRepaint(RigPainter old) => old.step != step || old.rig != rig || old.cs != cs;
}
