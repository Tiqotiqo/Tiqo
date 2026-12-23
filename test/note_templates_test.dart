import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/logic/note_templates.dart';

void main() {
  setUpAll(() => initializeDateFormatting());
  final at = DateTime(2026, 3, 4, 9, 5);
  String fill(String b) => fillTemplate(b, title: 'Cell', now: at);

  test('dates, times and title fill themselves in, in both languages', () {
    final was = Lang.es;
    addTearDown(() => Lang.es = was);
    Lang.es = false;
    expect(fill('{{date}} {{time}} {{title}}'), 'March 4, 2026 09:05 Cell‸');
    expect(fill('{{date:dddd D MMMM}}'), 'Wednesday 4 March‸');
    Lang.es = true;
    expect(fill('{{fecha}} {{HORA}} {{título}}'), '4 de marzo de 2026 09:05 Cell‸');
  });

  test('Obsidian formats, literals and other braces', () {
    expect(fill('{{date:YYYY-MM-DD}}'), '2026-03-04‸');
    expect(fill('{{date: DD/MM/YY }}'), '04/03/26‸');
    expect(fill('{{time:HH:mm:ss}}'), '09:05:00‸');
    expect(fill('{{date:YYYY [week] MM}}'), '2026 week 03‸');
    expect(fill('{{red:hello}} {{nope}}'), '{{red:hello}} {{nope}}‸');
  });

  test('the cursor goes where the template says, once', () {
    expect(fill('A {{cursor}} b {{cursor}}'), 'A ‸ b ');
    expect(fill('Tail\n\n'), 'Tail‸');
  });

  test('template folder in either language, also nested', () {
    expect(isTemplateFolder('Templates'), isTrue);
    expect(isTemplateFolder('plantillas/clase'), isTrue);
    expect(isTemplateFolder('University'), isFalse);
  });
}
