import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/dots.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = await Directory.systemTemp.createTemp('tiqo_dots');
    await AppState.load(path: dir.path);
  });

  test('un punto por día mientras quepan; si no, semanas, meses y años', () {
    expect(DotCount.fit(47, 60).$1, 47);
    expect(DotCount.fit(47, 60).$2, isNull);
    expect(DotCount.fit(61, 60).$1, 9);
    expect(DotCount.fit(61, 60).$2, isNotNull);
    expect(DotCount.fit(700, 60).$1, 23);
    expect(DotCount.fit(20000, 60).$1, 55);
  });

  for (final w in [60.0, 180.0, 320.0, 900.0]) {
    testWidgets('gráficas y contadores de puntos caben a $w', (t) async {
      await t.pumpWidget(MaterialApp(
        home: Material(
          child: Center(
            child: SizedBox(
              width: w,
              child: Column(children: [
                for (final n in [1, 7, 24, 31])
                  DotChart(
                    series: [for (var s = 0; s < 2; s++) [for (var i = 0; i < n; i++) (i * 7 + s) % 5]],
                    colors: const [Colors.white, Colors.grey],
                    labels: [for (var i = 0; i < n; i++) '$i'],
                    highlight: n - 1,
                    height: 90,
                    average: 2,
                  ),
                IntrinsicHeight(child: DotChart(series: const [[0, 3, 1]], height: 60)),
                DotTrack(.4),
                DotTrack.count(3, 200),
                DotTrack.count(0, 0),
                DotCount(47, color: Colors.white),
                DotCount(0, color: Colors.white),
                DotCount(-400, color: Colors.white),
              ]),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
