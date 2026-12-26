import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/database/db_view.dart';

bool _ready = false;
final _shot = GlobalKey();

Database _board({int rows = 4}) {
  final d = Database.blank(name: 'B')..rows.clear();
  final p = d.props[1];
  for (var i = 0; i < rows; i++) {
    d.addRow(cells: {d.titleProp.id: 'Row $i', p.id: p.options.first.id});
  }
  d.views.first
    ..kind = ViewKind.board
    ..groupProp = p.id;
  return d;
}

Future<void> _show(WidgetTester t, Database d) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  await t.runAsync(() async {
    if (_ready) return;
    _ready = true;
    await initializeDateFormatting();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_arrastre')).path);
    await Vault.instance.load();
  });
  Lang.es = false;
  Vault.instance.dbs[d.id] = d;
  t.view.physicalSize = const Size(1200, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: RepaintBoundary(
      key: _shot,
      child: Scaffold(
        backgroundColor: C.s2,
        body: ListenableBuilder(listenable: Vault.instance, builder: (_, _) => Column(children: [Expanded(child: DbBody(db: d, view: d.views.first))])),
      ),
    ),
  ));
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
  debugDefaultTargetPlatformOverride = null;
}

Future<List<int>> _light(WidgetTester t, List<Offset> at) async => (await t.runAsync(() async {
      final im = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      final d = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final out = [for (final p in at) d.getUint8((p.dy.round() * im.width + p.dx.round()) * 4 + 1)];
      im.dispose();
      return out;
    }))!;

void main() {
  tearDown(() => C.light = false);

  for (final light in [false, true]) {
    testWidgets('al coger una tarjeta y pasarla de columna no hay destello (${light ? 'claro' : 'oscuro'})', (t) async {
      C.light = light;
      Lang.es = false;
      final d = _board(), held = d.rows[1];
      await _show(t, d);
      final a = t.getTopLeft(find.text('To do')), b = t.getTopLeft(find.text('Doing'));
      final spots = [Offset(a.dx + 60, 760), Offset(b.dx + 60, 760)];
      final rest = await _light(t, spots);
      final g = await t.startGesture(t.getCenter(find.text('Row 1')), kind: PointerDeviceKind.mouse);
      final seen = <List<int>>[rest];
      Future<void> frames(int n) async {
        for (var i = 0; i < n; i++) {
          await t.pump(const Duration(milliseconds: 16));
          seen.add(await _light(t, spots));
        }
      }

      await t.pump(const Duration(milliseconds: 16));
      for (var i = 0; i < 4; i++) {
        await g.moveBy(const Offset(6, 0));
        await frames(1);
      }
      await frames(16);
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(28, 0));
        await frames(1);
      }
      await frames(16);
      await g.up();
      await frames(20);
      debugPrint('LUZ ${light ? 'claro' : 'oscuro'}: ${seen.map((s) => s.join('/')).join(' ')}');
      for (var k = 0; k < spots.length; k++) {
        final all = [for (final s in seen) s[k]];
        final far = all.map((v) => (v - rest[k]).abs()).reduce((x, y) => x > y ? x : y);
        expect(far, lessThan(24), reason: '$all');
      }
      expect(held.cells[d.props[1].id], d.props[1].options[1].id);
      await _end(t);
    });
  }

  testWidgets('la tarjeta cae en el hueco que se abre, vuelve si se suelta fuera, y con orden puesto no lo toca', (t) async {
    Lang.es = false;
    final d = _board(rows: 5), p = d.props[1], doing = p.options[1].id;
    for (final r in d.rows.skip(2)) {
      r.cells[p.id] = doing;
    }
    await _show(t, d);
    List<String> column() => [for (final r in d.rows) if (r.cells[p.id] == doing) d.rowTitle(r)];
    Future<void> carry(String name, Offset to) async {
      final from = t.getCenter(find.text(name)), g = await t.startGesture(from, kind: PointerDeviceKind.mouse);
      for (var i = 1; i <= 12; i++) {
        await g.moveTo(Offset.lerp(from, to, i / 12)!);
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.pump(const Duration(milliseconds: 250));
      await g.moveBy(const Offset(0, 1));
      await t.pump(const Duration(milliseconds: 250));
      await g.up();
      for (var i = 0; i < 24; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
    }

    final third = t.getCenter(find.text('Row 3'));
    await carry('Row 0', third + const Offset(0, -6));
    expect(column(), ['Row 2', 'Row 0', 'Row 3', 'Row 4']);
    await carry('Row 4', t.getCenter(find.text('Row 2')) + const Offset(0, -14));
    expect(column(), ['Row 4', 'Row 2', 'Row 0', 'Row 3']);
    await carry('Row 1', const Offset(1190, 790));
    expect(d.rows.firstWhere((r) => d.rowTitle(r) == 'Row 1').cells[p.id], p.options.first.id);
    expect(find.text('Row 1'), findsOneWidget);
    d.views.first.sortProp = d.titleProp.id;
    Vault.instance.saveDb(d);
    await t.pump();
    final order = [...d.rows];
    await carry('Row 1', t.getCenter(find.text('Row 0')));
    expect(d.rows, order);
    expect(column(), contains('Row 1'));
    expect(t.takeException(), isNull);
    await _end(t);
  });
}
