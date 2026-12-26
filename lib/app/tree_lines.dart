import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'rail.dart' show PanelRow;
import 'theme.dart';

class TreeGuides extends StatelessWidget {
  const TreeGuides({super.key, required this.depths, required this.active, required this.child, this.scroll, this.top = 0, this.left = 0});
  final List<int> depths;
  final int active;
  final Widget child;

  final ScrollController? scroll;
  final double top, left;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.passthrough, children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: Builder(
                builder: (context) => CustomPaint(
                  painter: TreeLines(
                    depths: depths,
                    active: active,
                    rowH: PanelRow.heightOf(context),
                    accent: Tq.of(context).accent,
                    top: top,
                    left: left,
                    scroll: scroll,
                    moves: scroll ?? Scrollable.maybeOf(context)?.position,
                    dpr: MediaQuery.devicePixelRatioOf(context),
                    at: () => context.findRenderObject(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);
}

class TreeLines extends CustomPainter {
  TreeLines({required this.depths, required this.active, required this.rowH, required this.accent, required this.dpr, required this.at, this.scroll, Listenable? moves, this.top = 0, this.left = 0})
      : light = C.light,
        super(repaint: moves);

  final List<int> depths;

  final int active;
  final double rowH, top, left, dpr;
  final ScrollController? scroll;

  final RenderObject? Function() at;
  final Color accent;
  final bool light;

  late final List<({int level, int from, List<int> kids})> trunks = () {
    final out = <({int level, int from, List<int> kids})>[], open = <({int level, int from, List<int> kids})>[];
    for (final (i, d) in depths.indexed) {
      while (open.isNotEmpty && open.last.level > d) {
        out.add(open.removeLast());
      }
      if (d == 0) continue;
      if (open.isEmpty || open.last.level < d) {
        if (i == 0 || depths[i - 1] >= d) continue;
        open.add((level: d, from: i - 1, kids: []));
      }
      open.last.kids.add(i);
    }
    return out..addAll(open);
  }();

  static double trunkX(int level) => PanelRow.indent * (level - 1) + PanelRow.padL + PanelRow.iconW / 2;

  @override
  void paint(Canvas canvas, Size size) {
    if (trunks.isEmpty) return;
    final off = scroll?.hasClients ?? false ? scroll!.offset : 0.0, m = at()?.getTransformTo(null).storage;
    final sx = m == null || m[0] <= 0 ? dpr : m[0] * dpr, sy = m == null || m[5] <= 0 ? dpr : m[5] * dpr;
    final tx = (m?[12] ?? 0) * dpr, ty = (m?[13] ?? 0) * dpr;
    final px = max(1, sx.round()), w = px / sx;
    double snap(double v, double s, double t) => ((v * s + t).floor() + px / 2 - t) / s;
    double x(int level) => snap(left + trunkX(level), sx, tx);
    double y(int row) => snap(top - off + rowH * (row + .5), sy, ty);
    const r = 4.0;
    double start(int row) => y(row) + PanelRow.iconW / 2 + 2;
    void branch(Path p, int level, int row) {
      final a = x(level), b = y(row);
      p
        ..moveTo(a, b - r)
        ..arcToPoint(Offset(a + r, b), radius: const Radius.circular(r), clockwise: false)
        ..lineTo(left + PanelRow.indent * level - 1, b);
    }

    final all = Path(), lit = Path(), stems = <Rect>[];
    Rect stem(int level, int from, int to) => Rect.fromLTRB(x(level) - w / 2, start(from), x(level) + w / 2, y(to) - r);
    Rect? litStem;
    Offset? tip;
    for (final t in trunks) {
      if (y(t.kids.last) < -rowH || start(t.from) > size.height + rowH) continue;
      for (final k in t.kids) {
        if (y(k) < -rowH || y(k) > size.height + rowH) continue;
        branch(all, t.level, k);
      }
      stems.add(stem(t.level, t.from, t.kids.last));
      if (t.kids.contains(active)) {
        litStem = stem(t.level, t.from, active);
        branch(lit, t.level, active);
        tip = Offset(left + PanelRow.indent * t.level - 1, y(active));
      }
    }
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    final block = Paint()..isAntiAlias = false;
    final box = Offset.zero & size, tone = C.lineStrong;
    canvas
      ..save()
      ..clipRect(box)
      ..saveLayer(box, Paint()..color = Colors.black.withValues(alpha: tone.a))
      ..drawPath(all, pen..color = tone.withValues(alpha: 1));
    block.color = tone.withValues(alpha: 1);
    for (final s in stems) {
      canvas.drawRect(s, block);
    }
    canvas
      ..restore()
      ..drawPath(lit, pen..color = accent);
    if (litStem != null) canvas.drawRect(litStem, block..color = accent);
    if (tip != null) canvas.drawCircle(tip, 2, Paint()..color = accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(TreeLines o) => o.active != active || o.rowH != rowH || o.dpr != dpr || o.accent != accent || o.light != light || o.left != left || o.top != top || !listEquals(o.depths, depths);
}
