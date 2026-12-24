import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/note_table.dart';

void main() {
  const src = '| A | B |\n| :--- | ---: |\n| 1 | [[Nota|alias]] |\n| x \\| y | a<br>b |';

  test('a table reads and writes back the same', () {
    final t = NoteTableData.parse(src)!;
    expect(t.rows, [['A', 'B'], ['1', '[[Nota|alias]]'], ['x | y', 'a\nb']]);
    expect(t.aligns, [CellAlign.left, CellAlign.right]);
    expect(t.toString(), src);
    expect(NoteTableData.parse('A | B\n--- | ---\n1')!.toString(), '| A | B |\n| --- | --- |\n| 1 |  |');
    expect(NoteTableData.parse('una frase | con barra\ny otra'), isNull);
  });

  test('rows and columns come, go and move', () {
    final t = NoteTableData.parse(src)!;
    t.addCol(2);
    expect(t.rows.map((r) => r.length), everyElement(3));
    t.moveCol(0, 1);
    expect(t.rows.first, ['B', 'A', '']);
    expect(t.aligns, [CellAlign.right, CellAlign.left, CellAlign.none]);
    t.moveRow(2, -1);
    expect(t.rows[1][1], 'x | y');
    t.moveRow(1, -1);
    expect(t.rows.first, ['B', 'A', ''], reason: 'la cabecera no se mueve');
    t.removeRow(0);
    expect(t.rows.length, 3);
    t.removeCol(2);
    t.removeCol(1);
    t.removeCol(0);
    expect(t.cols, 1);
  });

  test('tab walks the cells and adds a row at the end', () {
    const text = 'Hola\n\n| A | B |\n| --- | --- |\n| 1 |  |\n\nfin';
    final a = text.indexOf('A') + 1;
    var r = tableTab(text, a)!;
    expect(r.text.substring(0, r.at), endsWith('| B'));
    r = tableTab(r.text, r.at)!;
    expect(r.text.substring(0, r.at), endsWith('| 1'));
    r = tableTab(r.text, r.at)!;
    r = tableTab(r.text, r.at)!;
    expect(r.text, 'Hola\n\n| A | B |\n| --- | --- |\n| 1 |  |\n|  |  |\n\nfin');
    r = tableTab(r.text, r.at, back: true)!;
    expect(r.text.substring(0, r.at), endsWith('| 1 | '));
    expect(tableTab(text, 2), isNull);
  });
}
