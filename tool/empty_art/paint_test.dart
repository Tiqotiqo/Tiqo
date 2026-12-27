import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'empty_paint.dart';

void main() {
  final out = Platform.environment['EMPTY_OUT'];
  testWidgets('paisajes', skip: out == null, (t) async {
    await t.runAsync(() async {
      for (final s in Scene.values) {
        final b = await sceneImage(s, 360, 2).toByteData(format: ui.ImageByteFormat.png);
        File('$out/${s.name}.png').writeAsBytesSync(b!.buffer.asUint8List());
      }
    });
  });
}
