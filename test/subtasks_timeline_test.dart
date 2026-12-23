import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/tasks/task_detail.dart';
import 'package:tiqo/ui/tasks/task_tile.dart';
import 'package:tiqo/ui/timeline/timeline_simple.dart';

AppState? _s;

Future<AppState> _load(WidgetTester t) async {
  AsciiMotion.enabled = false;
  if (_s == null) {
    await t.runAsync(() async {
      await initializeDateFormatting();
      _s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_sub')).path);
      await Vault.instance.load();
    });
  }
  return _s!;
}

Task _add(AppState s, String id, {String? parent, double order = 0, DateTime? start, DateTime? due}) =>
    s.addTask(Task(id: id, title: id, parentId: parent, order: order, start: start, due: due, createdAt: DateTime.now(), updatedAt: DateTime.now()));

Future<void> _show(WidgetTester t, AppState s, Widget child, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  Nav.instance.wide = size.width > 760;
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: s),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
    ],
    child: MaterialApp(theme: buildTheme(Brightness.dark, s.accent, AppStyle.values.first), home: Scaffold(body: child)),
  ));
  await t.pump(const Duration(milliseconds: 600));
}

void main() {
  for (final phone in [false, true]) {
    testWidgets('las subtareas se ordenan arrastrando y Enter deja escribir la siguiente (${phone ? 'móvil' : 'escritorio'})', (t) async {
      if (!phone) debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final s = await _load(t);
      final k = 'p$phone';
      _add(s, k);
      for (final (i, n) in ['uno', 'dos', 'tres'].indexed) {
        _add(s, '$n$phone', parent: k, order: i.toDouble());
      }
      List<String> order() => [for (final x in s.subtasksOf(k)) x.title];
      await _show(t, s, SizedBox(width: phone ? 412 : 520, child: TaskDetail(id: k, onClose: () {})), phone ? const Size(412, 1100) : const Size(1200, 1000));
      final g = await t.startGesture(t.getCenter(find.text('uno$phone')), kind: phone ? PointerDeviceKind.touch : PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(0, 9));
        await t.pump(const Duration(milliseconds: 30));
      }
      await g.up();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(order(), ['dos$phone', 'tres$phone', 'uno$phone']);
      expect(Nav.instance.selecting, isFalse);

      final line = find.byType(TextField).last;
      final add = find.ancestor(of: find.byWidgetPredicate((w) => w is Text && (w.data == 'Add subtask' || w.data == 'Añadir subtarea')), matching: find.byType(TextField));
      expect(add, findsOneWidget);
      expect(line, findsOneWidget);
      await t.enterText(add, 'cuatro');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump(const Duration(milliseconds: 300));
      expect(order().last, 'cuatro');
      expect(t.testTextInput.isVisible, isTrue);
      expect(find.byType(TaskTile), findsNWidgets(4));

      s.toggle(s.subtasksOf(k).first);
      await t.pump(const Duration(milliseconds: 300));
      final dots = t.widgetList<StepDots>(find.byType(StepDots)).last;
      expect((dots.done, dots.total), (1, 4));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('estirar el principio de una barra más allá del final no mueve el final', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _load(t);
    final d = dateOnly(DateTime.now());
    final task = _add(s, 'barra', start: d, due: DateTime(d.year, d.month, d.day + 2));
    final end = task.due;
    await _show(t, s, TimelineSimple(tasks: [task]), const Size(1200, 700));
    final edge = find.byWidgetPredicate((w) => w is MouseRegion && w.cursor == SystemMouseCursors.resizeLeftRight);
    await t.dragFrom(t.getCenter(edge.first), const Offset(500, 0), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 300));
    expect(dateOnly(task.due!), dateOnly(end!));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('el cronograma sencillo enseña los días y el nombre de una barra que ya empezó', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _load(t);
    final d = dateOnly(DateTime.now());
    final task = _add(s, 'Empezada', start: DateTime(d.year, d.month, d.day - 10), due: DateTime(d.year, d.month, d.day + 10));
    await _show(t, s, TimelineSimple(tasks: [task]), const Size(1200, 700));
    await t.pump(const Duration(milliseconds: 300));
    final head = find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_HeadPainter');
    expect(t.getSize(head).height, 46);
    expect(t.getTopLeft(find.text('Empezada').last).dx, greaterThan(244));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });
}
