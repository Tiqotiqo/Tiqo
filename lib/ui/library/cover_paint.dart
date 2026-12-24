import 'dart:math';

import 'package:flutter/material.dart';

double _r(int a, int b, int c) {
  var h = (a * 374761393 + b * 668265263 + c * 1274126177) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1103515245) & 0x7fffffff;
  return ((h ^ (h >> 16)) % 10007) / 10007;
}

enum CoverScene { hills, sea, moon, poplars, wheat }

class CoverPainting extends CustomPainter {
  const CoverPainting({required this.scene, required this.deep, required this.pale, required this.seed, required this.unit});
  final CoverScene scene;
  final Color deep, pale;
  final int seed;

  final double unit;

  static Color _turn(Color c, double hue, double light, [double sat = 0]) {
    final h = HSLColor.fromColor(c);
    return h.withHue((h.hue + hue + 360) % 360).withLightness((h.lightness + light).clamp(.04, .94)).withSaturation((h.saturation + sat).clamp(0, .62)).toColor();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || unit <= 0) return;
    final w = size.width, h = size.height, k = Random(seed);
    final horizon = switch (scene) {
          CoverScene.sea => .5,
          CoverScene.wheat => .42,
          CoverScene.moon => .8,
          _ => .6,
        } +
        k.nextDouble() * .08;
    final sun = Offset(.28 + k.nextDouble() * .48, scene == CoverScene.moon ? .3 : horizon * (.42 + k.nextDouble() * .26));
    final disc = unit * (scene == CoverScene.moon ? .085 : .07);
    final warm = Color.lerp(pale, const Color(0xFFE59A5B), .42)!;
    final night = scene == CoverScene.moon;
    final top = night ? _turn(deep, 0, -.05, .06) : Color.lerp(deep, pale, .3)!;
    final low = night ? Color.lerp(deep, pale, .26)! : Color.lerp(Color.lerp(deep, pale, .66)!, warm, .4)!;
    final field = scene == CoverScene.wheat ? Color.lerp(_turn(deep, 0, .06), const Color(0xFFC9973F), .6)! : _turn(deep, 14, -.01, .05);
    final wave = k.nextDouble() * 6;
    double ridge(double x, int n) => horizon + (n == 0 ? -.05 : .1) + sin(x * (3.2 + n * 1.7) + wave + n * 2) * (n == 0 ? .045 : .035);
    final trees = [for (var i = 0; i < 5; i++) (.12 + i * .19 + (k.nextDouble() - .5) * .07, .2 + k.nextDouble() * .16)];

    (Color, double) at(double x, double y) {
      final away = Offset((x - sun.dx) * w, (y - sun.dy) * h);
      if (y < horizon || scene == CoverScene.hills && y < ridge(x, 0)) {
        final near = (1 - away.distance / (unit * .62)).clamp(0.0, 1.0);
        if (scene == CoverScene.poplars) {
          for (final (tx, tall) in trees) {
            if ((x - tx).abs() < .035 && y > horizon - tall) return (_turn(deep, 10, -.05, .04), pi / 2);
          }
        }
        final c = Color.lerp(Color.lerp(top, low, pow((y / horizon).clamp(0, 1), 1.4).toDouble())!, night ? pale : warm, near * near * (night ? .5 : .55))!;
        return (c, night ? away.direction + pi / 2 : -.22 + sin(x * 5 + wave) * .22);
      }
      switch (scene) {
        case CoverScene.hills:
          return y < ridge(x, 1) ? (Color.lerp(field, low, .34)!, cos(x * 3.2 + wave) * .3) : (_turn(field, 8, -.05), cos(x * 4.9 + wave) * .3 + .12);
        case CoverScene.sea:
          final d = (y - horizon) / (1 - horizon), road = (1 - (x - sun.dx).abs() / (.07 + d * .16)).clamp(0.0, 1.0);
          return (Color.lerp(Color.lerp(low, deep, .5 + d * .5)!, warm, road * (.75 - d * .3))!, sin(y * 40) * .06);
        case CoverScene.moon:
          return (_turn(deep, 8, -.09), sin(x * 4 + wave) * .2);
        case CoverScene.poplars:
          for (final (tx, tall) in trees) {
            if ((x - tx).abs() < .04 && y < horizon + tall * .8) return (Color.lerp(deep, low, .2)!, 0);
          }
          return (Color.lerp(low, deep, .42)!, 0);
        case CoverScene.wheat:
          final d = (y - horizon) / (1 - horizon);
          return (Color.lerp(Color.lerp(field, pale, .3)!, _turn(field, -8, -.12), d)!, -pi / 2 + sin(x * 6 + wave) * .35);
      }
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = Color.lerp(top, low, .5)!);
    final small = unit < 62;
    final p = Paint()..strokeCap = StrokeCap.round;
    for (final (pass, cw, ch, thick) in small ? const [(0, .11, .07, .1)] : const [(0, .09, .055, .075), (1, .062, .036, .026)]) {
      final dx = cw * unit, dy = ch * unit;
      for (var j = 0; j * dy < h + dy; j++) {
        for (var i = 0; i * dx < w + dx; i++) {
          double n(int c) => _r(seed + pass * 31, i * 131 + j * 7919, c);
          final c = Offset((i + n(1) - .3) * dx, (j + n(2) - .3) * dy);
          final (tone, angle) = at((c.dx / w).clamp(0, 1), (c.dy / h).clamp(0, 1));
          final v = Offset.fromDirection(angle + (n(3) - .5) * .3, dx * (.55 + n(4) * .7));
          p
            ..color = _turn(tone, (n(5) - .5) * (pass == 0 ? 14 : 30), (n(6) - .5) * (pass == 0 ? .05 : .13)).withValues(alpha: pass == 0 ? .92 : .7)
            ..strokeWidth = max(.5, thick * unit * (.7 + n(7) * .6));
          canvas.drawLine(c - v, c + v, p);
        }
      }
    }
    if (scene != CoverScene.wheat || sun.dy < horizon) {
      final c = Offset(sun.dx * w, sun.dy * h), light = Color.lerp(night ? pale : warm, Colors.white, night ? .3 : .18)!;
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: disc)));
      canvas.drawCircle(c, disc, Paint()..color = light);
      for (var i = 0; i < 9; i++) {
        final y = -1 + (i + .5) * 2 / 9, half = sqrt(1 - y * y) * disc;
        p
          ..color = _turn(light, (_r(seed, i, 41) - .5) * 14, (_r(seed, i, 42) - .5) * .06)
          ..strokeWidth = disc * .3;
        canvas.drawLine(c + Offset(-half, y * disc), c + Offset(half, y * disc + disc * .05), p);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CoverPainting old) => old.scene != scene || old.deep != deep || old.pale != pale || old.seed != seed || old.unit != unit;
}
