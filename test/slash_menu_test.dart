import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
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
    for (final it in slashItems.where((it) => it.stage == null)) {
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
}
