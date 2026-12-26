import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

Future<String> hardPhoto(String kind) async {
  final art = File('assets/art/$kind.webp');
  if (art.existsSync()) return base64Encode(art.readAsBytesSync());
  final (w, h) = switch (kind) { 'alta' => (500.0, 1100.0), 'ancha' => (2000.0, 420.0), 'mini' => (90.0, 60.0), _ => (1200.0, 800.0) };
  final rec = ui.PictureRecorder();
  final c = Canvas(rec), p = Paint(), all = Rect.fromLTWH(0, 0, w, h), rnd = Random(4);
  void fill(Color x) => c.drawRect(all, p..color = x);
  switch (kind) {
    case 'blanca':
      fill(Colors.white);
    case 'negra':
      fill(Colors.black);
    case 'mitad':
      fill(Colors.black);
      c.drawRect(Rect.fromLTWH(0, 0, w * .3, h), p..color = Colors.white);
    case 'cuadros':
      fill(Colors.black);
      for (var y = 0; y * 40 < h; y++) {
        for (var x = y % 2; x * 40 < w; x += 2) {
          c.drawRect(Rect.fromLTWH(x * 40.0, y * 40.0, 40, 40), p..color = Colors.white);
        }
      }
    case 'bosque':
      fill(const Color(0xFF14251A));
      for (var i = 0; i < 500; i++) {
        c.drawCircle(Offset(rnd.nextDouble() * w, rnd.nextDouble() * h), 4 + rnd.nextDouble() * 26, p..color = Color.lerp(const Color(0xFF0C1710), const Color(0xFFD9E08A), rnd.nextDouble() * rnd.nextDouble())!);
      }
    default:
      c.drawRect(all, p..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [const Color(0xFF2B4A8C), const Color(0xFFFFC46B), const Color(0xFFFFF3D0), const Color(0xFF7A2E1C)], [0, .5, .7, 1]));
  }
  final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
  return base64Encode((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
}
