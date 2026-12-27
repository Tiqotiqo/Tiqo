import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../motion/calm_ticker.dart';
import '../../app/tokens.dart';

abstract final class AsciiMotion {
  static bool enabled = true;
}

const _ramp = ' .:+*ox%#@';
const _streaks = '-~|/\\';
const _sparkSteps = '.+*+.';
const _glyphs = '$_ramp$_streaks';

const _windLife = .45;
const _glowLife = .7;
const _reach = 30.0;
const _drag = .55;
const _streakGlow = .28;
const _streakSpeed = 50.0;
const _level = 2.4;

const _breathFloor = .82;
const _breathDepth = .18;

class AsciiField extends StatefulWidget {
  const AsciiField({super.key, this.image, this.tint = const Color(0xFFECECEC), this.cell = 12, this.backdrop = .16, this.stars = true, this.ink = 1});
  final ui.Image? image;
  final Color tint;
  final double cell;

  final double backdrop;

  final bool stars;

  final double ink;

  @override
  State<AsciiField> createState() => _AsciiFieldState();
}

class _AsciiFieldState extends State<AsciiField> {
  late final _ticker = CalmTicker(_tick);
  final _repaint = ValueNotifier<int>(0);
  final _rnd = math.Random(7);
  Duration _last = Duration.zero;
  double _t = 0;
  double _sparkClock = 0;

  int _cols = 0, _rows = 0;
  double _cw = 0, _ch = 0;
  Size _size = Size.zero;
  Float32List _lum = Float32List(0);
  Int32List _rgb = Int32List(0);
  Float32List _phase = Float32List(0), _pace = Float32List(0);
  Float32List _vx = Float32List(0), _vy = Float32List(0), _glow = Float32List(0);
  final List<_Spark> _sparks = [];

  Offset? _ptr;
  Duration _ptrAt = Duration.zero;
  bool _lively = false;

  _Atlas? _atlas;
  Float32List _xf = Float32List(0), _rects = Float32List(0);
  Int32List _colors = Int32List(0);
  ui.Image? _sampled;
  ByteData? _pixels;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || !AsciiMotion.enabled;
    if (still && _ticker.isActive) _ticker.stop();
    _ticker.awake = TickerMode.valuesOf(context).enabled;
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void didUpdateWidget(AsciiField old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image || old.tint != widget.tint) {
      _sampled = null;
      _size = Size.zero;
    }
    if (old.cell != widget.cell) {
      _atlas?.dispose();
      _atlas = null;
      _size = Size.zero;
    }
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _atlas?.dispose();
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _onPointer(PointerEvent e) {
    if (e is! PointerHoverEvent && e is! PointerMoveEvent) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final p = box.globalToLocal(e.position);
    final inside = (Offset.zero & box.size).inflate(_reach).contains(p);
    final now = e.timeStamp;
    final last = _ptr;
    if (inside && last != null && now > _ptrAt) {
      final dt = (now - _ptrAt).inMicroseconds / 1e6;
      if (dt > 0 && dt < .2) {
        var sx = (p.dx - last.dx) / dt, sy = (p.dy - last.dy) / dt;
        final sp = math.sqrt(sx * sx + sy * sy);
        if (sp > 900) {
          sx *= 900 / sp;
          sy *= 900 / sp;
        }
        _stir(p, sx, sy, math.min(1.0, sp / 1400) * .9 + .05);
      }
    }
    _ptr = inside ? p : null;
    _ptrAt = now;
  }

  void _stir(Offset at, double sx, double sy, double lift) {
    if (_cols == 0) return;
    final reach = math.max(1, (_reach / _cw).round());
    final c0 = (at.dx / _cw).floor(), r0 = (at.dy / _ch).floor();
    final down = (reach * _cw / _ch).ceil();
    for (var r = math.max(0, r0 - down); r <= math.min(_rows - 1, r0 + down); r++) {
      for (var c = math.max(0, c0 - reach); c <= math.min(_cols - 1, c0 + reach); c++) {
        final d = math.sqrt(math.pow(((c + .5) * _cw - at.dx) / _cw, 2) + math.pow(((r + .5) * _ch - at.dy) / _cw, 2));
        if (d > reach + .5) continue;
        final w = math.pow(1 - d / (reach + 1), 2).toDouble();
        final i = r * _cols + c;
        _vx[i] += (sx * _drag - _vx[i]) * w;
        _vy[i] += (sy * _drag - _vy[i]) * w;
        _glow[i] = math.min(1.2, _glow[i] + w * lift);
      }
    }
    _lively = true;
  }

  void _tick(Duration now) {
    final dt = math.min(.1, (now - _last).inMicroseconds / 1e6);
    if (dt < .024) return;
    _last = now;
    _t += dt;
    if (_cols == 0) return;
    if (_lively) {
      final kw = math.exp(-dt / _windLife), kg = math.exp(-dt / _glowLife);
      var any = false;
      for (var i = 0; i < _glow.length; i++) {
        _vx[i] *= kw;
        _vy[i] *= kw;
        _glow[i] *= kg;
        if (_glow[i] > .02) any = true;
      }
      _lively = any;
    }
    _sparkClock += dt;
    while (_sparkClock > .09) {
      _sparkClock -= .09;
      for (final s in _sparks) {
        s.age++;
      }
      _sparks.removeWhere((s) => s.age >= _sparkSteps.length);
      if (_sparks.length < 10 && _rnd.nextDouble() < .35) {
        final i = _rnd.nextInt(_cols * _rows);
        if (_lum[i] > .08 && _lum[i] < .7) _sparks.add(_Spark(i, _rnd.nextInt(3)));
      }
    }
    _repaint.value++;
  }

  void _layout(Size size) {
    if (size == _size && _atlas != null) return;
    _size = size;
    _ch = widget.cell;
    _cw = (widget.cell * .62).roundToDouble();
    _cols = math.max(1, (size.width / _cw).ceil());
    _rows = math.max(1, (size.height / _ch).ceil());
    final n = _cols * _rows;
    _lum = Float32List(n);
    _rgb = Int32List(n);
    _phase = Float32List(n);
    _pace = Float32List(n);
    _vx = Float32List(n);
    _vy = Float32List(n);
    _glow = Float32List(n);
    _sparks.clear();
    for (var i = 0; i < n; i++) {
      _phase[i] = _hash(i, 23) * math.pi * 2;
      _pace[i] = .25 + _hash(i, 37) * .9;
    }
    _sample();
    _atlas ??= _Atlas.build(_cw, _ch, MediaQuery.devicePixelRatioOf(context));
  }

  void _sample() {
    final img = widget.image;
    if (img == null) {
      final t = widget.tint;
      for (var r = 0; r < _rows; r++) {
        for (var c = 0; c < _cols; c++) {
          final u = (c + .5) / _cols, v = (r + .5) / _rows;
          final dx = (u - .5) / .52, dy = (v - .22) / .78;
          final d = math.sqrt(dx * dx + dy * dy);
          final k = r * _cols + c;
          final n = _noise(u * 7, v * 5) * .35;
          _lum[k] = ((1 - d) * .8 + n - .12).clamp(0, 1).toDouble();
          _rgb[k] = t.toARGB32() & 0xFFFFFF;
        }
      }
      return;
    }
    if (_sampled != img) {
      _sampled = img;
      _pixels = null;
      img.toByteData(format: ui.ImageByteFormat.rawRgba).then((b) {
        if (!mounted || _sampled != img) return;
        _pixels = b;
        _fillFromPixels();
        _repaint.value++;
      });
    } else if (_pixels != null) {
      _fillFromPixels();
    }
  }

  void _fillFromPixels() {
    final img = _sampled!, px = _pixels!;
    final scale = math.max(_size.width / img.width, _size.height / img.height);
    final ox = (img.width * scale - _size.width) / 2;
    for (var r = 0; r < _rows; r++) {
      for (var c = 0; c < _cols; c++) {
        var R = 0, G = 0, B = 0, m = 0;
        for (final (fx, fy) in const [(.3, .3), (.7, .3), (.3, .7), (.7, .7)]) {
          final x = (((c + fx) * _cw + ox) / scale).floor().clamp(0, img.width - 1);
          final y = (((r + fy) * _ch) / scale).floor().clamp(0, img.height - 1);
          final o = (y * img.width + x) * 4;
          R += px.getUint8(o);
          G += px.getUint8(o + 1);
          B += px.getUint8(o + 2);
          m++;
        }
        R ~/= m;
        G ~/= m;
        B ~/= m;
        final k = r * _cols + c;
        final l = (.2126 * R + .7152 * G + .0722 * B) / 255;
        _lum[k] = math.pow(l, .8).toDouble();
        int lift(int v) => (v + (255 - v) * .28).round().clamp(0, 255);
        _rgb[k] = (lift(R) << 16) | (lift(G) << 8) | lift(B);
      }
    }
  }

  static double _hash(int i, int seed) {
    var h = (i * 374761393 + seed * 668265263) & 0xFFFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
    return ((h ^ (h >> 16)) & 0xFFFFFF) / 0xFFFFFF;
  }

  static double _noise(double x, double y) {
    final xi = x.floor(), yi = y.floor();
    final fx = x - xi, fy = y - yi;
    double h(int a, int b) => _hash(a * 92821 + b * 68917, 3);
    double s(double t) => t * t * (3 - 2 * t);
    final a = h(xi, yi), b = h(xi + 1, yi), c = h(xi, yi + 1), d = h(xi + 1, yi + 1);
    final u = s(fx), v = s(fy);
    return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      if (size.isEmpty || !size.isFinite) return const SizedBox.shrink();
      _layout(size);
      return RepaintBoundary(
        child: CustomPaint(
          size: size,
          isComplex: true,
          painter: _FieldPainter(this),
        ),
      );
    });
  }
}

class _Spark {
  _Spark(this.cell, this.tint);
  final int cell;
  final int tint;
  int age = 0;
}

const _sparkTints = [0xFFFFFF, 0xF3DFA8, 0xDDEFFF];

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.s) : super(repaint: s._repaint);
  final _AsciiFieldState s;

  @override
  void paint(Canvas canvas, Size size) {
    final atlas = s._atlas;
    if (atlas == null || atlas.image == null || s._cols == 0) return;
    final img = s.widget.image;
    if (img != null && s.widget.backdrop > 0) {
      paintImage(canvas: canvas, rect: Offset.zero & size, image: img, fit: BoxFit.cover, alignment: Alignment.topCenter, opacity: s.widget.backdrop, filterQuality: FilterQuality.low);
    }
    if (img != null && s._pixels == null) return;
    final n = s._cols * s._rows;
    if (s._colors.length != n) {
      s._xf = Float32List(n * 4);
      s._rects = Float32List(n * 4);
      s._colors = Int32List(n);
    }
    final xf = s._xf, rects = s._rects, colors = s._colors;
    final sparkAt = <int, _Spark>{for (final p in s._sparks) p.cell: p};
    final t = s._t;
    final scale = 1 / atlas.dpr;
    var k = 0;
    final drift = t * .025;
    for (var r = 0; r < s._rows; r++) {
      for (var c = 0; c < s._cols; c++) {
        final i = r * s._cols + c;
        var l = s._lum[i];
        l = (l + (_AsciiFieldState._noise(c / 11 + drift * 4, r / 5 + drift) - .5) * .16 * (l > .05 ? 1 : .3)).clamp(0, 1);
        var g = ((l * (_ramp.length - 1)) + .5).floor();
        final breath = .5 + .5 * math.sin(t * s._pace[i] + s._phase[i]);
        final edge = ((l - .04) / .22).clamp(0.0, 1.0);
        var a = (_breathFloor + _breathDepth * breath) * (.22 + .58 * l) * s.widget.ink * (edge * edge * (3 - 2 * edge));
        var rgb = s._rgb[i];
        if (s.widget.stars && l < .1 && AsciiStars.at(c, r)) {
          g = 1 + (_AsciiFieldState._hash(i, 103) * 3).floor() % 3;
          if (g == 3) g = 4;
          a = .30 + .55 * (.5 + .5 * math.sin(t * 2.2 * s._pace[i] + s._phase[i]));
          rgb = 0xFFF6D8;
        }
        final sp = sparkAt[i];
        if (sp != null) {
          g = _glyphs.indexOf(_sparkSteps[sp.age]);
          a = 1;
          rgb = _sparkTints[sp.tint];
        }
        final glow = math.min(1.0, s._glow[i]);
        if (glow > .02) {
          a += (1 - a) * glow;
          rgb = _mix(rgb, 0xFFFFFF, glow * .7);
          final vx = s._vx[i], vy = s._vy[i];
          if (glow > _streakGlow && vx.abs() + vy.abs() > _streakSpeed) {
            final ax = vx.abs(), ay = vy.abs();
            final ch = ax > ay * _level ? (glow > .7 ? '~' : '-') : (ay > ax * _level ? '|' : (vx * vy < 0 ? '/' : '\\'));
            g = _glyphs.indexOf(ch);
          }
        }
        if (g <= 0 || a <= .01) continue;
        final src = atlas.rect(g);
        final o = k * 4;
        xf[o] = scale;
        xf[o + 1] = 0;
        xf[o + 2] = c * s._cw;
        xf[o + 3] = r * s._ch;
        rects[o] = src.left;
        rects[o + 1] = src.top;
        rects[o + 2] = src.right;
        rects[o + 3] = src.bottom;
        colors[k] = ((a.clamp(0, 1) * 255).round() << 24) | rgb;
        k++;
      }
    }
    if (k == 0) return;
    canvas.drawRawAtlas(
      atlas.image!,
      Float32List.sublistView(xf, 0, k * 4),
      Float32List.sublistView(rects, 0, k * 4),
      Int32List.sublistView(colors, 0, k),
      BlendMode.modulate,
      null,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  static int _mix(int a, int b, double t) {
    int ch(int sh) => ((((a >> sh) & 255) * (1 - t)) + (((b >> sh) & 255) * t)).round().clamp(0, 255);
    return (ch(16) << 16) | (ch(8) << 8) | ch(0);
  }

  @override
  bool shouldRepaint(_FieldPainter o) => o.s != s;
}

abstract final class AsciiStars {
  static bool at(int c, int r) => _AsciiFieldState._hash(c * 7919 + r * 104729, 101) < .03;
}

class _Atlas {
  _Atlas(this.cw, this.ch, this.dpr, this.glyphs);
  final double cw, ch, dpr;
  final String glyphs;
  ui.Image? image;

  Rect rect(int g) => Rect.fromLTWH(g * cw * dpr, 0, cw * dpr, ch * dpr);

  void dispose() {
    image?.dispose();
    image = null;
  }

  static _Atlas build(double cw, double ch, double dpr, [String glyphs = _glyphs, FontWeight weight = FontWeight.w600]) {
    final a = _Atlas(cw, ch, dpr, glyphs);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final w = cw * dpr, h = ch * dpr;
    for (var i = 0; i < glyphs.length; i++) {
      final tp = TextPainter(
        text: TextSpan(text: glyphs[i], style: TextStyle(fontFamily: 'GeistMono', fontSize: ch * .86 * dpr, fontWeight: weight, color: const Color(0xFFFFFFFF), height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(i * w, 0, w, h));
      tp.paint(canvas, Offset(i * w + (w - tp.width) / 2, (h - tp.height) / 2));
      canvas.restore();
    }
    a.image = rec.endRecording().toImageSync((w * glyphs.length).ceil(), h.ceil());
    return a;
  }
}

const _markRamp = ':-=+*#%@';
const _scramble = r'!?$&<>/\{}[]01';

class AsciiMark extends StatefulWidget {
  AsciiMark({super.key, this.text = 'TIQO', this.height = 96, this.colors = const [Color(0xFFECECEC), Dk.amber, Color(0xFFECECEC), Dk.blue], this.bg = const Color(0xFF1B1B1B)});
  final String text;
  final double height;
  final List<Color> colors;

  final Color bg;

  @override
  State<AsciiMark> createState() => _AsciiMarkState();
}

class _AsciiMarkState extends State<AsciiMark> {
  late final _ticker = CalmTicker(_tick, rest: const Duration(milliseconds: 44));
  final _repaint = ValueNotifier<int>(0);
  int _frame = 0;
  Duration _last = Duration.zero;
  List<Offset> _points = const [];
  Size _size = Size.zero;
  _Atlas? _atlas;
  double _step = 0;

  @override
  void initState() {
    super.initState();
    _build();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || !AsciiMotion.enabled;
    if (still && _ticker.isActive) _ticker.stop();
    _ticker.awake = TickerMode.valuesOf(context).enabled;
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void didUpdateWidget(AsciiMark old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text || old.height != widget.height) _build();
  }

  @override
  void dispose() {
    _atlas?.dispose();
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    if ((now - _last).inMilliseconds < 40) return;
    _last = now;
    _frame++;
    _repaint.value++;
  }

  Future<void> _build() async {
    final h = widget.height;
    final tp = TextPainter(
      text: TextSpan(text: widget.text, style: TextStyle(fontFamily: 'Inter', fontSize: h * 1.05, fontWeight: FontWeight.w800, letterSpacing: -h * .02, height: 1, color: const Color(0xFFFFFFFF))),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width.ceil() + 8, hh = tp.height.ceil() + 8;
    final rec = ui.PictureRecorder();
    tp.paint(Canvas(rec), const Offset(4, 4));
    final img = rec.endRecording().toImageSync(w, hh);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    img.dispose();
    if (!mounted || bytes == null) return;
    _step = math.max(4.5, h / 16);
    final pts = <Offset>[];
    for (var y = _step / 2; y < hh; y += _step) {
      for (var x = _step * .6 / 2; x < w; x += _step * .62) {
        final a = bytes.getUint8(((y.floor() * w) + x.floor()) * 4 + 3);
        if (a > 110) pts.add(Offset(x, y));
      }
    }
    _atlas?.dispose();
    setState(() {
      _points = pts;
      _size = Size(w.toDouble(), hh.toDouble());
      _atlas = _Atlas.build((_step * 1.15 * .62).roundToDouble(), (_step * 1.15).roundToDouble(), MediaQuery.devicePixelRatioOf(context), '$_markRamp$_scramble', FontWeight.w700);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_points.isEmpty) return SizedBox(height: widget.height + 8);
    return SizedBox.fromSize(
      size: _size,
      child: Semantics(label: widget.text, image: true, child: CustomPaint(painter: _MarkPainter(this))),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.s) : super(repaint: s._repaint);
  final _AsciiMarkState s;

  static double _bell(double d) => math.exp(-2 * d * d);

  @override
  void paint(Canvas canvas, Size size) {
    final atlas = s._atlas;
    if (atlas?.image == null) return;
    final pts = s._points;
    final time = s._frame * .05;
    final tick = s._frame ~/ 3;
    final cyc = time / 4.5 - (time / 4.5).floor();
    final crest = -.25 + 1.5 * (cyc * cyc * (3 - 2 * cyc));
    final phase = s._frame / 240;
    final n = pts.length;
    final xf = Float32List(n * 4), rects = Float32List(n * 4);
    final colors = Int32List(n);
    final scale = 1 / atlas!.dpr;
    final W = size.width, H = size.height;
    for (var i = 0; i < n; i++) {
      final p = pts[i];
      final u = p.dx / W, v = p.dy / H;
      final rip = math.sqrt(math.pow(u - .5 - .3 * math.sin(time * .4), 2) + math.pow(v - .5, 2));
      final height = math.sin(rip * 9 - time * 1.6) * .6 + math.sin(u * 5 + time * .7) * .4;
      final sway = 1.5 * math.sin(math.pi * 2 * (.9 * v - .17 * time) + 3 * u);
      final weave = _bell((u - crest) / .09);
      final level = (.5 + .5 * height + .6 * weave).clamp(0.0, 1.0);
      var g = ((1.4 * level - .4).clamp(0.0, 1.0) * (_markRamp.length - 1)).round();
      final noise = _AsciiFieldState._hash(i, tick);
      if (noise < .04) g = _markRamp.length + (_AsciiFieldState._hash(i, tick + 1) * (_scramble.length - 1)).floor();
      final strength = (.5 + .4 * level + .25 * weave).clamp(0.0, 1.0);
      final pos = (u * .7 + v * .3 + phase) % 1;
      final col = _sample(s.widget.colors, pos);
      final c = Color.lerp(s.widget.bg, col, strength)!;
      final src = atlas.rect(g);
      final o = i * 4;
      xf[o] = scale;
      xf[o + 2] = p.dx + sway - atlas.cw / 2;
      xf[o + 3] = p.dy - 4 * height - atlas.ch / 2;
      rects[o] = src.left;
      rects[o + 1] = src.top;
      rects[o + 2] = src.right;
      rects[o + 3] = src.bottom;
      colors[i] = c.toARGB32();
    }
    canvas.drawRawAtlas(atlas.image!, xf, rects, colors, BlendMode.modulate, null, Paint()..filterQuality = FilterQuality.medium);
  }

  static Color _sample(List<Color> cs, double t) {
    final x = t * cs.length;
    final i = x.floor() % cs.length;
    return Color.lerp(cs[i], cs[(i + 1) % cs.length], x - x.floor())!;
  }

  @override
  bool shouldRepaint(_MarkPainter o) => o.s != s;
}
