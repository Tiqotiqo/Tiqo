
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../../app/tokens.dart';
import '../ascii/ascii_field.dart' show AsciiMotion;
import '../kit.dart' show reduceMotion;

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
