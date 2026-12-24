import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/calendar/calendar_view.dart';
import 'package:tiqo/ui/countdowns/countdowns_view.dart';
import 'package:tiqo/ui/dots.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/matrix/matrix_view.dart';
import 'package:tiqo/ui/timeline/timeline_phone.dart';
import 'package:tiqo/ui/timeline/timeline_simple.dart';

AppState? _s;

Future<AppState> _load(WidgetTester t) async {
  AsciiMotion.enabled = false;
  if (_s == null) {
    await t.runAsync(() async {
      await initializeDateFormatting();
      _s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_p2')).path);
      await Vault.instance.load();
    });
  }
  for (final x in _s!.tasks.values.toList()) {
    _s!.tasks.remove(x.id);
  }
  return _s!;
}

final _today = dateOnly(DateTime.now());
DateTime _in(int n, [int h = 0]) => DateTime(_today.year, _today.month, _today.day + n, h);

Task _add(AppState s, String id, {DateTime? start, DateTime? due, bool time = false, Priority p = Priority.none, List<String> after = const []}) =>
    s.addTask(Task(id: id, title: id, start: start, due: due, hasTime: time, priority: p, dependsOn: [...after], createdAt: DateTime.now(), updatedAt: DateTime.now()));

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

Future<void> _close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 8));
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  const phone = Size(412, 900), desk = Size(1200, 700);

  testWidgets('el calendario abre en la última vista usada', (t) async {
    final s = await _load(t);
    s.setSettingQuiet('calMode', CalMode.week.index);
    await _show(t, s, const CalendarView(), desk);
    expect((t.state(find.byType(CalendarView)) as dynamic).mode, CalMode.week);
    s.setSettingQuiet('calMode', null);
    await _close(t);
  });

  testWidgets('en el móvil una barra se coge y se estira por los dos lados', (t) async {
    final s = await _load(t);
    final task = _add(s, 'viga', start: _in(0), due: _in(2, 17), time: true);
    s.setSetting('timelinePhoneDw', 46.0);
    await _show(t, s, TimelinePhone(tasks: [task]), phone);
    expect(find.byKey(const ValueKey('grip-end')), findsNothing);
    await t.longPress(find.byKey(const ValueKey('bar')));
    await t.pump(const Duration(milliseconds: 300));
    expect(dateOnly(task.due!), _in(2));

    Future<void> pull(String side, double dx) async {
      await t.drag(find.byKey(ValueKey('grip-$side')), Offset(dx, 0), kind: PointerDeviceKind.touch);
      await t.pump(const Duration(milliseconds: 300));
    }

    await pull('end', 46 * 2);
    expect((dateOnly(task.begin!), task.due), (_in(0), _in(4, 17)));
    await pull('start', 46);
    expect((dateOnly(task.begin!), task.due), (_in(1), _in(4, 17)));
    await pull('start', 46 * 6);
    expect((dateOnly(task.begin!), task.due), (_in(4), _in(4, 17)));
    await pull('end', -46 * 5);
    expect((dateOnly(task.begin!), task.due), (_in(4), _in(4, 17)));
    await pull('start', -46);
    expect((dateOnly(task.begin!), task.due), (_in(3), _in(4, 17)));

    await t.tapAt(const Offset(200, 700));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('grip-end')), findsNothing);
    await _close(t);
  });

  testWidgets('en el cronograma sencillo el nombre que no cabe en la barra sale a su derecha, entero', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _load(t);
    final task = _add(s, 'Un nombre bastante largo para un día', due: _in(0));
    await _show(t, s, TimelineSimple(tasks: [task]), desk);
    final name = t.renderObject<RenderParagraph>(find.descendant(of: find.text(task.title).at(1), matching: find.byType(RichText)));
    expect(name.didExceedMaxLines, isFalse);
    expect(name.size.width, greaterThanOrEqualTo(name.getMaxIntrinsicWidth(double.infinity) - .5));
    expect(find.text(task.title), findsNWidgets(2));
    await _close(t);
  });

  testWidgets('la matriz dice por dónde empezar, no propone lo bloqueado y arranca en un toque', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _load(t);
    _add(s, 'luego', due: _in(20), p: Priority.high);
    _add(s, 'parada', due: _in(-1), p: Priority.high, after: ['luego']);
    _add(s, 'ahora', due: _in(0), p: Priority.high);
    await _show(t, s, const MatrixView(), desk);
    Finder start(String x) => find.descendant(of: find.byType(MatrixStart), matching: find.textContaining(x, findRichText: true));
    expect(start('ahora'), findsWidgets);
    expect(start('parada'), findsNothing);
    await t.tap(find.text('Otra'));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(start('luego'), findsWidgets);
    await t.tap(find.text('Empezar'));
    await t.pump(const Duration(milliseconds: 400));
    expect(FocusController.instance.taskId, 'luego');
    expect(FocusController.instance.running, isTrue);
    FocusController.instance.reset();
    FocusController.instance.setTask(null);
    await _close(t);
  });

  for (final size in [phone, desk]) {
    testWidgets('las cuentas atrás llevan portada pintada y puntos, sin cortarse (${size.width.round()})', (t) async {
      if (size == desk) debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final s = await _load(t);
      s.saveCountdown(Countdown(id: 'cd', title: 'Entrega del trabajo final de historia', date: _in(12)));
      await _show(t, s, const CountdownsView(), size);
      expect(find.byType(CountCover), findsOneWidget);
      expect(find.byType(DotCount), findsOneWidget);
      expect(t.getRect(find.byType(CountCover)).overlaps(t.getRect(find.text('Entrega del trabajo final de historia').last)), isFalse);
      expect(t.takeException(), isNull);
      s.countdowns.remove('cd');
      await _close(t);
    });
  }

  testWidgets('en la agenda del móvil tocar el número abre ese día', (t) async {
    final s = await _load(t);
    _add(s, 'algo', due: _in(1, 10), time: true);
    CalendarView.debugMode = CalMode.agenda;
    addTearDown(() => CalendarView.debugMode = null);
    await _show(t, s, const CalendarView(), phone);
    final n = find.text('${_in(1).day}');
    await t.tap(n.first);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == 'HourDots'), findsWidgets);
    await _close(t);
  });

  testWidgets('la raya de ahora pasa por detrás del bloque y no tacha su título', (t) async {
    final s = await _load(t);
    final now = DateTime.now();
    s.addTask(Task(id: 'yo', title: 'yo', due: DateTime(now.year, now.month, now.day, now.hour), hasTime: true, duration: 60, createdAt: now, updatedAt: now));
    CalendarView.debugMode = CalMode.day;
    addTearDown(() => CalendarView.debugMode = null);
    await _show(t, s, const CalendarView(), phone);
    final all = t.allElements.toList();
    final line = all.indexOf(t.element(find.byKey(const ValueKey('now-line'))));
    final block = all.indexOf(t.element(find.byKey(const ValueKey('tyo'))));
    expect(line, lessThan(block));
    await _close(t);
  });

  testWidgets('en el sencillo el nombre de una barra que ya salió de la vista no asoma a medias', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _load(t);
    final task = _add(s, 'Contratos de la interfaz entera', start: _in(-9), due: _in(-6));
    await _show(t, s, TimelineSimple(tasks: [task]), desk);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text(task.title), findsOneWidget);
    await _close(t);
  });
}
