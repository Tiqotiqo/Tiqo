import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

enum Scene { meadow, dusk, tulips, lilies, poplars, peaks, snow, house, hay, sail, autumn }

Color _lit(Color c, double light, [double hue = 0]) {
  final h = HSLColor.fromColor(c);
  return h.withHue((h.hue + hue + 360) % 360).withLightness((h.lightness + light).clamp(.03, .97)).toColor();
}

Color _ramp(List<(double, Color)> stops, double t) {
  if (t <= stops.first.$1) return stops.first.$2;
  for (var i = 1; i < stops.length; i++) {
    final (b, cb) = stops[i];
    final (a, ca) = stops[i - 1];
    if (t <= b) return Color.lerp(ca, cb, (t - a) / (b - a))!;
  }
  return stops.last.$2;
}

class Oil {
  Oil(this.canvas, this.wide, int seed, {this.frayed = false}) : rnd = Random(seed);
  final Canvas canvas;
  final double wide;
  final bool frayed;
  final Random rnd;

  static const high = .6;

  double r([double a = 0, double b = 1]) => a + rnd.nextDouble() * (b - a);

  bool _in(double x, double y) {
    if (!frayed) return true;
    final u = (x - .5).abs() / .47, v = (y - high / 2).abs() / (high * .46);
    return pow(u, 3.2) + pow(v, 3.2) < .93 + sin(y * 37) * .07 + sin(x * 29 + 2) * .06 + r(-.09, .09);
  }

  void dab(double x, double y, double len, double angle, double thick, Color c, {double bend = 0, double alpha = .92}) {
    if (!_in(x, y)) return;
    final p = Offset(x, y) * wide, d = Offset.fromDirection(angle, len * wide / 2), n = Offset.fromDirection(angle + pi / 2), t = thick * wide;
    final b = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void line(double off, double w, Color c) {
      final o = p + n * off, m = o + n * (bend * wide * 2);
      canvas.drawPath(
          Path()
            ..moveTo((o - d).dx, (o - d).dy)
            ..quadraticBezierTo(m.dx, m.dy, (o + d).dx, (o + d).dy),
          b
            ..strokeWidth = max(.6, w)
            ..color = c);
    }

    line(0, t, c.withValues(alpha: alpha));
    if (t < 2) return;
    line(-t * r(.18, .34), t * r(.12, .22), _lit(c, r(.02, .07), r(-6, 6)).withValues(alpha: .65));
    line(t * r(.14, .36), t * r(.1, .2), _lit(c, -r(.02, .055), r(-6, 6)).withValues(alpha: .55));
  }

  void cover((Color, double)? Function(double x, double y) at, {double cell = .026, double long = 1.9, double thick = .95, double hue = 9, double light = .035, double from = 0, double to = high, double load = 1, bool ground = true, Path? inside}) {
    canvas.save();
    if (inside != null) canvas.clipPath(big(inside));
    if (ground && load == 1) {
      final step = cell / 2;
      for (var y = from - step; y < to + step; y += step) {
        for (var x = -step; x < 1 + step; x += step) {
          final got = at(x + step / 2, y + step / 2);
          if (got != null) canvas.drawRect(Rect.fromLTWH(x * wide - .5, y * wide - .5, step * wide + 1, step * wide + 1), Paint()..color = got.$1);
        }
      }
    }
    final spots = [
      for (var y = from - cell; y < to + cell; y += cell * .8)
        for (var x = -cell; x < 1 + cell; x += cell * 1.15) Offset(x + r(-.5, .5) * cell, y + r(-.5, .5) * cell),
    ]..shuffle(rnd);
    for (final o in spots) {
      if (load < 1 && r() > load) continue;
      final got = at(o.dx, o.dy);
      if (got == null) continue;
      dab(o.dx, o.dy, cell * long * r(.7, 1.3), got.$2 + r(-.14, .14), cell * thick * r(.75, 1.2), _lit(got.$1, r(-light, light), r(-hue, hue)), bend: r(-.1, .1) * cell);
    }
    canvas.restore();
  }

  Path big(Path p) => p.transform(Matrix4.diagonal3Values(wide, wide, 1).storage);

  void shape(Path p, Color Function(double x, double y) tone, double angle, {double cell = .012, double long = 2.2, double light = .03}) {
    final b = p.getBounds();
    canvas.save();
    canvas.clipPath(big(p));
    canvas.drawRect(Rect.fromLTRB(b.left * wide, b.top * wide, b.right * wide, b.bottom * wide), Paint()..color = tone(b.center.dx, b.center.dy));
    for (var y = b.top; y < b.bottom + cell; y += cell * .7) {
      for (var x = b.left; x < b.right + cell; x += cell * 1.2) {
        final ox = x + r(-.4, .4) * cell, oy = y + r(-.4, .4) * cell;
        dab(ox, oy, cell * long, angle + r(-.12, .12), cell * .9, _lit(tone(ox, oy), r(-light, light), r(-7, 7)));
      }
    }
    canvas.restore();
  }
}

Path _poly(List<(double, double)> p) => Path()..addPolygon([for (final (x, y) in p) Offset(x, y)], true);

Path _under(double Function(double x) top) => _poly([(-.05, 1), for (var x = -.05; x <= 1.05; x += .005) (x, top(x)), (1.05, 1)]);

void paintScene(Oil o, Scene s) => switch (s) {
      Scene.meadow => _meadow(o),
      Scene.dusk => _dusk(o),
      Scene.tulips => _tulips(o),
      Scene.lilies => _lilies(o),
      Scene.poplars => _poplars(o),
      Scene.peaks => _peaks(o),
      Scene.snow => _snow(o),
      Scene.house => _house(o),
      Scene.hay => _hay(o),
      Scene.sail => _sail(o),
      Scene.autumn => _autumn(o),
    };

void _sky(Oil o, List<(double, Color)> ramp, double horizon, {double tilt = -.12, double cell = .034}) {
  o.cover((x, y) => y > horizon + .02 ? null : (_ramp(ramp, y / horizon), tilt + sin(x * 5 + y * 9) * .2), cell: cell, long: 2.4, to: horizon + .02);
}

void _cloud(Oil o, double cx, double cy, double w, Color light, Color shade) {
  for (var i = 0; i < 120; i++) {
    final a = o.r(0, pi * 2), k = o.r() * o.r(.5, 1), dx = cos(a) * k * w * 1.25, dy = sin(a) * k * w * .3;
    final up = (.55 - dy / (w * .5)).clamp(0.0, 1.0);
    o.dab(cx + dx, cy + dy - (1 - (dx / w).abs()) * w * .1, o.r(.035, .075), -.12 + o.r(-.18, .18), o.r(.009, .017), _lit(Color.lerp(shade, light, up)!, o.r(-.015, .015), o.r(-5, 5)), alpha: .3 * (1.2 - k));
  }
}

void _meadow(Oil o) {
  const hz = .3;
  _sky(o, const [(0, Color(0xFF8FA9B6)), (.45, Color(0xFFBCC8BE)), (.8, Color(0xFFEFDDB4)), (1, Color(0xFFF6E2B6))], hz, tilt: -.06);
  o.canvas.drawCircle(Offset(.3, .13) * o.wide, .03 * o.wide, Paint()..color = const Color(0xFFFFF3CF));
  double wood(double x) => hz - .02 - .022 * sin(x * 7 + 1).abs() - .035 * exp(-pow((x - .82) / .1, 2)) - .012 * sin(x * 23);
  o.cover((x, y) => y < wood(x) || y > hz + .015 ? null : (Color.lerp(const Color(0xFFA9B2A2), const Color(0xFF7F9580), x)!, pi / 2 + .3), cell: .014, from: .2, to: hz + .02);
  o.cover((x, y) {
    if (y < hz) return null;
    final d = (y - hz) / (Oil.high - hz);
    return (_ramp(const [(0, Color(0xFFDCCB8E)), (.3, Color(0xFFB0B271)), (1, Color(0xFF66804F))], d + sin(x * 6 + y * 14) * .1), -pi / 2 + sin(x * 9) * .3 + (d < .25 ? .9 : 0));
  }, cell: .022, from: hz, long: 2, hue: 12, light: .05);
  for (var i = 0; i < 150; i++) {
    final d = pow(o.r(), 1.3).toDouble(), y = hz + .03 + d * (Oil.high - hz - .03), x = o.r();
    if (sin(x * 7 + y * 11) < -.35) continue;
    final z = .005 + d * .014;
    o.dab(x, y, z * 1.1, o.r(-.4, .4), z, _lit(const Color(0xFFC4513B), o.r(-.04, .09), o.r(-8, 10)));
  }
}

void _dusk(Oil o) {
  const hz = .33, sx = .63;
  _sky(o, const [(0, Color(0xFF56608A)), (.35, Color(0xFF9285A2)), (.68, Color(0xFFD79C8C)), (1, Color(0xFFF0C486))], hz, tilt: -.06);
  for (final (x, y, w) in const [(.2, .15, .24), (.5, .205, .18), (.84, .12, .2), (.88, .235, .14)]) {
    for (var i = 0; i < 44; i++) {
      final k = o.r(-1, 1), low = o.r(-1, 1);
      o.dab(x + k * w, y + low * .014 * (1.2 - k.abs()) - k * .012, o.r(.045, .1) * (1.25 - k.abs()), -.05 + o.r(-.05, .05), o.r(.006, .012), _lit(Color.lerp(const Color(0xFF8A7A9C), const Color(0xFFF0B48C), (low * .5 + .5 + o.r(-.2, .2)).clamp(0, 1))!, o.r(-.02, .02)), alpha: .6);
    }
  }
  o.canvas.drawCircle(Offset(sx, hz - .012) * o.wide, .034 * o.wide, Paint()..color = const Color(0xFFFBE3AE));
  double ridge(double x) => hz - .012 - .045 * exp(-pow((x - .1) / .2, 2)) - .03 * exp(-pow((x - .98) / .16, 2)) - .005 * sin(x * 21);
  o.cover((x, y) => y < ridge(x) || y > hz + .008 ? null : (Color.lerp(const Color(0xFF5E5F86), const Color(0xFF8F7892), (x * 1.3).clamp(0, 1))!, .05), cell: .013, long: 2.6, from: .25, to: hz + .01);
  o.cover((x, y) {
    if (y < hz) return null;
    final d = (y - hz) / (Oil.high - hz);
    return (_ramp(const [(0, Color(0xFFE2AE8B)), (.28, Color(0xFFA8879A)), (.65, Color(0xFF5F6690)), (1, Color(0xFF3C476E))], d + (x - .6).abs() * .22), sin(y * 60) * .05);
  }, cell: .021, long: 3.1, thick: .8, from: hz, light: .03);
  for (var i = 0; i < 64; i++) {
    final d = o.r(), y = hz + .008 + d * .22, spread = .016 + d * .05;
    o.dab(sx + o.r(-1, 1) * spread, y, o.r(.02, .05) * (.6 + d), o.r(-.05, .05), .006 + d * .006, _lit(const Color(0xFFF6CC8B), o.r(-.05, .04), o.r(-10, 4)), alpha: .9 - d * .25);
  }
  const bx = .33, by = .455;
  final hull = Path()
    ..moveTo(bx - .115, by - .03)
    ..quadraticBezierTo(bx, by + .004, bx + .12, by - .036)
    ..quadraticBezierTo(bx + .1, by + .026, bx + .055, by + .03)
    ..lineTo(bx - .06, by + .03)
    ..quadraticBezierTo(bx - .1, by + .02, bx - .115, by - .03)
    ..close();
  for (var i = 0; i < 40; i++) {
    final k = o.r(-1, 1), d = o.r();
    o.dab(bx + k * .1 * (1 - d * .3), by + .032 + d * .045, o.r(.02, .05), o.r(-.05, .05), .008, _lit(const Color(0xFF343A5C), o.r(-.02, .05)), alpha: .8 - d * .35);
  }
  o.shape(hull, (x, y) => Color.lerp(const Color(0xFF6B4A4C), const Color(0xFF2C2A42), ((y - by + .03) / .05).clamp(0, 1))!, .04, cell: .01, long: 4);
  for (var i = 0; i < 12; i++) {
    final t = i / 11, x = bx - .11 + t * .225, y = (1 - t) * (1 - t) * (by - .03) + 2 * t * (1 - t) * (by + .004) + t * t * (by - .036);
    o.dab(x, y, .026, (t - .5) * -.5 + .02, .0055, _lit(const Color(0xFFE8B083), o.r(-.05, .05)));
  }
  o.dab(bx + .01, by - .02, .1, -.32, .004, const Color(0xFF3B344B));
  for (var i = 0; i < 46; i++) {
    final x = o.r(-.01, .2), tall = o.r(.06, .15) * (1 - x * 2.4).clamp(.25, 1);
    o.dab(x, Oil.high - tall * .5 + .01, tall, -pi / 2 + o.r(-.16, .22), .0045, _lit(const Color(0xFF34385A), o.r(-.03, .07), o.r(-14, 20)), bend: o.r(-.006, .006));
  }
}

void _tulips(Oil o) {
  const hz = .27, vx = .6;
  _sky(o, const [(0, Color(0xFF86A2BD)), (.55, Color(0xFFBBC9CF)), (1, Color(0xFFF0E3C8))], hz);
  _cloud(o, .2, .1, .14, const Color(0xFFF7EFE0), const Color(0xFFB6BFCD));
  _cloud(o, .52, .15, .1, const Color(0xFFF7EFE0), const Color(0xFFC0C6CF));
  o.cover((x, y) => y < hz - .014 - .012 * sin(x * 9 + 2).abs() || y > hz + .01 ? null : (const Color(0xFF6E8288), 0), cell: .011, from: .22, to: hz + .01);
  const mx = .8, my = .215;
  o.shape(_poly([(mx - .02, my), (mx + .02, my), (mx + .032, hz + .012), (mx - .032, hz + .012)]), (x, y) => x < mx ? const Color(0xFF9B7F72) : const Color(0xFF5D5566), pi / 2, cell: .008);
  o.shape(_poly([(mx - .022, my + .002), (mx, my - .024), (mx + .022, my + .002)]), (_, _) => const Color(0xFF56506A), .4, cell: .008);
  for (var i = 0; i < 4; i++) {
    final a = .5 + i * pi / 2, d = Offset.fromDirection(a, .042);
    o.dab(mx + d.dx, my - .004 + d.dy, .08, a, .0035, const Color(0xFF4A4358));
    final e = Offset.fromDirection(a, .05) + Offset.fromDirection(a + pi / 2, .007);
    o.dab(mx + e.dx, my - .004 + e.dy, .054, a, .011, const Color(0xFFEFE3CC), alpha: .85);
  }
  const rows = [Color(0xFFC4584C), Color(0xFFE2B65C), Color(0xFFD98C92), Color(0xFF8C75A6), Color(0xFFEBDCC0)];
  (Color, double)? field(double x, double y) {
    if (y < hz + .006) return null;
    final d = y - hz + .012, u = (x - vx) / d * .62 + 40, i = u.floor(), f = u - i;
    final far = (1 - (y - hz) / .1).clamp(0.0, 1.0);
    final c = f < .3 ? const Color(0xFF66804F) : rows[i % rows.length];
    return (Color.lerp(f > .3 && f < .48 ? _lit(c, -.09) : c, const Color(0xFFC7B7A4), far * .55)!, atan2(d, x - vx));
  }

  o.cover(field, cell: .02, long: 2.4, from: hz, light: .03);
  o.cover(field, cell: .011, long: 1.3, from: hz + .02, light: .07, hue: 12, load: .75);
}

void _lilies(Oil o) {
  o.cover((x, y) {
    final d = y / Oil.high, mid = exp(-pow((x - .56 - sin(y * 9) * .03) / .27, 2)).toDouble();
    final sky = _ramp(const [(0, Color(0xFFC9CFDC)), (.4, Color(0xFFB6B7D6)), (1, Color(0xFF7F8FBE))], d);
    final trees = _ramp(const [(0, Color(0xFF4F7565)), (.5, Color(0xFF3E6568)), (1, Color(0xFF2F4B66))], d);
    return (Color.lerp(trees, sky, mid)!, pi / 2 + sin(x * 8) * .12);
  }, cell: .024, long: 2.6, light: .03, hue: 14);
  for (var i = 0; i < 120; i++) {
    final x = o.r(), y = o.r(0, Oil.high), mid = exp(-pow((x - .56) / .27, 2)).toDouble();
    o.dab(x, y, o.r(.02, .06) * (.5 + y), 0, .0035, Color.lerp(const Color(0xFF6E9490), const Color(0xFFDDDDEA), mid)!, alpha: .55);
  }
  for (final (cx, cy, w, n) in const [(.2, .09, .13, 10), (.7, .11, .1, 8), (.42, .2, .16, 11), (.9, .24, .13, 9), (.12, .32, .17, 10), (.66, .36, .19, 11), (.34, .5, .24, 12), (.92, .52, .16, 8)]) {
    final z = .012 + cy * .072, pads = [for (var i = 0; i < n; i++) (cx + o.r(-1, 1) * w * .6, cy + o.r(-1, 1) * z * .9)]..sort((a, b) => a.$2.compareTo(b.$2));
    for (final (x, y) in pads) {
      final rx = z * o.r(.75, 1.15), ry = rx * .34, tone = _lit(Color.lerp(const Color(0xFF5E8C62), const Color(0xFFA9B878), o.r())!, 0, o.r(-10, 10));
      o.canvas.drawOval(Rect.fromCenter(center: Offset(x, y + ry * .55) * o.wide, width: rx * 2 * o.wide, height: ry * 2 * o.wide), Paint()..color = const Color(0x8C24404E));
      final cut = o.r(-2.6, -.5), leaf = Path();
      for (var k = 0; k <= 24; k++) {
        final a = cut + .16 + k / 24 * (pi * 2 - .32), px = x + cos(a) * rx, py = y + sin(a) * ry;
        k == 0 ? leaf.moveTo(px, py) : leaf.lineTo(px, py);
      }
      leaf
        ..lineTo(x, y)
        ..close();
      o.shape(leaf, (_, py) => _lit(tone, (y - py) / ry * .05), .03, cell: max(.005, ry * .5), long: 3, light: .035);
    }
    for (var i = 0; i < (z > .03 ? 2 : 1); i++) {
      final x = cx + (i == 0 ? -.25 : .3) * w + o.r(-.02, .02), y = cy - z * .15 + o.r(-.3, .3) * z, pink = o.r() > .4;
      for (final (count, reach, open, up) in const [(9, 1.0, 1.35, 0.0), (7, .8, .95, -.12), (5, .6, .5, -.2)]) {
        for (var k = 0; k < count; k++) {
          final a = -pi / 2 + (k / (count - 1) - .5) * 2 * open, len = z * .42 * reach;
          final base = Color.lerp(pink ? const Color(0xFFDF8F9F) : const Color(0xFFE9D3CF), const Color(0xFFFFF4EA), (1 - reach) * 1.6 + o.r(0, .3))!;
          o.dab(x + cos(a) * len * .5, y + up * z + sin(a) * len * .5, len * .62, a, z * .13, base);
        }
      }
    }
  }
}

void _poplars(Oil o) {
  const hz = .4;
  _sky(o, const [(0, Color(0xFF8DA3B8)), (.4, Color(0xFFC3C6C4)), (.72, Color(0xFFEFCBA8)), (1, Color(0xFFF6D9A8))], hz, tilt: -.05);
  o.canvas.drawCircle(Offset(.572, .285) * o.wide, .03 * o.wide, Paint()..color = const Color(0xFFFFEFC6));
  double far(double x) => hz - .03 - .012 * sin(x * 13).abs() - .008 * sin(x * 31).abs();
  o.cover((x, y) => y < far(x) || y > hz + .006 ? null : (Color.lerp(const Color(0xFFA4A6B0), const Color(0xFFB3A898), x)!, pi / 2), cell: .012, from: .32, to: hz + .01);
  final trees = [for (var i = 0; i < 7; i++) (.09 + i * .137 + o.r(-.012, .012), .21 + .035 * sin(i * 1.9 + .5) + i * .006)];
  Color leaf(double side, double up) => Color.lerp(Color.lerp(const Color(0xFF3F6152), const Color(0xFFC9A950), (side * .5 + .5).clamp(0, 1))!, const Color(0xFF7F9A5C), up * .3)!;
  o.cover((x, y) {
    if (y < hz + .022) return null;
    final d = (y - hz) / (Oil.high - hz);
    var c = _ramp(const [(0, Color(0xFFE9CDA9)), (.4, Color(0xFFA9B4C0)), (1, Color(0xFF6484A3))], d);
    for (final (tx, tall) in trees) {
      final off = (x - tx + sin(y * 90) * .005).abs();
      if (off < .02 && y < hz + .03 + tall * .8) c = Color.lerp(c, const Color(0xFF55705C), .75)!;
    }
    return (c, sin(y * 50) * .05);
  }, cell: .017, long: 2.8, thick: .8, from: hz, light: .025);
  o.cover((x, y) => y < hz - .002 || y > hz + .026 + .006 * sin(x * 17) ? null : (Color.lerp(const Color(0xFF6F8A4E), const Color(0xFFB3AC5E), sin(x * 12) * .5 + .5)!, .02), cell: .011, from: hz - .01, to: hz + .035);
  for (final (tx, tall) in trees) {
    o.dab(tx, hz - .012, .05, -pi / 2, .0065, const Color(0xFF5B4A46));
    for (var i = 0; i < 150; i++) {
      final t = o.r(), half = .025 * pow(sin(pi * (.06 + t * .9)), .7) * (1.12 - t * .5), k = o.r(-1, 1);
      final y = hz - .03 - t * (tall - .01);
      o.dab(tx + k * half + t * .004, y, o.r(.016, .032), -pi / 2 + k * .45 + o.r(-.35, .35), o.r(.006, .011), _lit(leaf(k + o.r(-.35, .35), t), o.r(-.035, .035), o.r(-8, 8)), alpha: .95);
    }
  }
}

void _peaks(Oil o) {
  const hz = .5;
  _sky(o, const [(0, Color(0xFF8AA0BC)), (.4, Color(0xFFC4C7D0)), (.62, Color(0xFFF1D3B4)), (1, Color(0xFFF3DFC8))], hz, tilt: -.05);
  o.canvas.drawCircle(Offset(.66, .19) * o.wide, .032 * o.wide, Paint()..color = const Color(0xFFFFF0CB));
  double rough(double x, double k) => sin(x * 5.1 + k) * .5 + sin(x * 11.3 + k * 2.3) * .3 + sin(x * 23 + k * 1.7) * .13 + sin(x * 51 + k) * .05;
  const layers = [
    (.265, .05, 1.2, Color(0xFFB3B3C6), Color(0xFFF0DCC9)),
    (.335, .055, 3.4, Color(0xFF9099B5), Color(0xFFE7D6CE)),
    (.415, .06, 5.3, Color(0xFF6C7D9F), Color(0xFFD3CCD3)),
    (.51, .055, .4, Color(0xFF475F80), Color(0xFFA9B0C4)),
  ];
  for (final (i, (base, swing, k, top, mist)) in layers.indexed) {
    double crest(double x) => base - rough(x, k) * swing;
    o.cover((x, y) {
      final d = ((y - crest(x)) / (.075 + i * .012)).clamp(0.0, 1.0);
      if (y < crest(x)) return null;
      final slope = (crest(x + .01) - crest(x - .01)) / .02, sun = (slope * (x < .66 ? -1 : 1)).clamp(-.6, .6);
      return (Color.lerp(_lit(top, sun * .06, sun * 8), mist, pow(d, 1.3).toDouble())!, atan(slope) * (1 - d) + .04);
    }, cell: .013 + i * .003, long: 2.5, from: base - swing * 1.2, light: .022, inside: _under(crest));
  }
  double near(double x) => .575 - .05 * exp(-pow((x - .06) / .2, 2)) + .02 * x;
  for (var i = 0; i < 46; i++) {
    final x = -.01 + i * .0225 + o.r(-.006, .006), tall = o.r(.035, .07) * (1.25 - .55 * sin(x * pi)), foot = near(x) + .02;
    for (var n = 0; n < 16; n++) {
      final t = n / 16, k = o.r(-1, 1);
      o.dab(x + k * (1 - t) * tall * .2, foot - t * tall, .011, k * .6, .006, _lit(Color.lerp(const Color(0xFF2C4257), const Color(0xFF55707A), t * .5 + k * .2 + .15)!, o.r(-.02, .03)));
    }
  }
  o.cover((x, y) => y < near(x) + .01 ? null : (const Color(0xFF2F4559), .1), cell: .014, from: .5);
}

void _snow(Oil o) {
  const hz = .27, sx = .68;
  _sky(o, const [(0, Color(0xFFA7B3C9)), (.5, Color(0xFFD6D0D4)), (1, Color(0xFFF8DBB6))], hz, tilt: -.05);
  o.canvas.drawCircle(Offset(sx, .165) * o.wide, .029 * o.wide, Paint()..color = const Color(0xFFFFF1CF));
  double field(double x) => hz + .012 * sin(x * 5 + .6);
  for (final (n, tall, tone, up) in const [(110, .075, Color(0xFFB6B1C4), .004), (90, .05, Color(0xFF8D90AC), -.002)]) {
    for (var i = 0; i < n; i++) {
      final x = i / n * 1.04 - .02, h = tall * (.55 + .45 * sin(x * 9 + tall * 90).abs()) * (1 - .55 * exp(-pow((x - sx) / .13, 2)));
      for (var k = 0; k < 5; k++) {
        o.dab(x + o.r(-.01, .01), field(x) - up - h * o.r(.05, .95), o.r(.016, .03), -pi / 2 + o.r(-.35, .35), .011, _lit(Color.lerp(tone, const Color(0xFFE8C4AE), exp(-pow((x - sx) / .16, 2)) * .55)!, o.r(-.03, .03), o.r(-8, 8)), alpha: .8);
      }
    }
  }
  o.cover((x, y) {
    final d = (y - field(x)) / (Oil.high - hz);
    if (d < 0) return null;
    final lane = exp(-pow((x - sx + d * .1) / (.05 + d * .16), 2)).toDouble(), drift = sin(y * 38 + sin(x * 6 + 1) * 2.4) * .5 + .5;
    final c = _ramp(const [(0, Color(0xFFE9DDDD)), (.4, Color(0xFFDCE1EC)), (1, Color(0xFFC3CFE4))], d);
    return (Color.lerp(Color.lerp(c, const Color(0xFFF9F4EE), drift * .75)!, const Color(0xFFFFE9C9), lane * .75)!, cos(x * 6 + 1) * .1);
  }, cell: .02, from: hz - .02, long: 2.8, light: .014, hue: 6);
}

void _house(Oil o) {
  const hz = .355, hx = .62;
  _sky(o, const [(0, Color(0xFF2B3A66)), (.5, Color(0xFF4C6492)), (.85, Color(0xFF8A90AE)), (1, Color(0xFFBCA5AB))], hz, tilt: -.08);
  o.canvas.drawCircle(Offset(.24, .125) * o.wide, .029 * o.wide, Paint()..color = const Color(0xFFF7E8C0));
  for (final (x, y) in const [(.4, .06), (.53, .13), (.71, .05), (.86, .11), (.95, .05), (.08, .05), (.36, .19)]) {
    o.dab(x, y, .005, .2, .005, const Color(0xFFE9DFC4), alpha: .85);
  }
  double back(double x) => hz - .045 - .05 * exp(-pow((x - .12) / .22, 2)) - .035 * exp(-pow((x - .95) / .2, 2)) - .006 * sin(x * 17);
  o.cover((x, y) => y < back(x) || y > hz + .01 ? null : (Color.lerp(const Color(0xFF5E6D95), const Color(0xFF777C9E), ((y - back(x)) / .08).clamp(0, 1))!, .06), cell: .014, long: 2.6, from: .22, to: hz + .01);
  double grove(double x) => hz - .012 - .05 * exp(-pow((x - .5) / .07, 2)) - .075 * exp(-pow((x - .76) / .06, 2)) - .035 * exp(-pow((x - .88) / .1, 2)) - .008 * sin(x * 37).abs();
  void trees(double from, double to) => o.cover((x, y) => y < grove(x) || y > hz + .006 || x < from || x > to ? null : (Color.lerp(const Color(0xFF3E5A68), const Color(0xFF21354F), ((y - grove(x)) / .06).clamp(0, 1))!, -pi / 2 + sin(x * 40) * .4), cell: .011, from: .24, to: hz + .008, light: .03);
  trees(-.1, 1.1);
  const l = hx - .042, r = hx + .042, top = .305, base = hz + .002;
  o
    ..shape(_poly(const [(l, top), (r, top), (r, base), (l, base)]), (x, _) => Color.lerp(const Color(0xFF8288A8), const Color(0xFF565F86), (x - l) / (r - l))!, pi / 2, cell: .008)
    ..shape(_poly(const [(l - .011, top + .004), (l + .012, top - .034), (r - .012, top - .034), (r + .011, top + .004)]), (_, _) => const Color(0xFF3B3F60), .06, cell: .008);
  o.dab(hx + .024, top - .04, .018, -pi / 2, .009, const Color(0xFF3B3F60));
  o.dab(hx - .012, .329, .019, -pi / 2, .017, const Color(0xFFFFD98A), alpha: 1);
  o.dab(hx - .012, .326, .007, -pi / 2, .008, const Color(0xFFFFF0C0), alpha: .9);
  o.cover((x, y) {
    if (y < hz) return null;
    final d = (y - hz) / (Oil.high - hz), wob = sin(y * 110) * .008;
    var c = _ramp(const [(0, Color(0xFF9291AC)), (.35, Color(0xFF5E7099)), (1, Color(0xFF26365C))], d);
    final deep = (hz - grove(x + wob)) * 1.25 / (Oil.high - hz);
    if (d < deep) c = Color.lerp(c, const Color(0xFF263B56), .78)!;
    return (c, sin(y * 50) * .05);
  }, cell: .017, long: 3.1, thick: .8, from: hz, light: .028);
  for (var i = 0; i < 54; i++) {
    final d = pow(o.r(), .8).toDouble(), y = hz + .012 + d * .18;
    o.dab(hx - .012 + o.r(-1, 1) * (.006 + d * .026), y, o.r(.014, .034) * (.6 + d * .6), o.r(-.05, .05), .0065, _lit(const Color(0xFFF2B765), o.r(-.05, .05), o.r(-6, 6)), alpha: .92 - d * .4);
  }
  for (var i = 0; i < 34; i++) {
    final d = o.r(), y = hz + .03 + d * .2;
    o.dab(.24 + o.r(-1, 1) * (.012 + d * .035), y, o.r(.016, .036), o.r(-.05, .05), .005, const Color(0xFFD8D3CB), alpha: .6 - d * .25);
  }
}

void _hay(Oil o) {
  const hz = .25;
  _sky(o, const [(0, Color(0xFF93A9C4)), (.55, Color(0xFFD7CBC8)), (1, Color(0xFFF8D9A4))], hz);
  double wood(double x) => hz - .02 - .016 * sin(x * 9).abs() - .008 * sin(x * 33).abs();
  o.cover((x, y) => y < wood(x) || y > hz + .008 ? null : (Color.lerp(const Color(0xFF7B86A6), const Color(0xFF6E8A84), x)!, pi / 2), cell: .012, from: .2, to: hz + .01);
  const stacks = [(.67, .47, .19, .25), (.28, .355, .095, .125), (.47, .3, .04, .05)];
  o.cover((x, y) {
    if (y < hz) return null;
    final d = (y - hz) / (Oil.high - hz);
    var c = _ramp(const [(0, Color(0xFFC3B878)), (.3, Color(0xFFDDB267)), (1, Color(0xFFB98A56))], d + sin(x * 7 + y * 12) * .08);
    for (final (sx, sy, w, _) in stacks) {
      final u = (x - sx + w * .9) / (w * 1.5), v = (y - sy + w * .02 + (sx - x) * -.12) / (w * .24);
      if (u * u + v * v < 1 && x < sx + w * .6) c = Color.lerp(c, const Color(0xFF6B6190), .72)!;
    }
    return (c, sin(x * 8) * .16 + .05);
  }, cell: .02, from: hz, long: 1.9, hue: 12, light: .035);
  for (final (sx, sy, w, h) in stacks.reversed) {
    Color side(double x, double y, Color a, Color b) => Color.lerp(a, b, pow((1 - (x - sx + w) / (w * 1.9)).clamp(0, 1), 1.2).toDouble())!;
    final heap = Path()
      ..moveTo(sx - w * .78, sy - h * .02)
      ..cubicTo(sx - w * .9, sy - h * .3, sx - w * .96, sy - h * .42, sx - w * .86, sy - h * .52)
      ..cubicTo(sx - w * .6, sy - h * .74, sx - w * .3, sy - h * .98, sx, sy - h)
      ..cubicTo(sx + w * .3, sy - h * .98, sx + w * .6, sy - h * .74, sx + w * .86, sy - h * .52)
      ..cubicTo(sx + w * .96, sy - h * .42, sx + w * .9, sy - h * .3, sx + w * .78, sy - h * .02)
      ..quadraticBezierTo(sx, sy + h * .09, sx - w * .78, sy - h * .02)
      ..close();
    o.canvas
      ..save()
      ..clipPath(o.big(heap))
      ..drawRect(Rect.fromLTRB((sx - w) * o.wide, (sy - h) * o.wide, (sx + w) * o.wide, (sy + h) * o.wide), Paint()..color = const Color(0xFFBE8A5C));
    final z = max(.006, w * .06);
    for (var i = 0; i < 640; i++) {
      final x = sx + o.r(-1, 1) * w, t = i / 640, y = sy - h * (t < .45 ? t / .45 * .5 : .5 + (t - .45) / .55 * .52), k = (x - sx) / w;
      final low = y > sy - h * .47, tuck = exp(-pow((y - sy + h * (.45 - k * k * .06)) / (h * .06), 2)).toDouble();
      final c = low ? side(x, y, const Color(0xFFE3A556), const Color(0xFF6B5676)) : side(x, y, const Color(0xFFF9D68F), const Color(0xFF8E6B80));
      o.dab(x, y, h * (low ? .13 : .17), pi / 2 - k * (low ? -.1 : 1.0) + o.r(-.3, .3), z, _lit(Color.lerp(c, const Color(0xFF6A4A62), tuck * .4)!, o.r(-.045, .045), o.r(-10, 10)));
    }
    o.canvas.restore();
    for (var i = 0; i < 26; i++) {
      final k = o.r(-1, 1);
      o.dab(sx + k * w * .85, sy + h * (.05 - k * k * .06) + o.r(-.004, .008), w * .1, o.r(-.5, .5), z * .7, _lit(Color.lerp(const Color(0xFF8E6B74), const Color(0xFFE6BC6E), k * .5 + .5)!, o.r(-.05, .05)));
    }
  }
}

void _sail(Oil o) {
  const hz = .3;
  _sky(o, const [(0, Color(0xFF8FAABF)), (.5, Color(0xFFC9CFCE)), (1, Color(0xFFF8DDB4))], hz, tilt: -.08);
  _cloud(o, .24, .13, .19, const Color(0xFFFDF1E0), const Color(0xFFBAC2D1));
  _cloud(o, .82, .09, .15, const Color(0xFFFCEBD3), const Color(0xFFC6C2CC));
  double coast(double x) => hz - .012 - .035 * pow((x - .35).clamp(0, 1), .8) - .006 * sin(x * 26);
  o.cover((x, y) => x < .35 || y < coast(x) || y > hz + .006 ? null : (Color.lerp(const Color(0xFF93A3B4), const Color(0xFF7C9490), x)!, .03), cell: .011, long: 2.4, from: .22, to: hz + .01);
  const boats = [(.83, .322, .06), (.17, .33, .085), (.645, .34, .12), (.4, .415, .235)];
  o.cover((x, y) {
    if (y < hz) return null;
    final d = (y - hz) / (Oil.high - hz), wave = sin(y * (170 - d * 80) + sin(x * 9) * 1.4) * .5 + .5;
    final c = _ramp(const [(0, Color(0xFFC7D2CB)), (.3, Color(0xFF86ABB5)), (1, Color(0xFF40698A))], d);
    return (Color.lerp(c, const Color(0xFFE9E3CF), pow(wave, 4) * (.6 - d * .3))!, sin(x * 9 + y * 20) * .08);
  }, cell: .016, from: hz, long: 2.9, thick: .8, light: .03);
  for (final (i, (x, y, z)) in boats.indexed) {
    final cloth = i == 1 ? const Color(0xFFE3A877) : const Color(0xFFFFF5E1), shade = i == 1 ? const Color(0xFFB07F78) : const Color(0xFFC4B9C6), w = max(.004, z * .05);
    for (var k = 0; k < 44; k++) {
      final d = o.r();
      o.dab(x + z * .06 + o.r(-1, 1) * z * .2 * (1 - d * .55), y + z * .05 + d * z * .62, z * o.r(.1, .24), o.r(-.04, .04), w * .8, Color.lerp(shade, const Color(0xFF7FA3B0), d * .75)!, alpha: .85 - d * .4);
    }
    void sheet(double foot, double wide, double tall, Color a, Color b) {
      final p = Path()
        ..moveTo(x + z * foot, y - z * tall)
        ..quadraticBezierTo(x + z * (foot + wide * .72), y - z * tall * .48, x + z * (foot + wide), y - z * .1)
        ..quadraticBezierTo(x + z * (foot + wide * .5), y - z * .05, x + z * (foot + .004), y - z * .09)
        ..close();
      o.shape(p, (px, py) => Color.lerp(a, b, (((px - x) / z - foot) / wide).clamp(0, 1))!, wide > 0 ? 1.2 : -1.2, cell: max(.005, z * .055), long: 3.2, light: .025);
    }

    sheet(-.015, -.3, .84, Color.lerp(shade, cloth, .3)!, Color.lerp(shade, cloth, .85)!);
    sheet(.015, .38, 1.04, cloth, Color.lerp(shade, cloth, .35)!);
    for (var k = 0; k < 14; k++) {
      final u = o.r(-1, 1);
      o.dab(x + z * (.04 + u * .27), y + z * (o.r(-.03, .012) - u.abs() * .02), z * .16, u * -.1, max(.0035, z * .03), _lit(Color.lerp(const Color(0xFF6E4A50), const Color(0xFF353A56), o.r())!, o.r(-.02, .03)));
    }
  }
}

void _autumn(Oil o) {
  const hz = .33;
  _sky(o, const [(0, Color(0xFF93AAC4)), (.55, Color(0xFFCDD2D2)), (1, Color(0xFFF5DFB8))], hz);
  const gold = Color(0xFFE7B254), rust = Color(0xFFC0623A), wine = Color(0xFF7D4350);
  double wall(double x) => .03 + .19 * exp(-pow((x + .02) / .22, 2)) + .06 * exp(-pow((x - .3) / .09, 2)) + .17 * exp(-pow((x - 1.0) / .17, 2)) + .045 * exp(-pow((x - .76) / .07, 2));
  double bank(double x) => hz + .012 * exp(-pow((x - .02) / .3, 2)) + .008 * exp(-pow((x - 1) / .2, 2));
  o.cover((x, y) => y < hz - .035 - .008 * sin(x * 21) || y > hz + .004 ? null : (Color.lerp(const Color(0xFF8E93AE), const Color(0xFFB59C9C), sin(x * 5) * .5 + .5)!, pi / 2), cell: .012, from: .26, to: hz + .006);
  Color tone(double x, double up) {
    final n = sin(x * 31 + up * 9) * .5 + sin(x * 13 + 2) * .5;
    return Color.lerp(Color.lerp(wine, rust, (up * 2.2).clamp(0, 1))!, gold, (up * .9 + n * .3).clamp(0, 1))!;
  }

  o.cover((x, y) {
    final d = (y - hz) / (Oil.high - hz);
    if (d < 0) return null;
    var c = _ramp(const [(0, Color(0xFFEBD6B4)), (.4, Color(0xFFAEBBC8)), (1, Color(0xFF6483A6))], d);
    final h = wall(x + sin(y * 95) * .01) * 1.05, up = (y - hz) / h;
    if (up < 1) c = Color.lerp(c, _lit(tone(x, up), -.05), .72 - up * .25)!;
    return (c, sin(y * 46) * .05);
  }, cell: .017, long: 2.9, thick: .8, from: hz, light: .03);
  final spots = [for (var i = 0; i < 1500; i++) (o.r(-.03, 1.03), o.r())]..sort((a, b) => a.$2.compareTo(b.$2));
  for (final (x, up) in spots) {
    final h = wall(x) * (1 + .13 * sin(x * 44) + .07 * sin(x * 91));
    if (h < .045) continue;
    o.dab(x + o.r(-.008, .008), bank(x) - up * h, o.r(.014, .026), o.r(-1.1, .5), o.r(.008, .013), _lit(tone(x, up), o.r(-.05, .05), o.r(-9, 9)), alpha: .9);
  }
  for (final (x, tall, a) in const [(.045, .15, -.04), (.13, .13, .07), (.21, .1, -.03), (.93, .12, .05), (.985, .14, -.05)]) {
    o.dab(x, bank(x) - tall / 2, tall, -pi / 2 + a, .0055, const Color(0xFF5A4350), alpha: .7);
  }
  o.cover((x, y) => y < bank(x) - .004 || y > bank(x) + .012 ? null : (Color.lerp(const Color(0xFF8C7A55), const Color(0xFFB99B5C), sin(x * 19) * .5 + .5)!, .03), cell: .009, long: 2.4, from: hz - .01, to: hz + .03, ground: false);
  for (var i = 0; i < 95; i++) {
    final d = pow(o.r(), .8).toDouble(), x = o.r(), y = hz + .05 + d * .21, z = .004 + d * .007;
    if (sin(x * 8 + y * 26) < .05) continue;
    o.dab(x, y, z * 1.7, o.r(-.2, .2), z * .8, _lit(Color.lerp(rust, gold, o.r())!, o.r(-.02, .05)));
  }
}

ui.Image sceneImage(Scene s, double wide, double dpr, {bool frayed = false}) {
  final rec = ui.PictureRecorder(), c = Canvas(rec)..scale(dpr);
  paintScene(Oil(c, wide, s.index * 71 + 5, frayed: frayed), s);
  final pic = rec.endRecording(), out = pic.toImageSync((wide * dpr).ceil(), (wide * Oil.high * dpr).ceil());
  pic.dispose();
  return out;
}
