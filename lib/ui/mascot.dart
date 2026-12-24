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
import 'motion/motion.dart' show BlurIn;
import '../app/lang.dart';
import 'tiqo/tiqo_talk.dart' show TiqoTalk;

export 'tiqo/tiqo_pet.dart' show MascotPet;

enum TiqoMood { idle, wave, walk, happy, think, sleep, focus, dance, look, love, stretch, read, held, dizzy, listen, talk, hungry, eat, point, write, proud, scared, laugh }

bool get mascotOn => AppState.instance.setting('mascot', true);

abstract final class MascotMotion {
  static bool inTests = false;
  static bool asleep(int hour) => hour >= 23 || hour < 7;
  static bool get on => !reduceMotion && (inTests || kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST'));
}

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

class MascotTouch extends ChangeNotifier {
  double _push = 0, _side = 0;
  bool _down = false, _eye = false, _flying = false;

  void press({double side = 0, bool eye = false}) {
    _down = true;
    _eye = eye;
    _side = side;
    notifyListeners();
  }

  void lift() {
    _down = _eye = false;
    _side = 0;
    notifyListeners();
  }

  void bump(double v) {
    _push += v;
    notifyListeners();
  }

  void fly(bool on) => _flying = on;

  double _take() {
    final v = _push;
    _push = 0;
    return v;
  }
}

class Mascot extends StatefulWidget {
  Mascot({super.key, this.mood = TiqoMood.idle, this.size = 120, Color? tint, this.flip = false, this.glance, this.level, this.touch}) : tint = tint ?? C.violet;
  final TiqoMood mood;
  final bool flip;
  final double size;
  final Color tint;

  final Offset? glance;

  final ValueListenable<double>? level;
  final MascotTouch? touch;

  @override
  State<Mascot> createState() => _MascotState();
}

class _Beat {
  double t = .8, blend = 1, was = 0;
  TiqoMood from = TiqoMood.idle;
  Offset gaze = Offset.zero;
  double loud = 0;

  double squash = 0, squashV = 0, lean = 0, leanV = 0, rot = 0, wince = 0, air = 0;

  void spring(double dt, double turned, double aim, double side) {
    for (var left = dt; left > 0; left -= .012) {
      final h = math.min(left, .012);
      squashV += ((aim - squash) * 420 - squashV * 15) * h;
      squash = (squash + squashV * h).clamp(-.3, .34);
      leanV += ((side - lean) * 150 - leanV * 8.5) * h;
      lean = (lean + leanV * h).clamp(-.32, .32);
    }
    leanV -= turned * .055;
  }
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier<int>(0);
  final _beat = _Beat();
  double _now = 0;
  double _base = -.8;
  double _shown = -1;
  final _seed = math.Random().nextInt(1000);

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
        ..gaze += (_aim() - _beat.gaze) * math.min(1, dt * 9)
        ..loud += ((widget.level?.value ?? 0) - _beat.loud) * math.min(1, dt * 14);
      final touch = widget.touch, rot = _posed(widget.mood, _beat, _beat.t).rot;
      if (touch != null) _beat.squashV += touch._take();
      _beat
        ..spring(dt, _beat.blend < 1 ? 0 : (rot - _beat.rot).clamp(-6, 6), touch != null && touch._down ? .2 : 0, touch?._side ?? 0)
        ..rot = rot
        ..air += ((touch?._flying ?? false ? 1.0 : 0.0) - _beat.air) * math.min(1, dt * 22)
        ..wince += ((touch?._eye ?? false ? 1.0 : 0.0) - _beat.wince) * math.min(1, dt * 16);
      _time.value++;
    });
    if (MascotMotion.on) _ticker.start();
  }

  Offset _aim() {
    final g = widget.glance;
    if (g != null) return widget.flip ? Offset(-g.dx, g.dy) : g;
    final at = TiqoGaze.at;
    if (at == null || TiqoGaze.still.inMilliseconds > 3500) return _wander();
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return Offset.zero;
    final d = at - box.localToGlobal(Offset(widget.size * .4, widget.size * .65));
    if (d.distance < 2) return Offset.zero;
    final v = d / d.distance * (d.distance / 140).clamp(0.0, 1.0);
    return widget.flip ? Offset(-v.dx, v.dy) : v;
  }

  Offset _wander() {
    final n = (_now / 1.7).floor() * 37 + _seed, a = (math.sin(n * 12.9898) * 43758.5453) % 1, b = (math.sin(n * 78.233) * 12543.123) % 1;
    return a < .45 ? Offset.zero : Offset((a - .72) * 2.4, (b - .5) * .9);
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
    if (_ticker.isActive) _beat.squashV += 1.6;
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

_Pose _posed(TiqoMood mood, _Beat beat, double t) {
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
    case TiqoMood.listen:
      p.rot = 8 + math.sin(t * math.pi * 2 / 3.4) * 1.5 + beat.loud * 4;
      p.dy = -beat.loud * 12;
      p.sy = 1 + .02 * beat.loud;
    case TiqoMood.talk:
      p.rot = math.sin(t * math.pi * 2 / 1.7) * 3;
      p.dy = -_mouth(mood, beat, t).$1 * 10;
    case TiqoMood.hungry:
      final a = math.sin(t * math.pi * 2 / .8);
      p.sy = 1.05 + .015 * a;
      p.sx = .97;
      p.rot = -3;
    case TiqoMood.eat:
      final a = math.sin(t * math.pi * 2 / .42).abs();
      p.sy = 1 - .05 * a;
      p.sx = 1 + .035 * a;
      p.dy = 4 * a;
    case TiqoMood.point:
      final a = math.sin(t * math.pi * 2 / 1.1).abs();
      p.rot = 15 + 4 * a;
      p.footLa = -8;
    case TiqoMood.write:
      p.rot = -4 + math.sin(t * math.pi * 2 / .56) * 1.2;
      p.dy = 4;
    case TiqoMood.proud:
      final a = math.sin(t * math.pi * 2 / 2.2);
      p.sy = 1.05 + .012 * a;
      p.sx = 1.045;
      p.rot = -5;
      p.dy = -3;
    case TiqoMood.scared:
      p.rot = -7 + math.sin(t * 58) * 1.3;
      p.sy = 1.08;
      p.sx = .94;
      p.footLa = -14;
      p.footRa = 14;
    case TiqoMood.laugh:
      final a = math.sin(t * math.pi * 2 / .3).abs();
      p.dy = -a * 14;
      p.rot = math.sin(t * math.pi * 2 / 1.1) * 7;
      p.sy = 1 - .035 * a;
      p.sx = 1 + .025 * a;
  }
  return p;
}

(double, double) _mouth(TiqoMood mood, _Beat beat, double t) => switch (mood) {
      TiqoMood.talk => (math.max(beat.loud, .12 + .75 * (.5 + .5 * math.sin(t * 15.7)) * (.5 + .5 * math.sin(t * 6.1 + 1)).clamp(.15, 1.0)), 62.0),
      TiqoMood.hungry => (.86 + .1 * math.sin(t * math.pi * 2 / .8), 92.0),
      TiqoMood.eat => (.1 + .34 * math.sin(t * math.pi * 2 / .42).abs(), 64.0),
      TiqoMood.scared => (.5, 48.0),
      TiqoMood.laugh => (.62 + .2 * math.sin(t * math.pi * 2 / .3).abs(), 86.0),
      _ => (0.0, 48.0),
    };

Path get tiqoShape => _MascotPainter.body;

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

  void _drawMouth(Canvas canvas, double open, double w) {
    if (open < .04) return;
    final h = 76 * open;
    canvas.save();
    canvas.translate(432, 774);
    canvas.rotate(-7 * math.pi / 180);
    final lips = Path()
      ..moveTo(-w / 2, 0)
      ..quadraticBezierTo(0, 10, w / 2, 0)
      ..cubicTo(w / 2, h * .8, w * .28, h, 0, h)
      ..cubicTo(-w * .28, h, -w / 2, h * .8, -w / 2, 0)
      ..close();
    canvas.drawPath(lips, Paint()..color = const Color(0xFF7A2340));
    canvas.save();
    canvas.clipPath(lips);
    canvas.drawOval(Rect.fromCenter(center: Offset(0, h * 1.02), width: w * .8, height: h * .8), Paint()..color = const Color(0xFFFF6B8B));
    canvas.restore();
    canvas.drawPath(
        lips,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 9
          ..color = Colors.white);
    canvas.restore();
  }

  void _blush(Canvas canvas, double k) {
    final p = Paint()
      ..color = const Color(0xFFFF6B8B).withValues(alpha: .42 * k)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.save();
    canvas.clipPath(body);
    _oval(canvas, const Offset(264, 764), 40, 24, 8, p);
    _oval(canvas, const Offset(578, 726), 40, 24, -12, p);
    canvas.restore();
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
    final now = _posed(mood, beat, t);
    final pose = k >= 1 ? now : _posed(beat.from, beat, beat.was).mix(now, k);
    pose.rot += beat.gaze.dx * 2.5;
    canvas.save();
    canvas.scale(size.width / 1100);
    canvas.translate(0, 60);

    pose.shadow *= 1 - beat.air;
    if (pose.shadow > .02) {
      _oval(canvas, const Offset(420, 935), 250 * pose.shadow, 30, 0,
          Paint()
            ..color = Color.lerp(_ink, tint, .3)!.withValues(alpha: C.light ? .2 : .5)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));
    }

    canvas.save();
    canvas.translate(_pivot.dx, _pivot.dy + pose.dy);
    canvas.rotate(pose.rot * math.pi / 180);
    canvas.scale(pose.sx * (1 + beat.squash * .72), pose.sy * (1 - beat.squash));
    canvas.skew(beat.lean, 0);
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
          ..strokeWidth = 54
          ..shader = LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color.lerp(tint, Colors.white, .18)!.withValues(alpha: .9), tint.withValues(alpha: .72), tint.withValues(alpha: .36)],
            stops: const [0, .5, 1],
          ).createShader(const Rect.fromLTWH(136, 140, 780, 740))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20));
    canvas.drawLine(
        const Offset(760, 190),
        const Offset(520, 430),
        Paint()
          ..strokeWidth = 30
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: .14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    canvas.restore();

    final b = beat.blend;
    final to = _mouth(mood, beat, t), was = k >= 1 ? to : _mouth(beat.from, beat, beat.was);
    final gape = was.$1 + (to.$1 - was.$1) * k;
    if (const {TiqoMood.proud, TiqoMood.laugh, TiqoMood.eat, TiqoMood.love}.contains(mood)) _blush(canvas, k);
    canvas.save();
    canvas.translate(0, -34 * math.min(1, gape * 1.6));
    if (beat.wince > .04) {
      canvas.translate(422, 667);
      canvas.scale(1 + .12 * beat.wince, 1 - .84 * beat.wince);
      canvas.translate(-422, -667);
    }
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
    canvas.restore();
    _drawMouth(canvas, gape, was.$2 + (to.$2 - was.$2) * k);
    if (mood == TiqoMood.read) _glasses(canvas, k);
    if (mood == TiqoMood.sleep) _cap(canvas, t, k);
    _extras(canvas, t);
    canvas.restore();
    canvas.restore();
  }

  void _pencil(Canvas canvas, double t, Color soft) {
    final q = (t % 2.24) / 2.24;
    final x = 640 + 210 * q, up = 16 * math.sin(t * math.pi * 2 / .28).abs();
    final trace = Path()..moveTo(640, 900);
    for (var i = 1; i <= 24 * q; i++) {
      trace.lineTo(640 + 210 * i / 24, 900 + (i.isEven ? 9 : -9));
    }
    canvas.drawPath(
        trace,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 13
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = soft);
    canvas.save();
    canvas.translate(x, 896 - up);
    canvas.rotate(32 * math.pi / 180);
    canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-24, -52)
          ..lineTo(24, -52)
          ..close(),
        Paint()..color = const Color(0xFFF1D9B8));
    canvas.drawCircle(const Offset(0, -8), 8, Paint()..color = _ink);
    canvas.drawRect(const Rect.fromLTWH(-24, -210, 48, 158), Paint()..color = Dk.amber);
    canvas.drawRect(const Rect.fromLTWH(-8, -210, 16, 158), Paint()..color = const Color(0xFFFFE08A));
    canvas.drawRect(const Rect.fromLTWH(-24, -228, 48, 20), Paint()..color = C.text2);
    canvas.drawRRect(RRect.fromRectAndCorners(const Rect.fromLTWH(-24, -268, 48, 42), topLeft: const Radius.circular(20), topRight: const Radius.circular(20)), Paint()..color = const Color(0xFFFF8FA8));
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
    if (mood != TiqoMood.sleep && mood != TiqoMood.look && mood != TiqoMood.write && mood != TiqoMood.point) canvas.translate(beat.gaze.dx * 34, beat.gaze.dy * 30);
    final white = Paint()..color = Colors.white;
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final b = t % 4.3;
    final blink = b < .16 ? math.sin(b / .16 * math.pi) : 0.0;
    final ry = 86 * (1 - .92 * blink);
    switch (mood) {
      case TiqoMood.happy || TiqoMood.wave || TiqoMood.dance || TiqoMood.proud || TiqoMood.eat:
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
      case TiqoMood.laugh:
        line
          ..strokeWidth = 26
          ..strokeJoin = StrokeJoin.round;
        for (final (e, d) in [(_eyeL, 1.0), (_eyeR, -1.0)]) {
          canvas.drawPath(
              Path()
                ..moveTo(e.dx - 34 * d, e.dy - 40)
                ..lineTo(e.dx + 34 * d, e.dy)
                ..lineTo(e.dx - 34 * d, e.dy + 40),
              line);
        }
      case TiqoMood.scared:
        final s = 1 + .05 * math.sin(t * 40);
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawCircle(e, 70 * s, white);
          canvas.drawCircle(e, 20, Paint()..color = _ink);
        }
      case TiqoMood.hungry:
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawOval(Rect.fromCenter(center: e, width: 116, height: 176 * (1 - .92 * blink)), white);
        }
      case TiqoMood.listen:
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawOval(Rect.fromCenter(center: e + const Offset(10, -10), width: 112, height: ry * (2 + .12 * beat.loud)), white);
        }
      case TiqoMood.point:
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawOval(Rect.fromCenter(center: e + const Offset(24, -26), width: 104, height: ry * 1.9), white);
        }
      case TiqoMood.write:
        final dx = 10 * math.sin(t * math.pi * 2 / 1.12);
        for (final e in [_eyeL, _eyeR]) {
          canvas.drawOval(Rect.fromCenter(center: e + Offset(26 + dx, 32), width: 92, height: ry * 1.3), white);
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
      case TiqoMood.listen:
        for (var i = 0; i < 3; i++) {
          final on = ((beat.loud * 3.4 - i).clamp(0.0, 1.0) * .8 + .2 * (.5 + .5 * math.sin(t * 5 - i * 1.1))).clamp(0.0, 1.0);
          canvas.drawArc(
              Rect.fromCircle(center: const Offset(846, 214), radius: 112.0 + i * 46),
              -62 * math.pi / 180,
              76 * math.pi / 180,
              false,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 16
                ..strokeCap = StrokeCap.round
                ..color = soft.withValues(alpha: .14 + .86 * on));
        }
      case TiqoMood.eat when t < 1.6:
        for (var i = 0; i < 6; i++) {
          final q = (t / .8 + i / 6) % 1;
          final side = i.isEven ? 1.0 : -1.0;
          canvas.drawCircle(Offset(434 + side * (46 + 90 * q + 14 * i), 812 - 70 * math.sin(math.pi * q) + 60 * q), 11 * (1 - q * .5), Paint()..color = C.text2.withValues(alpha: 1 - q));
        }
      case TiqoMood.point:
        final a = math.sin(t * math.pi * 2 / 1.1).abs();
        final p = Paint()
          ..strokeWidth = 18
          ..strokeCap = StrokeCap.round
          ..color = soft.withValues(alpha: .35 + .65 * a);
        for (final deg in [-78.0, -44.0, -10.0]) {
          final d = Offset.fromDirection(deg * math.pi / 180);
          canvas.drawLine(const Offset(846, 214) + d * (116 + 14 * a), const Offset(846, 214) + d * (162 + 26 * a), p);
        }
      case TiqoMood.write:
        _pencil(canvas, t, soft);
      case TiqoMood.proud:
        final a = .5 + .5 * math.sin(t * math.pi * 2 / 1.6);
        canvas.save();
        canvas.translate(858, 66 - 8 * a);
        canvas.rotate(.18 + .12 * math.sin(t * math.pi * 2 / 2.2));
        final star = Path();
        for (var i = 0; i < 10; i++) {
          final o = Offset.fromDirection(-math.pi / 2 + i * math.pi / 5, (i.isEven ? 74 : 36) * (.94 + .06 * a));
          i == 0 ? star.moveTo(o.dx, o.dy) : star.lineTo(o.dx, o.dy);
        }
        star.close();
        canvas.drawPath(star, Paint()..color = Dk.amber);
        canvas.drawPath(
            star,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = 16
              ..color = Dk.amber);
        canvas.restore();
      case TiqoMood.scared:
        final q = (t / 1.1) % 1;
        canvas.save();
        canvas.translate(214, 330 + 60 * q);
        canvas.drawPath(
            Path()
              ..moveTo(0, -46)
              ..cubicTo(14, -16, 28, 0, 28, 18)
              ..arcToPoint(const Offset(-28, 18), radius: const Radius.circular(28))
              ..cubicTo(-28, 0, -14, -16, 0, -46)
              ..close(),
            Paint()..color = const Color(0xFF8ED0FF).withValues(alpha: math.sin(math.pi * q)));
        canvas.restore();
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

  static final chat = ValueNotifier<bool>(false);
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

class BubbleTail {
  double x = 40;
  bool up = false;

  bool side = false;
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(this.tail, {super.repaint});
  final BubbleTail tail;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(R.xl));
    final x = tail.x.clamp(R.xl + 8, math.max(R.xl + 8, size.width - R.xl - 8)).toDouble();
    final y = tail.up ? 0.0 : size.height, d = tail.up ? -1.0 : 1.0, to = (tail.x - x).clamp(-10.0, 10.0);
    final beak = Path()
      ..moveTo(x - 10, y - d)
      ..quadraticBezierTo(x - 3, y + d, x - 3 + to, y + 9 * d)
      ..quadraticBezierTo(x + 3, y + 3 * d, x + 10, y - d)
      ..close();
    final m = size.height / 2;
    final left = Path()
      ..moveTo(1, m - 9)
      ..quadraticBezierTo(-2, m, -9, m + 6)
      ..quadraticBezierTo(-1, m + 7, 1, m + 9)
      ..close();
    final all = Path.combine(PathOperation.union, Path()..addRRect(box), tail.side ? left : beak);
    for (final s in Sh.float) {
      canvas.drawPath(all.shift(s.offset), s.toPaint());
    }
    canvas.drawPath(all, Paint()..color = C.s7);
    canvas.drawPath(
        all,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = C.line);
  }

  @override
  bool shouldRepaint(_BubblePainter o) => true;
}

class MascotBubble extends StatelessWidget {
  const MascotBubble({super.key, required this.text, this.action, this.onAction, this.onClose, this.width = 250, this.tail, this.follow});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final VoidCallback? onClose;
  final double width;
  final BubbleTail? tail;
  final Listenable? follow;

  TextStyle get _words => TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text, height: 1.35);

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
        child: CustomPaint(painter: tail == null ? null : _BubblePainter(tail!, repaint: follow), child: Container(
          constraints: BoxConstraints(maxWidth: width),
          padding: EdgeInsets.fromLTRB(14, 10, action == null ? 14 : 10, action == null ? 10 : 10),
          decoration: tail != null ? null : BoxDecoration(
            color: C.s7,
            borderRadius: BorderRadius.circular(R.xl),
            border: Border.all(color: C.line),
            boxShadow: Sh.float,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (tail != null && MascotMotion.on) BlurIn(text, style: _words) else Text(text, style: _words),
            if (action != null) ...[
              const SizedBox(height: Sp.sm + 2),
              Row(mainAxisSize: MainAxisSize.min, children: [
                _tap(action!, true, onAction),
                const SizedBox(width: 2),
                _tap(tr('Not now', 'Ahora no'), false, onClose),
              ]),
            ],
          ]),
        )),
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

  void poke() => play(const [TiqoMood.wave, TiqoMood.happy, TiqoMood.dance, TiqoMood.love, TiqoMood.laugh][_gen % 5], 1800);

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
    final face = Mascot(mood: _react ?? (focus ? TiqoMood.focus : (MascotMotion.asleep(h) && TiqoGaze.still.inSeconds > 60 ? TiqoMood.sleep : TiqoMood.idle)), size: widget.size);
    return ValueListenableBuilder<bool>(
      valueListenable: TiqoTalk.open,
      child: face,
      builder: (_, away, child) => AnimatedScale(scale: away ? 0 : 1, duration: reduceMotion ? Duration.zero : Mo.slow, curve: away ? Mo.exit : Mo.pop, alignment: const Alignment(-.1, .7), child: child),
    );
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
            final at = MediaQuery.sizeOf(context).width < 700 ? null : rectOf(context);
            askTiqo(Nav.instance.navigatorKey.currentContext ?? context, from: at?.shift(Offset(at.width + Sp.lg, 0)));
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
