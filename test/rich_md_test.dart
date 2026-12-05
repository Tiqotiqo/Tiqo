import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/ui/glyph.dart';
import 'package:tiqo/ui/icon_catalog.dart';
import 'package:tiqo/ui/notes/md_blocks.dart';

void main() {
  test('diagrama: nodos, formas, etiquetas y dirección', () {
    final p = FlowDiagram.parse('graph LR\n  A[Datos] --> B(Limpiar)\n  B --> C{¿Faltan?}\n  C -->|Sí| D[Rellenar]\n  C -->|No| E[Entrenar]\n  D -.-> E');
    expect(p, isNotNull);
    final (nodes, edges, lr) = p!;
    expect(lr, isTrue);
    expect(nodes.keys, ['A', 'B', 'C', 'D', 'E']);
    expect(nodes['C']!.label, '¿Faltan?');
    expect(edges.length, 5);
    expect(edges.where((e) => e.label == 'Sí').length, 1);
    expect(edges.last.dashed, isTrue);
  });

  test('diagrama: otros tipos de Mermaid no se dibujan', () {
    expect(FlowDiagram.parse('sequenceDiagram\n  A->>B: hola'), isNull);
  });

  test('avisos y fórmulas en bloque pasan a vallas; el código no se toca', () {
    final out = prepRich('> [!TIP] Truco\n> uno\n\n\$\$\nx^2\n\$\$\n\n```\n> [!NOTE] dentro\n```');
    expect(out, contains('```callout-tip\nTruco\nuno\n```'));
    expect(out, contains('```math\nx^2\n```'));
    expect(out, contains('> [!NOTE] dentro'));
  });

  test('catálogo de iconos: claves sol: se resuelven', () {
    expect(solarAll.length, greaterThan(1000));
    final k = 'sol:${solarAll.keys.first}';
    expect(glyphKey(k), k);
    expect(glyphIcon(k), isA<IconData>());
    expect(glyphKey('no-existe'), 'dot');
  });
}
