import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

class IslandShape {
  const IslandShape(this.body, this.radius, {this.bubble = 0});

  static const window = Size(680, 460);
  static const shoulder = 12.0;
  static const bubbleSize = Size(48, 36);
  static const bubbleGap = shoulder * 2 + 4;

  final Rect body;
  final double radius;

  final double bubble;

  static IslandShape centered(Size size, double radius, {double? width, double bubble = 0}) =>
      IslandShape(
        Rect.fromLTWH(((width ?? window.width) - size.width) / 2, 0, size.width, size.height),
        radius,
        bubble: bubble,
      );

  double get _shoulder => math.min(shoulder, body.height / 2);

  double get _corner =>
      math.max(0, math.min(radius, math.min(body.width / 2, body.height - _shoulder)));

  Rect get bubbleRect {
    final out = body.right + bubbleGap, hid = body.right - bubbleSize.width - 6;
    return Rect.fromLTWH(hid + (out - hid) * bubble, 0, bubbleSize.width, math.min(bubbleSize.height, body.height));
  }

  bool get hasBubble => bubble > .02;

  static void _drop(Path to, Rect b, double s, double r) => to
    ..moveTo(b.left - s, 0)
    ..arcToPoint(Offset(b.left, s), radius: Radius.circular(s))
    ..lineTo(b.left, b.bottom - r)
    ..arcToPoint(Offset(b.left + r, b.bottom), radius: Radius.circular(r), clockwise: false)
    ..lineTo(b.right - r, b.bottom)
    ..arcToPoint(Offset(b.right, b.bottom - r), radius: Radius.circular(r), clockwise: false)
    ..lineTo(b.right, s)
    ..arcToPoint(Offset(b.right + s, 0), radius: Radius.circular(s))
    ..close();

  Path path() {
    final p = Path();
    _drop(p, body, _shoulder, _corner);
    if (hasBubble) _drop(p, bubbleRect, _shoulder, bubbleRect.height / 2);
    return p;
  }

  Int32List region(double ratio) {
    final points = <double>[];
    void arc(Offset center, double radius, double from, double to) {
      const steps = 10;
      for (var i = 0; i <= steps; i++) {
        final angle = from + (to - from) * i / steps;
        points
          ..add(center.dx + radius * math.cos(angle))
          ..add(center.dy + radius * math.sin(angle));
      }
    }

    void drop(Rect rect, double corner) {
      final s = _shoulder, r = corner + 1, b = rect.inflate(1);
      points
        ..add(b.left - s)
        ..add(-2);
      arc(Offset(b.left - s, s), s, -math.pi / 2, 0);
      arc(Offset(b.left + r, b.bottom - r), r, math.pi, math.pi / 2);
      arc(Offset(b.right - r, b.bottom - r), r, math.pi / 2, 0);
      arc(Offset(b.right + s, s), s, math.pi, math.pi * 1.5);
      points
        ..add(b.right + s)
        ..add(-2);
    }

    drop(body, _corner);
    if (hasBubble) drop(bubbleRect, bubbleRect.height / 2);
    return Int32List.fromList([for (final v in points) (v * ratio).round()]);
  }

  static IslandShape cover(IslandShape a, IslandShape b) {
    final w = math.max(a.body.width, b.body.width), h = math.max(a.body.height, b.body.height);
    final x = a.body.center.dx;
    return IslandShape(
      Rect.fromLTRB(x - w / 2 - 8, 0, x + w / 2 + 8, h + 10),
      math.min(a.radius, b.radius),
      bubble: math.max(a.bubble, b.bubble) > .02 ? 1 : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is IslandShape && other.body == body && other.radius == radius && other.bubble == bubble;

  @override
  int get hashCode => Object.hash(body, radius, bubble);
}

class IslandMotion {
  IslandMotion(TickerProvider vsync, IslandShape at)
      : _w = AnimationController.unbounded(vsync: vsync, value: at.body.width),
        _h = AnimationController.unbounded(vsync: vsync, value: at.body.height),
        _r = AnimationController.unbounded(vsync: vsync, value: at.radius),
        _b = AnimationController.unbounded(vsync: vsync, value: at.bubble),
        target = at;

  final AnimationController _w, _h, _r, _b;
  IslandShape target;

  late final Listenable tick = Listenable.merge([_w, _h, _r, _b]);

  bool get moving => _w.isAnimating || _h.isAnimating || _r.isAnimating || _b.isAnimating;

  IslandShape shape(double width) => IslandShape.centered(
        Size(math.max(24, _w.value), math.max(8, _h.value)),
        math.max(0, _r.value),
        width: width,
        bubble: _b.value.clamp(0.0, 1.15),
      );

  void to(IslandShape next, SpringDescription spring, {bool jump = false, VoidCallback? onRest}) {
    target = next;
    var left = 0;
    void go(AnimationController c, double end, double slack) {
      if (jump) {
        c.value = end;
        return;
      }
      left++;
      c
          .animateWith(SpringSimulation(spring, c.value, end, c.velocity, snapToEnd: true, tolerance: Tolerance(distance: slack, velocity: slack * 10)))
          .whenComplete(() {
        if (--left == 0) onRest?.call();
      });
    }

    go(_w, next.body.width, .1);
    go(_h, next.body.height, .1);
    go(_r, next.radius, .1);
    go(_b, next.bubble, .004);
    if (jump) onRest?.call();
  }

  void dispose() {
    _w.dispose();
    _h.dispose();
    _r.dispose();
    _b.dispose();
  }
}

class IslandPainter extends CustomPainter {
  IslandPainter(this.motion, {this.ring}) : super(repaint: motion.tick);

  final IslandMotion motion;

  final Color? ring;

  @override
  void paint(Canvas canvas, Size size) {
    final path = motion.shape(size.width).path();
    canvas.drawPath(path, Paint()..color = Colors.black);
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring == null ? 1.6 : 3
        ..color = ring ?? Colors.white.withValues(alpha: .07),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(IslandPainter old) => old.ring != ring || old.motion != motion;
}

class IslandClip extends CustomClipper<Path> {
  IslandClip(this.motion) : super(reclip: motion.tick);
  final IslandMotion motion;

  @override
  Path getClip(Size size) => motion.shape(size.width).path();

  @override
  bool shouldReclip(IslandClip old) => old.motion != motion;
}
