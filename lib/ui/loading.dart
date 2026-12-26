import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app/lang.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import 'ascii/ascii_field.dart' show AsciiMotion;

class BlockLoader extends StatefulWidget {
  const BlockLoader({super.key, this.color, this.label}) : size = const Size(30, 10);

  const BlockLoader.page({super.key, this.color, this.label}) : size = const Size(104, 20);

  final Color? color;
  final Size size;

  final String? label;

  static const after = Duration(milliseconds: 280);

  @override
  State<BlockLoader> createState() => _BlockLoaderState();
}

class _BlockLoaderState extends State<BlockLoader> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _s = ValueNotifier<double>(0);
  final _still = AppState.instance.reduceMotion || !AsciiMotion.enabled;

  static final double _wait = BlockLoader.after.inMilliseconds / 1000;

  void _tick(Duration d) {
    _s.value = d.inMicroseconds / 1e6;
    if (_still && _s.value > _wait + .3) _ticker.stop();
  }

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _s.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: widget.label ?? tr('Loading', 'Cargando'),
        child: RepaintBoundary(
          child: CustomPaint(size: widget.size, painter: _Stroke(_s, _wait, widget.color ?? Tq.of(context).accent, still: _still)),
        ),
      );
}

class _Stroke extends CustomPainter {
  _Stroke(this.s, this.wait, this.color, {required this.still}) : super(repaint: s);
  final ValueNotifier<double> s;
  final double wait;
  final Color color;
  final bool still;

  static const _turn = 2.2;

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.value - wait;
    if (t <= 0) return;
    final seen = Mo.ease.transform((t / .3).clamp(0.0, 1.0));
    if (still) return _lay(canvas, size, 0, 1, seen);
    final n = t ~/ _turn, k = Mo.move.transform((t / _turn - n).clamp(0.0, 1.0));
    if (n > 0) _lay(canvas, size, n - 1, 1, seen * (1 - .7 * k));
    _lay(canvas, size, n, k, seen);
  }

  void _lay(Canvas canvas, Size size, int n, double k, double seen) {
    if (k <= 0) return;
    final h = HSLColor.fromColor(color);
    final tone = h.withHue((h.hue + const [0.0, 9.0, -12.0][n % 3]) % 360).toColor();
    final rnd = Random(40 + n % 3), hairs = size.height < 14 ? 4 : 7, w = size.height / hairs;
    for (var i = 0; i < hairs; i++) {
      final y = w * (i + .5), edge = (i - (hairs - 1) / 2).abs() / hairs;
      final from = w + rnd.nextDouble() * size.width * (.03 + edge * .12), to = size.width - w - rnd.nextDouble() * size.width * (.05 + edge * .3);
      final bow = (rnd.nextDouble() - .5) * w, load = .42 + rnd.nextDouble() * .4, shade = rnd.nextDouble();
      final end = from + (to - from) * k;
      final p = Paint()
        ..color = Color.lerp(tone, shade > .5 ? Colors.white : Colors.black, (shade - .5).abs() * .3)!.withValues(alpha: color.a * load * seen)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * (1.35 + shade * .6)
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(Path()..moveTo(from, y)..quadraticBezierTo((from + end) / 2, y + bow, max(end, from + .1), y), p);
    }
  }

  @override
  bool shouldRepaint(_Stroke o) => o.color != color || o.still != still;
}
