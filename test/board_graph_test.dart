import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdraw/src/core/math/math.dart' as mm;
import 'package:markdraw/src/rendering/rough/freedraw_renderer.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/board/board_view.dart';
import 'package:tiqo/ui/notes/graph_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

void main() {
  final v = Vault.instance;
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_board');
    await AppState.load(path: dir.path);
    await v.load();
  });

  Future<void> open(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: v), ChangeNotifierProvider.value(value: AppState.instance), ChangeNotifierProvider.value(value: NoteNav.instance)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: Scaffold(body: w)),
    ));
    await t.pump(const Duration(seconds: 1));
  }

  Map<String, dynamic> card(String id, double x, double y) => {'id': id, 'type': 'text', 'text': id, 'x': x, 'y': y, 'width': 200, 'height': 100};

  testWidgets('una tarjeta arrastrada encaja con el borde de otra', (t) async {
    final b = v.newBoard()..canvas = {'nodes': [card('uno', 0, 0), card('dos', 300, 200)], 'edges': []};
    await open(t, BoardEditor(board: b, onBack: () {}));
    final zoom = t.getSize(find.byType(BoardEditor)).width > 0 ? 1.2 : 1.0;
    final g = await t.startGesture(t.getCenter(find.text('dos')), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(-30, 0));
    await t.pump();
    await g.moveBy(Offset(-(300 * zoom - 30) + 4, 0));
    await t.pump();
    await g.up();
    await t.pump(const Duration(seconds: 1));
    final x = b.nodes.firstWhere((n) => n['id'] == 'dos')['x'] as num;
    expect(x % 100, 0, reason: 'x=$x');
    expect(b.nodes.firstWhere((n) => n['id'] == 'uno')['x'], 0);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('una tarjeta borrada vuelve aunque ya se haya salido del tablero', (t) async {
    final b = v.newBoard()..canvas = {'nodes': [card('uno', 0, 0), card('dos', 300, 200)], 'edges': []};
    final inside = ValueNotifier(true);
    await open(t, ValueListenableBuilder(valueListenable: inside, builder: (_, on, _) => on ? BoardEditor(board: b, onBack: () {}) : const SizedBox.expand()));
    await t.tap(find.text('dos'));
    await t.pump(const Duration(milliseconds: 500));
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pump(const Duration(milliseconds: 600));
    inside.value = false;
    await t.pump(const Duration(milliseconds: 300));
    expect(b.nodes.map((n) => n['id']), ['uno']);
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.text('Deshacer'));
    await t.pump(const Duration(milliseconds: 900));
    expect(b.nodes.map((n) => n['id']), ['uno', 'dos']);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('varias a la vez: el grupo se lleva lo suyo', (t) async {
    final b = v.newBoard()
      ..canvas = {'nodes': [{'id': 'g', 'type': 'group', 'label': 'G', 'x': 0, 'y': 0, 'width': 300, 'height': 200}, card('dentro', 50, 50), card('fuera', 400, 50)], 'edges': []};
    await open(t, BoardEditor(board: b, onBack: () {}));
    await t.tap(find.text('fuera'));
    await t.pump(const Duration(milliseconds: 500));
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.tapAt(t.getCenter(find.text('dentro')) + const Offset(-130, -65));
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump(const Duration(milliseconds: 500));
    final g = await t.startGesture(t.getCenter(find.text('fuera')), kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 4; i++) {
      await g.moveBy(const Offset(0, 40));
      await t.pump();
    }
    await g.up();
    await t.pump(const Duration(seconds: 1));
    num y(String id) => b.nodes.firstWhere((n) => n['id'] == id)['y'] as num;
    expect(y('fuera'), greaterThan(60));
    expect(y('dentro') - 50, y('fuera') - 50);
    expect(y('g'), y('fuera') - 50);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('el zoom de los botones llega sin mover el centro', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final b = v.newBoard()..canvas = {'nodes': [card('uno', 0, 0)], 'edges': []};
    await open(t, BoardEditor(board: b, onBack: () {}));
    final before = t.getCenter(find.text('uno'));
    await t.tap(find.byIcon(Ic.minus));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('96 %'), findsOneWidget);
    final after = t.getCenter(find.text('uno')), still = (after - before * .8) / .2;
    expect(still.dx, closeTo(t.getCenter(find.byType(BoardEditor)).dx, 2));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('tocar una nota del grafo viaja hasta ella y la abre', (t) async {
    final a = v.newNote(title: 'Sol'), z = v.newNote(title: 'Luna');
    a.body = '[[Luna]]';
    NoteNav.instance.openNote(null);
    NoteNav.instance.setMode('graph');
    await open(t, const SizedBox(width: 1200, height: 800, child: NoteGraph()));
    for (var i = 0; i < 120; i++) {
      await t.pump(const Duration(milliseconds: 32));
    }
    final box = t.getRect(find.byType(NoteGraph));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    Offset? hit;
    for (var y = box.top + 60; y < box.bottom && hit == null; y += 8) {
      for (var x = box.left + 20; x < box.right; x += 8) {
        await mouse.moveTo(Offset(x, y));
        await t.pump();
        final m = t.widgetList<MouseRegion>(find.descendant(of: find.byType(NoteGraph), matching: find.byType(MouseRegion)));
        if (m.first.cursor == SystemMouseCursors.click) {
          hit = Offset(x, y);
          break;
        }
      }
    }
    expect(hit, isNotNull);
    await mouse.down(hit!);
    await mouse.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(NoteNav.instance.open, isNull);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    expect([a.id, z.id], contains(NoteNav.instance.open));
    expect(t.takeException(), isNull);
    await mouse.removePointer();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  test('el trazo adelgaza donde la mano corre y recoge las puntas', () {
    final pts = [
      for (var i = 0; i < 40; i++) mm.Point(i * 2.0, 0),
      for (var i = 1; i < 20; i++) mm.Point(78 + i * 14.0, 0),
    ];
    final o = FreedrawRenderer.outline(pts, 4)!;
    double at(double x) => o.where((p) => (p.x - x).abs() < 6).map((p) => p.y.abs()).reduce(max);
    expect(at(40), greaterThan(at(200)));
    expect(at(342), lessThan(at(200)));
    expect(FreedrawRenderer.outline(pts.take(3).toList(), 4), isNull);
  });

  testWidgets('muestra del trazo', (t) async {
    final out = Platform.environment['TIQO_TRAZO'];
    if (out == null) return;
    final rec = ui.PictureRecorder(), c = Canvas(rec)..drawColor(Colors.white, BlendMode.src);
    void line(double w, double y, double Function(int) dx, double Function(double) f) {
      final p = <mm.Point>[];
      var x = 40.0;
      for (var i = 0; i < 170 && x < 1100; i++) {
        p.add(mm.Point(x, y + f(x)));
        x += dx(i);
      }
      final o = FreedrawRenderer.outline(p, w)!;
      c.drawPath(Path()..addPolygon([for (final q in o) Offset(q.x, q.y)], true), Paint()..color = const Color(0xFF1E1E1E));
    }

    line(4, 100, (i) => 6 + 5 * sin(i / 9), (x) => 46 * sin(x / 40));
    line(8, 260, (i) => 7 + 6 * sin(i / 14), (x) => 50 * sin(x / 70));
    final loop = [for (var i = 0; i < 90; i++) mm.Point(300 + i * 3 + 60 * cos(i / 5), 430 + 60 * sin(i / 5))];
    c.drawPath(Path()..addPolygon([for (final q in FreedrawRenderer.outline(loop, 5)!) Offset(q.x, q.y)], true), Paint()..color = const Color(0xFF1E1E1E));
    final zig = [for (var i = 0; i < 60; i++) mm.Point(640 + i * 6.0, 430 + ((i % 12) < 6 ? i % 6 : 6 - i % 6) * 14.0)];
    c.drawPath(Path()..addPolygon([for (final q in FreedrawRenderer.outline(zig, 5)!) Offset(q.x, q.y)], true), Paint()..color = const Color(0xFF1E1E1E));
    await t.runAsync(() async {
      final im = await rec.endRecording().toImage(1140, 540);
      final d = await im.toByteData(format: ui.ImageByteFormat.png);
      File(out).writeAsBytesSync(d!.buffer.asUint8List());
    });
  });
}
