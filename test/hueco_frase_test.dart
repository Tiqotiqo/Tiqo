import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/home/start_card.dart';

void main() {
  for (final size in const [Size(400, 800), Size(1400, 900)]) {
    testWidgets('lo que se acorta no deja hueco debajo (${size.width.round()})', (t) async {
      await t.runAsync(() async => AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_hueco')).path));
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Widget app(double h) => MaterialApp(home: Align(alignment: Alignment.topLeft, child: Column(children: [HoldHeight(child: SizedBox(width: 200, height: h)), const Text('abajo')])));
      double below() => t.getTopLeft(find.text('abajo')).dy;
      await t.pumpWidget(app(120));
      expect(below(), 120);
      await t.pumpWidget(app(60));
      await t.pump(const Duration(seconds: 3));
      expect(below(), 120, reason: 'mientras se marca, nada se mueve');
      await t.pump(const Duration(milliseconds: 1100));
      await t.pump();
      await t.pumpAndSettle();
      expect(below(), 60);
    });
  }
}
