import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/common.dart';

void main() {
  late AppState s;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es');
    final dir = await Directory.systemTemp.createTemp('tiqo_toast');
    s = await AppState.load(path: dir.path);
  });

  for (final size in [const Size(1280, 800), const Size(400, 860)]) {
    testWidgets('toast se abre, se transforma y se va (${size.width.toInt()})', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.dark, s.accent, s.style),
        home: Scaffold(body: Builder(builder: (c) => (ctx = c, const SizedBox.expand()).$2)),
      ));
      toast(ctx, 'Tarea completada');
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('Tarea completada'), findsOneWidget);

      toast(ctx, 'Movida a mañana', undo: true);
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Movida a mañana'), findsOneWidget);
      expect(find.text('Tarea completada'), findsNothing);
      expect(find.text('Deshacer'), findsOneWidget);

      toast(ctx, 'Un aviso larguísimo que no cabe de ninguna manera en una sola línea del móvil', undo: true);
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(t.takeException(), isNull);

      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(find.text('Movida a mañana'), findsNothing);
    });
  }
}
