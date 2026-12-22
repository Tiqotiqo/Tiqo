import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/flashcards.dart';
import 'package:tiqo/logic/grades.dart';

Exam ex(String id, DateTime d, {double? w, double? g, int? term}) => Exam(id: id, title: id, date: d, weight: w, grade: g, term: term);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('tarjetas en las notas', () {
    test('una línea, listas, dos sentidos y bloques', () {
      final c = parseCards('n', '# Tema :: no\n\nVelocidad :: espacio / tiempo\n- [ ] Masa :: kg\n1. perro ::: dog\n\nQ: ¿Qué es\nun MRU?\nA: Movimiento recto\n- constante\n\nP: sin respuesta\n\nfin');
      expect([for (final x in c) (x.front, x.back)], [
        ('Velocidad', 'espacio / tiempo'),
        ('Masa', 'kg'),
        ('perro', 'dog'),
        ('dog', 'perro'),
        ('¿Qué es\nun MRU?', 'Movimiento recto\n- constante'),
      ]);
      expect(c.map((x) => x.id).toSet().length, 5);
    });

    test('no confunde código, campos ni enlaces', () {
      expect(parseCards('n', '```\nstd::a :: b\n```\n`x :: y`\nstd::vector\nestado:: leído\n :: vacía'), isEmpty);
    });

    test('la identidad aguanta mover la línea y cambiar la respuesta', () {
      final a = parseCards('n', 'a :: 1').single, b = parseCards('n', '\n\n-  A  :: 2').single;
      expect(a.id, b.id);
      expect(parseCards('otra', 'a :: 1').single.id, isNot(a.id));
    });

    test('añadir, cambiar y quitar dejan el resto de la nota intacto', () {
      var body = appendCard('Hola\n', 'a', '1');
      expect(body, 'Hola\n\na :: 1\n');
      body = appendCard(body, 'b', '2', twoWay: true);
      expect(body, 'Hola\n\na :: 1\nb ::: 2\n');
      body = replaceCard(body, parseCards('n', body).first, 'a', '1\n2');
      expect(parseCards('n', body).first.back, '1\n2');
      body = replaceCard(body, parseCards('n', body).first, null, '');
      expect(parseCards('n', body).map((c) => c.front), ['b', '2']);
      expect(body, startsWith('Hola\n'));
    });

    test('conserva la viñeta al editar', () {
      const body = '- a :: 1\n- b :: 2';
      expect(replaceCard(body, parseCards('n', body)[1], 'c', '3'), '- a :: 1\n- c :: 3');
    });
  });

  group('repetición espaciada', () {
    final d0 = DateTime(2026, 3, 1, 18);

    test('a los días de su estabilidad se recuerda un 90 %', () {
      for (final s in [1.0, 7.0, 90.0]) {
        expect(Srs.recall(s, s), closeTo(.9, .001));
      }
      expect(Srs.recall(0, 5), 1);
    });

    test('una tarjeta nueva: fallo hoy, y cada respuesta más lejos que la anterior', () {
      expect(Srs.intervals(null, d0), [0, 1, 4, 14]);
      final m = Srs.rate(null, Grade.again, d0);
      expect(m.due, dateOnly(d0));
      expect(m.lapses, 0);
    });

    test('acertar a tiempo alarga el plazo; fallar lo acorta y la hace más difícil', () {
      CardMemory? m;
      var now = d0, before = 0;
      for (var i = 0; i < 5; i++) {
        m = Srs.rate(m, Grade.good, now);
        final gap = calDays(now, m.due);
        expect(gap, greaterThan(before));
        before = gap;
        now = m.due.add(const Duration(hours: 18));
      }
      expect(before, greaterThan(60));
      final bad = Srs.rate(m, Grade.again, now);
      expect(bad.stability, lessThan(m!.stability / 3));
      expect(bad.difficulty, greaterThan(m.difficulty));
      expect(bad.lapses, 1);
    });

    test('los botones nunca se cruzan y el tope es un año', () {
      for (final s in [.1, .5, 1.0, 2.0, 9.0, 80.0, 900.0]) {
        for (final d in [1.0, 5.0, 10.0]) {
          for (final gap in [0, 1, 10, 400]) {
            final m = CardMemory(stability: s, difficulty: d, last: d0, due: d0, first: '');
            final i = Srs.intervals(m, addDays(d0, gap));
            expect(i[1] <= i[2] && i[2] <= i[3] && i[3] <= 365 && i[1] >= 1, isTrue, reason: '$s $d $gap $i');
          }
        }
      }
    });

    test('repasar otra vez el mismo día no infla la memoria', () {
      final m = Srs.rate(null, Grade.good, d0);
      expect(Srs.rate(m, Grade.good, d0).stability, closeTo(m.stability, .001));
    });

    test('con examen, vuelve como tarde la víspera', () {
      expect(Srs.rate(null, Grade.easy, d0, before: addDays(d0, 6)).due, dateOnly(addDays(d0, 5)));
      expect(Srs.rate(null, Grade.easy, d0, before: addDays(d0, 1)).due, dateOnly(addDays(d0, 14)));
    });

    test('ida y vuelta en JSON, y basura', () {
      final m = Srs.rate(null, Grade.hard, d0, noteId: 'n', answer: 'x');
      final o = CardMemory.decode(m.encode())!;
      expect((o.stability, o.difficulty, o.last, o.due, o.first, o.reps, o.noteId, o.answerKey), (m.stability, m.difficulty, m.last, m.due, m.first, 1, 'n', m.answerKey));
      expect(CardMemory.decode('{'), isNull);
    });
  });

  group('mazo', () {
    late Vault v;
    setUpAll(() async {
      final dir = await Directory.systemTemp.createTemp('tiqo_study');
      await AppState.load(path: dir.path);
      v = Vault.instance;
      await v.load();
    });

    test('une nota, asignatura y tema; cuenta lo de hoy y no pierde la memoria al corregir la pregunta', () {
      final now = DateTime.now();
      final s = v.newSubject('Física X')..topics.add(Topic(id: 't1', name: 'Ondas'));
      final n = v.newNote(title: 'Ondas', body: [for (var i = 0; i < 30; i++) 'p$i :: r$i'].join('\n'));
      s.items.add(StudyItem(id: 'i1', kind: 'note', title: n.title, ref: n.id, topicId: 't1'));
      v.saveSubject(s);
      final loose = v.newNote(title: 'Otra', body: '#física-x\n\nsola :: sí');
      List<DeckCard> mine() => [for (final c in Deck.all(v)) if (c.subject?.id == s.id) c];
      expect(mine().length, 31);
      expect(mine().first.topic!.name, 'Ondas');
      expect(Deck.today(mine(), now).length, 20);
      final c = mine().first;
      Deck.rate(v, c, null, Grade.good, now);
      expect(Deck.today(mine(), now).length, 19);
      expect(Deck.today(mine(), addDays(now, 4)).length, 21);

      v.updateNote(n, (n) => n.body = n.body.replaceFirst('p0 ::', '¿p cero? ::'));
      final fixed = mine().first;
      expect(fixed.card.question, '¿p cero?');
      expect(fixed.memory, isNotNull);
      Deck.rate(v, fixed, fixed.memory, Grade.good, now);
      expect(v.memory(c.card.id), isNull);
      expect(v.memory(fixed.card.id), isNotNull);

      final back = jsonDecode(jsonEncode(v.exportMap())) as Map;
      v.setMemory(fixed.card.id, null);
      v.importMap({'misc': back['misc']});
      expect(mine().first.memory, isNotNull);
      v
        ..deleteNote(n)
        ..deleteNote(loose)
        ..deleteSubject(s);
      expect(mine(), isEmpty);
    });
  });

  group('notas del curso', () {
    final d = DateTime(2026, 10, 10);

    test('media con pesos, sin pesos y su evolución', () {
      expect(averageOf([ex('a', d, w: 40, g: 5), ex('b', d, w: 60, g: 10)]), 8);
      expect(averageOf([ex('a', d, g: 5), ex('b', d, w: 60, g: 10)]), 7.5);
      expect(averageOf([ex('a', d)]), isNull);
      final r = runningAverage([ex('b', addDays(d, 5), g: 9), ex('a', d, g: 5), ex('c', addDays(d, 9))]);
      expect([for (final (e, a) in r) (e.id, a)], [('a', 5.0), ('b', 7.0)]);
    });

    test('lo que hace falta en el siguiente y en todo lo que queda', () {
      final l = [ex('a', d, w: 20, g: 6), ex('b', addDays(d, 9), w: 40), ex('c', addDays(d, 40), w: 40)];
      expect(needInRest(l, 7), closeTo(7.25, .001));
      expect(needInNext(l, l[1], 7), closeTo((700 - 120 - 240) / 40, .001));
      expect(needInNext([l[1], l[2]], l[1], 7), 7);
      expect(needInRest([ex('a', d, w: 20), ex('b', d)], 7), isNull);
      expect(needInRest([ex('a', d, g: 4), ex('b', d)], 6), 8);
      expect(nextUngraded(l)!.id, 'b');
      expect(needInRest([l.first], 7), isNull);
    });

    test('trimestre por fecha, por elección y a través del año', () {
      expect(termAt(DateTime(2026, 12, 20), TermMode.tri), (year: 2026, n: 1));
      expect(termAt(DateTime(2027, 1, 20), TermMode.tri), (year: 2026, n: 2));
      expect(termAt(DateTime(2027, 1, 20), TermMode.sem), (year: 2026, n: 1));
      expect(termAt(DateTime(2027, 6, 1), TermMode.tri).n, 3);
      expect(termOf(ex('a', DateTime(2027, 1, 8), term: 1), TermMode.tri).n, 1);
      expect(termOf(ex('a', DateTime(2027, 6, 8), term: 3), TermMode.sem).n, 2);
    });

    test('una prueba guardada antes sigue valiendo', () {
      final e = Exam.fromJson({'id': 'a', 'title': 'T', 'date': '2026-01-01T00:00:00.000'});
      expect(e.term, isNull);
      expect(e.toJson().containsKey('term'), isFalse);
      expect(Exam.fromJson(ex('a', d, term: 2).toJson()).term, 2);
    });
  });
}
