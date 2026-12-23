import 'dart:math';

import 'package:flutter/material.dart';

const markInks = [Color(0xFFFFD84A), Color(0xFF7FDC8C), Color(0xFF74B7FF), Color(0xFFFF8FB4)];

const _nightInks = [Color(0xFFE0A80E), Color(0xFF2EA84F), Color(0xFF3B82E0), Color(0xFFD94A7C)];

Color markerOn(int ink, bool dark) => (dark ? _nightInks : markInks)[ink.clamp(0, markInks.length - 1)].withValues(alpha: dark ? .36 : .62);

void drawMarker(Canvas canvas, List<Rect> lines, int ink, {required bool dark, int seed = 0, bool opens = true, bool ends = true, double drawn = 1, BlendMode? blend, Color? color}) {
  if (lines.isEmpty || drawn <= 0) return;
  final base = color ?? markerOn(ink, dark), total = lines.fold(0.0, (a, r) => a + r.width);
  var left = total * drawn;
  for (final (i, r) in lines.indexed) {
    if (left <= 0) return;
    final rnd = Random(seed ^ (i * 7919));
    final h = r.height, slant = h * .16, first = i == 0 && opens, last = i == lines.length - 1 && ends;
    final w = min(r.width, left);
    left -= r.width;
    final a = r.left - (first ? h * .1 : 3), z = r.left + w + (w < r.width ? 0 : (last ? h * .12 : 3));
    double jit() => (rnd.nextDouble() - .5) * h * .055;
    final n = max(2, (r.width / (h * 2.6)).ceil()), top = <Offset>[], end = <Offset>[];
    for (var k = 0; k <= n; k++) {
      final x = a + (z - a) * k / n;
      top.add(Offset(x + slant * .5, r.top + jit()));
      end.add(Offset(x - slant * .5, r.bottom + jit()));
    }
    Path run(List<Offset> l, Path p) {
      for (var k = 1; k < l.length; k++) {
        final m = Offset((l[k - 1].dx + l[k].dx) / 2, (l[k - 1].dy + l[k].dy) / 2);
        p.quadraticBezierTo(l[k - 1].dx, l[k - 1].dy, m.dx, m.dy);
      }
      return p..lineTo(l.last.dx, l.last.dy);
    }

    final path = run(top, Path()..moveTo(top.first.dx, top.first.dy));
    final low = end.reversed.toList();
    path.quadraticBezierTo(top.last.dx + h * .05, r.center.dy, low.first.dx, low.first.dy);
    run(low, path);
    path.quadraticBezierTo(low.last.dx - h * .05, r.center.dy, top.first.dx, top.first.dy);
    path.close();
    final p = Paint();
    if (blend != null) p.blendMode = blend;
    canvas.drawPath(path, p..color = base);

    canvas.save();
    canvas.clipPath(path);
    final pool = Paint()..color = base.withValues(alpha: base.a * .3);
    if (blend != null) pool.blendMode = blend;
    if (first) canvas.drawRect(Rect.fromLTRB(a - h, r.top - h, a + h * .22, r.bottom + h), pool);
    if (last && w == r.width) canvas.drawRect(Rect.fromLTRB(z - h * .26, r.top - h, z + h, r.bottom + h), pool);
    canvas.drawRect(Rect.fromLTRB(a - h, r.bottom - h * .13, z + h, r.bottom + h), pool..color = base.withValues(alpha: base.a * .22));
    canvas.restore();
  }
}
