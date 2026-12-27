import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/ui/focus/focus_scene.dart';

void main() {
  for (final (what, img) in [('sin foto', null), ('con una foto que no se abre', MemoryImage(Uint8List.fromList([1, 2, 3])))]) {
    testWidgets('$what, el reloj de puntos no lleva ninguna sombra', (t) async {
      await t.pumpWidget(MaterialApp(
        home: SceneScope(
          image: img,
          focus: Offset.zero,
          dim: .5,
          child: const Stack(children: [
            SceneShadeLayer(),
            Center(child: SceneShade(big: true, thin: true, child: SizedBox(width: 400, height: 200))),
          ]),
        ),
      ));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump();
      expect(find.descendant(of: find.byType(SceneShadeLayer), matching: find.byType(CustomPaint)), findsNothing);
    });
  }
}
