import 'package:flutter/material.dart';

import '../../app/tokens.dart';
import 'book_art.dart';

class GhostBook extends CustomPainter {
  const GhostBook(this.seed, {required this.plus, required this.light});
  final int seed;
  final bool plus;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final tall = const [1.0, .9, .96, .86][seed % 4], shape = BookShape(ratio: const [.66, .7, .64, .68][seed % 4], depth: const [.13, .09, .17, .1][seed % 4]);
    final b = shape.bounds, floor = size.height * .03;
    final s = [size.width / b.width, (size.height - floor) / b.height].reduce((a, z) => a < z ? a : z) * tall;
    final o = Offset((size.width - b.width * s) / 2 - b.left * s, size.height - floor - b.bottom * s);
    Offset at(double x, double y, double z) => shape.at(x, y, z) * s + o;
    final r = shape.ratio, d = -shape.depth;
    final face = [at(0, 0, 0), at(r, 0, 0), at(r, 1, 0), at(0, 1, 0)], side = [at(r, 0, 0), at(r, 0, d), at(r, 1, d), at(r, 1, 0)];
    canvas.drawPath(Path()..addPolygon(face, true), Paint()..color = C.veil(plus ? .07 : .04));
    canvas.drawPath(Path()..addPolygon(side, true), Paint()..color = C.veil(plus ? .12 : .08));
    final ink = Paint()..color = (plus ? C.muted : C.dim).withValues(alpha: plus ? 1 : .7);
    final rad = (s * .0085).clamp(.9, 1.6), step = rad * 4.4;
    void row(Offset a, Offset z, {bool end = true}) {
      final n = ((z - a).distance / step).round().clamp(1, 400);
      for (var i = 0; i < (end ? n + 1 : n); i++) {
        canvas.drawCircle(Offset.lerp(a, z, i / n)!, rad, ink);
      }
    }

    for (var i = 0; i < 4; i++) {
      row(face[i], face[(i + 1) % 4], end: false);
    }
    row(side[0], side[1], end: false);
    row(side[1], side[2], end: false);
    row(side[2], side[3], end: false);
    if (!plus) return;
    final c = at(r / 2, .5, 0), k = Paint()..color = C.text;
    for (var i = -2; i <= 2; i++) {
      canvas.drawCircle(c.translate(0, i * step * 1.25), rad * 1.7, k);
      if (i != 0) canvas.drawCircle(c.translate(i * step * 1.25, 0), rad * 1.7, k);
    }
  }

  @override
  bool shouldRepaint(GhostBook old) => old.seed != seed || old.plus != plus || old.light != light;
}
