import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/database.dart';
import 'package:tiqo/logic/csv.dart';
import 'package:tiqo/logic/csv_db.dart';

void main() {
  Object? cell(Database d, int row, int col) => d.rows[row].cells[d.props[col].id];

  test('cada columna toma el tipo de lo que contiene', () {
    final d = dbFromCsv('Nombre,Precio,Fecha,Pagado,Web,Código\nPan,1.5,2026-12-01,sí,https://a.es,007\nLeche,2,2026-12-03,no,https://b.es,012\n', name: 'Compra')!;
    expect([for (final p in d.props) p.type], [PropType.text, PropType.number, PropType.date, PropType.check, PropType.url, PropType.text]);
    expect(cell(d, 0, 1), 1.5);
    expect(cell(d, 1, 2), '2026-12-03');
    expect(cell(d, 0, 3), true);
    expect(cell(d, 0, 5), '007');
  });

  test('entiende los números escritos en español y en inglés', () {
    expect(csvNumbers(['1.234,5', '2.000']), [1234.5, 2000]);
    expect(csvNumbers(['1,234.5', '2,000']), [1234.5, 2000]);
    expect(csvNumbers(['0.125', '1.234']), [.125, 1.234]);
    final es = dbFromCsv('Mes;Total\nEnero;1.250\nMarzo;980\n', name: 'x')!;
    expect(cell(es, 0, 1), 1250);
    final en = dbFromCsv('Run,Score\na,1.250\nb,2.375\n', name: 'x')!;
    expect(cell(en, 0, 1), 1.25);
  });

  test('las fechas con barras deciden el orden mirando la columna entera', () {
    final d = dbFromCsv('A,B\nx,03/04/2026\ny,25/04/2026\n', name: 'x')!;
    expect(cell(d, 0, 1), '2026-04-03');
    final us = dbFromCsv('A,B\nx,03/04/2026\ny,04/25/2026\n', name: 'x')!;
    expect(cell(us, 0, 1), '2026-03-04');
    expect(dbFromCsv('A,B\nx,31/02/2026\n', name: 'x')!.props[1].type, PropType.text);
  });

  test('pocos valores repetidos se vuelven opciones', () {
    final d = dbFromCsv('T,Estado\na,Hecho\nb,Pendiente\nc,Hecho\nd,Hecho\n', name: 'x')!;
    expect(d.props[1].type, PropType.select);
    expect(d.props[1].options.map((o) => o.name), ['Hecho', 'Pendiente']);
    expect(d.props[1].option(cell(d, 2, 1))!.name, 'Hecho');
  });

  test('filas cortas, tabuladores y archivos vacíos', () {
    expect(dbFromCsv('A\tB\n1\n2\t3\n', name: 'x')!.rows, hasLength(2));
    expect(dbFromCsv('solo cabecera\n', name: 'x'), isNull);
    expect(csvSeparator('a;b,c;d'), ';');
  });

  test('los acentos llegan bien vengan en UTF-8, en UTF-16 o de una hoja de Windows', () {
    const text = 'Título;Año;Precio\r\nEl niño – «ñandú»;2001;3,50 €\r\n';
    final win = Uint8List.fromList([for (final c in text.codeUnits) c == 0x20AC ? 0x80 : (c == 0x2013 ? 0x96 : c)]);
    final utf16 = Uint8List.fromList([0xFF, 0xFE, for (final c in text.codeUnits) ...[c & 255, c >> 8]]);
    for (final b in [Uint8List.fromList(utf8.encode(text)), win, utf16]) {
      expect(csvText(b), text);
    }
    final d = dbFromCsv(csvText(win), name: 'x')!;
    expect([for (final p in d.props) p.name], ['Título', 'Año', 'Precio']);
    expect(d.rowTitle(d.rows.first), 'El niño – «ñandú»');
    expect(cell(d, 0, 2), 3.5);
  });

  test('comas, comillas y saltos de línea dentro de una celda, y la línea sep= de las hojas de cálculo', () {
    final d = dbFromCsv('sep=;\r\nObra;Nota\r\n"Uno; dos, ""tres""";"a\nb"\r\n', name: 'x')!;
    expect(d.props.map((p) => p.name), ['Obra', 'Nota']);
    expect((cell(d, 0, 0), cell(d, 0, 1)), ('Uno; dos, "tres"', 'a\nb'));
    final q = dbFromCsv('"Título; con punto y coma; y más",Año\nA,2001\n', name: 'x')!;
    expect(q.props, hasLength(2));
  });

  test('lo que se exporta se vuelve a importar igual', () {
    final d = dbFromCsv('T,Estado,Nota,Visto,Día\n"a, b",Hecho,1.5,yes,2026-01-02\nc,Hecho,2,no,2026-01-03\nd,Otro,,no,\ne,Otro,4,yes,2026-02-01\n', name: 'x')!;
    final back = dbFromCsv(dbToCsv(d, d.views.first), name: 'x')!;
    expect([for (final p in back.props) (p.name, p.type)], [for (final p in d.props) (p.name, p.type)]);
    for (var i = 0; i < 4; i++) {
      expect([for (final (k, p) in back.props.indexed) cellText(p, cell(back, i, k))], [for (final (k, p) in d.props.indexed) cellText(p, cell(d, i, k))]);
    }
  });

  test('veinte mil filas entran sin hacer esperar', () {
    final raw = StringBuffer('Título,Año,Tipo,Fecha,Nota\n');
    for (var i = 0; i < 20000; i++) {
      raw.write('"Película, número $i",${1950 + i % 70},${i.isEven ? 'Cine' : 'Serie'},2026-01-${(1 + i % 28).toString().padLeft(2, '0')},${i % 10}.5\n');
    }
    final w = Stopwatch()..start();
    final d = dbFromCsv(raw.toString(), name: 'x')!;
    expect(d.rows, hasLength(20000));
    expect([for (final p in d.props) p.type], [PropType.text, PropType.number, PropType.select, PropType.date, PropType.number]);
    // ignore: avoid_print
    print('CSV 20000 filas: ${w.elapsedMilliseconds} ms');
    expect(w.elapsedMilliseconds, lessThan(4000));
  });
}
