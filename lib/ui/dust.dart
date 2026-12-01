import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../data/app_state.dart';
import '../data/models.dart';

final Map<String, Set<GlobalKey>> dustKeys = {};

void registerDust(String id, GlobalKey k) => dustKeys.putIfAbsent(id, () => {}).add(k);

void unregisterDust(String id, GlobalKey k) {
  final set = dustKeys[id];
  set?.remove(k);
  if (set != null && set.isEmpty) dustKeys.remove(id);
}

class _Grain {
  _Grain(this.x, this.y, this.color, this.vx, this.vy, this.delay, this.spin);
  final double x;
  final double y;
  final int color;
  final double vx;
  final double vy;
  final double delay;
  final double spin;
}

Future<void> dissolve(BuildContext context, Iterable<Task> tasks, {String? toastText}) async {
  final list = tasks.toList();
  final s = AppState.instance;
  if (s.reduceMotion) {
    s.trash(list);
    return;
  }
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final obox = overlay?.context.findRenderObject();
  final shift = obox is RenderBox && obox.hasSize ? obox.globalToLocal(Offset.zero) : Offset.zero;
  final shots = <(Rect, ui.Image)>[];
  for (final t in list) {
    for (final k in [...?dustKeys[t.id]]) {
      final ro = k.currentContext?.findRenderObject();
      if (ro is! RenderRepaintBoundary || !ro.attached || !ro.hasSize) continue;
      try {
        final origin = ro.localToGlobal(Offset.zero);
        final img = await ro.toImage(pixelRatio: 1);
        shots.add((origin & ro.size, img));
      } catch (_) {}
    }
  }
  s.trash(list);
  if (overlay == null || shots.isEmpty) {
    for (final (_, img) in shots) {
      img.dispose();
    }
    return;
  }
  var area = 0.0;
  for (final (_, img) in shots) {
    area += img.width * img.height;
  }
  const maxGrains = 45000;
  final step = max(2, sqrt(area / maxGrains).ceil());
  final rand = Random();
  final grains = <_Grain>[];
  for (final (rect, img) in shots) {
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = img.width;
    final h = img.height;
    img.dispose();
    if (data == null) continue;
    final origin = rect.topLeft + shift;
    for (var y = 0; y < h; y += step) {
      for (var x = 0; x < w; x += step) {
        final i = (y * w + x) * 4;
        final a = data.getUint8(i + 3);
        if (a < 24) continue;
        final r = data.getUint8(i);
        final g = data.getUint8(i + 1);
        final b = data.getUint8(i + 2);
        grains.add(_Grain(
          origin.dx + x,
          origin.dy + y,
          (a << 24) | (r << 16) | (g << 8) | b,
          18 + rand.nextDouble() * 70,
          -(10 + rand.nextDouble() * 55),
          (x / w) * .5 + rand.nextDouble() * .12,
          rand.nextDouble() * 2 - 1,
        ));
      }
    }
  }
  if (grains.isEmpty || !overlay.mounted) return;
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _DustLayer(grains: grains, size: step.toDouble(), onDone: () => entry.remove()));
  overlay.insert(entry);
}

class _DustLayer extends StatefulWidget {
  const _DustLayer({required this.grains, required this.size, required this.onDone});
  final List<_Grain> grains;
  final double size;
  final VoidCallback onDone;

  @override
  State<_DustLayer> createState() => _DustLayerState();
}

class _DustLayerState extends State<_DustLayer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _DustPainter(widget.grains, _c, widget.size)),
      ),
    );
  }
}

class _DustPainter extends CustomPainter {
  _DustPainter(this.grains, this.anim, this.size) : super(repaint: anim);
  final List<_Grain> grains;
  final Animation<double> anim;
  final double size;

  @override
  void paint(Canvas canvas, Size _) {
    final t = anim.value;
    final n = grains.length;
    final pos = Float32List(n * 12);
    final cols = Int32List(n * 6);
    var k = 0;
    var c = 0;
    for (final g in grains) {
      final local = ((t - g.delay) / .55).clamp(0.0, 1.0);
      final e = Curves.easeOutCubic.transform(local);
      final x = g.x + g.vx * e + g.spin * 6 * e * e;
      final y = g.y + g.vy * e - 14 * e * e;
      final s = size * (1 - local * .6);
      final alpha = ((g.color >> 24) & 0xFF) * (1 - Curves.easeInQuad.transform(local));
      if (alpha <= 1) continue;
      final col = (alpha.round() << 24) | (g.color & 0xFFFFFF);
      pos[k++] = x;
      pos[k++] = y;
      pos[k++] = x + s;
      pos[k++] = y;
      pos[k++] = x;
      pos[k++] = y + s;
      pos[k++] = x + s;
      pos[k++] = y;
      pos[k++] = x + s;
      pos[k++] = y + s;
      pos[k++] = x;
      pos[k++] = y + s;
      for (var j = 0; j < 6; j++) {
        cols[c++] = col;
      }
    }
    if (k == 0) return;
    final v = ui.Vertices.raw(ui.VertexMode.triangles, Float32List.sublistView(pos, 0, k), colors: Int32List.sublistView(cols, 0, c));
    canvas.drawVertices(v, BlendMode.dst, Paint());
    v.dispose();
  }

  @override
  bool shouldRepaint(_DustPainter o) => o.grains != grains || o.size != size;
}
