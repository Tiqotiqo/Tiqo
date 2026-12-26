import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/vault.dart';

Database sample() {
  final d = Database.blank(name: 'Courses')..rows.clear();
  final status = d.props[1];
  final grade = d.addProp(PropType.number, name: 'Grade');
  final tags = d.addProp(PropType.multi, name: 'Tags');
  final done = d.addProp(PropType.check, name: 'Done');
  final due = d.addProp(PropType.date, name: 'Due');
  final hard = optionFor(tags, 'hard');
  for (final (n, s, g, t, ok, day) in [
    ('Calculus', 0, 7.5, true, true, '2026-12-20'),
    ('Physics', 1, 4.0, false, false, '2026-12-01'),
    ('Algorithms', 2, 9.0, true, true, null),
    ('History', 1, null, false, false, '2027-01-10'),
  ]) {
    d.addRow(cells: {d.titleProp.id: n, status.id: status.options[s].id, grade.id: ?g, if (t) tags.id: [hard.id], if (ok) done.id: true, due.id: ?day});
  }
  return d;
}

List<String> names(Database d, DbView v) => [for (final r in viewRows(d, v)) d.rowTitle(r)];

void main() {
  test('survives a JSON round trip', () {
    final d = sample();
    final c = Database.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map);
    expect(c.name, 'Courses');
    expect(c.props.map((p) => p.type), d.props.map((p) => p.type));
    expect(c.rows.length, 4);
    expect(names(c, c.views.first), names(d, d.views.first));
    expect(c.props[1].options.length, 3);
  });

  test('filters', () {
    final d = sample();
    final v = d.views.first;
    v.filters.add(DbFilter(prop: d.props[2].id, op: FilterOp.greater, value: 5));
    expect(names(d, v), ['Calculus', 'Algorithms']);
    v.filters
      ..clear()
      ..add(DbFilter(prop: d.props[4].id, op: FilterOp.checked));
    expect(names(d, v), ['Calculus', 'Algorithms']);
    v.filters
      ..clear()
      ..add(DbFilter(prop: d.props[1].id, op: FilterOp.equals, value: d.props[1].options[1].id));
    expect(names(d, v), ['Physics', 'History']);
    v.filters
      ..clear()
      ..add(DbFilter(prop: d.props[5].id, op: FilterOp.less, value: '2026-12-15'));
    expect(names(d, v), ['Physics']);
    v.filters
      ..clear()
      ..add(DbFilter(prop: d.titleProp.id, op: FilterOp.contains, value: 'IC'));
    expect(names(d, v), ['Physics']);
    v.filters.clear();
    expect(names(d, v).length, 4);
    expect([for (final r in viewRows(d, v, query: 'alg')) d.rowTitle(r)], ['Algorithms']);
  });

  test('sort keeps empty values last both ways', () {
    final d = sample();
    final v = d.views.first..sortProp = d.props[2].id;
    expect(names(d, v), ['Physics', 'Calculus', 'Algorithms', 'History']);
    v.asc = false;
    expect(names(d, v), ['Algorithms', 'Calculus', 'Physics', 'History']);
    v.sortProp = d.titleProp.id;
    v.asc = true;
    expect(names(d, v), ['Algorithms', 'Calculus', 'History', 'Physics']);
  });

  test('board columns follow the options, then the rows without one', () {
    final d = sample();
    d.addRow(cells: {d.titleProp.id: 'Loose'});
    final g = groupRows(d.props[1], d.rows);
    expect(g.length, 4);
    expect([for (final c in g) c.$4.length], [1, 2, 1, 1]);
    expect(g.last.$1, isNull);
  });

  test('changing a type keeps what it can', () {
    final d = sample();
    final grade = d.props[2];
    d.changeType(grade, PropType.text);
    expect(d.rows.first.cells[grade.id], '7.5');
    d.changeType(grade, PropType.number);
    expect(d.rows.first.cells[grade.id], 7.5);
    final status = d.props[1];
    d.changeType(status, PropType.text);
    expect(d.rows.first.cells[status.id], isA<String>());
    d.changeType(status, PropType.select);
    expect(status.option(d.rows.first.cells[status.id]), isNotNull);
  });

  test('removing a property cleans rows and views', () {
    final d = sample();
    final v = d.views.first;
    final grade = d.props[2];
    v.sortProp = grade.id;
    v.filters.add(DbFilter(prop: grade.id, op: FilterOp.notEmpty));
    d.removeProp(grade);
    expect(d.prop(grade.id), isNull);
    expect(v.sortProp, isNull);
    expect(v.filters, isEmpty);
    expect(d.rows.every((r) => !r.cells.containsKey(grade.id)), isTrue);
    d.removeProp(d.titleProp);
    expect(d.props.first.type, PropType.text);
  });

  test('markdown table', () {
    final d = sample();
    d.views.first.hidden.addAll([d.props[3].id, d.props[4].id, d.props[5].id]);
    final md = dbMarkdown(d, d.views.first).split('\n');
    expect(md.first, contains('| Grade |'));
    expect(md[1], startsWith('| --- |'));
    expect(md.length, 6);
    expect(md[2], contains('7.5'));
  });

  test('templates are ready to use', () {
    for (final t in dbTemplates) {
      final d = dbFromTemplate(t);
      expect(d.props.length, greaterThan(3));
      if (d.firstImage != null) continue;
      expect(d.rows, isNotEmpty);
      expect(d.views.first.kind, ViewKind.table);
    }
  });

  test('las colecciones llevan portada, un tablero por estado y empiezan vacías', () {
    for (final t in dbCollections) {
      final d = dbFromTemplate(t);
      expect(d.name, templateName(t));
      expect(d.rows, isEmpty);
      expect([for (final v in d.views) v.kind], [ViewKind.gallery, ViewKind.table, ViewKind.board], reason: t);
      expect(d.coverOf(d.views.first), d.firstImage);
      expect(d.prop(d.views.last.groupProp)!.options.length, greaterThan(2));
      expect({for (final p in d.props) p.name}.length, d.props.length);
    }
  });

  test('una base guardada antes de las portadas y el lienzo se abre y se guarda igual', () {
    final old = {
      'id': 'a', 'name': 'Películas', 'icon': '',
      'props': [{'id': 't', 'name': 'Título', 'type': 'text'}, {'id': 'v', 'name': 'Vista', 'type': 'check'}, {'id': 'f', 'name': 'Archivo', 'type': 'file'}, {'id': 's', 'name': 'Estado', 'type': 'select', 'options': [{'id': 'o', 'name': 'Por ver', 'color': 0xFF98A2B3}]}, {'id': 'd', 'name': 'Día', 'type': 'date'}],
      'rows': [{'id': 'r', 'cells': {'t': 'Totoro', 'v': true, 's': 'o', 'd': '2026-01-05', 'f': {'name': 'a.png', 'path': '/x/a.png', 'size': 3}}, 'created': '2026-01-01T00:00:00.000', 'updated': '2026-01-01T00:00:00.000'}],
      'views': [
        {'id': 'w', 'name': 'Tabla', 'kind': 'table', 'asc': true},
        {'id': 'b', 'name': 'Tablero', 'kind': 'board', 'filters': [{'prop': 't', 'op': 'contains', 'value': 'o'}], 'sort': 't', 'asc': false, 'group': 's', 'hidden': ['v'], 'widths': {'#card': 300.0}},
        {'id': 'g', 'name': 'Galería', 'kind': 'gallery', 'asc': true},
        {'id': 'c', 'name': 'Calendario', 'kind': 'calendar', 'asc': true, 'date': 'd'},
      ],
      'created': '2026-01-01T00:00:00.000', 'updated': '2026-01-01T00:00:00.000',
    };
    final d = Database.fromJson(jsonDecode(jsonEncode(old)) as Map);
    expect(d.toJson(), old);
    expect(d.coverOf(d.views.first), isNull);
    d.changeType(d.props[2], PropType.image);
    expect((d.rows.first.cells['f']! as Map)['path'], '/x/a.png');
    expect(d.coverOf(d.views.first)!.id, 'f');
  });

  test('el lienzo recuerda sitios, zonas y líneas, y olvida las filas que ya no están', () {
    final d = Database.blank();
    final v = d.views.first..kind = ViewKind.canvas;
    v.spread.places[d.rows[0].id] = (10, -20, 240);
    v.spread.places['se fue'] = (0, 0, 220);
    v.spread.links.addAll([DbLink(d.rows[0].id, d.rows[1].id, label: 'sigue'), DbLink(d.rows[0].id, 'se fue')]);
    v.spread.zones.add(DbZone(id: 'z', name: 'Ahora', x: 1, y: 2, w: 300, h: 200, color: 0xFF4F90EC));
    v.spread.cam = (5, 6, .8);
    v.shape = CoverShape.square;
    final c = Database.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map).views.first;
    expect((c.kind, c.shape, c.spread.cam), (ViewKind.canvas, CoverShape.square, (5.0, 6.0, .8)));
    expect(c.spread.places, {d.rows[0].id: (10.0, -20.0, 240.0)});
    expect([for (final l in c.spread.links) l.label], ['sigue']);
    expect((c.spread.zones.single.name, c.spread.zones.single.w), ('Ahora', 300.0));
    expect(DbView.fromJson({'id': 'x', 'spread': 'roto'}).spread.isEmpty, isTrue);
  });
}
