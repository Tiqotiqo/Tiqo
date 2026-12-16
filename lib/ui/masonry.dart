import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Columnas que se llenan por la más corta: cada hijo toma su altura (Inicio y la Bóveda).
class Masonry extends MultiChildRenderObjectWidget {
  const Masonry({super.key, required this.cols, this.gap = 14, required super.children});
  final int cols;
  final double gap;

  @override
  RenderMasonry createRenderObject(BuildContext context) => RenderMasonry(cols, gap);

  @override
  void updateRenderObject(BuildContext context, RenderMasonry renderObject) => renderObject
    ..cols = cols
    ..gap = gap;
}

class _MasonryData extends ContainerBoxParentData<RenderBox> {}

class RenderMasonry extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _MasonryData>, RenderBoxContainerDefaultsMixin<RenderBox, _MasonryData> {
  RenderMasonry(this._cols, this._gap);
  int _cols;
  double _gap;
  set cols(int v) {
    if (v == _cols) return;
    _cols = v;
    markNeedsLayout();
  }

  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MasonryData) child.parentData = _MasonryData();
  }

  @override
  void performLayout() {
    final w = constraints.maxWidth;
    final cw = (w - _gap * (_cols - 1)) / _cols;
    final hs = List<double>.filled(_cols, 0);
    var child = firstChild;
    while (child != null) {
      var k = 0;
      for (var i = 1; i < _cols; i++) {
        if (hs[i] < hs[k] - .5) k = i;
      }
      child.layout(BoxConstraints.tightFor(width: cw), parentUsesSize: true);
      final d = child.parentData! as _MasonryData;
      d.offset = Offset(k * (cw + _gap), hs[k]);
      hs[k] += child.size.height + _gap;
      child = d.nextSibling;
    }
    final h = hs.reduce(max);
    size = constraints.constrain(Size(w, max(0, h - _gap)));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}
