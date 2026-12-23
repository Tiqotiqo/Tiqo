import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../ui/motion/motion.dart' show brushStroke;
import '../theme.dart';

abstract final class Isl {
  static const tile = Dk.s1;
  static const tileHover = Dk.s4;
  static const text = Dk.text;
  static const muted = Dk.muted;
  static const faint = Dk.dim;
  static const off = Color(0x29FFFFFF);
  static const line = Color(0x17FFFFFF);
  static const fig = [FontFeature.tabularFigures()];

  static bool get still => AppState.instance.reduceMotion;

  static Color priority(Priority p) => switch (p) {
        Priority.high => Dk.red,
        Priority.medium => Dk.amber,
        Priority.low => Dk.blue,
        Priority.none => Dk.faint,
      };

  static Color paint(Color c) {
    final h = HSLColor.fromColor(c);
    return HSLColor.fromAHSL(1, h.hue, h.saturation < .15 ? .06 : (h.hue > 85 && h.hue < 172 ? .26 : .46), .7).toColor();
  }

  static Color ink(Color c) {
    final h = HSLColor.fromColor(c);
    return h.lightness >= .55 ? c : h.withLightness(.55 + h.lightness * .1).toColor();
  }
}

TextStyle islText(double size, {Color color = Isl.text, FontWeight w = FontWeight.w600, double? h}) =>
    TextStyle(color: color, fontSize: size, fontWeight: w, height: h, letterSpacing: Fs.track, fontFeatures: Isl.fig, decoration: TextDecoration.none);

class IslSwap extends StatelessWidget {
  const IslSwap({super.key, required this.child, this.align = Alignment.topCenter, this.blur = 7, this.scale = .96, this.shift = 0});
  final Widget child;
  final Alignment align;
  final double blur;
  final double scale;

  final double shift;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Isl.still ? Duration.zero : Mo.panel,
        reverseDuration: Isl.still ? Duration.zero : Mo.fast,
        switchInCurve: const Interval(.2, 1, curve: Mo.enter),
        switchOutCurve: Mo.enter,
        layoutBuilder: (cur, prev) => Stack(alignment: align, clipBehavior: Clip.none, children: [
          for (final p in prev) IgnorePointer(child: ExcludeSemantics(child: p)),
          ?cur,
        ]),
        transitionBuilder: (kid, a) => AnimatedBuilder(
          animation: a,
          child: kid,
          builder: (_, child) {
            final v = a.value.clamp(0.0, 1.0), b = (1 - v) * blur;
            final dx = (kid.key == this.child.key ? shift : -shift) * (1 - v);
            return Opacity(
              opacity: v,
              child: Transform.translate(
                offset: Offset(dx, 0),
                child: Transform.scale(
                alignment: align,
                scale: scale + (1 - scale) * v,
                child: ImageFiltered(enabled: b > .1, imageFilter: ImageFilter.blur(sigmaX: b, sigmaY: b, tileMode: TileMode.decal), child: child),
                ),
              ),
            );
          },
        ),
        child: child,
      );
}

class IslHover extends StatefulWidget {
  const IslHover({super.key, required this.builder, this.onTap, this.label, this.press = .97, this.focusable = true});
  final Widget Function(bool hover) builder;
  final VoidCallback? onTap;
  final String? label;
  final double press;
  final bool focusable;

  @override
  State<IslHover> createState() => _IslHoverState();
}

class _IslHoverState extends State<IslHover> {
  bool _over = false;
  bool _down = false;
  bool _focus = false;

  void _tap() => widget.onTap?.call();

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    return FocusableActionDetector(
      enabled: on && widget.focusable,
      mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
      onShowFocusHighlight: (v) => setState(() => _focus = v),
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _tap())},
      child: MouseRegion(
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = _down = false),
        child: Semantics(
          button: on,
          label: widget.label,
          child: GestureDetector(
            behavior: on ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
            onTapDown: on ? (_) => setState(() => _down = true) : null,
            onTapCancel: on ? () => setState(() => _down = false) : null,
            onTapUp: on ? (_) => setState(() => _down = false) : null,
            onTap: on ? _tap : null,
            child: AnimatedScale(
              scale: _down && !Isl.still ? widget.press : 1,
              duration: Mo.fast,
              curve: Mo.enter,
              child: widget.builder((_over || _focus) && on),
            ),
          ),
        ),
      ),
    );
  }
}

class IslWord extends StatelessWidget {
  const IslWord(this.label, {super.key, this.icon, required this.onTap, this.main = false, this.height = 32, this.size = Fs.base});
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool main;
  final double height;
  final double size;

  @override
  Widget build(BuildContext context) => IslHover(
        onTap: onTap,
        label: label,
        press: .95,
        builder: (h) {
          final ink = main || (h && onTap != null) ? Isl.text : (onTap == null ? Isl.faint : Isl.muted);
          return SizedBox(
            height: height,
            child: ExcludeSemantics(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: size + 1, color: ink), const SizedBox(width: 6)],
                Flexible(
                  child: AnimatedDefaultTextStyle(
                    duration: Mo.fast,
                    style: DefaultTextStyle.of(context).style.merge(islText(size, color: ink, w: FontWeight.w700)),
                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ]),
            ),
          );
        },
      );
}

class IslHead extends StatelessWidget {
  const IslHead({super.key, required this.over, required this.title, this.color = Isl.muted, this.icon, this.size = Fs.x2});
  final String over;
  final String title;
  final Color color;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (over.isNotEmpty)
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 6)],
            Flexible(child: Text(over, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.sm, color: color))),
          ]),
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(size, w: FontWeight.w700, h: 1.25).copyWith(letterSpacing: -.6)),
      ]);
}

class IslStroke extends StatelessWidget {
  const IslStroke(this.color, {super.key, this.dim = false});
  final Color color;
  final bool dim;

  @override
  Widget build(BuildContext context) => Container(
        width: 4,
        height: 18,
        decoration: BoxDecoration(color: Isl.paint(color).withValues(alpha: dim ? .4 : 1), borderRadius: BorderRadius.circular(2)),
      );
}

class IslRound extends StatelessWidget {
  const IslRound(this.icon, {super.key, required this.tip, required this.onTap, this.size = 28, this.filled = false, this.bare = false});
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;
  final double size;
  final bool filled;
  final bool bare;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        excludeFromSemantics: true,
        child: IslHover(
          onTap: onTap,
          label: tip,
          press: .92,
          builder: (h) => AnimatedContainer(
            duration: Mo.fast,
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? (h ? Colors.white : Dk.primary) : (h ? Dk.s7 : (bare ? Dk.s7.withValues(alpha: 0) : Dk.s4)),
            ),
            child: Icon(icon, size: size * (size > 48 ? .42 : .5), color: onTap == null ? Isl.faint : (filled ? Dk.onPrimary : Isl.text)),
          ),
        ),
      );
}

class IslRing extends StatelessWidget {
  const IslRing({super.key, required this.value, this.color = Isl.text, required this.size, required this.stroke, this.child});
  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value.clamp(0.0, 1.0)),
          duration: Isl.still ? Duration.zero : Mo.panel,
          curve: Mo.enter,
          builder: (_, v, child) => CustomPaint(painter: _RingPainter(v, color, stroke), child: Center(child: child)),
          child: child,
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.w);
  final double v;
  final Color color;
  final double w;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(w / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = Isl.off);
    if (v > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.w != w;
}

class IslDots extends StatelessWidget {
  const IslDots(this.value, {super.key, this.color = Isl.text, this.dot = 4, this.count});
  final double value;
  final Color color;
  final double dot;
  final int? count;

  @override
  Widget build(BuildContext context) => Semantics(
        value: '${(value * 100).round()} %',
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: value.clamp(0.0, 1.0)),
            duration: Isl.still ? Duration.zero : Mo.panel,
            curve: Mo.enter,
            builder: (_, v, _) => CustomPaint(size: Size(double.infinity, dot), painter: _DotsPainter(v, color, dot, count)),
          ),
        ),
      );
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.v, this.color, this.dot, this.count);
  final double v;
  final Color color;
  final double dot;
  final int? count;

  @override
  void paint(Canvas canvas, Size size) {
    final n = count ?? math.max(2, ((size.width + dot) / (dot * 2)).floor());
    final pitch = n < 2 ? 0.0 : (size.width - dot) / (n - 1);
    final lit = v * n;
    final p = Paint();
    for (var i = 0; i < n; i++) {
      p.color = Color.lerp(Isl.off, color, (lit - i).clamp(0.0, 1.0))!;
      canvas.drawCircle(Offset(dot / 2 + i * pitch, size.height / 2), dot / 2, p);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter o) => (o.v * 240).floor() != (v * 240).floor() || o.color != color || o.dot != dot || o.count != count;
}

class IslPick extends StatelessWidget {
  const IslPick(this.text, {super.key, required this.label, required this.on, required this.onTap});
  final String text;
  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: on,
        child: IslHover(
          onTap: onTap,
          label: label,
          press: .93,
          builder: (h) => ExcludeSemantics(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: on ? 1 : 0),
              duration: Isl.still ? Duration.zero : Mo.panel,
              curve: Mo.enter,
              builder: (_, v, child) => CustomPaint(foregroundPainter: _PickPainter(v, onTap == null ? Isl.faint : Isl.text), child: child),
              child: Container(
                height: 44,
                constraints: const BoxConstraints(minWidth: 52),
                alignment: Alignment.center,
                child: AnimatedDefaultTextStyle(
                  duration: Mo.fast,
                  style: DefaultTextStyle.of(context).style.merge(islText(Fs.x2, color: on ? (onTap == null ? Isl.muted : Isl.text) : (onTap == null ? Isl.off : (h ? Dk.text2 : Isl.muted)), w: FontWeight.w700)),
                  child: Text(text, maxLines: 1),
                ),
              ),
            ),
          ),
        ),
      );
}

class _PickPainter extends CustomPainter {
  _PickPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 5, l = size.width / 2 - 16, r = size.width / 2 + 17;
    final line = Path()
      ..moveTo(l, y + .8)
      ..cubicTo(l + 10, y - 1, r - 12, y + 1, r, y - 1);
    canvas.drawPath(brushStroke(line, t, 5, seed: 2), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PickPainter o) => o.t != t || o.color != color;
}

class IslTicks extends StatelessWidget {
  const IslTicks(this.value, {super.key, required this.count, this.color = Isl.text});
  final double value;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        value: '${(value * 100).round()} %',
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: value.clamp(0.0, 1.0)),
            duration: Isl.still ? Duration.zero : Mo.panel,
            curve: Mo.enter,
            builder: (_, v, _) => CustomPaint(size: const Size(double.infinity, 22), painter: _TicksPainter(v, math.max(1, count), color)),
          ),
        ),
      );
}

class _TicksPainter extends CustomPainter {
  _TicksPainter(this.v, this.count, this.color);
  final double v;
  final int count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 2.0;
    final p = Paint()
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    final pitch = (size.width - w) / count;
    final lit = v * count;
    for (var i = 0; i <= count; i++) {
      final x = w / 2 + i * pitch, k = v <= 0 ? 0.0 : (lit - i + 1).clamp(0.0, 1.0);
      final h = (i % 5 == 0 ? 18.0 : 10.0);
      p.color = Color.lerp(Isl.off, color, k)!;
      canvas.drawLine(Offset(x, size.height - w / 2), Offset(x, size.height - h), p);
    }
  }

  @override
  bool shouldRepaint(_TicksPainter o) => (o.v * o.count * 8).floor() != (v * count * 8).floor() || o.count != count || o.color != color;
}

class IslDot extends StatelessWidget {
  const IslDot(this.color, {super.key, this.size = 7});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: Isl.ink(color))));
}

class IslRule extends StatelessWidget {
  const IslRule({super.key});

  @override
  Widget build(BuildContext context) => Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 6), color: Isl.line);
}
