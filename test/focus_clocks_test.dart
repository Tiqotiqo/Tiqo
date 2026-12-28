import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/focus/focus_faces.dart';
import 'package:tiqo/ui/focus/focus_scene.dart';

void main() {
  setUpAll(() async => AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_clocks')).path));

  test('los relojes que ya no están pasan al pincel', () {
    final s = AppState.instance;
    for (final (was, now) in const [('canvas', 'brush'), ('day', 'brush'), ('cards', 'cards')]) {
      s.setSetting('focusFace', was);
      expect(focusFace(s), now);
    }
    for (final p in focusPaintings) {
      expect(File(p.large).existsSync() && File(p.asset).existsSync(), isTrue, reason: p.id);
    }
  });
}
