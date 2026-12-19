import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

abstract final class _Wood {
  static const w = 1024, h = 192;
  static final ready = ValueNotifier<ui.Image?>(null);
  static bool _asked = false;

  static void load() {
    if (_asked) return;
    _asked = true;
    ui.decodeImageFromPixels(_grain(), w, h, ui.PixelFormat.rgba8888, (i) => ready.value = i);
  }

  static Uint8List _grain() {
    final rnd = Random(41);
    final lattice = Float64List.fromList([for (var i = 0; i < 4096; i++) rnd.nextDouble()]);
    double noise(double x, double y, int wrap) {
      final xi = x.floor(), yi = y.floor();
      final fx = x - xi, fy = y - yi;
      final ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy);
      double at(int a, int b) => lattice[((a % wrap) * 73 + b * 977) & 4095];
      final a = at(xi, yi), b = at(xi + 1, yi), c = at(xi, yi + 1), d = at(xi + 1, yi + 1);
      return (a + (b - a) * ux) * (1 - uy) + (c + (d - c) * ux) * uy;
    }

    final out = Uint8List(w * h * 4);
    var o = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final u = x / w, v = y / h;
        final bend = noise(u * 4, v * 3, 4) * 1.5 + noise(u * 9, v * 5 + 40, 9) * .45;
        final ring = .5 + .5 * sin((v * 8 + bend * 2.6) * pi * 2);
        final fibre = noise(u * 26, y * .62 + 90, 26);
        final fine = noise(u * 92, y * 1.0 + 300, 92);
        final patch = noise(u * 3, v * 2 + 700, 3);
        final pore = noise(u * 56, y * .9 + 900, 56) > .86 ? .2 : 0.0;
        final t = (.16 + ring * .24 + fibre * .3 + fine * .16 + patch * .22 - pore).clamp(0.0, 1.0);
        out[o++] = (38 + t * 92).round();
        out[o++] = (25 + t * 62).round();
        out[o++] = (17 + t * 42).round();
        out[o++] = 255;
      }
    }
    return out;
  }
}

class ShelfPlank extends StatefulWidget {
  const ShelfPlank({super.key, this.seed = 0, this.scale = 1});
  final int seed;
  final double scale;

  static const top = 22.0, face = 17.0, shade = 34.0;

  static const stand = 14.0;

  static double height(double scale) => (top + face + shade) * scale;

  @override
  State<ShelfPlank> createState() => _ShelfPlankState();
}

class _ShelfPlankState extends State<ShelfPlank> {
  @override
  void initState() {
    super.initState();
    _Wood.load();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ValueListenableBuilder(
          valueListenable: _Wood.ready,
          builder: (_, wood, _) => CustomPaint(
            size: Size(double.infinity, ShelfPlank.height(widget.scale)),
            painter: _PlankPainter(wood, widget.seed, widget.scale),
          ),
        ),
      );
}

class _PlankPainter extends CustomPainter {
  const _PlankPainter(this.wood, this.seed, this.k);
  final ui.Image? wood;
  final int seed;
  final double k;

  Paint _grain(double dx, double dy, double sx, double sy, Color fallback) {
    final w = wood;
    if (w == null) return Paint()..color = fallback;
    final m = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(sx, sy, 1, 1);
    return Paint()..shader = ImageShader(w, TileMode.mirror, TileMode.mirror, m.storage, filterQuality: FilterQuality.medium);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, top = ShelfPlank.top * k, face = ShelfPlank.face * k;
    final inset = min(22.0 * k, w * .05);
    final bottom = top + face;

    final wall = Path()
      ..moveTo(inset * .6, bottom - 2)
      ..lineTo(w - inset * .2, bottom - 2)
      ..lineTo(w - inset * 1.4, bottom + 13 * k)
      ..lineTo(inset * 1.6, bottom + 13 * k)
      ..close();
    canvas.drawPath(wall, Paint()..color = const Color(0x8C000000)..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * k));
    canvas.drawRect(Rect.fromLTRB(3, bottom - 1, w - 3, bottom + 3 * k), Paint()..color = const Color(0xA6000000)..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 * k));

    final slab = Path()
      ..moveTo(inset, 0)
      ..lineTo(w - inset, 0)
      ..lineTo(w, top)
      ..lineTo(0, top)
      ..close();
    final shift = -(seed * 337 % 900).toDouble();
    canvas.drawPath(slab, _grain(shift, 0, .9 * k, .3 * k, const Color(0xFF4A3626)));
    canvas.drawPath(
      slab,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, top), const [Color(0xB3000000), Color(0x4D000000), Color(0x0AFFE9CC)], const [0, .5, 1]),
    );

    final front = RRect.fromRectAndCorners(Rect.fromLTRB(0, top, w, bottom), bottomLeft: Radius.circular(2.5 * k), bottomRight: Radius.circular(2.5 * k));
    canvas.save();
    canvas.clipRRect(front);
    canvas.drawRect(front.outerRect, _grain(shift * 1.3 - 120, top - 60 * k, .8 * k, .42 * k, const Color(0xFF35261A)));
    canvas.drawRect(
      front.outerRect,
      Paint()..shader = ui.Gradient.linear(Offset(0, top), Offset(0, bottom), const [Color(0x1AFFE9CC), Color(0x33000000), Color(0x99000000)], const [0, .35, 1]),
    );
    canvas.drawRect(Rect.fromLTWH(0, bottom - 1.2, w, 1.2), Paint()..color = const Color(0x80000000));
    canvas.restore();

    final side = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(w, 0),
        const [Color(0x80000000), Color(0x1F000000), Color(0x00000000), Color(0x00000000), Color(0x4D000000)],
        const [0, .22, .5, .86, 1],
      );
    canvas.drawPath(slab, side);
    canvas.drawRRect(front, side);

    canvas.drawRect(
      Rect.fromLTWH(0, top - .6, w, 1.4),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(w, 0), const [Color(0x1FFFE3C2), Color(0x59FFE3C2), Color(0x8CFFE3C2), Color(0x33FFE3C2)], const [0, .4, .74, 1]),
    );
  }

  @override
  bool shouldRepaint(_PlankPainter old) => old.wood != wood || old.seed != seed || old.k != k;
}
