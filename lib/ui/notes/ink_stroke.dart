import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/tokens.dart';

Color get plainInk => C.light ? const Color(0xFFF0BE3C) : const Color(0xFFD9A21B);

double inkAlpha(Color c, bool dark) => dark ? .36 : (c == const Color(0xFFF0BE3C) ? .56 : .3);

void paintInk(Canvas canvas, List<Rect> lines, Color color, {required bool dark, int seed = 0}) {
  final a = inkAlpha(color, dark);
  final h0 = HSLColor.fromColor(color);
  final thick = h0.withLightness((h0.lightness * (dark ? 1.18 : .86)).clamp(0, 1)).toColor().withValues(alpha: a * .5);
  for (final (i, r) in lines.indexed) {
    final rnd = Random(seed ^ (i * 7919 + 13)), h = r.height;
    if (r.width <= 0 || h <= 0) continue;
    final first = i == 0, last = i == lines.length - 1;
    final n = max(5, (h / 2.6).round()), gap = h / n, reach = min(h * .42, r.width * .5 + 3);
    final body = Path()..fillType = PathFillType.nonZero, veins = Path();
    for (var k = 0; k < n; k++) {
      final y = r.top + gap * (k + .5), mid = 1 - ((k + .5) / n * 2 - 1).abs();
      final from = r.left - (first ? 1.5 + mid * 2.5 - rnd.nextDouble() * 3 : 2 + rnd.nextDouble() * 2);
      final to = r.right + (last ? mid * reach * .55 + (rnd.nextDouble() - .45) * reach * .7 : 2 + rnd.nextDouble() * 3);
      if (to <= from + 1) continue;
      final thickness = gap * .8, bow = (rnd.nextDouble() - .5) * gap * .5, tip = min(thickness * 1.6, (to - from) / 2);
      body
        ..moveTo(from, y)
        ..quadraticBezierTo(from + tip * .2, y - thickness, from + tip, y - thickness)
        ..quadraticBezierTo((from + to) / 2, y - thickness + bow, to - tip, y - thickness)
        ..quadraticBezierTo(to - tip * .1, y - thickness * .8, to, y)
        ..quadraticBezierTo(to - tip * .1, y + thickness * .8, to - tip, y + thickness)
        ..quadraticBezierTo((from + to) / 2, y + thickness + bow, from + tip, y + thickness)
        ..quadraticBezierTo(from + tip * .2, y + thickness, from, y)
        ..close();
      if (k.isOdd || rnd.nextDouble() < .3) {
        final w = to - from, x0 = from + w * rnd.nextDouble() * .35, x1 = to - w * rnd.nextDouble() * .3;
        veins
          ..moveTo(x0, y + bow)
          ..quadraticBezierTo((x0 + x1) / 2, y - bow, x1, y + bow * .5);
      }
    }
    canvas
      ..drawPath(body, Paint()..color = color.withValues(alpha: a))
      ..save()
      ..clipPath(body)
      ..drawPath(
        veins,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = gap * .55
          ..color = thick,
      )
      ..restore();
  }
}

class InkDab extends StatelessWidget {
  const InkDab(this.color, {super.key, this.seed = 3});
  final Color color;
  final int seed;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _DabPainter(color, !C.light, seed),
        child: SizedBox(width: 22, height: 20, child: Center(child: Text('A', style: TextStyle(fontSize: Fs.sm, height: 1, fontWeight: FontWeight.w600, color: C.text)))),
      );
}

class _DabPainter extends CustomPainter {
  const _DabPainter(this.color, this.dark, this.seed);
  final Color color;
  final bool dark;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) => paintInk(canvas, [Rect.fromLTRB(1, 1, size.width - 3, size.height - 1)], color, dark: dark, seed: seed);

  @override
  bool shouldRepaint(_DabPainter o) => o.color != color || o.dark != dark;
}
