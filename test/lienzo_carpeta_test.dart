import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/canvas/canvas_view.dart';

void main() {
  testWidgets('en el móvil un lienzo va a una carpeta desde su menú, y quitarla no lo borra', (t) async {
    final v = Vault.instance;
    late AppState st;
    await t.runAsync(() async {
      st = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_carpeta')).path);
      await v.load();
    });
    v.sketches.clear();
    v.setSketchFolders(['Clase']);
    final s = v.newSketch(title: 'Célula');
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: v), ChangeNotifierProvider.value(value: st)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, st.accent, st.style), home: const Scaffold(body: CanvasView())),
    ));
    Future<void> wait() async {
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
    }

    await wait();
    await t.longPress(find.text('Célula'));
    await wait();
    await t.tap(find.text('Mover a carpeta…'));
    await wait();
    await t.tap(find.text('Clase').last);
    await wait();
    expect(s.folder, 'Clase');
    expect(find.text('Célula'), findsNothing);
    await t.longPress(find.text('Clase').last);
    await wait();
    await t.tap(find.text('Quitar carpeta'));
    await wait();
    expect(v.sketchFolders, isEmpty);
    expect(find.text('Célula'), findsOneWidget);
    await t.tap(find.text('Deshacer').last);
    await wait();
    expect(s.folder, 'Clase');
    expect(v.sketchFolders, ['Clase']);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
}
