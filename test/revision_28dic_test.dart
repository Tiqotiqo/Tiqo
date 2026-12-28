import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/common.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/tasks/task_tile.dart';

void main() {
  setUpAll(() async {
    AsciiMotion.enabled = false;
    await initializeDateFormatting('es');
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_28')).path);
    await Vault.instance.load();
  });

  test('en diciembre, una fecha de enero no lleva el año', () {
    final now = DateTime(2026, 12, 28);
    Task due(DateTime d) => Task(id: 'x', title: 'x', due: d, createdAt: now, updatedAt: now);
    expect(fmtShortDay(DateTime(2027, 1, 9), now).contains('2027'), isFalse);
    expect(fmtDue(due(DateTime(2027, 1, 9)), now).contains('2027'), isFalse);
    expect(fmtDue(due(DateTime(2027, 9, 9)), now).contains('2027'), isTrue);
    expect(fmtShortDay(DateTime(2025, 6, 28), now).contains('2025'), isTrue);
  });

  testWidgets('lo que arrastras de la lista enseña su título', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1400, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: AppState.instance),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ], child: const TiqoApp()));
    Future<void> rest() async {
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    final s = AppState.instance;
    final list = s.addList('Lanzamiento de la app');
    final now = DateTime.now();
    s.addTask(Task(id: 'x', title: 'Terminar la navegación', listId: list.id, due: now, createdAt: now, updatedAt: now));
    Nav.instance.go(Dest.tasks);
    Nav.instance.select(const Sel.smart(SmartList.all));
    await rest();
    final title = find.descendant(of: find.byType(TaskTile), matching: find.text('Terminar la navegación')).hitTestable();
    expect(title, findsOneWidget);
    final before = find.text('Terminar la navegación').evaluate().toSet();
    final g = await t.startGesture(t.getCenter(title), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(30, 20));
    await t.pump();
    await g.moveBy(const Offset(60, 40));
    await rest();
    final dragged = find.text('Terminar la navegación').evaluate().where((e) => !before.contains(e)).map((e) => (e.renderObject! as RenderBox).size.width).toList();
    expect(dragged, isNotEmpty, reason: 'lo que va con el ratón');
    expect(dragged.every((w) => w > 100), isTrue, reason: '$dragged');
    expect(t.takeException(), isNull);
    await g.up();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('al cambiar de vista las tareas viajan y no queda nada encima', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1400, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: AppState.instance),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ], child: const TiqoApp()));
    Future<void> rest() async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    final s = AppState.instance, now = DateTime.now();
    final list = s.addList('Viaje');
    s.addTask(Task(id: 'viaja', title: 'Hacer la maleta', listId: list.id, due: now, createdAt: now, updatedAt: now));
    Nav.instance.go(Dest.tasks);
    Nav.instance.select(Sel.list(list.id));
    await rest();
    final flying = find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_MorphPainter');
    for (final v in const ['kanban', 'list', 'timeline', 'kanban', 'timeline', 'list']) {
      s.setView(Nav.instance.sel, v);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(flying, findsOneWidget, reason: v);
      await rest();
      expect(flying, findsNothing, reason: v);
      expect(t.takeException(), isNull, reason: v);
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
}
