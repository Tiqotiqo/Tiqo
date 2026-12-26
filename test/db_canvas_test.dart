import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/db_spread.dart';
import 'package:tiqo/ui/database/db_card.dart';
import 'package:tiqo/ui/database/db_cover.dart';
import 'package:tiqo/ui/database/db_faces.dart';
import 'package:tiqo/ui/database/db_view.dart';

bool _ready = false;

Database _some(int n) {
  final d = Database.blank(name: 'L')..rows.clear();
  for (var i = 0; i < n; i++) {
    d.addRow(cells: {d.titleProp.id: 'Row $i', d.props[1].id: d.props[1].options[i % 3].id});
  }
  d.views.first.kind = ViewKind.canvas;
  return d;
}

Future<void> _show(WidgetTester t, Database d) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  await t.runAsync(() async {
    if (_ready) return;
    _ready = true;
    await initializeDateFormatting();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_lienzo')).path);
    await Vault.instance.load();
  });
  Lang.es = false;
  Vault.instance.dbs[d.id] = d;
  t.view.physicalSize = const Size(1200, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: Scaffold(body: ListenableBuilder(listenable: Vault.instance, builder: (_, _) => Column(children: [Expanded(child: DbBody(db: d, view: d.views.first))]))),
  ));
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 30));
  debugDefaultTargetPlatformOverride = null;
}

Future<void> _pull(WidgetTester t, Offset from, Offset by) async {
  final g = await t.startGesture(from, kind: PointerDeviceKind.mouse);
  for (var i = 0; i < 10; i++) {
    await g.moveBy(by / 10);
    await t.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await t.pump(const Duration(milliseconds: 400));
}

Uint8List _image(int w, int h) => img.encodePng(img.Image(width: w, height: h)..clear(img.ColorRgb8(180, 90, 40)));

void main() {
  tearDown(() => Lang.es = true);
  double tall(DbRow r, double w) => 90;

  test('ordenar no encima ninguna ficha y cada zona rodea las suyas', () {
    final d = _some(23), s = d.views.first.spread;
    tidyBy(s, d.props[1], d.rows, tall);
    expect([for (final z in s.zones) z.name], [for (final o in d.props[1].options) o.name]);
    for (final (i, z) in s.zones.indexed) {
      for (final r in d.rows.where((r) => r.cells[d.props[1].id] == d.props[1].options[i].id)) {
        final c = cardRect(s, r, tall), q = zoneRect(z);
        expect(q.contains(c.topLeft) && q.contains(c.bottomRight), isTrue);
      }
    }
    for (final a in d.rows) {
      for (final b in d.rows) {
        if (a != b) expect(cardRect(s, a, tall).overlaps(cardRect(s, b, tall)), isFalse);
      }
    }
    final before = {...s.places};
    final r = d.addRow();
    expect(placeNew(s, d.rows, tall), isTrue);
    expect(cardRect(s, r, tall).top, greaterThan(s.zones.map((z) => zoneRect(z).bottom).reduce((a, b) => a > b ? a : b)));
    expect({...s.places}..remove(r.id), before);
  });

  testWidgets('una ficha se queda donde se deja, se deshace y sobrevive a cerrar', (t) async {
    final d = _some(6), s = d.views.first.spread;
    await _show(t, d);
    final id = d.rows[2].id, at = t.getCenter(find.text('Row 2'));
    final was = s.places[id]!;
    await _pull(t, at, const Offset(30, 260));
    final now = s.places[id]!;
    expect(now.$2 - was.$2, greaterThan(200));
    expect(find.byType(Dialog), findsNothing);
    final c = Database.fromJson(d.toJson()).views.first.spread.places[id]!;
    expect((c.$1, c.$2), (now.$1.roundToDouble(), now.$2.roundToDouble()));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect((s.places[id]!.$1 - was.$1).abs() + (s.places[id]!.$2 - was.$2).abs(), lessThan(2));
    expect(t.takeException(), isNull);
    await _end(t);
  });

  testWidgets('del borde de una ficha sale una línea hasta otra', (t) async {
    final d = _some(4), s = d.views.first.spread;
    await _show(t, d);
    final m = await t.createGesture(kind: PointerDeviceKind.mouse);
    await m.addPointer(location: t.getCenter(find.text('Row 0')));
    await m.moveTo(t.getCenter(find.text('Row 0')) + const Offset(1, 1));
    await t.pump(const Duration(milliseconds: 200));
    final card = t.getRect(find.ancestor(of: find.text('Row 0'), matching: find.byType(DbCard)));
    await m.moveTo(card.centerRight);
    await t.pump(const Duration(milliseconds: 50));
    await m.down(card.centerRight);
    final to = t.getCenter(find.text('Row 1'));
    for (var i = 1; i <= 8; i++) {
      await m.moveTo(Offset.lerp(card.centerRight, to, i / 8)!);
      await t.pump(const Duration(milliseconds: 16));
    }
    await m.up();
    await t.pump(const Duration(milliseconds: 200));
    expect([for (final l in s.links) (l.from, l.to)], [(d.rows[0].id, d.rows[1].id)]);
    expect(t.takeException(), isNull);
    await m.removePointer();
    await _end(t);
  });

  testWidgets('el texto de una línea que pasa por detrás de otra ficha se aparta para leerse', (t) async {
    final d = _some(3), s = d.views.first.spread;
    for (final (i, r) in d.rows.indexed) {
      s.places[r.id] = (i * 260, 0, 220);
    }
    s.places[d.rows[1].id] = (270, 0, 160);
    s.links.add(DbLink(d.rows[0].id, d.rows[2].id, label: 'x'));
    await _show(t, d);
    final card = t.getRect(find.ancestor(of: find.text('Row 1'), matching: find.byType(DbCard)));
    expect(t.getRect(find.text('x')).overlaps(card), isFalse);
    await _end(t);
  });

  testWidgets('con mil fichas solo se montan las que se ven y en reposo no pide fotogramas', (t) async {
    final d = _some(1000);
    await _show(t, d);
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(DbCard).evaluate().length, lessThan(420));
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(t.takeException(), isNull);
    await _end(t);
  });

  testWidgets('una imagen soltada en una ficha es su portada y en el hueco es una ficha nueva', (t) async {
    final d = dbFromTemplate('watch')..addRow();
    d.rows.first.cells[d.titleProp.id] = 'Totoro';
    await _show(t, d);
    final p = d.firstImage!, drop = t.state<CoverDropState>(find.byType(CoverDrop));
    await t.runAsync(() async {
      await drop.drop(d.rows.first.id, [('poster.png', _image(300, 450))]);
      await drop.drop(null, [('el_viaje-de-chihiro.jpg', _image(1600, 2400)), ('nota.txt', Uint8List(3))]);
    });
    await t.pump(const Duration(milliseconds: 300));
    expect((d.rows.first.cells[p.id]! as Map)['w'], 300);
    expect(d.rowTitle(d.rows[1]), 'El viaje de chihiro');
    final big = d.rows[1].cells[p.id]! as Map;
    expect((big['w'], big['h']), (733, 1100));
    expect(Vault.instance.blob(big['blob'] as String), isNotNull);
    expect(find.descendant(of: find.byType(DbGallery), matching: find.byType(Image)), findsNWidgets(2));
    final e = t.takeException();
    if (e is Error) debugPrintStack(stackTrace: e.stackTrace, maxFrames: 25);
    expect(e, isNull);
    await _end(t);
  });
}
