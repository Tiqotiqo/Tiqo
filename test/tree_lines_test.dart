import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/rail.dart' show PanelRow;
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/app/tree_lines.dart';

import 'dart:io';
import 'package:tiqo/data/app_state.dart';

void main() {
  setUpAll(() async => AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_tree')).path));

  const depths = [0, 1, 1, 2, 1, 1, 0, 1];

  for (final (dpr, scale, off) in [(1.0, 1.0, 0.0), (1.25, 1.0, 0.0), (1.25, 1.5, 13.4), (1.5, 1.0, 7.3), (2.0, 1.0, 0.0)]) {
    testWidgets('el tronco es una sola línea de un píxel ×$dpr, letra ×$scale, desplazado $off', (t) async {
      t.view
        ..physicalSize = Size(300 * dpr, 500 * dpr)
        ..devicePixelRatio = dpr;
      addTearDown(t.view.reset);
      final scroll = ScrollController(initialScrollOffset: off), key = GlobalKey();
      var h = 0.0;
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: Colors.black,
            child: Padding(
              padding: const EdgeInsets.only(left: 10.3),
              child: Builder(builder: (c) {
                h = PanelRow.heightOf(c);
                return ListView(controller: scroll, children: [
                  TreeGuides(depths: depths, active: -1, child: Column(children: [for (final _ in depths) SizedBox(height: h)])),
                  const SizedBox(height: 600),
                ]);
              }),
            ),
          ),
        ),
      ));
      await t.pump();
      final (w, data) = (await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: dpr);
        return (img.width, (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!);
      }))!;
      int at(int x, int y) => data.getUint8((y * w + x) * 4);
      final x = ((10.3 + TreeLines.trunkX(1)) * dpr).floor();
      double y(double row) => (row * h - off) * dpr;
      final from = (y(.5) + 14 * dpr).ceil(), to = (y(5.5) - 6 * dpr).floor(), tone = at(x, from);
      expect(tone, greaterThan(20));
      for (var i = from; i < to; i++) {
        expect(at(x, i), tone, reason: 'fila de píxeles $i');
        expect(at(x - 1, i), 0, reason: 'a la izquierda, $i');
      }
      expect(at(x, y(6).round() + 2), 0);
      expect(at(((10.3 + TreeLines.trunkX(2)) * dpr).floor(), y(5).round()), 0);
      expect(C.light, isFalse);
      await t.pumpWidget(const SizedBox());
      scroll.dispose();
    });
  }
}
