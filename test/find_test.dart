import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/find.dart';

void main() {
  int? s(String q, String name, [String more = '']) => Query(q).score(name, more);

  test('tildes, mayúsculas y palabras en otro orden', () {
    expect(s('fisica', 'Física'), 100);
    expect(s('EXÁMEN', 'Examen de Historia'), 90);
    expect(s('historia', 'Examen de Historia'), Query.sure);
    expect(s('historia examen', 'Examen de Historia'), 60);
    expect(s('quimica', 'Física'), isNull);
  });

  test('una errata se perdona, pero vale menos que lo escrito tal cual', () {
    for (final (q, name) in [('exmen', 'Examen final'), ('matematcias', 'Matemáticas'), ('fsica', 'Física'), ('histroia', 'Historia'), ('exame', 'Examen')]) {
      expect(s(q, name), isNotNull, reason: q);
    }
    expect(s('exmen', 'Examen final')! < Query.exact, isTrue);
    expect(s('casa', 'Pasa'), isNull);
    expect(s('sol', 'Sal'), isNull, reason: 'tres letras no dan para adivinar');
  });

  test('lo que está solo dentro cuenta el último', () {
    expect(s('mitosis', 'Tema 3', 'la mitosis tiene cuatro fases'), Query.exact);
    expect(s('tema mitosis', 'Tema 3', 'la mitosis tiene cuatro fases'), Query.exact);
    expect(s('meiosis', 'Tema 3', 'la mitosis'), isNull);
  });

  test('marca lo encontrado y enseña el trozo', () {
    expect(Query('fisi').marks('La Física'), [(3, 7)]);
    expect(Query('final exam').marks('Examen final'), [(0, 4), (7, 12)]);
    expect(Query('ana').marks('ana'), [(0, 3)]);
    final g = Query('mitosis').glimpse('# Tema 3\n\nLa célula se divide y entonces la **mitosis** tiene cuatro fases');
    expect(g, contains('mitosis tiene cuatro'));
    expect(g, startsWith('…'));
    expect(g, isNot(contains('*')));
  });
}
