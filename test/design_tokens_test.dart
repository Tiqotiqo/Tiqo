import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.endsWith('tokens.dart'));
  final literal = RegExp(r'fontSize: *(?:[^,)?]+\? *)?(\d+(?:\.\d+)?)(?: *: *(\d+(?:\.\d+)?))?');

  List<String> offenders(bool Function(double) bad) => [
        for (final f in files)
          for (final (i, l) in f.readAsLinesSync().indexed)
            for (final m in literal.allMatches(l))
              for (final g in [m[1], m[2]])
                if (g != null && bad(double.parse(g))) '${f.path}:${i + 1}  fontSize $g',
      ];

  test('ningún tamaño de letra con medio píxel', () {
    final bad = offenders((v) => v != v.roundToDouble());
    expect(bad, isEmpty, reason: 'Usa la escala Fs (lib/app/tokens.dart):\n${bad.join('\n')}');
  });

  test('los tamaños de texto normales salen de la escala Fs', () {
    final bad = offenders((v) => v >= 10 && v <= 16);
    expect(bad, isEmpty, reason: 'Cambia el número por Fs.micro/xxs/xs/sm/md/base/lg:\n${bad.join('\n')}');
  });

  test('ningún color repite a mano uno que ya tiene nombre en C', () {
    final tokens = {
      for (final m in RegExp(r'static const (\w+) = Color\((0x[0-9A-Fa-f]{8})\)').allMatches(File('lib/app/tokens.dart').readAsStringSync().split('class Lt').first)) m[2]!.toUpperCase(): m[1]!,
    };
    final bad = [
      for (final f in files)
        for (final (i, l) in f.readAsLinesSync().indexed)
          for (final m in RegExp(r'Color\((0x[0-9A-Fa-f]{8})\)').allMatches(l))
            if (m[1]!.toUpperCase() != '0XFFFFFFFF')
              if (tokens[m[1]!.toUpperCase()] case final name?) '${f.path}:${i + 1}  ${m[1]} → C.$name',
    ];
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('lo que se arrastra usa la sombra Sh.lifted', () {
    final bad = [
      for (final f in files)
        for (final (i, l) in f.readAsLinesSync().indexed)
          if (RegExp(r'(dragging|lifted) \? const \[BoxShadow').hasMatch(l)) '${f.path}:${i + 1}',
    ];
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('las curvas y los muelles salen de Mo y Spr', () {
    final bad = [
      for (final f in files)
        for (final (i, l) in f.readAsLinesSync().indexed)
          if (RegExp(r'Curves\.(?!linear\b)\w+|SpringDescription\(').hasMatch(l)) '${f.path}:${i + 1}  ${l.trim()}',
    ];
    expect(bad, isEmpty, reason: 'Usa Mo.enter/exit/move/pop o un muelle Spr (lib/app/tokens.dart):\n${bad.join('\n')}');
  });
}
