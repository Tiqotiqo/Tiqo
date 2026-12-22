import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/models.dart' show calDays;
import '../../data/vault.dart';
import '../kit.dart';
import '../library/book_art.dart';
import '../library/library_view.dart' show BookStars, bookName;
import '../library/shelf_art.dart';
import '../mascot.dart';
import 'reader_skin.dart';

/// La última hoja: el libro cerrado sobre su balda, lo que ha dado de sí y la nota que le pones.
class ReaderEnd extends StatefulWidget {
  const ReaderEnd({super.key, required this.book, required this.skin, required this.marks, required this.onRate, required this.onBack, required this.onNote, required this.onDone});
  final Book book;
  final ReaderSkin skin;
  final int marks;
  final ValueChanged<double> onRate;
  final VoidCallback onBack;
  final VoidCallback onNote;
  final VoidCallback onDone;

  @override
  State<ReaderEnd> createState() => _ReaderEndState();
}

class _ReaderEndState extends State<ReaderEnd> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));

  @override
  void initState() {
    super.initState();
    reduceMotion ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _fact(String n, String l) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(n, style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.6, height: 1.2, fontFeatures: [FontFeature.tabularFigures()])),
        Text(l, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, height: 1.4)),
      ]);

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    final from = b.started, days = from == null ? 0 : calDays(from, b.finished ?? DateTime.now()) + 1;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Stack(fit: StackFit.expand, children: [
        ColoredBox(color: C.bg.withValues(alpha: Mo.enter.transform((_c.value * 4).clamp(0, 1)))),
        if (_c.value < 1) CustomPaint(painter: _Dots(_c.value)),
        Opacity(opacity: ((_c.value - .04) * 5).clamp(0, 1), child: Transform.scale(scale: .94 + .06 * Mo.settle.transform((_c.value * 2.4).clamp(0, 1)), child: child)),
      ]),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Sp.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: 300,
                  height: 236 + ShelfPlank.height(.9) - ShelfPlank.stand * .9,
                  child: Stack(alignment: Alignment.topCenter, children: [
                    const Positioned(left: 0, right: 0, top: 236 - ShelfPlank.stand * .9, child: ShelfPlank(scale: .9)),
                    if (mascotOn) const Positioned(right: 0, bottom: ShelfPlank.top * .9 + ShelfPlank.face * .9 + ShelfPlank.shade * .9 - ShelfPlank.stand * .9 - 8, child: Mascot(mood: TiqoMood.happy, size: 74)),
                    SizedBox(width: 190, height: 236, child: BookCover(book: b)),
                  ]),
                ),
                Text(tr('You\'ve finished it', 'Lo has terminado'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.15)),
                const SizedBox(height: 6),
                Text(b.author.isEmpty ? bookName(b) : tr('${bookName(b)}, by ${b.author}', '${bookName(b)}, de ${b.author}'), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, height: 1.4)),
                const SizedBox(height: Sp.xl),
                Wrap(spacing: Sp.x2, runSpacing: Sp.md, alignment: WrapAlignment.center, children: [
                  if (b.pages > 0) _fact('${b.pages}', b.pages == 1 ? tr('page', 'página') : tr('pages', 'páginas')),
                  if (days > 0) _fact('$days', days == 1 ? tr('day', 'día') : tr('days', 'días')),
                  if (widget.marks > 0) _fact('${widget.marks}', widget.marks == 1 ? tr('highlight', 'subrayado') : tr('highlights', 'subrayados')),
                ]),
                const SizedBox(height: Sp.lg),
                BookStars(b.rating, size: 30, onTap: widget.onRate),
                const SizedBox(height: Sp.xl),
                Wrap(spacing: Sp.sm, runSpacing: Sp.sm, alignment: WrapAlignment.center, children: [
                  Btn(tr('Put it on the shelf', 'Dejarlo en su balda'), primary: true, pill: true, onTap: widget.onDone),
                  Btn(tr('Write about it', 'Escribir sobre él'), pill: true, icon: Ic.notebook, onTap: widget.onNote),
                ]),
                const SizedBox(height: Sp.sm),
                Btn(tr('Go back to the last page', 'Volver a la última página'), ghost: true, onTap: widget.onBack),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Puntos que suben y se apagan.
class _Dots extends CustomPainter {
  const _Dots(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = Random(12);
    const inks = [C.amber, C.rose, C.blue, C.green, C.text];
    for (var i = 0; i < 110; i++) {
      final a = -pi / 2 + (rnd.nextDouble() - .5) * 2.7, far = (.18 + rnd.nextDouble() * .62) * size.shortestSide * .95, late = rnd.nextDouble() * .16, r = 2.0 + rnd.nextInt(3);
      final k = ((t - late) / (1 - late)).clamp(0.0, 1.0);
      if (k <= 0) continue;
      final go = Mo.settle.transform(k);
      final p = Offset(size.width / 2 + cos(a) * far * go, size.height * .36 + sin(a) * far * go + 170 * k * k);
      canvas.drawCircle(p, r * (1 - k * .5), Paint()..color = inks[i % inks.length].withValues(alpha: (1 - k) * .95));
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.t != t;
}
