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
    for (final it in slashItems) {
      expect(slashSnippet(it).contains('‸'), isTrue, reason: it.en);
    }
  });
}
