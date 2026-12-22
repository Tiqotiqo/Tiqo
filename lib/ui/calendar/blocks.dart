import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/tokens.dart';

/// Las horas en filas de puntos, con uno suelto en cada media.
class HourDots extends CustomPainter {
  const HourDots(this.hourH, {this.inset = 0});
  final double hourH;

  /// Lo que baja la primera hora.
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    final n = (size.width / 9).floor();
    final gap = size.width / max(1, n);
    final half = hourH / 2;
    for (var h = inset > 0 ? 0 : 1; inset + h * half <= size.height; h++) {
      final full = h.isEven;
      p.color = full ? C.dim.withValues(alpha: .5) : C.dim.withValues(alpha: .22);
      for (var i = 0; i < n; i += full ? 1 : 4) {
        canvas.drawCircle(Offset((i + .5) * gap, inset + h * half), .9, p);
      }
    }
  }

  @override
  bool shouldRepaint(HourDots o) => o.hourH != hourH || o.inset != inset;
}

/// La cara de un bloque: círculo si es tarea, punto si es evento. Con sitio, la hora baja a su línea.
class BlockFace extends StatelessWidget {
  const BlockFace({super.key, required this.title, required this.time, required this.color, this.done = false, this.ring = false, this.tinted = false, this.hot = false, this.tight = false});
  final String title;
  final String time;
  final Color color;
  final bool done;
  final bool ring;
  final bool tinted;
  final bool hot;
  final bool tight;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: done ? C.s4 : (tinted ? Color.alphaBlend(color.withValues(alpha: hot ? .32 : .22), C.s3) : (hot ? C.picked : C.s7)),
          borderRadius: BorderRadius.circular(R.sm),
        ),
        duration: Mo.fast,
        child: LayoutBuilder(builder: (context, c) {
          final slim = c.maxWidth < 60;
          final tall = c.maxHeight >= 44;
          final lines = tall ? max(1, ((c.maxHeight - 28) / 15).floor()).clamp(1, 4) : 1;
          final name = TextStyle(fontSize: slim ? Fs.micro : Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: done ? C.faint : C.text, decoration: done ? TextDecoration.lineThrough : null, decorationColor: C.faint);
          const when = TextStyle(fontSize: Fs.xxs, height: 1.3, color: C.muted, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()]);
          return Padding(
            padding: EdgeInsets.fromLTRB(slim ? 4 : (tight ? 5 : 8), tall ? 7 : 0, slim || tight ? 2 : 6, 0),
            child: Row(crossAxisAlignment: tall ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
              if (!slim) Padding(
                padding: EdgeInsets.only(top: tall ? 3 : 0),
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: ring && !done ? null : (done ? C.ghost : color), border: ring && !done ? Border.all(color: color, width: 1.5) : null),
                ),
              ),
              if (!slim) SizedBox(width: tight ? 4 : 7),
              Expanded(
                child: tall
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, maxLines: slim ? lines + 1 : (c.maxWidth < 100 ? 1 : lines), overflow: slim ? TextOverflow.clip : TextOverflow.ellipsis, style: name),
                        if (!slim) Text(c.maxWidth < 116 ? time.split(' – ').first : time, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: when),
                      ])
                    : Text.rich(TextSpan(children: [TextSpan(text: title), TextSpan(text: '  $time', style: when)]), maxLines: 1, overflow: TextOverflow.ellipsis, style: name),
              ),
            ]),
          );
        }),
      );
}
