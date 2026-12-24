import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/vault.dart';
import '../dots.dart' show pigment;
import '../kit.dart';

String waitLine(List<ChatStep> steps, {ChatMsg? ask, Project? project, bool slow = false}) {
  if (slow) return tr('Still on it, this one takes a while…', 'Sigo en ello, esta lleva su rato…');
  final s = steps.where((x) => x.kind != 'note').lastOrNull;
  if (s == null) {
    final files = ask?.files ?? const <ChatFile>[];
    if (files.length == 1) return tr('Reading ${files.first.name}…', 'Leyendo ${files.first.name}…');
    if (files.isNotEmpty) return tr('Reading your ${files.length} files…', 'Leyendo tus ${files.length} archivos…');
    if (project != null && project.files.isNotEmpty) return tr('Going through ${project.name}…', 'Repasando lo de ${project.name}…');
    return tr('Let me think…', 'Déjame pensar…');
  }
  if (s.kind == 'act') return tr('Done, now I\'ll tell you…', 'Hecho, ahora te cuento…');
  if (s.kind == 'fail') return tr('That didn\'t work, trying another way…', 'Eso no ha salido, pruebo de otra forma…');
  bool has(List<String> w) => w.any(s.tool.contains);
  if (has(['project'])) return project == null ? tr('Reading the project…', 'Leyendo el proyecto…') : tr('Reading what I found in ${project.name}…', 'Leyendo lo que hay en ${project.name}…');
  if (has(['note'])) return tr('Reading your notes…', 'Leyendo tus apuntes…');
  if (has(['card'])) return tr('Looking through your cards…', 'Mirando tus tarjetas…');
  if (has(['subject', 'study', 'exam', 'topic'])) return tr('Looking at your subjects…', 'Mirando tus asignaturas…');
  if (has(['calendar', 'free', 'event', 'week'])) return tr('Looking at your calendar…', 'Mirando tu calendario…');
  if (has(['task', 'filter', 'overview'])) return tr('Looking at your tasks…', 'Mirando tus tareas…');
  return tr('Putting it together…', 'Atando cabos…');
}

mixin SlowWait<T extends StatefulWidget> on State<T> {
  static const after = Duration(seconds: 14);
  Timer? _late;
  bool slow = false;

  void waitAgain({required bool on}) {
    _late?.cancel();
    slow = false;
    if (!on) return;
    _late = Timer(after, () {
      if (mounted) setState(() => slow = true);
    });
  }

  @override
  void dispose() {
    _late?.cancel();
    super.dispose();
  }
}

class WaitPaint extends StatefulWidget {
  const WaitPaint({super.key, this.color});
  final Color? color;

  static const row = 24.0;
  static const height = row * 3;

  @override
  State<WaitPaint> createState() => _WaitPaintState();
}

class _WaitPaintState extends State<WaitPaint> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));

  @override
  void initState() {
    super.initState();
    reduceMotion ? _c.value = .7 : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: const Size(double.infinity, WaitPaint.height),
            painter: _WaitPainter(_c, widget.color == null ? C.faint : pigment(widget.color!), C.light),
          ),
        ),
      );
}

class _WaitPainter extends CustomPainter {
  _WaitPainter(this.t, this.color, this.light) : super(repaint: t);
  final Animation<double> t;
  final Color color;
  final bool light;

  static const _wide = [.86, .7, .44];
  static const _hairs = 6;

  @override
  void paint(Canvas canvas, Size s) {
    final v = t.value;
    final wet = v < .8 ? 1.0 : 1 - Mo.move.transform((v - .8) / .2);
    final full = min(s.width, 560.0);
    for (var i = 0; i < 3; i++) {
      final k = Mo.settle.transform(((v - i * .15) / .32).clamp(0.0, 1.0));
      if (k <= 0) continue;
      final rnd = Random(31 + i * 7), y = WaitPaint.row * (i + .5), long = full * _wide[i];
      for (var h = 0; h < _hairs; h++) {
        final from = rnd.nextDouble() * 7, to = long - rnd.nextDouble() * 26, tone = rnd.nextDouble(), w = 2.6 + rnd.nextDouble() * 1.8;
        final end = from + (to - from) * k;
        final at = y - 5 + h * 10 / (_hairs - 1);
        final c = Color.lerp(color, tone > .5 ? Colors.white : Colors.black, (tone - .5).abs() * .36)!;
        canvas.drawLine(
          Offset(from + w / 2, at),
          Offset(max(end, from + w), at + (rnd.nextDouble() - .5) * 1.6),
          Paint()
            ..color = c.withValues(alpha: (light ? .42 : .5) * wet)
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WaitPainter o) => o.color != color || o.light != light;
}

class WaitThenText extends StatelessWidget {
  const WaitThenText({super.key, required this.text, this.color});
  final Widget? text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final time = reduceMotion ? Duration.zero : Mo.panel;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: text == null ? WaitPaint.height : 0),
      duration: time,
      curve: Mo.settle,
      builder: (_, h, child) => ConstrainedBox(constraints: BoxConstraints(minHeight: h), child: child),
      child: AnimatedSwitcher(
        duration: time,
        layoutBuilder: (now, old) => Stack(clipBehavior: Clip.none, children: [
          for (final o in old) Positioned(top: 0, left: 0, right: 0, child: o),
          if (now != null) SizedBox(width: double.infinity, child: now),
        ]),
        child: text == null ? WaitPaint(key: const ValueKey('wait'), color: color) : KeyedSubtree(key: const ValueKey('text'), child: text!),
      ),
    );
  }
}
