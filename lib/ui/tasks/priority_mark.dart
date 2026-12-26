import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models.dart';

class PriorityMark extends StatelessWidget {
  const PriorityMark(this.p, {super.key, this.size = 13, this.off = false});
  final Priority p;
  final double size;

  final bool off;

  @override
  Widget build(BuildContext context) => Semantics(
        label: priorityNames[p],
        child: CustomPaint(size: Size.square(size), painter: _Bars(p.index, off ? C.dim : priorityColor(p, C.dim), C.ghost)),
      );
}

class _Bars extends CustomPainter {
  const _Bars(this.n, this.color, this.rest);
  final int n;
  final Color color, rest;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width, w = s * .22, gap = (s - w * 3) / 2.4, left = (s - w * 3 - gap * 2) / 2;
    for (var i = 0; i < 3; i++) {
      final h = s * (.42 + i * .22);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(left + i * (w + gap), s * .93 - h, w, h), Radius.circular(w * .4)),
        Paint()..color = i < n ? color : rest,
      );
    }
  }

  @override
  bool shouldRepaint(_Bars o) => o.n != n || o.color != color || o.rest != rest;
}
