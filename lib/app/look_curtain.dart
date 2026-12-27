import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../ui/kit.dart' show TapOrigin, reduceMotion;
import 'look.dart';
import 'tokens.dart';

class LookCurtain extends StatefulWidget {
  const LookCurtain({super.key, required this.child});
  final Widget child;

  @override
  State<LookCurtain> createState() => LookCurtainState();
}

class LookCurtainState extends State<LookCurtain> with SingleTickerProviderStateMixin {
  final _app = GlobalKey();
  late final AnimationController _c;
  ui.Image? _was;
  Offset? _from;

  bool get running => _was != null;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this)..addStatusListener((s) => s == AnimationStatus.completed ? _clear() : null);
    Look.cover = _cover;
  }

  @override
  void dispose() {
    if (Look.cover == _cover) Look.cover = null;
    _c.dispose();
    _was?.dispose();
    super.dispose();
  }

  void _clear() {
    if (_was == null) return;
    final old = _was;
    setState(() => _was = null);
    old?.dispose();
  }

  void _cover(VoidCallback change) {
    ui.Image? shot;
    try {
      final box = _app.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (box != null && box.hasSize && !box.size.isEmpty) shot = box.toImageSync(pixelRatio: View.of(context).devicePixelRatio);
    } catch (_) {}
    change();
    if (shot == null || !mounted) return;
    final old = _was;
    setState(() {
      _was = shot;
      _from = reduceMotion ? null : TapOrigin.recent;
    });
    old?.dispose();
    _c.duration = reduceMotion ? Mo.fast : (_from == null ? Mo.panel : const Duration(milliseconds: 520));
    _c.value = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance
      ..addPostFrameCallback((_) => mounted && _was == shot ? _c.forward(from: 0) : null)
      ..ensureVisualUpdate());
  }

  @override
  Widget build(BuildContext context) {
    final was = _was;
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(key: _app, child: widget.child),
      if (was != null) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Curtain(was, _from, _c)))),
    ]);
  }
}

class _Curtain extends CustomPainter {
  _Curtain(this.was, this.from, this.a) : super(repaint: a);
  final ui.Image was;
  final Offset? from;
  final Animation<double> a;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final src = Rect.fromLTWH(0, 0, was.width.toDouble(), was.height.toDouble());
    final o = from;
    if (o == null) {
      canvas.drawImageRect(was, src, all, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - Mo.ease.transform(a.value)));
      return;
    }
    final far = [all.topLeft, all.topRight, all.bottomLeft, all.bottomRight].map((c) => (c - o).distance).reduce(math.max);
    final r = far * Mo.move.transform(a.value);
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(all)
      ..addOval(Rect.fromCircle(center: o, radius: r)));
    canvas.drawImageRect(was, src, all, Paint());
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Curtain old) => old.was != was || old.from != from;
}
