import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/note_blocks.dart';
import 'package:tiqo/logic/note_columns.dart';

void main() {
  test('las columnas de antes se leen igual y los anchos van en la primera línea', () {
    final c = NoteColumns.parse('> [!columns]\n> izq\n>\n> ---\n>\n> der')!;
    expect(c.cols.map((c) => c.text), ['izq', 'der']);
    expect(c.even, isTrue);
    expect(NoteColumns.parse(c.source)!.cols.map((c) => c.text), ['izq', 'der']);
    final w = NoteColumns.parse('> [!columns] 60/40\n> a\n> ---\n> b')!;
    expect(w.shares, [.6, .4]);
    expect(w.source, startsWith('> [!columns] 60/40\n> a'));
    expect(NoteColumns.parse('> [!columns] Mi título\n> a\n> ---\n> b')!.title, 'Mi título');
    expect(NoteColumns.parse('> [!tip] a\n> b'), isNull);
  });

  test('una línea de guiones dentro del código no parte la columna', () {
    final c = NoteColumns.parse('> [!columns]\n> ```yaml\n> ---\n> a: 1\n> ```\n>\n> ---\n>\n> b')!;
    expect(c.cols, hasLength(2));
    expect(c.cols.first.text, '```yaml\n---\na: 1\n```');
  });

  test('poner un bloque al lado de otro, y sacarlo, deja la nota como estaba', () {
    const t = '# T\n\nuno\n\ndos\n\ntres';
    final a = relocateBlock(t, const NoteSpot(2), const NoteSpot(1, 1))!;
    expect(a, '# T\n\n> [!columns]\n> uno\n>\n> ---\n>\n> dos\n\ntres');
    expect(relocateBlock(t, const NoteSpot(2), const NoteSpot(1, 0))!, contains('> dos\n>\n> ---\n>\n> uno'));
    expect(relocateBlock(a, const NoteSpot(1, 1, 0), const NoteSpot(2)), t);
    expect(unstackColumns(a, 1), t);
  });

  test('dentro de unas columnas: otra más, reordenar y cambiar de lado', () {
    const t = '> [!columns] 70/30\n> a\n>\n> b\n>\n> ---\n>\n> c\n\nd';
    expect(NoteColumns.parse(splitBlocks(relocateBlock(t, const NoteSpot(1), const NoteSpot(0, 1))!).first.source)!.cols.map((c) => c.text), ['a\n\nb', 'd', 'c']);
    List<String> cols(String s) => [for (final c in NoteColumns.parse(splitBlocks(s).first.source)!.cols) c.text];
    expect(cols(relocateBlock(t, const NoteSpot(0, 0, 0), const NoteSpot(0, 0, 2))!), ['b\n\na', 'c']);
    expect(cols(relocateBlock(t, const NoteSpot(0, 0, 0), const NoteSpot(0, 1, 1))!), ['b', 'c\n\na']);
    expect(relocateBlock(t, const NoteSpot(0, 0, 0), const NoteSpot(0, 1, 1)), startsWith('> [!columns] 70/30'));
    expect(relocateBlock(t, const NoteSpot(0, 1, 0), const NoteSpot(0, 0, 0)), 'c\n\na\n\nb\n\nd');
    expect(relocateBlock(t, const NoteSpot(0, 0, 0), const NoteSpot(0, 0, 0)), isNull);
  });

  test('no se anidan, no pasan de cuatro y una lista sigue junta', () {
    const cols = '> [!columns]\n> a\n>\n> ---\n>\n> b';
    const t = '$cols\n\n$cols\n\nz';
    final four = relocateBlock(t, const NoteSpot(1), const NoteSpot(0, 2))!;
    expect(NoteColumns.parse(splitBlocks(four).first.source)!.cols.map((c) => c.text), ['a', 'b', 'a', 'b']);
    expect(relocateBlock(four, const NoteSpot(1), const NoteSpot(0, 0)), isNull);
    expect(relocateBlock(t, const NoteSpot(0), const NoteSpot(1, 0, 0)), isNull);
    final l = relocateBlock('- a\n- b\n- c', const NoteSpot(1), const NoteSpot(0, 1))!;
    expect(splitBlocks(l).map((b) => b.source).last, '- c');
    expect(relocateBlock(l, const NoteSpot(1), const NoteSpot(0, 0, 1)), contains('> - a\n> - c\n>\n> ---'));
  });

  test('un separador o un título subrayado no parten la columna', () {
    final a = relocateBlock('uno\n\n---', const NoteSpot(1), const NoteSpot(0, 1))!;
    expect(NoteColumns.parse(a)!.cols.map((c) => c.text), ['uno', '***']);
    final b = relocateBlock('Título\n---\n\ndos', const NoteSpot(1), const NoteSpot(0, 1))!;
    expect(NoteColumns.parse(b)!.cols.map((c) => c.text), ['## Título', 'dos']);
  });

  test('ningún viaje pierde un bloque', () {
    const t = 'a\n\n- b\n- c\n\n> [!columns] 30/70\n> d\n>\n> - e\n>\n> ---\n>\n> ```py\n> f\n> ```\n\n## g\nh';
    List<String> leaves(String s) => [
          for (final b in splitBlocks(s))
            if (NoteColumns.parse(b.source) case final c?) for (final x in c.cols) ...leaves(x.text) else b.source,
        ];
    final all = leaves(t)..sort();
    final spots = [for (var r = 0; r < 6; r++) NoteSpot(r), const NoteSpot(3, 0, 0), const NoteSpot(3, 0, 1), const NoteSpot(3, 1, 0)];
    final to = [for (var r = 0; r <= 6; r++) NoteSpot(r), for (var r = 0; r < 6; r++) for (final c in [0, 1, 2]) NoteSpot(r, c), for (final c in [0, 1]) for (final i in [0, 1, 2]) NoteSpot(3, c, i)];
    for (final a in spots) {
      for (final z in to) {
        final n = relocateBlock(t, a, z);
        if (n != null) expect(leaves(n)..sort(), all, reason: '${a.row},${a.col},${a.i} -> ${z.row},${z.col},${z.i}\n$n');
      }
    }
  });

  test('el cursor cae al final del bloque que se edita', () {
    const t = 'x\n\n> [!columns]\n> a\n>\n> bb\n>\n> ---\n>\n> c';
    expect(t.substring(0, columnOffset(t, const NoteSpot(1, 0, 1))), endsWith('> bb'));
    expect(columnOffset(t, const NoteSpot(1, 1, 0)), t.length);
  });
}
