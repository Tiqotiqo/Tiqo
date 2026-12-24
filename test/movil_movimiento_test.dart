@Timeout(Duration(seconds: 30))
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/mobile/m_sheet_route.dart';
import 'package:tiqo/ui/motion/motion.dart';

Future<void> _load(WidgetTester t, {bool still = false}) async {
  await t.runAsync(() async => AppState.instance.setSettingQuiet('reduceMotion', still));
}

Future<void> _pump(WidgetTester t, Widget w) => t.pumpWidget(MaterialApp(home: Scaffold(body: w)));

void main() {
  setUpAll(() async => AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_mov')).path));

  Future<(int, int)> swipe(WidgetTester t, List<double> steps, {bool still = false}) async {
    await _load(t, still: still);
    var right = 0, left = 0;
    await _pump(t, SwipeAct(right: SwipeDo('a', Icons.check, C.green, () async => right++), left: SwipeDo('b', Icons.delete, C.red, () async => left++), child: const SizedBox(key: Key('fila'), height: 60, width: double.infinity, child: ColoredBox(color: Colors.white))));
    final home = t.getTopLeft(find.byKey(const Key('fila')));
    final g = await t.startGesture(t.getCenter(find.byKey(const Key('fila'))));
    for (final s in steps) {
      for (var i = 0; i < 10; i++) {
        await g.moveBy(Offset(s / 10, 0), timeStamp: Duration(milliseconds: 40 * i));
        await t.pump(const Duration(milliseconds: 40));
      }
    }
    await g.up();
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.byKey(const Key('fila'))), home);
    return (right, left);
  }

  testWidgets('deslizar: pasado el punto completa, a la izquierda borra', (t) async {
    expect(await swipe(t, [180]), (1, 0));
    expect(await swipe(t, [-180]), (0, 1));
  });

  testWidgets('deslizar: corto o arrepentido no hace nada', (t) async {
    expect(await swipe(t, [60]), (0, 0));
    expect(await swipe(t, [180, -160]), (0, 0));
  });

  testWidgets('deslizar funciona igual sin movimiento', (t) async => expect(await swipe(t, [180], still: true), (1, 0)));

  Future<(int, double)> pull(WidgetTester t, List<double> steps) async {
    await _load(t);
    var n = 0;
    await _pump(t, PullAct(label: 'tira', ready: 'suelta', onAct: () => n++, builder: (p) => ListView(physics: p, children: [for (var i = 0; i < 40; i++) SizedBox(height: 50, child: Text('f$i'))])));
    final g = await t.startGesture(const Offset(200, 200));
    for (final s in steps) {
      for (var i = 0; i < 10; i++) {
        await g.moveBy(Offset(0, s / 10));
        await t.pump(const Duration(milliseconds: 16));
      }
    }
    final past = find.text('suelta').evaluate().isNotEmpty;
    await g.up();
    await t.pumpAndSettle();
    expect(n == 1, past);
    expect(find.text('tira'), findsNothing);
    return (n, t.state<ScrollableState>(find.byType(Scrollable)).position.pixels);
  }

  testWidgets('tirar para apuntar: abre al pasar el punto, y subir el dedo lo cancela', (t) async {
    expect(await pull(t, [240]), (1, 0.0));
    expect((await pull(t, [70])).$1, 0);
    expect((await pull(t, [240, -200])).$1, 0);
  });

  testWidgets('tirar no estorba al bajar por la lista', (t) async {
    final r = await pull(t, [-300]);
    expect(r.$1, 0);
    expect(r.$2, greaterThan(100));
  });

  testWidgets('la página nace de su fila, se puede cortar a medias y vuelve a ella', (t) async {
    await _load(t);
    late BuildContext row;
    await _pump(t, Align(alignment: const Alignment(0, .5), child: Builder(builder: (c) {
      row = c;
      return const SizedBox(width: 300, height: 60);
    })));
    final nav = Navigator.of(row);
    final from = spotOf(row)!;
    nav.push(OriginRoute<void>(spot: () => spotOf(row), builder: (_) => const Text('dentro')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    Rect box() => t.getRect(find.ancestor(of: find.text('dentro'), matching: find.byType(ClipRRect)).first);
    expect(box().top, closeTo(from.top, 30));
    await t.pump(const Duration(milliseconds: 110));
    final mid = box();
    expect(mid.height, greaterThan(from.height));
    nav.pop();
    await t.pump();
    expect(box().height, closeTo(mid.height, 40));
    await t.pump(const Duration(milliseconds: 230));
    expect(box().top, closeTo(from.top, 20));
    await t.pumpAndSettle();
    expect(find.text('dentro'), findsNothing);
  });

  testWidgets('la página aparece de golpe sin movimiento', (t) async {
    await _load(t, still: true);
    await _pump(t, const SizedBox());
    Navigator.of(t.element(find.byType(Scaffold))).push(OriginRoute<void>(spot: () => const Rect.fromLTWH(0, 100, 300, 60), builder: (_) => const Text('dentro')));
    await t.pump();
    await t.pump();
    expect(t.getRect(find.ancestor(of: find.text('dentro'), matching: find.byType(ClipRRect)).first).size, const Size(800, 600));
  });

  testWidgets('la hoja sale de lo que se tocó y, arrastrada, se va hacia abajo', (t) async {
    await _load(t);
    await _pump(t, const SizedBox());
    const from = Rect.fromLTWH(700, 520, 60, 60);
    final r = MSheetRoute<void>(from: from, builder: (_) => const SizedBox(key: Key('hoja'), height: 300, width: 800));
    Navigator.of(t.element(find.byType(Scaffold))).push(r);
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(t.getTopLeft(find.byKey(const Key('hoja'))), const Offset(0, 300));
    final clip = find.ancestor(of: find.byKey(const Key('hoja')), matching: find.byWidgetPredicate((w) => w is ClipRRect && w.clipper != null));
    final c = t.widget<ClipRRect>(clip).clipper!.getClip(const Size(800, 300));
    expect(c.left, inInclusiveRange(1, 700));
    await t.pumpAndSettle();
    r.pull(60, 300);
    await t.pump();
    expect(t.getTopLeft(find.byKey(const Key('hoja'))).dy, closeTo(360, 1));
    r.release(900, 300);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hoja')), findsNothing);
  });

  testWidgets('pasar de día con el dedo: decide la distancia', (t) async {
    await _load(t);
    final days = <int>[];
    await _pump(t, SidePull(onShift: days.add, builder: (x) => const SizedBox.expand()));
    for (final dx in [-140.0, 140.0, 40.0]) {
      final g = await t.startGesture(const Offset(400, 300));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(Offset(dx / 10, 0), timeStamp: Duration(milliseconds: 60 * i));
      }
      await g.up(timeStamp: const Duration(seconds: 2));
      await t.pumpAndSettle();
    }
    expect(days, [1, -1]);
  });

  testWidgets('el hueco del teclado va pegado y acompaña los saltos', (t) async {
    await _load(t);
    Future<void> kb(double v) => t.pumpWidget(MediaQuery(data: MediaQueryData(viewInsets: EdgeInsets.only(bottom: v)), child: const Directionality(textDirection: TextDirection.ltr, child: KeyboardPad(rest: 20, child: SizedBox.expand(key: Key('c'))))));
    double gap() => 600 - t.getRect(find.byKey(const Key('c'))).bottom;
    await kb(0);
    expect(gap(), 20);
    await kb(60);
    expect(gap(), 60);
    await kb(300);
    expect(gap(), lessThan(120));
    await t.pumpAndSettle();
    expect(gap(), 300);
  });

  testWidgets('la marca de origen solo vale para el mismo gesto', (t) async {
    await _load(t);
    await _pump(t, const SizedBox());
    markOrigin(const Rect.fromLTWH(1, 2, 3, 4));
    await t.pump();
    expect(takeOrigin(), null);
  });

  testWidgets('lo pequeño responde en 48 px sin ocupar más', (t) async {
    await _load(t);
    var n = 0;
    await _pump(t, Center(child: TouchRoom(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => n++, child: const SizedBox(key: Key('p'), width: 90, height: 30)))));
    final r = t.getRect(find.byKey(const Key('p')));
    expect(r.height, 30);
    await t.tapAt(r.topCenter - const Offset(0, 8));
    await t.tapAt(r.bottomCenter + const Offset(0, 8));
    expect(n, 2);
    await t.tapAt(r.topCenter - const Offset(0, 12));
    expect(n, 2);
  });
}
