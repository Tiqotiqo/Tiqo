import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class TiqoOff extends SingleChildRenderObjectWidget {
  const TiqoOff({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTiqoOff();
}

class _RenderTiqoOff extends RenderProxyBox {}

abstract final class TiqoGround {
  static List<(double, double)> free(RenderObject root, Rect strip, double size, {RenderObject? skip, double air = 10, List<Rect>? floats}) {
    final busy = <(double, double)>[];
    void add(Rect r) {
      if (r.isEmpty || !r.isFinite || !r.overlaps(strip)) return;
      busy.add((r.left - size - air + 14, r.right + air - 14));
    }

    void visit(RenderObject o, Rect clip, bool scrolls) {
      if (identical(o, skip)) return;
      if (o is RenderBox) {
        if (!o.hasSize) return;
        if (o is _RenderTiqoOff) return add(MatrixUtils.transformRect(o.getTransformTo(null), Offset.zero & o.size).intersect(clip));
        if (o is RenderParagraph || o is RenderEditable || o is RenderImage) {
          final m = o.getTransformTo(null);
          var r = Offset.zero & o.size;
          if (!MatrixUtils.transformRect(m, r).overlaps(strip)) return;
          if (o is RenderParagraph && o.textDirection == TextDirection.ltr && o.textAlign == TextAlign.start) {
            r = Rect.fromLTWH(0, 0, math.min(o.size.width, o.getMaxIntrinsicWidth(double.infinity)), o.size.height);
          }
          return add(MatrixUtils.transformRect(m, r).intersect(clip));
        }
        if (!scrolls && o is RenderDecoratedBox && _raised(o.decoration) && o.size.width <= 640 && o.size.height <= 240) {
          final r = MatrixUtils.transformRect(o.getTransformTo(null), Offset.zero & o.size);
          if (r.overlaps(strip)) {
            floats?.add(r);
            add(r);
          }
        }
        final small = o is RenderCustomPaint && o.size.longestSide <= 48;
        if (small || o is RenderDecoratedBox && o.size.height <= 96 && o.size.width <= 480 && _painted(o.decoration)) {
          add(MatrixUtils.transformRect(o.getTransformTo(null), Offset.zero & o.size).intersect(clip));
        }
        if (o is RenderOpacity && o.opacity == 0 || o is RenderAnimatedOpacity && o.opacity.value == 0) return;
        scrolls = scrolls || o is RenderAbstractViewport;
        if (o is RenderAbstractViewport || o is RenderClipRect || o is RenderClipRRect) {
          clip = clip.intersect(MatrixUtils.transformRect(o.getTransformTo(null), Offset.zero & o.size));
          if (clip.isEmpty || !clip.overlaps(strip)) return;
        }
      }
      o is RenderExcludeSemantics ? o.visitChildren((c) => visit(c, clip, scrolls)) : o.visitChildrenForSemantics((c) => visit(c, clip, scrolls));
    }

    visit(root, strip, false);
    busy.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <(double, double)>[];
    final end = strip.right - size;
    var from = strip.left;
    for (final (a, b) in busy) {
      if (a > from) out.add((from, math.min(a, end)));
      from = math.max(from, b);
      if (from >= end) break;
    }
    if (from <= end) out.add((from, end));
    return [for (final g in out) if (g.$2 >= g.$1) g];
  }

  static bool _raised(Decoration d) => d is BoxDecoration && (d.boxShadow?.isNotEmpty ?? false);

  static bool _painted(Decoration d) => switch (d) {
        BoxDecoration(:final color, :final border, :final gradient, :final image) => (color?.a ?? 0) > .02 || border != null || gradient != null || image != null,
        ShapeDecoration(:final color, :final gradient, :final image) => (color?.a ?? 0) > .02 || gradient != null || image != null,
        _ => false,
      };

  static (double, double)? near(List<(double, double)> list, double x) {
    (double, double)? best;
    var far = double.infinity;
    for (final g in list) {
      final d = x < g.$1 ? g.$1 - x : (x > g.$2 ? x - g.$2 : 0.0);
      final cost = d + (g.$2 - g.$1 < 40 ? 60 : 0);
      if (cost < far) {
        far = cost;
        best = g;
      }
    }
    return best;
  }
}
