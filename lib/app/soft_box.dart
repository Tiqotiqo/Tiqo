import 'package:flutter/widgets.dart';

Color mixSoft(Color a, Color b, double t) {
  final al = a.a + (b.a - a.a) * t;
  if (al <= 0) return b.withValues(alpha: 0);
  double ch(double x, double y) => ((x * a.a * (1 - t) + y * b.a * t) / al).clamp(0.0, 1.0);
  return Color.from(alpha: al.clamp(0.0, 1.0), red: ch(a.r, b.r), green: ch(a.g, b.g), blue: ch(a.b, b.b));
}

class SoftBox extends BoxDecoration {
  const SoftBox({super.color, super.border, super.borderRadius, super.boxShadow});

  static const _none = Color(0x00000000);

  @override
  BoxDecoration? lerpFrom(Decoration? a, double t) => a is BoxDecoration ? _mix(a, this, t) : super.lerpFrom(a, t);

  @override
  BoxDecoration? lerpTo(Decoration? b, double t) => b is BoxDecoration ? _mix(this, b, t) : super.lerpTo(b, t);

  static BoxDecoration? _mix(BoxDecoration a, BoxDecoration b, double t) => BoxDecoration.lerp(a, b, t)?.copyWith(color: mixSoft(a.color ?? _none, b.color ?? _none, t));
}
