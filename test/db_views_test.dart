import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/database/db_cells.dart';
import 'package:tiqo/ui/database/db_list.dart';
import 'package:tiqo/ui/database/db_timeline.dart';
import 'package:tiqo/ui/database/db_view.dart';

String _on(int n) {
  final d = DateTime.now();
  return dayKey(DateTime(d.year, d.month, d.day + n));
}

Database _plan({int rows = 3, bool end = true}) {
  final d = Database.blank(name: 'Plan')..rows.clear();
  final a = d.addProp(PropType.date, name: 'Start'), b = end ? d.addProp(PropType.date, name: 'End') : null;
  for (var i = 0; i < rows; i++) {
    d.addRow(cells: {d.titleProp.id: 'Row $i', a.id: _on(i), if (b != null) b.id: _on(i + 4)});
  }
  return d;
}

bool _ready = false;

Future<void> _show(WidgetTester t, Database d, DbView v) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  await t.runAsync(() async {
    if (_ready) return;
    _ready = true;
    await initializeDateFormatting();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_vistas')).path);
    await Vault.instance.load();
  });
  Lang.es = false;
  t.view.physicalSize = const Size(1200, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: ListenableBuilder(listenable: Vault.instance, builder: (_, _) => Column(children: [Expanded(child: DbBody(db: d, view: v))])),
    ),
  ));
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
  debugDefaultTargetPlatformOverride = null;
}

Finder _named(String s) => find.descendant(of: find.byType(DbTimeline), matching: find.text(s));

Future<void> _pull(WidgetTester t, Offset from, double dx) async {
  final g = await t.startGesture(from, kind: PointerDeviceKind.mouse);
  for (var i = 0; i < 8; i++) {
    await g.moveBy(Offset(dx / 8, 0));
    await t.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() => Lang.es = false);
  tearDown(() => Lang.es = true);

  test('las vistas nuevas se guardan y una base vieja se lee igual', () {
    final d = _plan();
    d.views.add(DbView(id: 'x', name: 'Timeline', kind: ViewKind.timeline, dateProp: d.props[2].id, endProp: d.props[3].id, zoom: 'months'));
    d.views.add(DbView(id: 'y', name: 'List', kind: ViewKind.list));
    final c = Database.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map);
    expect([for (final v in c.views) v.kind], [ViewKind.table, ViewKind.timeline, ViewKind.list]);
    expect((c.view('x').endProp, c.view('x').zoom), (d.props[3].id, 'months'));
    final old = DbView.fromJson({'id': 'z', 'name': 'Cal', 'kind': 'calendar', 'date': 'q'});
    expect((old.kind, old.dateProp, old.endProp, old.zoom), (ViewKind.calendar, 'q', null, null));
    expect(old.toJson().keys, isNot(contains('end')));
  });

  test('quitar la fecha de fin, o cambiarle el tipo, la quita de la vista', () {
    for (final gone in [true, false]) {
      final d = _plan();
      final v = d.views.first..endProp = d.props[3].id;
      gone ? d.removeProp(d.props[3]) : d.changeType(d.props[3], PropType.text);
      expect(v.endProp, isNull);
    }
  });

  test('el tramo de una fila y mover un día conservan lo suyo', () {
    final d = _plan(rows: 1), a = d.props[2], b = d.props[3], r = d.rows.first;
    r.cells[a.id] = '2026-03-27T09:30';
    r.cells[b.id] = '2026-03-30';
    expect(rowSpan(r, a, b), (DateTime(2026, 3, 27), DateTime(2026, 3, 30)));
    expect(daysFrom(DateTime(2026, 3, 27), DateTime(2026, 3, 30)), 3);
    putDay(r, a, DateTime(2026, 4, 2));
    expect(r.cells[a.id], '2026-04-02T09:30');
    expect(rowSpan(r, a, b), (DateTime(2026, 4, 2), DateTime(2026, 4, 2)));
    r.cells[a.id] = 'mañana';
    expect(rowSpan(r, a, b), isNull);
  });

  test('mover una fila la deja entre las que se ven', () {
    final d = _plan(rows: 5), r = [...d.rows];
    d.moveRow(r[0], next: r[3], prev: r[1]);
    expect([for (final x in d.rows) r.indexOf(x)], [1, 2, 0, 3, 4]);
    d.moveRow(r[1], prev: r[4]);
    expect([for (final x in d.rows) r.indexOf(x)], [2, 0, 3, 4, 1]);
  });

  testWidgets('en el cronograma se mueve la barra y se alarga por el borde', (t) async {
    final d = _plan(rows: 2), a = d.props[2], b = d.props[3];
    await _show(t, d, DbView(id: 'v', name: 'T', kind: ViewKind.timeline, dateProp: a.id, endProp: b.id));
    final at = t.getTopLeft(_named('Row 0'));
    await _pull(t, at + const Offset(40, 8), 80);
    expect((d.rows[0].cells[a.id], d.rows[0].cells[b.id]), (_on(2), _on(6)));
    final left = t.getTopLeft(_named('Row 0')).dx - 11;
    expect(left - (at.dx - 11), closeTo(80, .5));
    await _pull(t, Offset(left + 5 * 40 - 2 - 3, at.dy + 8), 120);
    expect((d.rows[0].cells[a.id], d.rows[0].cells[b.id]), (_on(2), _on(9)));
    await _pull(t, Offset(left + 3, at.dy + 8), 1200);
    expect((d.rows[0].cells[a.id], d.rows[0].cells[b.id]), (_on(9), _on(9)));
    expect(d.rows[1].cells[a.id], _on(1));
    expect(t.takeException(), isNull);
    await _end(t);
  });

  testWidgets('sin fecha de fin, alargar la crea y se puede deshacer', (t) async {
    final d = _plan(rows: 1, end: false), a = d.props[2];
    final v = d.views.first
      ..kind = ViewKind.timeline
      ..dateProp = a.id;
    await _show(t, d, v);
    final x = t.getTopLeft(_named('Row 0')).dx - 7, y = t.getCenter(_named('Row 0')).dy;
    await _pull(t, Offset(x - 3, y), 80);
    expect(d.props.last.name, 'End');
    expect((d.rows[0].cells[a.id], d.rows[0].cells[d.props.last.id]), (_on(0), _on(2)));
    expect(t.takeException(), isNull);
    await _end(t);
  });

  testWidgets('con mil filas solo se montan las que se ven', (t) async {
    final d = _plan(rows: 1000);
    for (final v in [
      DbView(id: 'l', name: 'L', kind: ViewKind.list),
      DbView(id: 't', name: 'T', kind: ViewKind.timeline, dateProp: d.props[2].id, endProp: d.props[3].id),
      d.views.first,
    ]) {
      await _show(t, d, v);
      expect(find.textContaining(RegExp(r'^Row \d+$')).evaluate().length, inInclusiveRange(5, 90), reason: v.kind.name);
      expect(t.takeException(), isNull);
    }
    await _end(t);
  });

  testWidgets('la lista se reordena arrastrando, salvo si está ordenada', (t) async {
    final d = _plan(rows: 4), v = DbView(id: 'l', name: 'L', kind: ViewKind.list);
    await _show(t, d, v);
    final grips = find.byType(ReorderableDragStartListener);
    expect(grips, findsNWidgets(4));
    final g = await t.startGesture(t.getCenter(grips.first), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 9.5));
      await t.pump(const Duration(milliseconds: 60));
    }
    await g.up();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 80));
    }
    expect([for (final r in d.rows) d.rowTitle(r)], ['Row 1', 'Row 2', 'Row 0', 'Row 3']);
    v.sortProp = d.titleProp.id;
    await _show(t, d, v);
    Vault.instance.saveDb(d);
    await t.pump(const Duration(seconds: 1));
    expect(find.descendant(of: find.byType(DbList), matching: grips), findsNothing);
    await _end(t);
  });
}
