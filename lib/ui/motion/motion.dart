
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult, RenderProxyBox;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';

import '../../app/tokens.dart';
import '../ascii/ascii_field.dart' show AsciiMotion;
import '../../mobile/m_kit.dart' show M;
import '../kit.dart' show reduceMotion;
import '../stats/brush.dart' show paintDab;

abstract final class Springs {
  static const lively = Spr.lively;
  static const glide = Spr.glide;
  static const pop = Spr.pop;
  static const calm = Spr.calm;
}

bool get _still => reduceMotion || !AsciiMotion.enabled;

void springTo(AnimationController c, double to, SpringDescription s) {
  if (_still) {
    c.value = to;
    return;
  }
  c.animateWith(SpringSimulation(s, c.value, to, c.velocity));
}

class NumberFlow extends StatelessWidget {
  const NumberFlow(this.value, {super.key, this.style, this.prefix = '', this.suffix = '', this.minDigits = 1});
  final int value;
  final int minDigits;
  final TextStyle? style;
  final String prefix;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    final st = DefaultTextStyle.of(context).style.merge(style).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final digits = value.abs().toString().padLeft(minDigits, '0');
    return Semantics(
      label: '$prefix$value$suffix',
      excludeSemantics: true,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 320),
        curve: Mo.settle,
        alignment: Alignment.centerLeft,
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (prefix.isNotEmpty) Text(prefix, style: st),
          if (value < 0) Text('−', style: st),
          for (var i = 0; i < digits.length; i++)
            _Digit(int.parse(digits[i]), style: st, key: ValueKey(digits.length - i)),
          if (suffix.isNotEmpty) Text(suffix, style: st),
        ]),
      ),
    );
  }
}

class _Digit extends StatefulWidget {
  const _Digit(this.digit, {super.key, required this.style});
  final int digit;
  final TextStyle style;

  @override
  State<_Digit> createState() => _DigitState();
}

class _DigitState extends State<_Digit> with TickerProviderStateMixin {
  late final _mv = AnimationController.unbounded(vsync: this, value: widget.digit.toDouble());
  late final _in = AnimationController.unbounded(vsync: this, value: 0);
  Size _cell = Size.zero;
  TextScaler? _scaler;

  Size _measure() {
    final tp = TextPainter(
      text: TextSpan(text: '0', style: widget.style),
      textDirection: TextDirection.ltr,
      textScaler: _scaler ?? TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    final s = tp.size;
    tp.dispose();
    return s;
  }

  @override
  void initState() {
    super.initState();
    springTo(_in, 1, Springs.glide);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sc = MediaQuery.textScalerOf(context);
    if (sc != _scaler || _cell == Size.zero) {
      _scaler = sc;
      _cell = _measure();
    }
  }

  @override
  void didUpdateWidget(_Digit old) {
    super.didUpdateWidget(old);
    if (old.style != widget.style) _cell = _measure();
    if (old.digit != widget.digit) {
      final cur = _mv.value;
      final target = widget.digit + ((cur - widget.digit) / 10).round() * 10;
      springTo(_mv, target.toDouble(), Springs.lively);
    }
  }

  @override
  void dispose() {
    _mv.dispose();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_mv, _in]),
      builder: (_, _) {
        final p = _in.value.clamp(0.0, 1.0);
        final place = ((_mv.value % 10) + 10) % 10;
        return ClipRect(
          child: SizedBox(
            width: _cell.width * p,
            height: _cell.height,
            child: OverflowBox(
              maxWidth: _cell.width,
              minWidth: _cell.width,
              alignment: Alignment.centerLeft,
              child: Stack(clipBehavior: Clip.none, children: [
                for (var n = 0; n < 10; n++)
                  if (_glyph(n, place) case final g?) g,
              ]),
            ),
          ),
        );
      },
    );
  }

  Widget? _glyph(int n, double place) {
    var offset = (10 + n - place) % 10;
    if (offset > 5) offset -= 10;
    final dist = offset.abs();
    if (dist >= 1) return null;
    final k = 1 - dist;
    return Positioned.fill(
      child: Opacity(
        opacity: (k * _in.value).clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, offset * _cell.height * .55),
          child: Transform.scale(scale: .6 + .4 * k, child: Text('$n', style: widget.style)),
        ),
      ),
    );
  }
}

class BlurIn extends StatelessWidget {
  const BlurIn(this.text, {super.key, this.style, this.maxLines, this.step = const Duration(milliseconds: 34)});
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final Duration step;

  @override
  Widget build(BuildContext context) {
    if (_still) return Text(text, style: style, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis);
    return Semantics(label: text, excludeSemantics: true, child: _words());
  }

  Widget _words() {
    final words = text.split(' ');
    final per = words.length <= 1 ? step : Duration(microseconds: math.min(step.inMicroseconds, 520000 ~/ words.length));
    return Text.rich(
      TextSpan(children: [
        for (final (i, w) in words.indexed) ...[
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: _Word(w, style: style, delay: per * i, key: ValueKey('$text·$i')),
          ),
          if (i < words.length - 1) const TextSpan(text: ' '),
        ],
      ]),
      style: style,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}

class _Word extends StatefulWidget {
  const _Word(this.word, {super.key, required this.style, required this.delay});
  final String word;
  final TextStyle? style;
  final Duration delay;

  @override
  State<_Word> createState() => _WordState();
}

class _WordState extends State<_Word> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(widget.word, style: widget.style);
    return MediaQuery.withNoTextScaling(child: AnimatedBuilder(
      animation: _c,
      child: text,
      builder: (_, child) {
        final t = Mo.settle.transform(_c.value);
        if (t >= 1) return child!;
        final blur = 5 * (1 - t);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 7 * (1 - t)),
            child: blur < .2 ? child : ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal), child: child),
          ),
        );
      },
    ));
  }
}

class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child, this.active = true, this.base, this.shine});
  final Widget child;
  final bool active;
  final Color? base;
  final Color? shine;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));

  void _sync() {
    if (widget.active && !_still) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(Shimmer old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active || _still) return widget.child;
    final base = widget.base ?? C.muted;
    final shine = widget.shine ?? C.text;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final x = -1.4 + 2.8 * Mo.move.transform(_c.value);
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment(x - .8, 0),
            end: Alignment(x + .8, 0),
            colors: [base, base, shine, base, base],
            stops: const [0, .3, .5, .7, 1],
          ).createShader(r),
          child: child,
        );
      },
    );
  }
}

class Aura extends StatefulWidget {
  const Aura({super.key, required this.active, required this.child, this.radius = R.lg, this.color, this.strength = 1});
  final bool active;
  final Widget child;
  final double radius;
  final Color? color;
  final double strength;

  @override
  State<Aura> createState() => _AuraState();
}

class _AuraState extends State<Aura> with TickerProviderStateMixin {
  late final _on = AnimationController.unbounded(vsync: this, value: 0);
  late final Ticker _spin = createTicker(_tick);
  double _t = 0;
  Duration _last = Duration.zero;

  void _tick(Duration d) {
    final dt = (d - _last).inMicroseconds / 1e6;
    _last = d;
    setState(() => _t += dt);
    if (!widget.active && _on.value < .01 && !_on.isAnimating) {
      _spin.stop();
      _last = Duration.zero;
    }
  }

  void _sync() {
    springTo(_on, widget.active ? 1 : 0, Springs.glide);
    if (widget.active && !_still && !_spin.isActive) {
      _last = Duration.zero;
      _spin.start();
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.active) _sync();
  }

  @override
  void didUpdateWidget(Aura old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void dispose() {
    _spin.dispose();
    _on.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _on,
      child: widget.child,
      builder: (_, child) {
        final k = _on.value.clamp(0.0, 1.2) * widget.strength;
        if (k <= .001) return child!;
        return CustomPaint(foregroundPainter: _AuraPainter(c, k, _t, widget.radius), child: child);
      },
    );
  }
}

class _AuraPainter extends CustomPainter {
  _AuraPainter(this.color, this.k, this.t, this.r);
  final Color color;
  final double k;
  final double t;
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect.deflate(.5), Radius.circular(r));
    final h = HSLColor.fromColor(color);
    Color hue(double d, double l) => h.withHue((h.hue + d) % 360).withLightness((h.lightness + l).clamp(.35, .82)).withSaturation(math.min(1, h.saturation + .1)).toColor();
    final cols = [hue(0, .05), hue(38, .12), hue(-30, 0), hue(70, .18), hue(0, .05)];
    final rot = t * .9;
    final breathe = .85 + .15 * math.sin(t * 2.3);
    final shader = SweepGradient(colors: cols, transform: GradientRotation(rot)).createShader(rect);
    final glow = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6 * k
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * k * breathe);
    canvas.saveLayer(rect.inflate(30), Paint()..color = Color.fromRGBO(0, 0, 0, (k * .75).clamp(0, 1)));
    canvas.drawRRect(rr, glow);
    canvas.restore();
    final line = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.saveLayer(rect.inflate(2), Paint()..color = Color.fromRGBO(0, 0, 0, k.clamp(0, 1)));
    canvas.drawRRect(rr, line);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AuraPainter o) => o.k != k || o.t != t || o.color != color;
}

class SpinArc extends StatefulWidget {
  const SpinArc({super.key, this.size = 22, this.color, this.width = 2});
  final double size;
  final Color? color;
  final double width;

  @override
  State<SpinArc> createState() => _SpinArcState();
}

class _SpinArcState extends State<SpinArc> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  @override
  void initState() {
    super.initState();
    if (!_still) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => CustomPaint(painter: _ArcPainter(_c.value, widget.color ?? C.text, widget.width)),
        ),
      );
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.t, this.color, this.w);
  final double t;
  final Color color;
  final double w;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(w / 2);
    canvas.drawArc(rect, 0, math.pi * 2, false, Paint()
      ..color = color.withValues(alpha: .18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w);
    final sweep = math.pi * (.25 + 1.1 * (.5 - .5 * math.cos(t * math.pi * 2)));
    final start = t * math.pi * 4 - math.pi / 2;
    canvas.drawArc(rect, start, sweep, false, Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w);
  }

  @override
  bool shouldRepaint(_ArcPainter o) => o.t != t || o.color != color;
}

class SquigglePainter extends CustomPainter {
  SquigglePainter({required this.phase, required this.amp, required this.color, this.from = 0, this.to = 1, this.width = 2.4, this.wavelength = 26});
  final double phase;
  final double amp;
  final Color color;
  final double from;
  final double to;
  final double width;
  final double wavelength;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final a = (size.height / 2 - width) * amp.clamp(0.0, 1.0);
    final x0 = size.width * from;
    final x1 = size.width * to;
    if (x1 - x0 < 1) return;
    final path = Path()..moveTo(x0, cy + a * math.sin(x0 / wavelength * math.pi * 2 + phase));
    for (var x = x0 + 2; x <= x1; x += 2) {
      path.lineTo(x, cy + a * math.sin(x / wavelength * math.pi * 2 + phase));
    }
    canvas.drawPath(path, Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width);
  }

  @override
  bool shouldRepaint(SquigglePainter o) => o.phase != phase || o.amp != amp || o.color != color || o.from != from || o.to != to;
}

class ClockFlow extends StatelessWidget {
  const ClockFlow(this.d, {super.key, this.style});
  final Duration d;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        NumberFlow(d.inMinutes, style: style),
        Text(':', style: style),
        NumberFlow(d.inSeconds % 60, style: style, minDigits: 2),
      ]);
}

class FlowText extends StatelessWidget {
  const FlowText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final runs = RegExp(r'\d+|\D+').allMatches(text).map((m) => m[0]!).toList();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, r) in runs.indexed)
        if (RegExp(r'^\d+$').hasMatch(r) && r.length <= 9)
          NumberFlow(int.parse(r), style: style, minDigits: r.length, key: ValueKey('n$i'))
        else
          Text(r, style: style, key: ValueKey('t$i')),
    ]);
  }
}

class StrikeText extends StatelessWidget {
  const StrikeText(this.text, {super.key, required this.struck, this.maxLines = 2, this.color, this.thickness = 1.2});
  final String text;
  final bool struck;
  final int maxLines;
  final Color? color;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final st = DefaultTextStyle.of(context).style;
    final label = Text(text, maxLines: maxLines, overflow: TextOverflow.ellipsis);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: struck ? 1 : 0),
      duration: _still ? Duration.zero : Duration(milliseconds: struck ? 420 : 200),
      curve: struck ? Mo.move : Mo.enter,
      child: label,
      builder: (context, t, child) {
        if (t <= 0) return child!;
        return LayoutBuilder(
          builder: (context, c) => CustomPaint(
            foregroundPainter: _StrikePainter(text, st, MediaQuery.textScalerOf(context), maxLines, c.maxWidth, t, color ?? st.color ?? C.faint, thickness),
            child: child,
          ),
        );
      },
    );
  }
}

Path brushStroke(Path line, double t, double width, {int seed = 0}) {
  final out = Path();
  if (t <= 0) return out;
  for (final m in line.computeMetrics()) {
    final end = m.length * t.clamp(0.0, 1.0);
    if (end < .5) continue;
    final n = (end / 3).ceil().clamp(6, 90);
    final a = <Offset>[], b = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final at = m.getTangentForOffset(end * i / n);
      if (at == null) continue;
      final k = i / n;
      final load = math.min(1.0, .45 + k * 6) * (1 - .55 * k * k);
      final shake = 1 + .16 * math.sin(k * 9 + seed) + .08 * math.sin(k * 23 + seed * 1.7);
      final side = Offset(-at.vector.dy, at.vector.dx) * (width / 2 * load * shake);
      a.add(at.position + side);
      b.add(at.position - side);
    }
    out.addPolygon([...a, ...b.reversed], true);
  }
  return out;
}

class _StrikePainter extends CustomPainter {
  _StrikePainter(this.text, this.style, this.scaler, this.maxLines, this.maxWidth, this.t, this.color, this.thickness);
  final String text;
  final TextStyle style;
  final TextScaler scaler;
  final int maxLines;
  final double maxWidth;
  final double t;
  final Color color;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: maxLines, ellipsis: '…')
      ..layout(maxWidth: maxWidth.isFinite ? maxWidth : size.width);
    final lines = tp.computeLineMetrics();
    tp.dispose();
    final total = lines.fold<double>(0, (a, l) => a + l.width);
    if (total <= 0) return;
    var left = total * t;
    final p = Paint()..color = color;
    for (final (i, l) in lines.indexed) {
      if (left <= 0) break;
      final y = l.baseline - l.ascent * .32;
      final line = Path()
        ..moveTo(l.left - 1.5, y + .7)
        ..cubicTo(l.left + l.width * .3, y - .9, l.left + l.width * .62, y + 1, l.left + l.width + 2, y - .5);
      canvas.drawPath(brushStroke(line, math.min(1, left / l.width), thickness * 1.7, seed: text.length + i), p);
      left -= l.width;
    }
  }

  @override
  bool shouldRepaint(_StrikePainter o) => o.t != t || o.text != text || o.color != color || o.maxWidth != maxWidth;
}


Rect? _origin;

Rect? spotOf(BuildContext context) {
  if (!context.mounted) return null;
  final box = context.findRenderObject();
  return box is RenderBox && box.attached && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
}

void markOrigin(Rect? r) {
  _origin = r;
  WidgetsBinding.instance.addPostFrameCallback((_) => _origin = null);
  WidgetsBinding.instance.ensureVisualUpdate();
}

Rect? takeOrigin() {
  final r = _origin;
  _origin = null;
  return r;
}

class _Grown extends StatelessWidget {
  const _Grown({required this.v, required this.from, required this.child});
  final double v;
  final Rect? from;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final full = Offset.zero & box.biggest;
        final k = v.clamp(0.0, 1.0);
        final r = from == null ? full.shift(Offset(0, Sp.xl * (1 - k))) : Rect.lerp(from, full, k)!;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fromRect(
            rect: r,
            child: Opacity(
              opacity: from == null ? k : (k * 6).clamp(0.0, 1.0),
              child: ClipRRect(
                clipBehavior: k >= 1 ? Clip.none : Clip.antiAlias,
                borderRadius: BorderRadius.circular(R.xl * (1 - k)),
                child: ColoredBox(
                  color: k >= 1 ? Colors.transparent : Color.lerp(C.s2, M.bg, k)!,
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minWidth: full.width,
                    maxWidth: full.width,
                    minHeight: full.height,
                    maxHeight: full.height,
                    child: Opacity(opacity: from == null ? 1 : const Interval(.12, .6).transform(k), child: RepaintBoundary(child: child)),
                  ),
                ),
              ),
            ),
          ),
        ]);
      });
}

class _CurveSim extends Simulation {
  _CurveSim(this.from, this.to, this.seconds);
  final double from, to, seconds;

  @override
  double x(double time) => from + (to - from) * Mo.enter.transform((time / seconds).clamp(0.0, 1.0));
  @override
  double dx(double time) => 0;
  @override
  bool isDone(double time) => time >= seconds;
}

class OriginRoute<T> extends PageRoute<T> {
  OriginRoute({required this.builder, required this.spot});
  final WidgetBuilder builder;
  final Rect? Function() spot;
  Rect? _from;

  static Rect? _fit(Rect? r) => r == null || r.isEmpty || r.height > 320 ? null : r;

  @override
  void install() {
    super.install();
    _from = _fit(spot());
  }

  @override
  bool didPop(T? result) {
    _from = _fit(spot());
    return super.didPop(result);
  }

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => reduceMotion ? Duration.zero : Mo.panel;

  @override
  Simulation? createSimulation({required bool forward}) {
    if (reduceMotion) return null;
    final at = controller?.value ?? 0;
    return forward ? SpringSimulation(Spr.glide, at, 1, 0, snapToEnd: true) : _CurveSim(at, 0, .24);
  }

  void peek(double progress) {
    controller?.stop();
    controller?.value = 1 - .14 * Mo.enter.transform(progress.clamp(0.0, 1.0));
  }

  void unpeek() => controller?.animateWith(SpringSimulation(Spr.back, controller!.value, 1, 0, snapToEnd: true));

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => _BackPeek(this, child: Builder(builder: builder));

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, child) => _Grown(v: animation.value, from: _from, child: child!),
      );
}

class _BackPeek extends StatefulWidget {
  const _BackPeek(this.route, {required this.child});
  final OriginRoute<dynamic> route;
  final Widget child;

  @override
  State<_BackPeek> createState() => _BackPeekState();
}

class _BackPeekState extends State<_BackPeek> with WidgetsBindingObserver {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent e) {
    final r = widget.route;
    _on = !e.isButtonEvent && r.isCurrent && !reduceMotion && r.popDisposition == RoutePopDisposition.pop;
    if (_on) r.peek(e.progress);
    return _on;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent e) {
    if (_on) widget.route.peek(e.progress);
  }

  @override
  void handleCancelBackGesture() {
    if (_on) widget.route.unpeek();
    _on = false;
  }

  @override
  void handleCommitBackGesture() {
    if (_on && widget.route.isCurrent) Navigator.of(context).pop();
    _on = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class GrowIn extends StatefulWidget {
  const GrowIn({super.key, required this.child, this.under});
  final Widget child;

  final Widget? under;

  @override
  State<GrowIn> createState() => _GrowInState();
}

class _GrowInState extends State<GrowIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, value: 1);
  Rect? _from;

  @override
  void initState() {
    super.initState();
    final r = OriginRoute._fit(takeOrigin());
    if (r == null || reduceMotion) return;
    _from = r;
    _c.value = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox;
      setState(() => _from = r.shift(-box.localToGlobal(Offset.zero)));
      _c.animateWith(SpringSimulation(Spr.glide, 0, 1, 0, snapToEnd: true));
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final v = _from == null ? 1.0 : _c.value;
          return Stack(fit: StackFit.expand, children: [
            if (v < 1 && widget.under != null) IgnorePointer(child: ExcludeSemantics(child: widget.under!)),
            KeyedSubtree(key: const ValueKey('grown'), child: _Grown(v: v, from: _from, child: child!)),
          ]);
        },
      );
}

class Born extends StatefulWidget {
  const Born({super.key, required this.at, required this.child});
  final DateTime at;
  final Widget child;

  @override
  State<Born> createState() => _BornState();
}

class _BornState extends State<Born> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Mo.panel, value: 1);

  @override
  void initState() {
    super.initState();
    if (!reduceMotion && DateTime.now().difference(widget.at).inMilliseconds.abs() < 1200) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
        sizeFactor: _c.drive(CurveTween(curve: Mo.enter)),
        axisAlignment: -1,
        child: FadeTransition(opacity: _c.drive(CurveTween(curve: const Interval(.3, 1))), child: widget.child),
      );
}


double _heavy(double raw, double far, double extra) => raw.abs() <= far ? raw : raw.sign * (far + extra * (1 - math.exp(-(raw.abs() - far) / 110)));

class SwipeAct extends StatefulWidget {
  const SwipeAct({super.key, required this.child, required this.right, required this.left});
  final Widget child;
  final SwipeDo right, left;

  @override
  State<SwipeAct> createState() => _SwipeActState();
}

class SwipeDo {
  const SwipeDo(this.label, this.icon, this.color, this.run);
  final String label;
  final IconData icon;
  final Color color;
  final Future<void> Function() run;
}

class _SwipeActState extends State<SwipeAct> with TickerProviderStateMixin {
  static const _far = 84.0;
  late final _x = AnimationController.unbounded(vsync: this, value: 0);
  late final _set = AnimationController(vsync: this, duration: Mo.fast);
  double _raw = 0;
  bool _past = false, _busy = false;

  SwipeDo? _did;

  @override
  void dispose() {
    _x.dispose();
    _set.dispose();
    super.dispose();
  }

  void _arm(bool on) {
    if (on == _past) return;
    _past = on;
    HapticFeedback.selectionClick();
    on ? _set.forward() : _set.reverse();
  }

  void _start(DragStartDetails _) {
    if (_busy) return;
    _did = null;
    _x.stop();
    _raw = _x.value;
  }

  void _move(DragUpdateDetails d) {
    if (_busy) return;
    _raw += d.delta.dx;
    _x.value = _heavy(_raw, _far, 64);
    _arm(_raw.abs() > _far);
  }

  Future<void> _end(double v) async {
    if (_busy) return;
    final flung = v.abs() > 900 && v.sign == _raw.sign && _raw.abs() > 36;
    final act = flung || (_past && v * _raw.sign > -300);
    final to = _raw > 0 ? widget.right : widget.left;
    _raw = 0;
    if (act) {
      HapticFeedback.mediumImpact();
      _did = to;
      _busy = true;
      try {
        await to.run();
      } finally {
        _busy = false;
      }
      if (!mounted) return;
    }
    _past = false;
    _set.reverse();
    if (reduceMotion) {
      _x.value = 0;
    } else {
      _x.animateWith(SpringSimulation(Spr.glide, _x.value, 0, 0, snapToEnd: true));
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
        customSemanticsActions: {
          for (final a in [widget.right, widget.left]) CustomSemanticsAction(label: a.label): () => a.run(),
        },
        child: GestureDetector(
          onHorizontalDragStart: _start,
          onHorizontalDragUpdate: _move,
          onHorizontalDragEnd: (d) => _end(d.primaryVelocity ?? 0),
          onHorizontalDragCancel: () => _end(0),
          child: AnimatedBuilder(
            animation: Listenable.merge([_x, _set]),
            child: widget.child,
            builder: (_, child) {
              final x = _x.value, a = _did ?? (x >= 0 ? widget.right : widget.left), k = (x.abs() / _far).clamp(0.0, 1.0), set = Mo.enter.transform(_set.value);
              return Stack(children: [
                if (x.abs() > .5)
                  Positioned(
                    left: x > 0 ? 0 : null,
                    right: x > 0 ? null : 0,
                    top: 0,
                    bottom: 0,
                    width: x.abs(),
                    child: CustomPaint(
                      painter: _SwipePaint(Color.lerp(C.s4, a.color, .16 + .1 * k + .22 * set)!, a.label.length),
                      child: Center(
                        child: OverflowBox(
                          maxWidth: 40,
                          maxHeight: 40,
                          child: Opacity(
                            opacity: const Interval(.3, .8).transform(k),
                            child: Transform.scale(scale: .7 + .2 * k + .2 * set, child: Icon(a.icon, size: 20, color: Color.lerp(a.color, C.text, set))),
                          ),
                        ),
                      ),
                    ),
                  ),
                Transform.translate(offset: Offset(x, 0), child: child),
              ]);
            },
          ),
        ),
      );
}

class _SwipePaint extends CustomPainter {
  const _SwipePaint(this.color, this.seed);
  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) => paintDab(canvas, (Offset.zero & size).deflate(size.width > 8 ? 2 : 0), color, seed, across: true, radius: R.md);

  @override
  bool shouldRepaint(_SwipePaint o) => o.color != color;
}

class PullPhysics extends ScrollPhysics {
  const PullPhysics(this.consume, {super.parent});
  final double Function(ScrollMetrics, double) consume;

  @override
  PullPhysics applyTo(ScrollPhysics? ancestor) => PullPhysics(consume, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final left = consume(position, offset);
    return left == 0 ? 0 : super.applyPhysicsToUserOffset(position, left);
  }
}

class PullAct extends StatefulWidget {
  const PullAct({super.key, required this.builder, required this.onAct, required this.label, required this.ready, this.top = 0, this.side = Sp.lg});
  final Widget Function(ScrollPhysics physics) builder;
  final VoidCallback onAct;
  final String label, ready;
  final double top, side;

  @override
  State<PullAct> createState() => _PullActState();
}

class _PullActState extends State<PullAct> with SingleTickerProviderStateMixin {
  static const _far = 108.0, _tall = 48.0;
  late final _y = AnimationController.unbounded(vsync: this, value: 0);
  late final _physics = PullPhysics(_consume, parent: const AlwaysScrollableScrollPhysics());
  double _raw = 0;
  final _past = ValueNotifier(false);

  @override
  void dispose() {
    _y.dispose();
    _past.dispose();
    super.dispose();
  }

  double _consume(ScrollMetrics m, double dy) {
    if (m.axis != Axis.vertical) return dy;
    if (_raw <= 0 && (dy <= 0 || m.pixels > m.minScrollExtent)) return dy;
    _y.stop();
    final next = _raw + dy, left = next < 0 ? next : 0.0;
    _raw = math.max(0, next);
    _y.value = 112 * (1 - math.exp(-_raw / 130));
    final past = _raw > _far;
    if (past != _past.value) {
      _past.value = past;
      HapticFeedback.selectionClick();
    }
    return left;
  }

  void _up(bool act) {
    if (_raw <= 0) return;
    final go = act && _past.value;
    _raw = 0;
    if (go) {
      widget.onAct();
    } else {
      _past.value = false;
    }
    if (reduceMotion) {
      _y.value = 0;
    } else {
      _y.animateWith(SpringSimulation(Spr.glide, _y.value, 0, 0, snapToEnd: true));
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerUp: (_) => _up(true),
        onPointerCancel: (_) => _up(false),
        child: AnimatedBuilder(
          animation: Listenable.merge([_y, _past]),
          child: widget.builder(_physics),
          builder: (_, child) {
            final y = _y.value, k = _past.value ? 1.0 : (_raw > 0 ? _raw / _far : y / 63).clamp(0.0, 1.0);
            return Stack(fit: StackFit.expand, children: [
              Transform.translate(offset: Offset(0, y), child: child),
              if (y > 1)
                Positioned(
                  left: widget.side,
                  right: widget.side,
                  top: widget.top + (y - _tall) / 2,
                  height: _tall,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: ((y - 20) / 34).clamp(0.0, 1.0),
                      child: Row(children: [
                        CustomPaint(size: const Size.square(20), painter: _RingDraw(k, _past.value ? C.text : C.muted)),
                        const SizedBox(width: Sp.md),
                        Expanded(child: Text(_past.value ? widget.ready : widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: _past.value ? C.text : C.muted))),
                      ]),
                    ),
                  ),
                ),
            ]);
          },
        ),
      );
}

class _RingDraw extends CustomPainter {
  const _RingDraw(this.v, this.color);
  final double v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawArc((Offset.zero & size).deflate(1), -math.pi / 2, math.pi * 2 * v, false, Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..color = color);

  @override
  bool shouldRepaint(_RingDraw o) => o.v != v || o.color != color;
}

class SidePull extends StatefulWidget {
  const SidePull({super.key, required this.onShift, required this.builder});
  final ValueChanged<int> onShift;
  final Widget Function(Animation<double> x) builder;

  @override
  State<SidePull> createState() => _SidePullState();
}

class _SidePullState extends State<SidePull> with SingleTickerProviderStateMixin {
  static const _far = 60.0;
  late final _x = AnimationController.unbounded(vsync: this, value: 0);
  double _raw = 0;
  bool _past = false;

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  void _drop(double v) {
    final flung = v.abs() > 400 && v.sign == _raw.sign;
    final go = flung || (_past && v * _raw.sign > -250), dir = _raw < 0 ? 1 : -1;
    _raw = 0;
    _past = false;
    if (go || reduceMotion) {
      _x.value = 0;
      if (go) widget.onShift(dir);
    } else {
      _x.animateWith(SpringSimulation(Spr.back, _x.value, 0, v * .4, snapToEnd: true));
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) {
          _x.stop();
          _raw = _x.value;
        },
        onHorizontalDragUpdate: (d) {
          _raw += d.delta.dx;
          _x.value = reduceMotion ? 0 : _raw.sign * 90 * (1 - math.exp(-_raw.abs() / 110));
          final past = _raw.abs() > _far;
          if (past != _past) {
            _past = past;
            HapticFeedback.selectionClick();
          }
        },
        onHorizontalDragEnd: (d) => _drop(d.primaryVelocity ?? 0),
        onHorizontalDragCancel: () => _drop(0),
        child: widget.builder(_x),
      );
}

class KeyboardPad extends StatefulWidget {
  const KeyboardPad({super.key, this.rest = 0, required this.child});

  final double rest;
  final Widget child;

  @override
  State<KeyboardPad> createState() => _KeyboardPadState();
}

class _KeyboardPadState extends State<KeyboardPad> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this, value: 0);
  double? _to;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(KeyboardPad old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    final to = math.max(widget.rest, MediaQuery.viewInsetsOf(context).bottom);
    if (to == _to) return;
    final jump = _to != null && (to - _to!).abs() > 90 && !reduceMotion;
    _to = to;
    if (jump) {
      _c.animateTo(to, duration: Mo.slow, curve: Mo.enter);
    } else {
      _c.value = to;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, child: widget.child, builder: (_, child) => Padding(padding: EdgeInsets.only(bottom: math.max(0, _c.value)), child: child));
}

class TouchRoom extends SingleChildRenderObjectWidget {
  const TouchRoom({super.key, this.on = true, required super.child});
  final bool on;

  @override
  RenderObject createRenderObject(BuildContext context) => _TouchRoom(on);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _TouchRoom).on = on;
}

class _TouchRoom extends RenderProxyBox {
  _TouchRoom(this.on);
  bool on;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!on || size.isEmpty || size.contains(position)) return super.hitTest(result, position: position);
    final room = Rect.fromCenter(center: size.center(Offset.zero), width: math.max(size.width, Sp.x3), height: math.max(size.height, Sp.x3));
    if (!room.contains(position)) return false;
    return super.hitTest(result, position: Offset(position.dx.clamp(0, size.width - .01), position.dy.clamp(0, size.height - .01)));
  }
}
