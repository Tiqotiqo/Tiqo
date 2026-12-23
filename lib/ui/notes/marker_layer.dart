import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../app/tokens.dart';
import '../reader/marker.dart';

const markerTag = Color(0x00FFD84A);

Color get flatMarker => markerOn(0, !C.light);

class MarkerLayer extends SingleChildRenderObjectWidget {
  const MarkerLayer({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => RenderMarkerLayer(!C.light);

  @override
  void updateRenderObject(BuildContext context, RenderMarkerLayer r) => r.dark = !C.light;
}

class RenderMarkerLayer extends RenderProxyBox {
  RenderMarkerLayer(this._dark);

  bool _dark;
  set dark(bool v) {
    if (v == _dark) return;
    _dark = v;
    markNeedsPaint();
  }

  List<List<Rect>> strokes() {
    final out = <List<Rect>>[];
    void walk(RenderObject o) {
      if (o is RenderMarkerLayer) return;
      if (o is RenderParagraph) out.addAll(_of(o));
      o.visitChildren(walk);
    }

    visitChildren(walk);
    return out;
  }

  Iterable<List<Rect>> _of(RenderParagraph p) sync* {
    final runs = <(int, int)>[];
    var at = 0;
    p.text.visitChildren((s) {
      final n = s is TextSpan ? s.text?.length ?? 0 : (s is PlaceholderSpan ? 1 : 0);
      if (n > 0 && s.style?.backgroundColor == markerTag) {
        runs.isNotEmpty && runs.last.$2 == at ? runs.last = (runs.last.$1, at + n) : runs.add((at, at + n));
      }
      at += n;
      return true;
    });
    if (runs.isEmpty) return;
    final to = p.getTransformTo(this);
    for (final (a, z) in runs) {
      final lines = <Rect>[];
      for (final b in p.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: z))) {
        final r = MatrixUtils.transformRect(to, b.toRect());
        if (lines.isNotEmpty && (lines.last.center.dy - r.center.dy).abs() < r.height * .5) {
          lines.last = lines.last.expandToInclude(r);
        } else {
          lines.add(r);
        }
      }
      if (lines.isNotEmpty) yield lines;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final (i, l) in strokes().indexed) {
      drawMarker(context.canvas, [for (final r in l) r.shift(offset)], 0, dark: _dark, seed: i * 31 + 7);
    }
    super.paint(context, offset);
  }
}
