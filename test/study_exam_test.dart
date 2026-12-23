import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/flashcards.dart';
import 'package:tiqo/logic/mock_exam.dart';

Note _note() => Note(id: 'n', title: 'T', created: DateTime(2026), updated: DateTime(2026));

List<DeckCard> _deck(String body, {String? topicId}) => [for (final c in parseCards('n', body)) DeckCard(card: c, note: _note(), topicId: topicId)];

void main() {
  group('frases con huecos', () {
    test('una tarjeta por hueco, con los demás destapados', () {
      final c = parseCards('n', '- El {{agua}} hierve a {{100 °C}}');
      expect(c.map((c) => c.question), ['El $gapBlank hierve a 100 °C', 'El agua hierve a $gapBlank']);
      expect(c.map((c) => c.answer), ['agua', '100 °C']);
      expect(c.first.filled, ('El ', 'agua', ' hierve a 100 °C'));
      expect(c.first.id, isNot(c.last.id));
    });

    test('no confunde código, fórmulas, huecos vacíos ni una línea que es toda hueco', () {
      expect(parseCards('n', '```\na {{b}} c\n```\n`x {{y}} z`\n\$x_{{1}} + 2\$\nnada {{ }} aquí\n{{todo}}'), isEmpty);
    });

    test('una línea con «::» sigue siendo una tarjeta normal', () {
      final c = parseCards('n', 'Agua :: hierve a {{100}}').single;
      expect(c.gap, isFalse);
    });

    test('editar cambia la frase, y borrar destapa solo ese hueco', () {
      const body = 'Antes\n- El {{agua}} hierve a {{100 °C}}\nDespués';
      final c = parseCards('n', body);
      expect(replaceCard(body, c.last, null, ''), 'Antes\n- El {{agua}} hierve a 100 °C\nDespués');
      expect(replaceCard(body, c.first, null, ''), 'Antes\n- El agua hierve a {{100 °C}}\nDespués');
      expect(replaceCard(body, c.first, 'El {{hielo}} funde a 0 °C', ''), 'Antes\n- El {{hielo}} funde a 0 °C\nDespués');
    });

    test('tapar la misma palabra repetida borra la que toca', () {
      const body = 'a {{x}} b {{x}} c';
      final c = parseCards('n', body);
      expect(c.length, 2);
      expect(replaceCard(body, c.last, null, ''), 'a {{x}} b x c');
    });

    test('añadir deja la frase en una sola línea', () => expect(appendGap('Hola\n', ' La {{luz}}\nva rápido '), 'Hola\n\nLa {{luz}} va rápido\n'));
  });

  group('examen de prueba', () {
    final cards = _deck('uno :: 1\ndos :: 2\ntres :: 3\ncuatro :: 4\ncinco :: 5\nseis :: 6\n');

    test('cuatro opciones distintas, una buena y sin repetir pregunta', () {
      for (var seed = 0; seed < 30; seed++) {
        final q = buildMock(cards, cards, 6, Random(seed));
        expect({for (final x in q) x.card.card.id}.length, 6);
        for (final x in q) {
          expect(x.options.toSet().length, 4);
          expect(x.options[x.right], x.card.card.answer);
        }
      }
    });

    test('otra respuesta válida a la misma pregunta nunca sale como falsa', () {
      final d = [..._deck('gas noble :: helio'), ...parseCards('m', 'gas noble :: neón\na :: 1\nb :: 2\nc :: 3').map((c) => DeckCard(card: c, note: _note()))];
      for (var seed = 0; seed < 30; seed++) {
        final q = buildMock([d.first], d, 1, Random(seed)).single;
        expect(q.options, isNot(contains('neón')));
      }
    });

    test('las de dos sentidos entran una vez, y hacen falta cuatro respuestas distintas', () {
      expect(mockPool(_deck('a ::: 1\nb ::: 2')).length, 2);
      expect(mockReady(_deck('a :: sí\nb :: sí\nc :: no\nd :: no')), isFalse);
      expect(mockReady(cards), isTrue);
    });

    test('reparte entre los temas', () {
      final pool = [..._deck('1 :: uno\n2 :: dos\n3 :: tres\n4 :: cuatro\n5 :: cinco\n6 :: seis', topicId: 'a'), ..._deck('7 :: siete\n8 :: ocho', topicId: 'b')];
      final q = buildMock(pool, pool, 4, Random(1));
      expect(q.where((q) => q.card.topicId == 'b').length, 2);
    });

    test('la nota: las falladas restan solo si se pide, y nunca baja de cero', () {
      const a = [(true, false, 4), (true, false, 4), (false, false, 4), (false, true, 4)];
      expect(mockGrade(a), 5);
      expect(mockGrade(a, minus: true), closeTo((2 - 1 / 3) / 4 * 10, 1e-9));
      expect(mockGrade(const [(false, false, 4)], minus: true), 0);
      expect(mockGrade(const []), 0);
    });

    test('el tiempo usado no pasa del límite', () {
      final r = MockRun(subjectId: 's', questions: const [], start: DateTime(2026), limit: const Duration(minutes: 1));
      expect(r.left(DateTime(2026, 1, 1, 0, 0, 20)), const Duration(seconds: 40));
      expect(r.left(DateTime(2026, 1, 1, 2)), Duration.zero);
    });
  });

  test('las que más fallas: solo las falladas y sin asentar, de más a menos', () {
    CardMemory m(int lapses, double st) => CardMemory(stability: st, difficulty: 5, last: DateTime(2026), due: DateTime(2026), first: '2026-01-01', reps: 3, lapses: lapses, noteId: 'n', answerKey: '');
    final c = _deck('a :: 1\nb :: 2\nc :: 3\nd :: 4');
    DeckCard w(int i, CardMemory? k) => DeckCard(card: c[i].card, note: c[i].note, memory: k);
    final got = Deck.tough([w(0, m(1, 2)), w(1, null), w(2, m(3, 2)), w(3, m(2, 300))]);
    expect(got.map((c) => c.card.front), ['c', 'a']);
  });
}
