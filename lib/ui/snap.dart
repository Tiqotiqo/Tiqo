import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

double snapPx(BuildContext context, double v) {
  final k = MediaQuery.devicePixelRatioOf(context);
  return (v * k).roundToDouble() / k;
}

class SnapAlign extends SingleChildRenderObjectWidget {
  const SnapAlign({super.key, this.alignment = Alignment.center, super.child});
  final Alignment alignment;

  @override
  RenderObject createRenderObject(BuildContext context) => _SnapAlign(alignment, MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _SnapAlign)
    ..alignment = alignment
    ..ratio = MediaQuery.devicePixelRatioOf(context);
}

class _SnapAlign extends RenderPositionedBox {
  _SnapAlign(Alignment alignment, this._ratio) : super(alignment: alignment);

  double _ratio;
  set ratio(double v) {
    if (v == _ratio) return;
    _ratio = v;
    markNeedsLayout();
  }

  @override
  void alignChild() {
    super.alignChild();
    final at = child!.parentData! as BoxParentData;
    at.offset = Offset((at.offset.dx * _ratio).roundToDouble() / _ratio, (at.offset.dy * _ratio).roundToDouble() / _ratio);
  }
}
