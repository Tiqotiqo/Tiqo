import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/tokens.dart';

int _mix(int a, int b, int c) {
  var h = (a * 374761393 + b * 668265263 + c * 2147483647) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
  return h ^ (h >> 16);
}

double _r(int a, int b, int c) => (_mix(a, b, c) % 10007) / 10007;

Color _near(Color c, double hue, double light) {
  final h = HSLColor.fromColor(c);
  return h.withHue((h.hue + hue) % 360).withLightness((h.lightness + light).clamp(.05, .95)).toColor();
}

final _dabs = <Object, ui.Picture>{};
final _cloths = <Object, ui.Image>{};

@visibleForTesting
(int, int) get brushKept => (_dabs.length, _cloths.length);

T _kept<T>(Map<Object, T> box, Object key, int most, T Function() make, void Function(T) drop) {
  final old = box.remove(key);
  if (old != null) return box[key] = old;
  if (box.length >= most) drop(box.remove(box.keys.first) as T);
  return box[key] = make();
}

void paintDab(Canvas canvas, Rect r, Color tone, int seed, {bool across = false, double radius = 4}) {
  if (r.width <= 0 || r.height <= 0) return;
  final size = Size((r.width * 2).ceil() / 2, (r.height * 2).ceil() / 2);
  final pic = _kept(_dabs, (size, tone.toARGB32(), seed, across, radius, C.light), 600, () {
    final rec = ui.PictureRecorder();
    _dab(Canvas(rec), Offset.zero & size, tone, seed, across, radius);
    return rec.endRecording();
  }, (p) => p.dispose());
  canvas
    ..save()
    ..translate(r.left, r.top)
    ..drawPicture(pic)
    ..restore();
}

void _dab(Canvas canvas, Rect r, Color tone, int seed, bool across, double radius) {
  final c = C.light ? Color.lerp(tone, Colors.white, .3)! : tone;
  canvas.save();
  canvas.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(min(radius, r.shortestSide / 2))));
  canvas.drawRect(r, Paint()..color = c);
  final wide = across ? r.height : r.width, long = across ? r.width : r.height;
  final n = (wide / 5).ceil().clamp(1, 24);
  for (var i = 0; i < n; i++) {
    final at = (i + _r(seed, i, 1)) / n * wide;
    final from = (_r(seed, i, 2) * .5 - .15) * long, to = (.55 + _r(seed, i, 3) * .55) * long;
    final up = _r(seed, i, 4) > .5;
    final p = Paint()
      ..color = _near(c, up ? 7 : -9, up ? .055 : -.05).withValues(alpha: .75)
      ..strokeWidth = 1.5 + _r(seed, i, 5) * 2.6
      ..strokeCap = StrokeCap.round;
    final a = across ? Offset(r.left + from, r.top + at) : Offset(r.left + at, r.top + from);
    final b = across ? Offset(r.left + to, r.top + at + 1) : Offset(r.left + at + 1, r.top + to);
    canvas.drawLine(a, b, p);
  }
  canvas.restore();
}

void paintStrokes(Canvas canvas, Size s, Color tone, int style, int seed, {bool ground = true}) {
  if (s.isEmpty || !s.isFinite) return;
  final dpr = (ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1).clamp(1.0, 3.0);
  final w = (s.width * dpr).ceil(), h = (s.height * dpr).ceil();
  if (w * h > 3000000) return _cloth(canvas, s, tone, style, seed, ground);
  final img = _kept(_cloths, (w, h, tone.toARGB32(), style, seed, ground, C.light), 24, () {
    final rec = ui.PictureRecorder();
    _cloth(Canvas(rec)..scale(dpr), s, tone, style, seed, ground);
    final pic = rec.endRecording(), out = pic.toImageSync(w, h);
    pic.dispose();
    return out;
  }, (i) => i.dispose());
  canvas.drawImageRect(img, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Offset.zero & s, Paint()..filterQuality = FilterQuality.low);
}

void _cloth(Canvas canvas, Size s, Color tone, int style, int seed, bool ground) {
  final rect = Offset.zero & s;
  final deep = C.light ? Color.lerp(Color.lerp(tone, Dk.blue, .12), Colors.white, .42)! : Color.lerp(tone, const Color(0xFF141A2C), .58)!;
  final pale = Color.lerp(Color.lerp(tone, Dk.primary, C.light ? .3 : .24), Colors.white, C.light ? .74 : .04)!;
  if (ground) canvas.drawRect(rect, Paint()..color = deep);
  if (style < 0) return;
  canvas.save();
  canvas.clipRect(rect);
  final focus = Offset(s.width * (.5 + .34 * _r(seed, 1, 9)), s.height * (.25 + .4 * _r(seed, 2, 9)));
  final reach = max(s.width * .5, 1.0);
  for (final (pass, cell, w) in const [(0, 15.0, 7.5), (1, 10.0, 3.6)]) {
    for (var j = -1; j * cell < s.height + cell; j++) {
      for (var i = -1; i * cell < s.width + cell; i++) {
        double k(int n) => _r(seed + pass * 17, i * 131 + n, j * 71 + n);
        final at = Offset((i + k(1) * 1.3) * cell, (j + k(2) * 1.3) * cell);
        final d = at - focus;
        final f = switch (style) {
          1 => 1 - d.distance / reach,
          2 => .46 + .42 * sin(at.dy / 11 + sin(at.dx / 90 + seed % 7) * 1.7),
          _ => at.dx / s.width * .8 + (1 - at.dy / s.height) * .3 - .15,
        }
            .clamp(0.0, 1.0);
        final lit = (f + (k(3) - .5) * .5).clamp(0.0, 1.0);
        final angle = switch (style) {
          1 => d.direction + pi / 2,
          2 => sin(at.dx / 60 + at.dy / 30) * .16,
          _ => -.5 + sin(at.dx / 130) * .3,
        } +
            (k(4) - .5) * .35;
        final len = (pass == 0 ? 24 : 19) * (.6 + k(5) * .9);
        final v = Offset.fromDirection(angle, len / 2);
        final c = _near(Color.lerp(deep, pale, lit)!, (k(6) - .5) * 44, (k(7) - .5) * .09);
        canvas.drawLine(
          at - v,
          at + v,
          Paint()
            ..color = c.withValues(alpha: pass == 0 ? .8 : .72)
            ..strokeWidth = w * (.55 + k(8) * .6)
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }
  canvas.restore();
}

class BrushBand extends StatelessWidget {
  const BrushBand({super.key, required this.tones, this.height = 28, this.still = false});

  final List<Color?> tones;
  final double height;
  final bool still;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: still ? Duration.zero : const Duration(milliseconds: 700),
          curve: Mo.settle,
          builder: (_, t, _) => CustomPaint(size: Size.infinite, painter: _BandPainter(tones, t, C.light)),
        ),
      );
}

class _BandPainter extends CustomPainter {
  _BandPainter(this.tones, this.t, this.light);
  final List<Color?> tones;
  final double t;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    if (tones.isEmpty) return;
    final n = tones.length, gap = n > 40 ? 1.0 : 3.0, w = min((size.width - gap * (n - 1)) / n, 64.0);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, (w + gap) * n * t, size.height));
    for (final (i, c) in tones.indexed) {
      final x = i * (w + gap);
      if (c == null) {
        canvas.drawLine(Offset(x + 1, size.height - 2), Offset(x + w - 1, size.height - 2), Paint()
          ..color = C.dim
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
      } else {
        paintDab(canvas, Rect.fromLTWH(x, 0, w, size.height), c, 900 + i, radius: 5);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BandPainter o) => o.t != t || o.light != light || o.tones.length != tones.length || o.tones.indexed.any((e) => e.$2 != tones[e.$1]);
}
