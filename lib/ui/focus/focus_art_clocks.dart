import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/tokens.dart';
import 'focus_scene.dart';

const _cw = 160.0, _ch = 96.0;

class _Stroke {
  const _Stroke(this.a, this.b, this.width, this.color);
  final Offset a, b;
  final double width;
  final Color color;
}

double _rnd(int a, int b) {
  var h = (a * 374761393 + b * 668265263) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
  return ((h ^ (h >> 16)) % 10007) / 10007;
}

ui.Image _bake(double width, double dpr, void Function(Canvas) paint) {
  final k = max(.1, width * dpr / _cw);
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)
    ..scale(k)
    ..clipRect(const Rect.fromLTWH(0, 0, _cw, _ch));
  paint(c);
  final pic = rec.endRecording();
  final img = pic.toImageSync((_cw * k).ceil(), (_ch * k).floor());
  pic.dispose();
  return img;
}

void _line(Canvas c, _Stroke s, Paint p) => c.drawLine(
    s.a,
    s.b,
    p
      ..color = s.color
      ..strokeWidth = s.width);

class _Baked extends StatefulWidget {
  const _Baked({required this.id, required this.width, required this.paint});
  final Object id;
  final double width;
  final void Function(Canvas) paint;

  @override
  State<_Baked> createState() => _BakedState();
}

class _BakedState extends State<_Baked> {
  ui.Image? _img;
  Object? _key;

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0), key = (widget.id, widget.width.round(), dpr);
    if (key != _key) {
      _key = key;
      _img?.dispose();
      _img = _bake(widget.width, dpr, widget.paint);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.md),
      child: RawImage(image: _img, width: widget.width, height: widget.width * _ch / _cw, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
    );
  }
}

final _strokes = <String, List<_Stroke>>{};

Future<List<_Stroke>> _strokesOf(FocusPainting p) async {
  if (_strokes[p.id] case final old?) return old;
  final data = await rootBundle.load(p.asset);
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 200);
  final img = (await codec.getNextFrame()).image;
  codec.dispose();
  final w = img.width, h = img.height;
  final px = (await img.toByteData())!.buffer.asUint8List();
  img.dispose();
  final box = sceneBox(const Size(_cw, _ch), w * 1.0, h * 1.0, p.focus);
  return _strokes[p.id] = _sketch(px, w, h, box);
}

List<_Stroke> _sketch(Uint8List px, int w, int h, Rect box) {
  int at(Offset o) {
    final x = ((o.dx - box.left) / box.width * w).floor().clamp(0, w - 1), y = ((o.dy - box.top) / box.height * h).floor().clamp(0, h - 1);
    return (y * w + x) * 4;
  }

  double lum(Offset o) {
    final i = at(o);
    return .3 * px[i] + .59 * px[i + 1] + .11 * px[i + 2];
  }

  final out = <_Stroke>[];
  for (final (pass, (cell, width, long)) in const [(9.0, 9.0, 20.0), (5.0, 4.4, 11.0), (3.0, 2.2, 6.0)].indexed) {
    final layer = <(double, _Stroke)>[];
    final cols = (_cw / cell).ceil(), rows = (_ch / cell).ceil();
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final n = (pass * 71 + j) * 997 + i;
        final o = Offset((i + .2 + _rnd(n, 1) * .6) * cell, (j + .2 + _rnd(n, 2) * .6) * cell);
        final gx = lum(o + Offset(cell * .5, 0)) - lum(o - Offset(cell * .5, 0)), gy = lum(o + Offset(0, cell * .5)) - lum(o - Offset(0, cell * .5));
        final dir = (gx.abs() + gy.abs() < 10 ? 0.0 : atan2(gy, gx) + pi / 2) + (_rnd(n, 3) - .5) * .5;
        final v = Offset.fromDirection(dir, long * (.35 + _rnd(n, 4) * .3));
        final k = at(o);
        layer.add((j / rows + _rnd(n, 5) * .8, _Stroke(o - v, o + v, width * (.75 + _rnd(n, 6) * .5), Color.fromARGB(pass == 0 ? 255 : 235, px[k], px[k + 1], px[k + 2]))));
      }
    }
    layer.sort((a, b) => a.$1.compareTo(b.$1));
    out.addAll([for (final (_, s) in layer) s]);
  }
  return out;
}

class CanvasArt extends StatefulWidget {
  const CanvasArt({super.key, required this.painting, required this.progress, required this.width});
  final FocusPainting painting;
  final double progress, width;

  @override
  State<CanvasArt> createState() => _CanvasArtState();
}

class _CanvasArtState extends State<CanvasArt> {
  late List<_Stroke>? _all = _strokes[widget.painting.id];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CanvasArt old) {
    super.didUpdateWidget(old);
    if (old.painting.id != widget.painting.id) _load();
  }

  Future<void> _load() async {
    final id = widget.painting.id;
    try {
      final s = await _strokesOf(widget.painting);
      if (mounted && id == widget.painting.id && _all != s) setState(() => _all = s);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final all = _all, p = widget.progress.clamp(0.0, 1.0);
    final n = all == null ? 0 : (all.length * pow(p, 1.35)).floor();
    return _Baked(
      id: (widget.painting.id, n, all == null, C.light),
      width: widget.width,
      paint: (c) {
        _linen(c);
        if (all == null) return;
        final paint = Paint()..strokeCap = StrokeCap.round;
        for (var i = 0; i < n; i++) {
          _line(c, all[i], paint);
        }
      },
    );
  }
}

void _linen(Canvas c) {
  c.drawRect(const Rect.fromLTWH(0, 0, _cw, _ch), Paint()..color = const Color(0xFFCFC3AC));
  final p = Paint()..strokeWidth = .25;
  for (var i = 0; i < _cw * 1.2; i++) {
    final x = i / 1.2;
    c.drawLine(Offset(x, 0), Offset(x, _ch), p..color = Color.fromRGBO(96, 78, 52, .05 + _rnd(i, 3) * .1));
    if (x < _ch) c.drawLine(Offset(0, x), Offset(_cw, x), p..color = Color.fromRGBO(255, 248, 230, .05 + _rnd(i, 4) * .12));
  }
}

class _Hour {
  const _Hour(this.at, this.top, this.low, this.far, this.near);
  final double at;
  final Color top, low, far, near;
}

const _hours = [
  _Hour(0, Color(0xFF4F5C7E), Color(0xFFE3B08F), Color(0xFF5E6478), Color(0xFF39443F)),
  _Hour(.16, Color(0xFF7C9AB5), Color(0xFFF0D6AE), Color(0xFF7D8F92), Color(0xFF5B6B47)),
  _Hour(.45, Color(0xFF6C9BBE), Color(0xFFDDE6DC), Color(0xFF7F9C9C), Color(0xFF75894D)),
  _Hour(.66, Color(0xFF7B93AE), Color(0xFFF0CF98), Color(0xFF85827C), Color(0xFF7C7442)),
  _Hour(.79, Color(0xFF5A5478), Color(0xFFDD8558), Color(0xFF5B4C62), Color(0xFF453C36)),
  _Hour(.9, Color(0xFF2A3154), Color(0xFF6C587A), Color(0xFF2F3450), Color(0xFF20262C)),
  _Hour(1, Color(0xFF131A31), Color(0xFF33456A), Color(0xFF1C2540), Color(0xFF12181F)),
];

class DayArt extends StatelessWidget {
  const DayArt({super.key, required this.progress, required this.width});
  final double progress, width;

  @override
  Widget build(BuildContext context) {
    final p = (progress.clamp(0.0, 1.0) * 360).floor() / 360;
    return _Baked(id: ('day', p), width: width, paint: (c) => _day(c, p));
  }
}

void _day(Canvas c, double p) {
  var i = 0;
  while (i < _hours.length - 2 && p > _hours[i + 1].at) {
    i++;
  }
  final a = _hours[i], b = _hours[i + 1], k = ((p - a.at) / (b.at - a.at)).clamp(0.0, 1.0);
  Color mix(Color x, Color y) => Color.lerp(x, y, k)!;
  final top = mix(a.top, b.top), low = mix(a.low, b.low), far = mix(a.far, b.far), near = mix(a.near, b.near);
  const horizon = 60.0;
  final paint = Paint()..strokeCap = StrokeCap.round;
  Color shade(Color c, double v) => v > 0 ? Color.lerp(c, Colors.white, v)! : Color.lerp(c, const Color(0xFF10141F), -v)!;

  final sunT = (p - .03) / .8;
  final sun = Offset(22 + 116 * sunT, horizon + 3 - 50 * sin(pi * sunT.clamp(-.1, 1.1)));
  final moonT = ((p - .84) / .16).clamp(0.0, 1.0);
  final moon = Offset(44, 40 - 20 * moonT);
  final day = sunT < 1.08;
  final light = day ? sun : moon;
  final warm = Color.lerp(const Color(0xFFFFF1C9), const Color(0xFFF2A562), ((sunT - .55) / .4).clamp(0.0, 1.0))!;

  c.drawRect(const Rect.fromLTWH(0, 0, _cw, _ch), Paint()..color = Color.lerp(top, low, .5)!);
  for (final (pass, cell, w) in const [(0, 7.0, 6.0), (1, 4.6, 2.6)]) {
    for (var j = 0; j * cell < horizon + 6; j++) {
      for (var x = 0; x * cell < _cw + cell; x++) {
        final n = (pass * 53 + j) * 911 + x;
        final o = Offset((x + _rnd(n, 1)) * cell, (j + _rnd(n, 2)) * cell);
        final d = (o - light).distance;
        var tone = Color.lerp(top, low, pow((o.dy / horizon).clamp(0.0, 1.0), 1.3).toDouble())!;
        tone = shade(tone, (_rnd(n, 3) - .5) * .14);
        if (day) tone = Color.lerp(tone, warm, .5 * pow(max(0, 1 - d / 44), 2))!;
        final bend = sin(o.dx / 26 + o.dy / 15) * .22;
        _line(c, _Stroke(o - Offset.fromDirection(bend, cell * .8), o + Offset.fromDirection(bend, cell * .8), w * (.7 + _rnd(n, 4) * .6), tone.withValues(alpha: .85)), paint);
      }
    }
  }
  final night = ((p - .82) / .14).clamp(0.0, 1.0);
  if (night > 0) {
    for (var n = 0; n < 34; n++) {
      final on = ((night * 1.6 - _rnd(n, 9) * .6)).clamp(0.0, 1.0);
      c.drawCircle(Offset(_rnd(n, 7) * _cw, _rnd(n, 8) * 42), .35 + _rnd(n, 6) * .4, Paint()..color = const Color(0xFFF1E7CC).withValues(alpha: .85 * on));
    }
  }
  void disc(Offset o, double r, Color tone) {
    c.drawCircle(o, r, Paint()..color = tone);
    for (var n = 0; n < 5; n++) {
      final y = (n - 2) * r * .36, half = sqrt(max(0, r * r - y * y)) * .75;
      _line(c, _Stroke(o + Offset(-half, y), o + Offset(half * .6, y - .3), r * .24, shade(tone, (_rnd(n, 5) - .35) * .22)), paint);
    }
  }

  if (day) disc(sun, 5.2, warm);
  if (moonT > 0) disc(moon, 4.2, const Color(0xFFEDE6D2).withValues(alpha: moonT));

  double ridge(double x, int which) => which == 0 ? horizon - 7 - 6 * sin(x / 21 + 1.2) - 3 * sin(x / 9) : horizon - 1.5 - 4 * sin(x / 30 + 4) - 1.2 * sin(x / 7);
  for (final (which, tone) in [(0, Color.lerp(far, low, .25)!), (1, Color.lerp(far, near, .45)!)]) {
    for (var x = -2; x < _cw / 1.6; x++) {
      final n = which * 631 + x + 9, at = x * 1.6;
      for (var y = ridge(at, which); y < horizon + 2; y += 2.6) {
        final o = Offset(at + _rnd(n, y.round()) * 1.5, y + 1);
        _line(c, _Stroke(o, o + Offset(3.6, 1.3 * cos(at / 21 + 1.2)), 2.2, shade(tone, (_rnd(n, y.round() + 5) - .5) * .16)), paint);
      }
    }
  }

  c.drawRect(const Rect.fromLTWH(0, horizon + 1, _cw, _ch), Paint()..color = shade(Color.lerp(low, top, .45)!, -.12));
  final path = day ? (sun.dy < horizon + 2 ? .75 : 0.0) : .6 * moonT;
  for (var j = 0; j < 17; j++) {
    final y = horizon + 2 + j * 2.0;
    for (var x = 0; x < 30; x++) {
      final n = j * 433 + x + 77, o = Offset((x + _rnd(n, 1)) * 5.6 - 3, y + _rnd(n, 2));
      var tone = shade(Color.lerp(low, top, .2 + j / 22)!, -.1 + (_rnd(n, 3) - .5) * .16);
      final off = (o.dx - light.dx).abs() / (3.5 + j * .35);
      if (off < 1 && _rnd(n, 4) > .25) tone = Color.lerp(tone, day ? warm : const Color(0xFFEDE6D2), path * (1 - off * .5))!;
      final len = 2.2 + _rnd(n, 5) * 4;
      _line(c, _Stroke(o - Offset(len, 0), o + Offset(len, .2), 1.1 + j * .05, tone.withValues(alpha: .9)), paint);
    }
  }
  for (var x = -2; x < 92; x++) {
    final at = x * 1.9, edge = 84 + 5 * sin(at / 34 + .6) - max(0, 34 - at) * .32;
    for (var y = edge; y < _ch + 4; y += 3.2) {
      final n = x * 37 + y.round();
      final o = Offset(at + _rnd(n, 1) * 2, y + 2), tall = 3.0 + _rnd(n, 2) * 3.6;
      _line(c, _Stroke(o, o + Offset(1.4 * sin(at / 12) + .6, -tall), 1.5, shade(near, (_rnd(n, 3) - .4) * .26)), paint);
    }
  }
}

class BrushRing extends StatelessWidget {
  const BrushRing({super.key, required this.progress, required this.color, required this.track, required this.child, required this.size});
  final double progress, size;
  final Color color, track;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: progress.clamp(0, 1)),
          duration: const Duration(milliseconds: 600),
          curve: Mo.settle,
          builder: (_, v, child) => CustomPaint(painter: _BrushRingPainter(v, color, track), child: child),
          child: Center(child: child),
        ),
      );
}

class _BrushRingPainter extends CustomPainter {
  _BrushRingPainter(this.v, this.color, this.track);
  final double v;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero), wide = size.width * .075, r = size.width / 2 - wide * .8;
    canvas.drawCircle(o, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = track);
    if (v <= 0) return;
    const hairs = 22;
    final h = HSLColor.fromColor(color), start = -pi / 2 - .12, whole = (2 * pi + .1) * v;
    for (var i = 0; i < hairs; i++) {
      final at = (i + .5) / hairs * 2 - 1, edge = at.abs();
      final from = _rnd(i, 1) * .10 * (.3 + edge), lift = min(whole * .5, (_rnd(i, 2) * .34) * (.35 + edge));
      final sweep = whole - from - lift;
      if (sweep <= 0) continue;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = wide / hairs * (1.5 + _rnd(i, 3) * 1.3)
        ..color = h.withLightness((h.lightness + (_rnd(i, 4) - .5) * .2).clamp(.05, .95)).withHue((h.hue + (_rnd(i, 5) - .5) * 14) % 360).toColor();
      final rect = Rect.fromCircle(center: o + Offset(_rnd(i, 6) - .5, _rnd(i, 7) - .5) * wide * .22, radius: r + at * wide / 2);
      canvas.drawArc(rect, start + from, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_BrushRingPainter o) => o.v != v || o.color != color || o.track != track;
}

const _digits = TextStyle(fontWeight: FontWeight.w500, height: 1, fontFeatures: [FontFeature.tabularFigures()]);

class ArtFace extends StatelessWidget {
  const ArtFace({super.key, required this.face, required this.text, required this.progress, required this.color, required this.on, required this.track, required this.painting, required this.maxWidth, required this.maxHeight});
  final String face, text;
  final double progress, maxWidth, maxHeight;
  final Color color, on, track;
  final FocusPainting painting;

  @override
  Widget build(BuildContext context) {
    if (face == 'brush') {
      final d = min(maxWidth, maxHeight);
      return BrushRing(
        progress: progress,
        color: color,
        track: track,
        size: d,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: d * .18),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: _digits.copyWith(fontSize: d * .19, letterSpacing: -d * .006, color: on))),
        ),
      );
    }
    Widget art(double w) => face == 'day' ? DayArt(progress: progress, width: w) : CanvasArt(painting: painting, progress: progress, width: w);
    Widget time(double h) => SceneShade(big: true, child: SizedBox(height: h, child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: _digits.copyWith(fontSize: h, letterSpacing: -h * .03, color: on)))));
    if (maxHeight < 150) {
      final w = min(maxHeight * _cw / _ch, maxWidth * .5);
      return Row(mainAxisSize: MainAxisSize.min, children: [art(w), const SizedBox(width: Sp.lg), Flexible(child: time(min(56, maxHeight)))]);
    }
    final digits = (maxHeight * .2).clamp(34.0, 84.0), w = min(maxWidth, (maxHeight - digits - Sp.lg) * _cw / _ch);
    return Column(mainAxisSize: MainAxisSize.min, children: [art(w), const SizedBox(height: Sp.lg), time(digits)]);
  }
}
