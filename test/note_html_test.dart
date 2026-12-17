import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/note_html.dart';

void main() {
  test('note to clean HTML', () {
    final h = noteBodyHtml(
      '## Plan\n\nSee [[Physics|the physics note]] and [[Maths]] :star: today.\n\n'
      '> [!tip] Remember\n> Bring the **calculator**\n\n'
      '![[Embedded note]]\n\n'
      '| A | B |\n| --- | --- |\n| 1 | 2 |\n\n'
      '```\n[[not a link]] :star:\n```\n\n- [ ] To do',
      isIcon: (n) => n == 'star',
    );
    expect(h, contains('<h2>Plan</h2>'));
    expect(h, contains('See the physics note and Maths today.'));
    expect(h, contains('<aside class="callout callout-tip"><p><strong>Remember</strong></p>'));
    expect(h, contains('<strong>calculator</strong>'));
    expect(h, contains('<em>Embedded note</em>'));
    expect(h, contains('<table>'));
    expect(h, contains('[[not a link]] :star:'));
    expect(h, contains('type="checkbox"'));
  });

  test('full page escapes the title and adds it as heading', () {
    final p = noteHtmlPage('A <b> & C', 'Text', lang: 'es');
    expect(p, startsWith('<!DOCTYPE html>'));
    expect(p, contains('<html lang="es">'));
    expect(p, contains('<title>A &lt;b&gt; &amp; C</title>'));
    expect(p, contains('<p>Text</p>'));
  });

  test('app blocks are turned into text', () {
    final h = noteBodyHtml('```book\nabc\n```\n\n```dart\nx\n```', block: (lang, code) => lang == 'book' ? '**Sapiens** · Harari' : null);
    expect(h, contains('<strong>Sapiens</strong> · Harari'));
    expect(h, contains('<code class="language-dart">x'));
  });
}
