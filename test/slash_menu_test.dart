import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/ui/notes/ref_things.dart' show refCatalog;
import 'package:tiqo/ui/notes/slash_menu.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  test('slash menu matches names in both languages, prefixes first', () {
    expect(slashMatches('').length, slashItems.length);
    expect(slashMatches('ta').first.en, 'Table');
    expect(slashMatches('ta').map((e) => e.en), contains('To-do'));
    expect(slashMatches('tabla').first.en, 'Table');
    expect(slashMatches('formula').first.en, 'Formula');
    expect(slashMatches('codigo').first.en, 'Code');
    expect(slashMatches('h2').first.en, 'Heading 2');
    expect(slashMatches('zzz'), isEmpty);
  });

  test('every snippet marks where the cursor goes', () {
    for (final it in slashItems.where((it) => it.stage == null && it.en != 'Time now')) {
      expect(slashSnippet(it).contains('‸'), isTrue, reason: it.en);
    }
  });

  test('table sizes', () {
    final t = tableSnippet(3, 4);
    final lines = t.split('\n');
    expect(lines.length, 5);
    expect(lines.first, matches(RegExp(r'^\| Columna? 1 \| Columna? 2 \| Columna? 3 \|$')));
    expect(lines[1], '| --- | --- | --- |');
    expect(lines[2], '| ‸ |  |  |');
    expect(slashMatches('3x4').single.snippet, tableSnippet(3, 4));
    expect(slashMatches('book').first.en, 'Book');
    expect(slashMatches('tab').first.stage, 'table');
  });

  test('recents go first and break ties, groups stay together', () {
    final l = slashMatches('', recent: ['Exam', 'Table']);
    expect(l.length, slashItems.length);
    expect(l.take(2).map((e) => e.en), ['Exam', 'Table']);
    expect(SlashPanel.groupAt(l, 2, 0), 'recent');
    expect(SlashPanel.groupAt(l, 2, 1), isNull);
    expect(SlashPanel.groupAt(l, 2, 2), 'block');
    expect(SlashPanel.groupsIn(slashItems, 0), 4);
    expect(slashTop(['Exam', 'Gone']), ['Exam', 'Table', 'Book', 'Sketch']);
    expect(slashMatches('ta', recent: ['Task with a date']).first.en, 'Task with a date');
    expect(withRecent(['a', 'b'], 'b'), ['b', 'a']);
  });

  test('a table with its size, a language and accents in both languages', () {
    for (final q in ['tabla 3x4', 'table 3 x 4', 'TABLA 3×4', '3x4']) {
      expect(slashMatches(q).single.snippet, tableSnippet(3, 4), reason: q);
    }
    expect(slashQuery.firstMatch('hola /tabla 3x4')![2], 'tabla 3x4');
    expect(slashQuery.hasMatch('y/o'), isFalse);
    expect(slashMatches('3').map((e) => e.en), ['Heading 3'], reason: 'un número suelto no es una tabla');
    expect(slashMatches('python').first.snippet, startsWith('```python'));
    expect(slashMatches('exámen').first.en, 'Exam');
    expect(slashMatches('columnas').first.en, 'Columns');
    expect(codeChoices(['SQL']).first.en, 'SQL');
  });

  test('an order takes its search with it, and options always come first', () {
    expect(slashMatches('libro').first.stage, 'book');
    final g = slashStaged('leo /libro mareas')!;
    expect((g.at, g.stage, g.skip, g.query), (4, 'book', 6, 'mareas'));
    expect(slashStaged('/hábito agua')!.stage, 'habit');
    expect(slashStaged('/canvas ideas')!.stage, 'board');
    expect(slashStaged('/timer 25')!.stage, 'timer');
    expect(slashStaged('ve a /home luego'), isNull);
    expect(slashStaged('y/libro mareas'), isNull);
  });

  test('every kind is found in both languages', () {
    for (final k in refCatalog) {
      for (final name in [k.en, k.es]) {
        expect(slashMatches(name).map((e) => e.stage), contains(k.kind), reason: name);
      }
    }
    for (final q in ['hora', 'hoy', 'mañana', 'tomorrow', 'temporizador', 'progreso', 'separador', 'llamada', 'casilla']) {
      expect(slashMatches(q), isNotEmpty, reason: q);
    }
  });

  test('a dash needs its word stuck to it: with a space it is a list', () {
    expect(dashQuery.firstMatch('a las -hora')![2], 'hora');
    for (final s in ['- hora', '-ho', 'bien-hecho', '---', '- [ ] hora', '-5']) {
      expect(dashQuery.hasMatch(s), isFalse, reason: s);
    }
    expect(dashMatches('hora').first.en, 'Time now');
    expect(dashMatches('hab').first.stage, 'habit');
    expect(dashMatches('comprar'), isEmpty);
  });

  test('search takes the words in any order', () {
    const l = [SlashItem(null, 'El mar', 'El mar', '', keys: 'Ana Ruiz'), SlashItem(null, 'Las mareas', 'Las mareas', '')];
    expect(pickMatches(l, 'ruiz mar').single.en, 'El mar');
    expect(pickMatches(l, 'mareas').single.en, 'Las mareas');
  });
}
