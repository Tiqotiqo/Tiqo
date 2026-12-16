import 'ai/ask_tiqo.dart' show askTiqo;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../app/nav.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import 'focus/focus_view.dart';
import 'common.dart' show Entrance;
import 'kit.dart';
import '../app/lang.dart';

enum TiqoMood { idle, wave, walk, happy, think, sleep, focus, dance, look, love, stretch }

bool get mascotOn => AppState.instance.setting('mascot', true);

abstract final class MascotMotion {
  static bool inTests = false;
  static bool get on => !reduceMotion && (inTests || kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST'));
}

class Mascot extends StatefulWidget {
  const Mascot({super.key, this.mood = TiqoMood.idle, this.size = 120, this.tint = C.violet, this.flip = false});
  final TiqoMood mood;
  final bool flip;
  final double size;
  final Color tint;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(.8);
  double _now = 0;
  double _base = -.8;
  double _shown = -1;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) {
      _now = e.inMicroseconds / 1e6;
      if (_now - _shown < 1 / 30) return;
      _shown = _now;
      _time.value = _now - _base;
    });
    if (MascotMotion.on) _ticker.start();
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _base = _now;
  }

  @override
  void dispose() {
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
          painter: _MascotPainter(widget.mood, widget.tint, _time),
        ),
      ),
    );
  }
}

class _Pose {
  double dy = 0, rot = 0, sx = 1, sy = 1, shadow = 1;
  double footL = 0, footR = 0, footLa = 0, footRa = 0;
}

class _MascotPainter extends CustomPainter {
  _MascotPainter(this.mood, this.tint, this.time) : super(repaint: time);
  final TiqoMood mood;
  final Color tint;
  final ValueNotifier<double> time;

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

  _Pose _pose(double t) {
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
    final t = time.value;
    final pose = _pose(t);
    canvas.save();
    canvas.scale(size.width / 1100);
    canvas.translate(0, 60);

    _oval(canvas, const Offset(420, 935), 250 * pose.shadow, 30, 0,
        Paint()
          ..color = tint.withValues(alpha: .22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));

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

    _eyes(canvas, t);
    _extras(canvas, t);
    canvas.restore();
    canvas.restore();
  }

  void _eyes(Canvas canvas, double t) {
    canvas.save();
    canvas.translate(422, 667);
    canvas.rotate(10 * math.pi / 180);
    canvas.translate(-422, -667);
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
  bool shouldRepaint(_MascotPainter o) => o.mood != mood || o.tint != tint;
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
    tr('Drag me and I\'ll sit wherever you want.', 'Arrástrame y me siento donde quieras.'),
  ];
  return lines[_lineRnd.nextInt(lines.length)];
}

class MascotBubble extends StatelessWidget {
  const MascotBubble({super.key, required this.text, this.tail = Alignment.bottomCenter});
  final String text;
  final Alignment tail;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 220),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF2A2A2C),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x1FFFFFFF)),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -6)],
          ),
          child: Text(text, style: const TextStyle(fontSize: Fs.sm, color: Color(0xFFEDEDED), height: 1.3)),
        ),
      );
}

TiqoMood _restFor(Dest d) {
  final h = DateTime.now().hour;
  if (h >= 23 || h < 7) return TiqoMood.sleep;
  return switch (d) {
    Dest.notes || Dest.study || Dest.ai || Dest.canvas => TiqoMood.think,
    Dest.focus => TiqoMood.focus,
    Dest.habits || Dest.stats => TiqoMood.wave,
    _ => TiqoMood.idle,
  };
}

class MascotBadge extends StatefulWidget {
  const MascotBadge({super.key, this.size = 40});
  final double size;

  @override
  State<MascotBadge> createState() => _MascotBadgeState();
}

class _MascotBadgeState extends State<MascotBadge> {
  TiqoMood? _react;
  int _gen = 0;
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
  void initState() {
    super.initState();
    MascotCheer.cue.addListener(_cheer);
  }

  @override
  void dispose() {
    MascotCheer.cue.removeListener(_cheer);
    super.dispose();
  }

  void _cheer() => _play(TiqoMood.happy, 1650);

  void _play(TiqoMood m, int ms) {
    if (!mounted) return;
    final g = ++_gen;
    setState(() => _react = m);
    Future.delayed(Duration(milliseconds: ms), () {
      if (mounted && g == _gen) setState(() => _react = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!context.select<AppState, bool>((s) => s.setting('mascot', true))) return const SizedBox.shrink();
    final focus = context.select<FocusController, bool>((f) => f.running);
    final mood = _react ?? (focus ? TiqoMood.focus : TiqoMood.idle);
    return Tooltip(
      message: tr('Ask Tiqo', 'Pídeselo a Tiqo'),
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _play(const [TiqoMood.wave, TiqoMood.happy, TiqoMood.dance, TiqoMood.love][_gen % 4], 1800);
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
              child: Mascot(mood: mood, size: widget.size),
            ),
          ),
        ),
      ),
    );
  }
}

class MascotPet extends StatefulWidget {
  const MascotPet({super.key});

  @override
  State<MascotPet> createState() => _MascotPetState();
}

class _MascotPetState extends State<MascotPet> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _rnd = math.Random();
  final _x = ValueNotifier<double>(-1);
  double _dir = 1;
  double _walk = 6;
  double _pause = 0;
  double _react = 0;
  Duration _last = Duration.zero;
  TiqoMood _mood = TiqoMood.walk;
  TiqoMood _rest = TiqoMood.idle;
  double _minX = 0, _maxX = 0;
  Dest? _dest;
  Offset? _drag;
  String? _say;
  int _sayGen = 0;

  Offset? get _pin {
    final v = AppState.instance.setting<List>('mascotPin', const []);
    if (v.length != 2) return null;
    return Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());
  }

  void _talk([String? text]) {
    final g = ++_sayGen;
    setState(() => _say = text ?? mascotLine());
    Future.delayed(const Duration(milliseconds: 2800), () {
      if (mounted && g == _sayGen) setState(() => _say = null);
    });
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    if (MascotMotion.on) _ticker.start();
    MascotCheer.cue.addListener(_cheer);
    MascotPoke.cue.addListener(_poke);
    Nav.instance.addListener(_onNav);
  }

  @override
  void dispose() {
    MascotCheer.cue.removeListener(_cheer);
    MascotPoke.cue.removeListener(_poke);
    Nav.instance.removeListener(_onNav);
    _ticker.dispose();
    _x.dispose();
    super.dispose();
  }

  void _set(TiqoMood m) {
    if (m != _mood && mounted) setState(() => _mood = m);
  }

  void _cheer() {
    _react = 1.65;
    _set(TiqoMood.happy);
  }

  void _poke() {
    const pool = [TiqoMood.wave, TiqoMood.happy, TiqoMood.dance, TiqoMood.love];
    final m = pool[_rnd.nextInt(pool.length)];
    _react = m == TiqoMood.dance ? 2.1 : 1.6;
    _set(m);
  }

  static bool _hidden(Dest? d) => d == Dest.canvas || d == Dest.board;

  void _onNav() {
    final d = Nav.instance.dest;
    if (d == _dest) return;
    final hide = _hidden(d) != _hidden(_dest);
    _dest = d;
    _rest = _restFor(d);
    if (hide && mounted) setState(() {});
    if (_react <= 0) {
      _pause = 2.5 + _rnd.nextDouble() * 2;
      _set(_rest);
    }
  }

  void _tick(Duration e) {
    final dt = ((e - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = e;
    if (_maxX <= _minX) return;
    if (_x.value < 0) _x.value = _minX + (_maxX - _minX) * .3;
    if (reduceMotion) return;
    if (_drag != null) return;
    if (_react > 0) {
      _react -= dt;
      if (_react <= 0) {
        _pause = 1.5;
        _set(_rest);
      }
      return;
    }
    if (FocusController.instance.running) {
      _set(TiqoMood.focus);
      return;
    }
    if (_pin != null) {
      if (_mood == TiqoMood.walk) _set(_rest);
      return;
    }
    if (_pause > 0) {
      _pause -= dt;
      if (_mood == TiqoMood.walk || _mood == TiqoMood.focus) _set(_rest);
      if (_mood == _rest && _rest == TiqoMood.idle && _pause > 2 && _rnd.nextDouble() < dt * .25) {
        _set(_rnd.nextBool() ? TiqoMood.look : TiqoMood.stretch);
      }
      if (_pause <= 0) {
        _walk = 4 + _rnd.nextDouble() * 7;
        if (_rnd.nextDouble() < .4) _dir = -_dir;
      }
      return;
    }
    _set(TiqoMood.walk);
    var x = _x.value + _dir * 44 * dt;
    if (x <= _minX || x >= _maxX) {
      x = x.clamp(_minX, _maxX);
      _dir = -_dir;
    }
    _x.value = x;
    _walk -= dt;
    if (_walk <= 0) {
      _pause = 3 + _rnd.nextDouble() * 5;
      _rest = _restFor(Nav.instance.dest);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = context.select<AppState, bool>((s) => s.setting('mascot', true) && s.setting('mascotWalk', true));
    if (!on) return const SizedBox.shrink();
    final mq = MediaQuery.of(context);
    final phone = mq.size.width < 700;
    if (phone || _hidden(Nav.instance.dest)) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(valueListenable: MascotStage.zen, builder: (context, zen, _) => zen ? const SizedBox.shrink() : _stage(context, mq, size: phone ? 52.0 : 60.0, phone: phone));
  }

  Widget _stage(BuildContext context, MediaQueryData mq, {required double size, required bool phone}) {
    final railed = context.select<AppState, bool>((s) => s.setting('layout', 'studio') == 'studio');
    _minX = phone ? 8 : (railed ? 70 : 12);
    _maxX = mq.size.width - size - 12;
    final bottom = phone ? mq.padding.bottom + 74 : 3.0;
    final pin = _pin;
    final maxY = mq.size.height - size - 4;
    Widget body = MouseRegion(
      cursor: _drag != null ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _poke();
          // La mascota del escritorio vive por encima del Navigator: abrir la ventana con el contexto de la app.
          askTiqo(Nav.instance.navigatorKey.currentContext ?? context);
        },
        onDoubleTap: pin == null
            ? null
            : () {
                AppState.instance.setSetting('mascotPin', const []);
                _pause = .5;
                _talk(tr('Off for a walk!', '¡A pasear!'));
              },
        onPanStart: (d) {
          final o = pin == null ? Offset(_x.value < 0 ? _minX : _x.value, mq.size.height - bottom - size) : Offset(pin.dx * mq.size.width, pin.dy * mq.size.height);
          setState(() {
            _drag = o;
            _mood = TiqoMood.happy;
          });
        },
        onPanUpdate: (d) => setState(() => _drag = Offset((_drag!.dx + d.delta.dx).clamp(0.0, mq.size.width - size), (_drag!.dy + d.delta.dy).clamp(0.0, maxY))),
        onPanEnd: (_) {
          final o = _drag!;
          AppState.instance.setSetting('mascotPin', [o.dx / mq.size.width, o.dy / mq.size.height]);
          final first = pin == null;
          setState(() {
            _drag = null;
            _mood = TiqoMood.idle;
          });
          _react = 0;
          if (first) _talk(Nav.instance.wide ? tr('I\'ll stay here. Double-click and I\'ll walk again.', 'Aquí me quedo. Doble clic y vuelvo a pasear.') : tr('I\'ll stay here. Double-tap and I\'ll walk again.', 'Aquí me quedo. Toca dos veces y vuelvo a pasear.'));
        },
        child: Mascot(mood: _mood, size: size, flip: _dir < 0 && pin == null && _drag == null),
      ),
    );
    if (_say != null) {
      body = Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
        body,
        Positioned(
          bottom: size + 4,
          child: IgnorePointer(child: Entrance(offset: 6, child: MascotBubble(text: _say!))),
        ),
      ]);
    }
    final Widget placed;
    if (_drag != null) {
      placed = Positioned(left: _drag!.dx, top: _drag!.dy, child: Transform.scale(scale: 1.08, child: body));
    } else if (pin != null) {
      placed = Positioned(left: (pin.dx * mq.size.width).clamp(0.0, mq.size.width - size), top: (pin.dy * mq.size.height).clamp(0.0, maxY), child: body);
    } else {
      placed = ValueListenableBuilder<double>(
        valueListenable: _x,
        builder: (context, x, child) => Positioned(left: x < 0 ? _minX : x, bottom: bottom, child: child!),
        child: body,
      );
    }
    return Stack(clipBehavior: Clip.none, children: [placed]);
  }
}
