import 'package:flutter/material.dart';

import '../../app/tokens.dart';
import '../reader/paper.dart';

class ReadPaper extends StatefulWidget {
  const ReadPaper({super.key, required this.child});
  final Widget child;

  @override
  State<ReadPaper> createState() => _ReadPaperState();
}

class _ReadPaperState extends State<ReadPaper> {
  @override
  void initState() {
    super.initState();
    PaperStock.load();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(R.lg),
        child: Stack(fit: StackFit.expand, children: [
          RepaintBoundary(child: CustomPaint(painter: _SheetPainter(C.paper, C.line))),
          widget.child,
        ]),
      );
}

class _SheetPainter extends CustomPainter {
  _SheetPainter(this.color, this.edge) : super(repaint: PaperStock.ready);
  final Color color, edge;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(all, Paint()..color = color);
    if (PaperStock.leaf case final leaf?) {
      canvas
        ..saveLayer(all, Paint()
          ..blendMode = BlendMode.multiply
          ..color = const Color(0x59000000))
        ..drawRect(all, PaperStock.paint(leaf))
        ..restore();
    }
    canvas.drawRRect(RRect.fromRectAndRadius(all.deflate(.5), const Radius.circular(R.lg)), Paint()
      ..color = edge
      ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(_SheetPainter o) => o.color != color || o.edge != edge;
}
