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
}
