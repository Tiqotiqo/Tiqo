import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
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
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/matrix/matrix_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

AppState? _state;

Future<AppState> _boot(WidgetTester t, Size size) async {
  await t.runAsync(() async {
    if (_state != null) return;
    AsciiMotion.enabled = false;
    await initializeDateFormatting('es');
    _state = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_matriz')).path);
    await Vault.instance.load();
  });
  final s = _state!;
  s.tasks.clear();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  Nav.instance
    ..dest = Dest.matrix
    ..openTask = null;
  await t.pumpWidget(MultiProvider(providers: [
    ChangeNotifierProvider.value(value: s),
    ChangeNotifierProvider.value(value: Nav.instance),
    ChangeNotifierProvider.value(value: FocusController.instance),
    ChangeNotifierProvider.value(value: Wallpaper.instance),
    ChangeNotifierProvider.value(value: Vault.instance),
    ChangeNotifierProvider.value(value: NoteNav.instance),
  ], child: const TiqoApp()));
  await _go(t);
  return s;
}

Future<void> _go(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Task _add(AppState s, String title, {DateTime? due, bool time = false, Priority p = Priority.none}) =>
    s.addTask(Task(id: title, title: title, due: due, hasTime: time, priority: p, createdAt: DateTime.now(), updatedAt: DateTime.now()));

Future<void> _close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 8));
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  final today = dateOnly(DateTime.now());

  testWidgets('sin tareas, cada zona enseña para qué es', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await _boot(t, const Size(1300, 860));
    expect(find.textContaining('Por ejemplo, el examen de mañana'), findsOneWidget);
    expect(find.textContaining('te digo por dónde empezar', findRichText: true), findsWidgets);
    await t.tap(find.textContaining('Por ejemplo, ordenar las fotos'));
    await _go(t);
    expect(find.byType(TextField), findsWidgets);
    expect(t.takeException(), isNull);
    await _close(t);
  });

  testWidgets('arrastrar dice qué cambia, conserva la hora y se deshace', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _boot(t, const Size(1300, 860));
    final task = _add(s, 'Dentista', due: DateTime(today.year, today.month, today.day, 17, 30), time: true, p: Priority.high);
    await _go(t);
    expect(find.descendant(of: find.byType(MatrixStart), matching: find.textContaining('importa y vence hoy', findRichText: true)), findsWidgets);
    final g = await t.startGesture(t.getCenter(find.descendant(of: find.byType(MatrixView), matching: find.text('Dentista')).last), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(20, 0));
    await t.pump();
    await g.moveTo(t.getCenter(find.text('Puede esperar')));
    await _go(t);
    expect(find.textContaining('Suelta aquí: vence el'), findsOneWidget);
    await g.up();
    await _go(t);
    final moved = s.tasks['Dentista']!;
    expect(moved.due, DateTime(today.year, today.month, today.day + 7, 17, 30));
    expect(moved.priority, Priority.low);
    expect(find.textContaining('«Dentista»: vence el'), findsOneWidget);
    s.undo();
    await _go(t);
    expect(s.tasks['Dentista']!.due, task.due == null ? isNull : DateTime(today.year, today.month, today.day, 17, 30));
    expect(s.tasks['Dentista']!.priority, Priority.high);
    await _close(t);
  });

  testWidgets('en el móvil las cuatro zonas suben al levantar una tarea', (t) async {
    final s = await _boot(t, const Size(390, 844));
    _add(s, 'Comprar pan', due: today, p: Priority.high);
    await _go(t);
    final pad = find.byKey(const ValueKey('mx-pad'));
    double shown() => t.widget<AnimatedOpacity>(find.ancestor(of: pad, matching: find.byType(AnimatedOpacity)).first).opacity;
    expect(shown(), 0);
    final g = await t.startGesture(t.getCenter(find.text('Comprar pan').last));
    await t.pump(const Duration(milliseconds: 400));
    await g.moveBy(const Offset(0, 20));
    await _go(t);
    expect(shown(), 1);
    await g.moveTo(t.getCenter(find.descendant(of: pad, matching: find.text('Búscale un hueco'))));
    await _go(t);
    expect(shown(), 1);
    await g.up();
    await _go(t);
    expect(shown(), 0);
    expect(s.tasks['Comprar pan']!.priority, Priority.high);
    expect(s.tasks['Comprar pan']!.due, addDays(today, 7));
    expect(t.takeException(), isNull);
    await _close(t);
  });
}
