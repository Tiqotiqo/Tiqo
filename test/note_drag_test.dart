import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/notes/note_flow.dart';

void main() {
  setUpAll(() async => AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_drag')).path));

  late String text;
  Future<void> show(WidgetTester t, String s, {double h = 30}) async {
    text = s;
    t.view
      ..physicalSize = const Size(800, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (_, set) => NoteFlow(text: text, onChange: (x, _) => set(() => text = x), block: (b, _) => SizedBox(height: b.source.startsWith('LARGO') ? 600 : h, child: Text(b.source))),
        ),
      ),
    ));
  }

  testWidgets('la señal de dónde cae se ve por encima de lo levantado', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await show(t, '- a\n- b\n- c');
    final g = await t.startGesture(t.getCenter(find.byType(BlockGrip).last), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(0, -10));
    await t.pump();
    await g.moveTo(const Offset(20, 3));
    await t.pump(const Duration(milliseconds: 400));
    final stack = t.widget<Stack>(find.descendant(of: find.byType(NoteFlow), matching: find.byType(Stack)).first);
    expect(stack.children.last, isA<AnimatedPositioned>());
    await g.up();
    await t.pump(const Duration(seconds: 1));
    expect(text, '- c\n- a\n- b');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('un bloque alto cogido por abajo sigue bajo el dedo', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await show(t, 'uno\n\nLARGO');
    const at = Offset(200, 560);
    final g = await t.startGesture(at);
    await t.pump(const Duration(milliseconds: 700));
    await g.moveBy(const Offset(0, -20));
    await t.pump(const Duration(milliseconds: 400));
    final held = t.getRect(find.text('LARGO').last);
    expect(held.top, greaterThan(at.dy - 20 - 220));
    expect(held.top, lessThan(at.dy));
    await g.up();
    await t.pump(const Duration(seconds: 1));
    debugDefaultTargetPlatformOverride = null;
  });
}
