import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdraw/markdraw.dart' as md;
import 'package:markdraw/src/rendering/rough/draw_style.dart';
import 'package:markdraw/src/rendering/rough/rough_canvas_adapter.dart';

void main() {
  test('una elipse rayada no deja huecos', () async {
    for (final fill in [md.FillStyle.hachure, md.FillStyle.crossHatch, md.FillStyle.zigzag]) {
      for (var seed = 1; seed <= 12; seed++) {
        final rec = ui.PictureRecorder();
        final style = DrawStyle(
            strokeColor: const Color(0x00000000), backgroundColor: const Color(0xFF00FF00), fillStyle: fill, strokeWidth: 2, strokeStyle: md.StrokeStyle.solid, roughness: 1, opacity: 1, seed: seed);
        RoughCanvasAdapter().drawEllipse(Canvas(rec), md.Bounds.fromLTWH(0, 0, 460, 320), style);
        final img = await rec.endRecording().toImage(460, 320);
        final px = (await img.toByteData())!.buffer.asUint8List();
        for (var y = 0; y + 20 <= 320; y += 20) {
          for (var x = 0; x + 20 <= 460; x += 20) {
            final far = [for (final (a, b) in [(x, y), (x + 20, y), (x, y + 20), (x + 20, y + 20)]) (a - 230) * (a - 230) / (230 * 230) + (b - 160) * (b - 160) / (160 * 160)];
            if (far.any((d) => d > .84)) continue;
            var inked = 0;
            for (var j = y; j < y + 20; j++) {
              for (var i = x; i < x + 20; i++) {
                if (px[(j * 460 + i) * 4 + 3] > 40) inked++;
              }
            }
            expect(inked, greaterThan(20), reason: '$fill semilla $seed en $x,$y');
          }
        }
        img.dispose();
      }
    }
  });
}
