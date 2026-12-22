import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/note_blocks.dart';

const _rich = '''---
title: Newton
tags: [physics, study]
---
# Newton

Intro line one
still the same paragraph
- one
- two
  - child
  - child two
- [ ] three

1. first
2. second
3. third

| A | B |
| --- | --- |
| 1 | 2 |

```python
# not a heading

- not a list
```
> [!tip] Remember
> inside

\$\$
x^2

y
\$\$

![[Other note]]
***
Last words.
''';

List<String> _sources(String t) => [for (final b in splitBlocks(t)) b.source];

void main() {
  test('blocks cover the whole text', () {
    final bs = splitBlocks(_rich);
    expect([for (final b in bs) b.kind], [
      BlockKind.front, BlockKind.heading, BlockKind.para, BlockKind.item, BlockKind.item, BlockKind.item, BlockKind.item, BlockKind.item, BlockKind.item,
      BlockKind.table, BlockKind.fence, BlockKind.quote, BlockKind.math, BlockKind.embed, BlockKind.rule, BlockKind.para,
    ]);
    expect(bs[4].source, '- two\n  - child\n  - child two');
    var at = 0;
    for (final b in bs) {
      expect(_rich.substring(at, b.start).trim(), isEmpty);
      expect(_rich.substring(b.start, b.end), b.source);
      at = b.end;
    }
    expect(_rich.substring(at).trim(), isEmpty);
  });

  test('moving list items keeps the list tight', () {
    expect(moveBlock('- a\n- b\n- c', 2, 0), '- c\n- a\n- b');
    expect(moveBlock('- a\n- b\n- c', 0, 3), '- b\n- c\n- a');
    expect(moveBlock('- a\n  - x\n- b\n\nend\n', 0, 2), '- b\n- a\n  - x\n\nend\n');
  });

  test('numbers stay in place when the list was in order', () {
    expect(moveBlock('1. a\n2. b\n3. c', 2, 0), '1. c\n2. a\n3. b');
    expect(moveBlock('1. a\n1. b\n1. c', 2, 0), '1. c\n1. a\n1. b');
    expect(moveBlock('9. a\n   more\n10. b', 1, 0), '10. b\n9. a\n   more', reason: 'un número más largo rompería la sangría');
  });

  test('a paragraph never melts into its new neighbours', () {
    final t = moveBlock('- a\n- b\n\npara', 2, 1)!;
    expect(_sources(t), ['- a', 'para', '- b']);
    final r = moveBlock('text\n\n---\n\nmore', 2, 1)!;
    expect(_sources(r), ['text', 'more', '---']);
  });

  test('frontmatter stays on top and an open fence stays at the end', () {
    expect(moveBlock(_rich, 0, 3), isNull);
    expect(moveBlock(_rich, 3, 0), isNull);
    expect(moveBlock('a\n\n```\nopen\n', 1, 0), isNull);
    expect(moveBlock('a\n\n```\nopen\n', 0, 2), isNull);
  });

  test('CRLF survives', () {
    const t = '# A\r\n\r\npara\r\n- x\r\n- y\r\n';
    final r = moveBlock(t, 1, 4)!;
    expect(r.replaceAll('\r\n', ''), isNot(contains('\n')));
    expect(r, '# A\r\n\r\n- x\r\n- y\r\n\r\npara\r\n');
  });

  test('any move keeps every block as it was', () {
    final rnd = Random(4);
    final pieces = _sources(_rich).skip(1).toList()
      ..addAll(['    indented code', 'Title\n===', '* star\n\n  second paragraph', '2) b', '~~~\n```\n~~~', 'a | b\n--|--\n1 | 2', '+ plus\n  ```\n- raw\n\nraw\n  ```', '> quote\nlazy']);
    var moved = 0, tried = 0;
    for (var round = 0; round < 1500; round++) {
      final eol = round.isEven ? '\n' : '\r\n';
      final parts = [for (var i = 0; i < 2 + rnd.nextInt(7); i++) pieces[rnd.nextInt(pieces.length)]];
      final text = '${round % 5 == 0 ? '---\nkey: v\n---\n' : ''}${parts.join(rnd.nextInt(3) == 0 ? '\n' : '\n\n')}${rnd.nextBool() ? '\n' : ''}'.replaceAll('\n', eol);
      final bs = splitBlocks(text);
      final from = rnd.nextInt(bs.length), slot = rnd.nextInt(bs.length + 1);
      final res = moveBlock(text, from, slot);
      final fixed = bs[from].fixed || (slot == 0 && bs.first.fixed) || (slot > 1 && bs[slot - 1].fixed);
      if (slot == from || slot == from + 1 || fixed) continue;
      tried++;
      if (res == null) continue;
      moved++;
      String bare(String s) => s.replaceFirst(RegExp(r'^ {0,3}\d+(?=[.)])'), 'N');
      final want = [for (final b in bs) bare(b.source)];
      final x = want.removeAt(from);
      want.insert(slot > from ? slot - 1 : slot, x);
      expect([for (final b in splitBlocks(res)) bare(b.source)], want, reason: text);
      if (eol == '\r\n') expect(res.replaceAll('\r\n', ''), isNot(contains('\n')));
      expect(res.replaceAll(RegExp(r'\s'), '').length, text.replaceAll(RegExp(r'\s'), '').length);
    }
    expect(moved, greaterThan(tried * .95));
  });

  test('duplicate and remove touch only their block', () {
    expect(duplicateBlock('- a\n- b', 0), '- a\n- a\n- b');
    expect(removeBlock('a\n\nb\n\nc\n', 1), 'a\n\nc\n');
    expect(removeBlock('a\n\nb\n', 1), 'a\n');
    expect(_sources(removeBlock('para\n- x\n\nother', 1)), ['para', 'other']);
  });

  test('frontmatter properties', () {
    final p = frontProps('---\ntitle: "Newton"\ntags: [a, b]\naliases:\n  - uno\n  - dos\n---');
    expect(p.map((e) => e.$1), ['title', 'tags', 'aliases']);
    expect(p[0].$2, ['Newton']);
    expect(p[1].$2, ['a', 'b']);
    expect(p[2].$2, ['uno', 'dos']);
  });
}
