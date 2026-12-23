import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/ui/study/paper.dart';

double _ratio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + .05) / (min(x, y) + .05);
}

void main() {
  test('la tinta se lee en todos los papeles, también encima de una raya', () {
    for (final t in PaperTone.values) {
      for (final r in PaperRule.values) {
        final p = Paper(r, t);
        final line = Color.alphaBlend(t.dark ? const Color(0x38FFFFFF) : const Color(0x59607A96), p.fill);
        expect(_ratio(p.ink, p.fill), greaterThan(7), reason: '${t.name} ${r.name}');
        expect(_ratio(p.ink, line), greaterThan(4.5), reason: '${t.name} ${r.name} raya');
        expect(_ratio(p.soft, p.fill), greaterThan(4.5), reason: '${t.name} floja');
        expect(_ratio(p.bad, p.fill), greaterThan(4.5), reason: '${t.name} fallo');
      }
    }
  });
}
