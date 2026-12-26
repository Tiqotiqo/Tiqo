import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/tokens.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return max(x, y) / min(x, y);
}

double _turn(double a, double b) => ((a - b + 540) % 360 - 180).abs();

List<int> _made(Color Function(int x, int y) at) => [
      for (var y = 0; y < 60; y++)
        for (var x = 0; x < 96; x++) ...[for (final c in [at(x, y)]) ...[(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round(), 255]],
    ];

Future<List<int>> _file(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync(), targetWidth: 96, targetHeight: 60);
  return (await (await codec.getNextFrame()).image.toByteData())!.buffer.asUint8List();
}

void _reads(Color c, String why) {
  addTearDown(() => C.light = false);
  for (final light in [false, true]) {
    C.light = light;
    final sheet = light ? Lt.s2 : Dk.s2;
    expect(_contrast(C.ink(c), sheet), greaterThan(4.5), reason: '$why ${light ? 'claro' : 'oscuro'}');
    C.accent = c;
    expect(_contrast(C.primary, C.onPrimary), greaterThan(7), reason: '$why botón');
    C.accent = null;
  }
}

void main() {
  test('ida y vuelta de OKLCH', () {
    for (final c in [Dk.amber, Dk.blue, Dk.green, Dk.text, Lt.red]) {
      final k = toLch(c), back = lch(k.l, k.c, k.h);
      expect((back.r - c.r).abs() + (back.g - c.g).abs() + (back.b - c.b).abs(), lessThan(.02));
    }
  });

  testWidgets('de cada cuadro sale un color vivo y legible', (t) async {
    final seen = <double>[];
    await t.runAsync(() async {
      for (final f in Directory('assets/art').listSync().whereType<File>()) {
        final px = await _file(f.path), c = accentOf(px)!, k = toLch(c);
        debugPrint('${f.path.split('/').last} ${c.toARGB32().toRadixString(16)} $k');
        expect(k.c, greaterThanOrEqualTo(.085), reason: f.path);
        seen.add(k.h);
        _reads(c, f.path);
      }
    });
    expect(seen.where((h) => h > 170 && h < 280).length, greaterThanOrEqualTo(3));
    expect(seen.where((h) => h < 110).length, greaterThanOrEqualTo(2));
  });

  test('imágenes difíciles', () {
    final r = Random(4);
    Color grain(Color c) => Color.fromARGB(255, ((c.r * 255) + r.nextInt(14) - 7).round().clamp(0, 255), ((c.g * 255) + r.nextInt(14) - 7).round().clamp(0, 255), ((c.b * 255) + r.nextInt(14) - 7).round().clamp(0, 255));
    const wine = Color(0xFFB02A45);
    final boat = accentOf(_made((x, y) => x > 40 && x < 52 && y > 30 && y < 40 ? wine : const Color(0xFF9A9C9E)))!;
    expect(_turn(toLch(boat).h, toLch(wine).h), lessThan(14));
    _reads(boat, 'barco');
    final half = toLch(accentOf(_made((x, _) => grain(x < 48 ? const Color(0xFF2B5EA8) : const Color(0xFFD9822B))))!);
    expect(min(_turn(half.h, toLch(const Color(0xFF2B5EA8)).h), _turn(half.h, toLch(const Color(0xFFD9822B)).h)), lessThan(16));
    final night = accentOf(_made((x, y) => y < 30 ? const Color(0xFF10182C) : const Color(0xFF1C3566)))!;
    expect(_turn(toLch(night).h, toLch(const Color(0xFF1C3566)).h), lessThan(16));
    _reads(night, 'noche');
    final sea = toLch(accentOf(_made((x, y) => y < 12 && x > 60 ? const Color(0xFFB9BDC2) : grain(const Color(0xFF2B6FA8))))!);
    expect(_turn(sea.h, toLch(const Color(0xFF2B6FA8)).h), lessThan(16));
    expect(toLch(accentOf(_made((x, _) => HSVColor.fromAHSV(1, x / 96 * 360, .8, .8).toColor()))!).c, greaterThan(.09));
    expect(accentOf(_made((x, y) => Color.fromARGB(255, x * 2, x * 2, x * 2))), isNull);
    expect(accentOf(_made((x, y) => x == 3 && y < 4 ? const Color(0xFFFF0000) : const Color(0xFF808080))), isNull);
    expect(accentOf(_made((x, y) => (x + y).isEven ? const Color(0xFF000000) : const Color(0xFFFFFFFF))), isNull);
  });
}
