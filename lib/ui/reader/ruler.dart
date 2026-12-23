import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../kit.dart';
import 'reader_skin.dart';

class ReadingRuler extends StatelessWidget {
  const ReadingRuler({super.key, required this.skin, required this.line, required this.top, required this.bottom, required this.y});
  final ReaderSkin skin;

  final double line;
  final double top;
  final double bottom;

  final ValueNotifier<double?> y;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final h = c.maxHeight, tall = line * 3.4, lo = top + tall / 2 - line * .3, hi = h - bottom - tall / 2;
        double keep(double y) => y.clamp(lo, hi < lo ? lo : hi).toDouble();
        final touch = touchUI(context);
        return Stack(fit: StackFit.expand, children: [
          ValueListenableBuilder(
            valueListenable: y,
            builder: (_, now, _) => IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: keep(now ?? h * .36)),
                duration: reduceMotion || touch ? Duration.zero : Mo.base,
                curve: Mo.settle,
                builder: (_, at, _) => CustomPaint(size: Size.infinite, painter: _Band(at, tall, line, skin)),
              ),
            ),
          ),
          if (touch)
            ValueListenableBuilder(
              valueListenable: y,
              builder: (_, now, _) => Positioned(
                right: 0,
                top: keep(now ?? h * .36) - 28,
                child: Semantics(
                  label: tr('Move the ruler', 'Mover la regla'),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onVerticalDragUpdate: (d) => y.value = keep(y.value ?? h * .36) + d.delta.dy,
                    child: SizedBox(
                      width: 32,
                      height: 56,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (var i = 0; i < 3; i++) Container(width: 4, height: 4, margin: const EdgeInsets.symmetric(vertical: 2.5), decoration: BoxDecoration(shape: BoxShape.circle, color: skin.soft)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]);
      });
}

class _Band extends CustomPainter {
  const _Band(this.at, this.tall, this.line, this.skin);
  final double at, tall, line;
  final ReaderSkin skin;

  @override
  void paint(Canvas canvas, Size size) {
    final veil = skin.page.withValues(alpha: .76), none = skin.page.withValues(alpha: 0), soft = line * .5;
    final a = at - tall / 2, z = at + tall / 2;
    final p = Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [veil, veil, none, none, veil, veil], stops: <double>[0, (a - soft) / size.height, a / size.height, z / size.height, (z + soft) / size.height, 1].map((x) => x.clamp(0.0, 1.0).toDouble()).toList()).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, p);
  }

  @override
  bool shouldRepaint(_Band old) => old.at != at || old.tall != tall || old.skin.page != skin.page;
}
