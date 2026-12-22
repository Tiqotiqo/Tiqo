import 'ai/ask_tiqo.dart' show askTiqo;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../app/nav.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import 'focus/focus_view.dart';
import 'common.dart' show Entrance, Pressable;
import 'kit.dart';
import '../app/lang.dart';

export 'tiqo/tiqo_pet.dart' show MascotPet;

enum TiqoMood { idle, wave, walk, happy, think, sleep, focus, dance, look, love, stretch, read, held, dizzy }

bool get mascotOn => AppState.instance.setting('mascot', true);

abstract final class MascotMotion {
  static bool inTests = false;
  static bool asleep(int hour) => hour >= 23 || hour < 7;
  static bool get on => !reduceMotion && (inTests || kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST'));
}

/// Dónde está el dedo o el ratón, para que Tiqo mire hacia allí.
abstract final class TiqoGaze {
  static Offset? at;
  static DateTime last = DateTime.now();
  static int _users = 0;

  static void _route(PointerEvent e) {
    if (e is PointerHoverEvent || e is PointerDownEvent || e is PointerMoveEvent) {
      at = e.position;
      last = DateTime.now();
    }
  }

  static void join() {
    if (_users++ == 0) GestureBinding.instance.pointerRouter.addGlobalRoute(_route);
  }

  static void leave() {
    if (--_users == 0) GestureBinding.instance.pointerRouter.removeGlobalRoute(_route);
  }

  static Duration get still => DateTime.now().difference(last);
}

class Mascot extends StatefulWidget {
  const Mascot({super.key, this.mood = TiqoMood.idle, this.size = 120, this.tint = C.violet, this.flip = false, this.glance});
  final TiqoMood mood;
  final bool flip;
  final double size;
  final Color tint;

  /// Hacia dónde mira (-1 a 1 en cada eje). Sin él, sigue el dedo o el ratón.
  final Offset? glance;

  @override
  State<Mascot> createState() => _MascotState();
}

class _Beat {
  double t = .8, blend = 1, was = 0;
  TiqoMood from = TiqoMood.idle;
  Offset gaze = Offset.zero;
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier<int>(0);
  final _beat = _Beat();
  double _now = 0;
  double _base = -.8;
  double _shown = -1;

  @override
  void initState() {
    super.initState();
    TiqoGaze.join();
    _ticker = createTicker((e) {
      _now = e.inMicroseconds / 1e6;
      if (_now - _shown < 1 / 30) return;
      final dt = (_now - _shown).clamp(0.0, .1);
      _shown = _now;
      _beat
        ..t = _now - _base
        ..was += dt
        ..blend = math.min(1, _beat.blend + dt / .26)
        ..gaze += (_aim() - _beat.gaze) * math.min(1, dt * 9);
      _time.value++;
    });
    if (MascotMotion.on) _ticker.start();
  }

  Offset _aim() {
    final g = widget.glance;
    if (g != null) return widget.flip ? Offset(-g.dx, g.dy) : g;
    final at = TiqoGaze.at;
    if (at == null || TiqoGaze.still.inMilliseconds > 3500) return Offset.zero;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return Offset.zero;
    final d = at - box.localToGlobal(Offset(widget.size * .4, widget.size * .65));
    if (d.distance < 2) return Offset.zero;
    final v = d / d.distance * (d.distance / 140).clamp(0.0, 1.0);
    return widget.flip ? Offset(-v.dx, v.dy) : v;
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    if (old.mood == widget.mood) return;
    _beat
      ..from = old.mood
      ..was = _beat.t
      ..blend = _ticker.isActive ? 0 : 1;
    _base = _now;
    _beat.t = _ticker.isActive ? 0 : .8;
  }

  @override
  void dispose() {
    TiqoGaze.leave();
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Transform.flip(
        flipX: widget.flip,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _MascotPainter(widget.mood, widget.tint, _beat, _time),
        ),
      ),
    );
  }
}

class _Pose {
  double dy = 0, rot = 0, sx = 1, sy = 1, shadow = 1;
  double footL = 0, footR = 0, footLa = 0, footRa = 0;

  _Pose mix(_Pose o, double k) {
    double l(double a, double b) => a + (b - a) * k;
    return _Pose()
      ..dy = l(dy, o.dy)
      ..rot = l(rot, o.rot)
      ..sx = l(sx, o.sx)
      ..sy = l(sy, o.sy)
      ..shadow = l(shadow, o.shadow)
      ..footL = l(footL, o.footL)
      ..footR = l(footR, o.footR)
      ..footLa = l(footLa, o.footLa)
      ..footRa = l(footRa, o.footRa);
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter(this.mood, this.tint, this.beat, Listenable time) : super(repaint: time);
  final TiqoMood mood;
  final Color tint;
  final _Beat beat;

  static final Path body = Path()
    ..moveTo(136, 512)
    ..cubicTo(122, 420, 214, 352, 294, 392)
    ..cubicTo(336, 413, 372, 446, 396, 462)
    ..cubicTo(410, 471, 424, 470, 436, 458)
    ..cubicTo(530, 368, 642, 252, 718, 178)
    ..cubicTo(786, 112, 924, 150, 906, 258)
    ..cubicTo(898, 312, 756, 556, 636, 724)
    ..cubicTo(566, 822, 470, 890, 370, 874)
    ..cubicTo(270, 858, 206, 790, 178, 702)
    ..cubicTo(156, 632, 140, 576, 136, 512)
    ..close();

  static const _ink = Color(0xFF0D0C13);
  static const _eyeL = Offset(350, 676);
  static const _eyeR = Offset(494, 658);
  static const _pivot = Offset(420, 890);

  _Pose _pose(TiqoMood mood, double t) {
    final p = _Pose();
    switch (mood) {
      case TiqoMood.idle:
        final a = math.sin(t * math.pi * 2 / 3.2);
        p.dy = a * 6;
        p.sy = 1 + .015 * a;
        p.sx = 1 - .01 * a;
      case TiqoMood.wave:
        final a = math.sin(t * math.pi * 2 / 1.6);
        p.rot = a * 8;
        p.dy = -a.abs() * 8;
      case TiqoMood.walk:
        final a = math.sin(t * math.pi * 2 / .9);
        p.rot = a * 6;
        p.dy = -a.abs() * 16;
        p.footL = math.max(0, a) * 28;
        p.footR = math.max(0, -a) * 28;
        p.footLa = -18 - a * 10;
        p.footRa = 10 - a * 10;
      case TiqoMood.happy:
        final q = (t % 1.1) / 1.1;
        final h = math.sin(math.pi * q);
        p.dy = -110 * h;
        p.sy = 1 + .07 * (h - .35);
        p.sx = 1 - .05 * (h - .35);
        p.rot = 4 * math.sin(math.pi * 2 * q);
        p.shadow = 1 - .35 * h;
        p.footLa = 24 * h;
        p.footRa = -24 * h;
        p.footL = 10 * h;
        p.footR = 10 * h;
      case TiqoMood.think:
        p.rot = -5 + math.sin(t * math.pi * 2 / 3) * 1.5;
        p.dy = math.sin(t * math.pi * 2 / 3) * 3;
      case TiqoMood.sleep:
        final a = math.sin(t * math.pi * 2 / 3.6);
        p.rot = 7;
        p.dy = 6;
        p.sy = 1 + .025 * a;
        p.sx = 1 - .012 * a;
      case TiqoMood.focus:
        p.rot = -3;
        p.dy = math.sin(t * math.pi * 2 / 2.4) * 3;
      case TiqoMood.dance:
        final a = math.sin(t * math.pi * 2 / .7);
        final hop = math.sin(t * math.pi * 2 / .35).abs();
        p.rot = a * 12;
        p.dy = -hop * 34;
        p.sx = 1 + .03 * hop;
        p.sy = 1 - .03 * hop;
        p.footL = math.max(0, a) * 22;
        p.footR = math.max(0, -a) * 22;
        p.footLa = -20 * a;
        p.footRa = -20 * a;
      case TiqoMood.look:
        final a = math.sin(t * math.pi * 2 / 3.2);
        p.rot = a * 3;
        p.dy = math.sin(t * math.pi * 2 / 1.6) * 2;
      case TiqoMood.love:
        final a = math.sin(t * math.pi * 2 / 1.2);
        p.rot = a * 4;
        p.dy = -a.abs() * 6;
        p.sx = 1 + .02 * a.abs();
      case TiqoMood.stretch:
        final q = (t % 2.6) / 2.6;
        final up = math.sin(math.pi * math.min(1, q * 1.6)).clamp(0.0, 1.0);
        p.sy = 1 + .14 * up;
        p.sx = 1 - .07 * up;
        p.rot = math.sin(t * math.pi * 2 / 2.6) * 2;
      case TiqoMood.read:
        p.rot = -2 + math.sin(t * math.pi * 2 / 5) * 1.5;
        p.dy = math.sin(t * math.pi * 2 / 3.4) * 3;
      case TiqoMood.held:
        final a = math.sin(t * math.pi * 2 / .5);
        p.sy = 1.06;
        p.sx = .96;
        p.shadow = 0;
        p.footL = -26 - a * 12;
        p.footR = -26 + a * 12;
        p.footLa = 24 * a;
        p.footRa = -24 * a;
      case TiqoMood.dizzy:
        final k = math.exp(-t * 1.4);
        p.rot = math.sin(t * math.pi * 2 / .8) * 11 * k;
        p.sy = 1 - .05 * k;
        p.sx = 1 + .05 * k;
    }
    return p;
  }

  void _oval(Canvas c, Offset o, double rx, double ry, double deg, Paint paint) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(deg * math.pi / 180);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), paint);
    c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = beat.t;
    final k = Mo.enter.transform(beat.blend);
    final now = _pose(mood, t);
    final pose = k >= 1 ? now : _pose(beat.from, beat.was).mix(now, k);
    pose.rot += beat.gaze.dx * 2.5;
    canvas.save();
    canvas.scale(size.width / 1100);
    canvas.translate(0, 60);

    if (pose.shadow > .02) {
      _oval(canvas, const Offset(420, 935), 250 * pose.shadow, 30, 0,
          Paint()
            ..color = tint.withValues(alpha: .22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));
    }

    canvas.save();
    canvas.translate(_pivot.dx, _pivot.dy + pose.dy);
    canvas.rotate(pose.rot * math.pi / 180);
    canvas.scale(pose.sx, pose.sy);
    canvas.translate(-_pivot.dx, -_pivot.dy);

    final feet = Paint()..color = _ink;
    _oval(canvas, Offset(330, 878 - pose.footL), 50, 30, pose.footLa, feet);
    _oval(canvas, Offset(446, 874 - pose.footR), 50, 30, pose.footRa, feet);

    canvas.drawPath(
        body,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xFF22212E), Color(0xFF0D0C13), Color(0xFF060509)],
            stops: [0, .55, 1],
          ).createShader(Rect.fromCircle(center: const Offset(435, 365), radius: 700)));

    canvas.save();
    canvas.clipPath(body);
    canvas.drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 56
          ..color = tint.withValues(alpha: .85)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));
    canvas.drawLine(
        const Offset(760, 190),
        const Offset(520, 430),
        Paint()
          ..strokeWidth = 30
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: .14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    canvas.restore();

    // El gesto cambia detrás de un parpadeo: se cierran los ojos de antes y se abren los nuevos.
    final b = beat.blend;
    if (b < 1) {
      final open = (b < .45 ? 1 - b / .45 : (b - .45) / .55).clamp(.06, 1.0);
      canvas.save();
      canvas.translate(422, 667);
      canvas.scale(1, open);
      canvas.translate(-422, -667);
      _eyes(canvas, b < .45 ? beat.from : mood, b < .45 ? beat.was : t);
      canvas.restore();
    } else {
      _eyes(canvas, mood, t);
    }
    if (mood == TiqoMood.read) _glasses(canvas, k);
    if (mood == TiqoMood.sleep) _cap(canvas, t, k);
    _extras(canvas, t);
    canvas.restore();
    canvas.restore();
  }

  void _glasses(Canvas canvas, double k) {
    canvas.save();
    canvas.translate(0, -90 * (1 - k));
    canvas.translate(422, 667);
    canvas.rotate(10 * math.pi / 180);
    canvas.translate(-422, -667);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(tint, Colors.white, .55)!.withValues(alpha: k);
    for (final e in [_eyeL, _eyeR]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: e, width: 126, height: 156), const Radius.circular(58)), p);
    }
    canvas.restore();
  }

  void _cap(Canvas canvas, double t, double k) {
    canvas.save();
    canvas.translate(806, 200);
    canvas.rotate((38 + math.sin(t * math.pi * 2 / 3.6) * 3) * math.pi / 180);
    canvas.scale(k);
    final cloth = Paint()..color = Color.lerp(tint, C.s7, .35)!;
    canvas.drawPath(
        Path()
          ..moveTo(-108, 10)
          ..quadraticBezierTo(-70, -170, 60, -190)
          ..quadraticBezierTo(150, -196, 168, -96)
          ..quadraticBezierTo(104, -118, 108, 10)
          ..close(),
        cloth);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-124, -12, 248, 48), const Radius.circular(24)), Paint()..color = const Color(0xFFE9E8EE));
    canvas.drawCircle(const Offset(170, -84), 30, Paint()..color = const Color(0xFFE9E8EE));
    canvas.restore();
  }

  void _eyes(Canvas canvas, TiqoMood mood, double t) {
    canvas.save();
    canvas.translate(422, 667);
    canvas.rotate(10 * math.pi / 180);
    canvas.translate(-422, -667);
    if (mood != TiqoMood.sleep && mood != TiqoMood.look) canvas.translate(beat.gaze.dx * 34, beat.gaze.dy * 30);
    final white = Paint()..color = Colors.white;
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final b = t % 4.3;
    final blink = b < .16 ? math.sin(b / .16 * math.pi) : 0.0;
    final ry = 86 * (1 - .92 * blink);
    switch (mood) {
      case TiqoMood.happy || TiqoMood.wave || TiqoMood.dance:
        line.strokeWidth = 30;
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawPath(
              Path()
                ..moveTo(e.dx - 44, e.dy + 14)
                ..quadraticBezierTo(e.dx, e.dy - 50, e.dx + 44, e.dy + 14),
              line);
        }
      case TiqoMood.sleep:
        line.strokeWidth = 22;
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawPath(
              Path()
                ..moveTo(e.dx - 44, e.dy - 6)
                ..quadraticBezierTo(e.dx, e.dy + 34, e.dx + 44, e.dy - 6),
              line);
        }
      case TiqoMood.think:
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawOval(Rect.fromCenter(center: e + const Offset(16, -22), width: 100, height: ry * 1.86), white);
        }
      case TiqoMood.look:
        final q = (t % 3.2) / 3.2;
        final dx = q < .25 ? -28.0 : (q < .5 ? 0.0 : (q < .75 ? 28.0 : 0.0));
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawOval(Rect.fromCenter(center: e + Offset(dx, -4), width: 100, height: ry * 1.9), white);
        }
      case TiqoMood.love:
        final k = 1 + .08 * math.sin(t * math.pi * 2 / .6);
        for (final e in [_eyeL, _eyeR]) {
          canvas.save();
          canvas.translate(e.dx, e.dy);
          canvas.scale(k);
          canvas.drawPath(
              Path()
                ..moveTo(0, 46)
                ..cubicTo(-80, -6, -46, -70, 0, -26)
                ..cubicTo(46, -70, 80, -6, 0, 46)
                ..close(),
              Paint()..color = const Color(0xFFFF6B8B));
          canvas.restore();
        }
      case TiqoMood.stretch:
        line.strokeWidth = 24;
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawLine(e + const Offset(-40, 0), e + const Offset(40, 0), line);
        }
      case TiqoMood.held:
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawCircle(e, 62, white);
        }
      case TiqoMood.dizzy when t < 1.5:
        line.strokeWidth = 20;
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawLine(e + const Offset(-34, -34), e + const Offset(34, 34), line);
          canvas.drawLine(e + const Offset(34, -34), e + const Offset(-34, 34), line);
        }
      case TiqoMood.read:
        final q = (t % 2.6) / 2.6;
        final dx = q < .8 ? -18 + 36 * q / .8 : 18 - 36 * (q - .8) / .2;
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawOval(Rect.fromCenter(center: e + Offset(dx, 12), width: 78, height: ry * 1.24), white);
        }
      case TiqoMood.focus:
        for (final (i, e) in [_eyeL, _eyeR].indexed) {
          canvas.save();
          canvas.translate(e.dx, e.dy);
          canvas.rotate((i == 0 ? -20 : 4) * math.pi / 180);
          canvas.clipRect(const Rect.fromLTWH(-90, -30, 180, 200));
          canvas.rotate(-(i == 0 ? -20 : 4) * math.pi / 180);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 108, height: ry * 2), white);
          canvas.restore();
        }
      default:
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawOval(Rect.fromCenter(center: e, width: 108, height: ry * 2), white);
        }
    }
    canvas.restore();
  }

  void _extras(Canvas canvas, double t) {
    final soft = Color.lerp(tint, Colors.white, .45)!;
    switch (mood) {
      case TiqoMood.happy:
        for (final (x, y, s, o) in [(900.0, 120.0, 1.1, 0.0), (970.0, 300.0, .6, .33), (800.0, 60.0, .5, .66)]) {
          final k = .55 + .45 * math.sin((t / 1.1 + o) * math.pi * 2);
          canvas.save();
          canvas.translate(x, y);
          canvas.scale(s * k);
          canvas.drawPath(
              Path()
                ..moveTo(0, -40)
                ..quadraticBezierTo(6, -6, 40, 0)
                ..quadraticBezierTo(6, 6, 0, 40)
                ..quadraticBezierTo(-6, 6, -40, 0)
                ..quadraticBezierTo(-6, -6, 0, -40)
                ..close(),
              Paint()..color = soft);
          canvas.restore();
        }
      case TiqoMood.sleep:
        for (var i = 0; i < 3; i++) {
          final q = (t / 2.4 + i / 3) % 1;
          final a = math.sin(math.pi * q);
          final s = 18 + 22 * q;
          final o = Offset(880 + 60 * q, 170 - 210 * q);
          canvas.drawPath(
              Path()
                ..moveTo(o.dx - s, o.dy - s)
                ..lineTo(o.dx + s, o.dy - s)
                ..lineTo(o.dx - s, o.dy + s)
                ..lineTo(o.dx + s, o.dy + s),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 12
                ..strokeCap = StrokeCap.round
                ..strokeJoin = StrokeJoin.round
                ..color = soft.withValues(alpha: a));
        }
      case TiqoMood.love:
        for (var i = 0; i < 3; i++) {
          final q = (t / 1.8 + i / 3) % 1;
          final a = math.sin(math.pi * q);
          canvas.save();
          canvas.translate(860 + 70 * i + 20 * math.sin(q * 6), 260 - 240 * q);
          canvas.scale(.5 + .3 * i / 2);
          canvas.drawPath(
              Path()
                ..moveTo(0, 46)
                ..cubicTo(-80, -6, -46, -70, 0, -26)
                ..cubicTo(46, -70, 80, -6, 0, 46)
                ..close(),
              Paint()..color = const Color(0xFFFF6B8B).withValues(alpha: a));
          canvas.restore();
        }
      case TiqoMood.dance:
        for (var i = 0; i < 2; i++) {
          final q = (t / .7 + i / 2) % 1;
          final a = math.sin(math.pi * q);
          final o = Offset(i == 0 ? 120 : 900, 220 - 120 * q);
          canvas.drawCircle(o, 10 + 8 * a, Paint()..color = soft.withValues(alpha: a));
          canvas.drawLine(o, o + const Offset(0, -70), Paint()
            ..strokeWidth = 10
            ..strokeCap = StrokeCap.round
            ..color = soft.withValues(alpha: a));
        }
      case TiqoMood.think:
        for (var i = 0; i < 3; i++) {
          final q = ((t * 1.2) - i * .25) % 1.5;
          final a = q < 1 ? math.sin(math.pi * q) : 0.0;
          canvas.drawCircle(Offset(960.0 + i * 46, 170.0 - i * 50), 14.0 + i * 6, Paint()..color = soft.withValues(alpha: .25 + .75 * a));
        }
      default:
    }
  }

  @override
  bool shouldRepaint(_MascotPainter o) => o.mood != mood || o.tint != tint || o.beat != beat;
}

abstract final class MascotCheer {
  static final cue = ValueNotifier<int>(0);
  static void fire() {
    if (mascotOn) cue.value++;
  }
}

abstract final class MascotStage {
  static final zen = ValueNotifier<bool>(false);
}

abstract final class MascotPoke {
  static final cue = ValueNotifier<int>(0);
  static void fire() => cue.value++;
}

final _lineRnd = math.Random();

String mascotLine() {
  final s = AppState.instance;
  final now = DateTime.now();
  final h = now.hour;
  final open = s.tasksFor(const Sel.smart(SmartList.today)).where((t) => t.isOpen).length;
  final done = s.tasks.values.where((t) => t.completedAt != null && dateOnly(t.completedAt!) == dateOnly(now)).length;
  final lines = <String>[
    if (FocusController.instance.running) ...[tr('Shh, we\'re focusing.', 'Shh, estamos concentrados.'), tr('You do your thing, I\'ll watch the clock.', 'Tú a lo tuyo, yo vigilo el reloj.')],
    if (h >= 23 || h < 6) ...[tr('It\'s late… leave it for tomorrow?', 'Es tarde… ¿lo dejamos para mañana?'), tr('Zzz… oh, hi.', 'Zzz… ah, hola.')],
    if (h >= 6 && h < 12) ...[tr('Good morning!', '¡Buenos días!'), tr('Coffee, then the first task.', 'Café y a por la primera tarea.')],
    if (h >= 12 && h < 20) ...[tr('How\'s the afternoon going?', '¿Qué tal va la tarde?'), tr('One more step and done.', 'Un paso más y listo.')],
    if (open == 0) ...[tr('Nothing pending today. Nice!', 'Nada pendiente para hoy. ¡Bien!'), tr('Today is all clear.', 'Hoy está todo limpio.')] else ...[
      open == 1 ? tr('1 task left today.', 'Te queda 1 tarea hoy.') : tr('$open tasks left today.', 'Te quedan $open tareas hoy.'),
      tr('Start with the smallest one.', 'Empieza por la más pequeña.'),
    ],
    if (done > 0) done == 1 ? tr('1 done today already.', 'Ya llevas 1 hecha hoy.') : tr('$done done today already. That\'s it!', 'Ya llevas $done hechas hoy. ¡Así!'),
    tr('Hi! I\'m Tiqo.', '¡Hola! Soy Tiqo.'),
    tr('Drag me and I\'ll sit wherever you want. Throw me and I fly.', 'Arrástrame y me siento donde quieras. Si me lanzas, vuelo.'),
  ];
  return lines[_lineRnd.nextInt(lines.length)];
}

class MascotBubble extends StatelessWidget {
  const MascotBubble({super.key, required this.text, this.action, this.onAction, this.onClose, this.width = 250});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final VoidCallback? onClose;
  final double width;

  Widget _tap(String label, bool main, VoidCallback? onTap) => Semantics(
        button: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Pressable(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: main ? C.text : null, borderRadius: BorderRadius.circular(999)),
              child: Text(label, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: main ? C.s1 : C.muted)),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(maxWidth: width),
          padding: EdgeInsets.fromLTRB(14, 10, action == null ? 14 : 10, action == null ? 10 : 10),
          decoration: BoxDecoration(
            color: C.s7,
            borderRadius: BorderRadius.circular(R.xl),
            border: Border.all(color: C.line),
            boxShadow: Sh.float,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text, height: 1.35)),
            if (action != null) ...[
              const SizedBox(height: Sp.sm + 2),
              Row(mainAxisSize: MainAxisSize.min, children: [
                _tap(action!, true, onAction),
                const SizedBox(width: 2),
                _tap(tr('Not now', 'Ahora no'), false, onClose),
              ]),
            ],
          ]),
        ),
      );
}

TiqoMood tiqoRest(Dest d) {
  final h = DateTime.now().hour;
  if (MascotMotion.asleep(h)) return TiqoMood.sleep;
  return switch (d) {
    Dest.notes || Dest.study || Dest.files || Dest.library => TiqoMood.read,
    Dest.ai || Dest.canvas => TiqoMood.think,
    Dest.focus => TiqoMood.focus,
    Dest.habits || Dest.stats => TiqoMood.wave,
    _ => TiqoMood.idle,
  };
}

/// Tiqo quieto en un sitio, pero atento: celebra, se concentra contigo y duerme de noche.
class LiveMascot extends StatefulWidget {
  const LiveMascot({super.key, required this.size});
  final double size;

  @override
  State<LiveMascot> createState() => LiveMascotState();
}

class LiveMascotState extends State<LiveMascot> {
  TiqoMood? _react;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    MascotCheer.cue.addListener(_cheer);
  }

  @override
  void dispose() {
    MascotCheer.cue.removeListener(_cheer);
    super.dispose();
  }

  void _cheer() => play(TiqoMood.happy, 1650);

  void poke() => play(const [TiqoMood.wave, TiqoMood.happy, TiqoMood.dance, TiqoMood.love][_gen % 4], 1800);

  void play(TiqoMood m, int ms) {
    if (!mounted) return;
    final g = ++_gen;
    setState(() => _react = m);
    Future.delayed(Duration(milliseconds: ms), () {
      if (mounted && g == _gen) setState(() => _react = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final focus = context.select<FocusController, bool>((f) => f.running);
    final h = DateTime.now().hour;
    return Mascot(mood: _react ?? (focus ? TiqoMood.focus : (MascotMotion.asleep(h) && TiqoGaze.still.inSeconds > 60 ? TiqoMood.sleep : TiqoMood.idle)), size: widget.size);
  }
}

class MascotBadge extends StatefulWidget {
  const MascotBadge({super.key, this.size = 40});
  final double size;

  @override
  State<MascotBadge> createState() => _MascotBadgeState();
}

class _MascotBadgeState extends State<MascotBadge> {
  final _face = GlobalKey<LiveMascotState>();
  final _tip = OverlayPortalController();
  final _link = LayerLink();
  String _say = '';
  int _sayGen = 0;

  void _talk() {
    final g = ++_sayGen;
    setState(() => _say = mascotLine());
    _tip.show();
    Future.delayed(const Duration(milliseconds: 2800), () {
      if (mounted && g == _sayGen) _tip.hide();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!context.select<AppState, bool>((s) => s.setting('mascot', true))) return const SizedBox.shrink();
    return Tooltip(
      message: tr('Ask Tiqo', 'Pídeselo a Tiqo'),
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _face.currentState?.poke();
            askTiqo(Nav.instance.navigatorKey.currentContext ?? context);
          },
          onLongPress: _talk,
          child: CompositedTransformTarget(
            link: _link,
            child: OverlayPortal(
              controller: _tip,
              overlayChildBuilder: (_) => Positioned(
                left: 0,
                top: 0,
                child: CompositedTransformFollower(
                  link: _link,
                  targetAnchor: Alignment.centerRight,
                  followerAnchor: Alignment.centerLeft,
                  offset: const Offset(8, 0),
                  child: IgnorePointer(child: Entrance(offset: 6, child: MascotBubble(text: _say))),
                ),
              ),
              child: LiveMascot(key: _face, size: widget.size),
            ),
          ),
        ),
      ),
    );
  }
}
