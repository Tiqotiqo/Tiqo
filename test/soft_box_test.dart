import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/soft_box.dart';

void main() {
  test('de una tarjeta oscura a un velo blanco no hay destello a mitad de camino', () {
    const back = Color(0xFF0C0B0A), solid = Color(0xFF574936), veil = Color(0x0DFFFFFF);
    double seen(Color c) => Color.alphaBlend(c, back).computeLuminance();
    final top = seen(solid);
    for (var i = 0; i <= 20; i++) {
      final box = Decoration.lerp(const SoftBox(color: solid), const SoftBox(color: veil), i / 20)! as BoxDecoration;
      expect(seen(box.color!), lessThanOrEqualTo(top + .002));
    }
    expect(mixSoft(solid, veil, 1), isSameColorAs(veil));
    expect(mixSoft(solid, veil, 0), isSameColorAs(solid));
  });
}
