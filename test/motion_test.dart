import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/kit.dart' show Toggle;
import 'package:tiqo/ui/motion/motion.dart';

void main() {
  late AppState s;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = await Directory.systemTemp.createTemp('tiqo_motion');
    s = await AppState.load(path: dir.path);
  });

  Widget host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

  Future<void> frames(WidgetTester t, [int n = 30]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  List<String> visible(WidgetTester t) => [
        for (final e in find.byType(Opacity).evaluate())
          if ((e.widget as Opacity).opacity > .99)
            for (final x in find.descendant(of: find.byWidget(e.widget), matching: find.byType(Text)).evaluate()) (x.widget as Text).data!,
      ];

  testWidgets('los dígitos ruedan y acaban en el número nuevo', (t) async {
    await t.pumpWidget(host(const NumberFlow(9)));
    await frames(t);
    expect(visible(t), ['9']);
    await t.pumpWidget(host(const NumberFlow(10)));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('9'), findsWidgets);
    await frames(t);
    expect(visible(t), ['1', '0']);
    expect(t.takeException(), isNull);
  });

  testWidgets('del 9 al 0 va por el camino corto', (t) async {
    await t.pumpWidget(host(const NumberFlow(9)));
    await frames(t);
    await t.pumpWidget(host(const NumberFlow(0)));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(find.text('5'), findsNothing);
    }
    await frames(t);
    expect(visible(t), ['0']);
  });

  testWidgets('FlowText anima solo las cifras', (t) async {
    await t.pumpWidget(host(const FlowText('1/3')));
    await frames(t);
    await t.pumpWidget(host(const FlowText('2/3')));
    await frames(t);
    expect(visible(t), ['2', '3']);
    expect(find.text('/'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('BlurIn deja el texto entero y nítido', (t) async {
    await t.pumpWidget(host(const BlurIn('Te lo apunto para mañana')));
    await frames(t);
    for (final w in ['Te', 'lo', 'apunto', 'para', 'mañana']) {
      expect(find.text(w), findsOneWidget);
    }
    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('el halo se va del todo y no deja nada girando', (t) async {
    await t.pumpWidget(host(const Aura(active: true, child: SizedBox(width: 200, height: 40))));
    await frames(t, 10);
    expect(find.byType(CustomPaint), findsWidgets);
    await t.pumpWidget(host(const Aura(active: false, child: SizedBox(width: 200, height: 40))));
    await frames(t, 40);
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('con menos movimiento no se anima nada', (t) async {
    s.setSetting('reduceMotion', true);
    addTearDown(() => s.setSetting('reduceMotion', false));
    await t.pumpWidget(host(const Column(children: [BlurIn('Hola qué tal'), Shimmer(child: Text('Pensando')), Aura(active: true, child: SizedBox(width: 50, height: 20))])));
    await t.pump();
    expect(find.text('Hola qué tal'), findsOneWidget);
    expect(find.byType(ShaderMask), findsNothing);
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('la raya cruza el texto y se recoge al desmarcar', (t) async {
    Widget w(bool on) => host(SizedBox(width: 120, child: StrikeText('Comprar pan y leche para la semana', struck: on)));
    await t.pumpWidget(w(false));
    expect(find.byType(CustomPaint), findsWidgets);
    final before = find.descendant(of: find.byType(StrikeText), matching: find.byType(CustomPaint)).evaluate().length;
    await t.pumpWidget(w(true));
    await frames(t, 12);
    final during = find.descendant(of: find.byType(StrikeText), matching: find.byType(CustomPaint)).evaluate().length;
    expect(during, greaterThan(before));
    await t.pumpWidget(w(false));
    await frames(t, 12);
    expect(find.descendant(of: find.byType(StrikeText), matching: find.byType(CustomPaint)).evaluate().length, before);
    expect(t.takeException(), isNull);
  });

  testWidgets('el interruptor cambia al tocarlo y al arrastrarlo', (t) async {
    var v = false;
    await t.pumpWidget(host(StatefulBuilder(builder: (_, set) => Toggle(v, (x) => set(() => v = x)))));
    await t.tap(find.byType(Toggle));
    await frames(t, 10);
    expect(v, isTrue);
    await t.drag(find.byType(Toggle), const Offset(-40, 0));
    await frames(t, 10);
    expect(v, isFalse);
    expect(t.takeException(), isNull);
  });
}
