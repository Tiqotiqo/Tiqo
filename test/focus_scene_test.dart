import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/ui/focus/focus_scene.dart';

void main() {
  test('las escenas de antes pasan a un cuadro que existe', () {
    for (final k in ['night_city', 'street_lamp', 'lantern_tree', 'frog_pond', 'valley_river', 'forest_cabin', 'desk/cabin_rain', 'desk/fireplace_room', 'desk/girl_study', 'desk/cat_fireplace']) {
      expect(focusPainting(focusSceneNow(k)), isNotNull, reason: k);
    }
    expect(focusSceneNow(''), '');
    expect(focusSceneNow('custom'), 'custom');
  });

  test('el cuadro cubre la pantalla en cualquier forma', () {
    for (final p in focusPaintings) {
      for (final s in const [Size(390, 844), Size(1440, 900), Size(2560, 1080)]) {
        final b = sceneBox(s, 1920, 1300, p.focus);
        expect(b.left <= .01 && b.top <= .01 && b.right >= s.width - .01 && b.bottom >= s.height - .01, isTrue, reason: '${p.id} $s $b');
      }
    }
  });

  testWidgets('el tiempo de los cuadros solo corre si alguien lo mira, y frena despacio', (t) async {
    final c = SceneClock.instance, who = Object();
    void on() {}
    c.addListener(on);
    c.want(who, true);
    await t.pump(const Duration(seconds: 3));
    final at = c.time;
    expect(at, greaterThan(1.5));
    c.want(who, false);
    await t.pump(const Duration(seconds: 3));
    expect(c.ticking, isFalse);
    expect(c.time - at, inInclusiveRange(.2, 1.2));
    final still = c.time;
    await t.pump(const Duration(seconds: 5));
    expect(c.time, still);
    c.removeListener(on);
  });
}
