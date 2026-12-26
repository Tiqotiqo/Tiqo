import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/nav_place.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/reminders.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/calendar/calendar_view.dart';
import 'package:tiqo/ui/files/files_view.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/pickers.dart';
import 'package:tiqo/ui/stats/stats_view.dart';
import 'package:tiqo/ui/tasks/due_picker.dart';
import 'package:tiqo/ui/tasks/reminder_picker.dart';

AppState? _state;

Future<void> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return;
  await initializeDateFormatting();
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(File('fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await inter.load();
  final dir = await Directory.systemTemp.createTemp('tiqo_tiempo');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
}

Future<void> _pump(WidgetTester t, [int n = 14]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 60));
  }
}

Widget _with(Widget child) => MultiProvider(providers: [
      ChangeNotifierProvider.value(value: _state!),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ], child: child);

Future<void> _boot(WidgetTester t, {Widget? home}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  await t.runAsync(_load);
  t.view.physicalSize = const Size(1400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _state!.setSetting('gridHintSeen', true);
  await t.pumpWidget(_with(home == null ? const TiqoApp() : MaterialApp(theme: ThemeData(fontFamily: 'Inter'), home: Scaffold(body: home))));
  await _pump(t);
}

Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
  debugDefaultTargetPlatformOverride = null;
}

const _hour = 64.0;

Future<List<String>> _drag(WidgetTester t, Finder grid, double x, double from, double to) async {
  final sc = t.state<ScrollableState>(find.descendant(of: grid, matching: find.byType(Scrollable)).last);
  final top = t.getTopLeft(find.byWidget(sc.widget)).dy - sc.position.pixels;
  double y(double h) => top + h * _hour;
  final g = await t.startGesture(Offset(x, y(from) + 3), kind: PointerDeviceKind.mouse);
  await t.pump(const Duration(milliseconds: 16));
  final seen = <String>[];
  const n = 24;
  for (var i = 1; i <= n; i++) {
    await g.moveTo(Offset(x, y(from + (to - from) * i / n) + (i == n ? 0 : 3)));
    _state!.setSetting('ruido', i);
    await t.pump(const Duration(milliseconds: 16));
    final s = _marks(t);
    if (s != null) seen.add(s);
  }
  await g.up();
  await _pump(t);
  return seen;
}

String? _marks(WidgetTester t) => t.widgetList<Text>(find.textContaining(RegExp(r'^\d\d:\d\d – \d\d:\d\d'))).map((x) => x.data!.substring(0, 13)).firstOrNull;

int _len(String s) {
  int m(String x) => int.parse(x.substring(0, 2)) * 60 + int.parse(x.substring(3, 5));
  final b = m(s.substring(8, 13));
  return (b == 0 ? 1440 : b) - m(s.substring(0, 5));
}

Future<void> _keys(WidgetTester t, String s) async {
  const k = {'0': LogicalKeyboardKey.digit0, '1': LogicalKeyboardKey.digit1, '2': LogicalKeyboardKey.digit2, '3': LogicalKeyboardKey.digit3, '5': LogicalKeyboardKey.digit5, '9': LogicalKeyboardKey.digit9, ':': LogicalKeyboardKey.semicolon};
  for (final c in s.split('')) {
    await t.sendKeyEvent(k[c]!, character: c);
    await t.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  group('trazar un hueco', () {
    for (final mode in [CalMode.day, CalMode.threeDays, CalMode.week]) {
      testWidgets('en $mode marca solo lo arrastrado, en los dos sentidos', (t) async {
        CalendarView.debugMode = mode;
        addTearDown(() => CalendarView.debugMode = null);
        await t.runAsync(_load);
        Nav.instance.goRoot(Dest.calendar);
        await _boot(t);
        final sc = t.state<ScrollableState>(find.descendant(of: find.byType(CalendarView), matching: find.byType(Scrollable)).last);
        for (final (a, b) in [(21.0, 22.0), (22.0, 21.0), (10.0, 11.0), (11.0, 10.0)]) {
          sc.position.jumpTo(a > 20 ? sc.position.maxScrollExtent : 9 * _hour);
          await t.pump();
          final seen = await _drag(t, find.byType(CalendarView), 700, a, b);
          expect(seen, isNotEmpty);
          expect(seen.map(_len).every((m) => m <= 75), isTrue, reason: '$seen');
          expect(seen.toSet().length, greaterThanOrEqualTo(4), reason: 'a saltos de 15 min: $seen');
          expect(_marks(t), a > 20 ? '21:00 – 22:00' : '10:00 – 11:00');
          await t.sendKeyEvent(LogicalKeyboardKey.escape);
          await _pump(t);
          expect(_marks(t), isNull);
        }
        await _end(t);
      });
    }

    testWidgets('en Hoy, con la hora de ahora a la vista; un clic propone una hora', (t) async {
      Nav.instance.dest = Dest.today;
      await _boot(t, home: SingleChildScrollView(child: SizedBox(height: 700, child: DayHours(day: dateOnly(DateTime.now())))));
      final sc = t.state<ScrollableState>(find.byType(Scrollable).last);
      sc.position.jumpTo(600);
      await t.pump();
      final seen = await _drag(t, find.byType(DayHours), 300, 10, 11);
      expect(seen.every((x) => x.startsWith('10:00') && _len(x) <= 60), isTrue, reason: '$seen');
      expect(_marks(t), '10:00 – 11:00');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await _pump(t);
      final top = t.getTopLeft(find.byWidget(sc.widget)).dy - sc.position.pixels;
      await t.tapAt(Offset(300, top + 12.6 * _hour), kind: PointerDeviceKind.mouse);
      await _pump(t);
      expect(_marks(t), '12:30 – 13:30');
      await _end(t);
    });
  });

  group('hora con el teclado', () {
    Future<TimeOfDay?> run(WidgetTester t, Future<void> Function() keys) async {
      late BuildContext ctx;
      await _boot(t, home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox.expand();
      }));
      TimeOfDay? out;
      pickTimeSq(context: ctx, initialTime: const TimeOfDay(hour: 14, minute: 10)).then((v) => out = v);
      await _pump(t);
      await keys();
      await _pump(t);
      await _end(t);
      return out;
    }

    for (final (typed, h, m) in [('930', 9, 30), ('9:30', 9, 30), ('0930', 9, 30), ('1:05', 1, 5), ('2359', 23, 59)]) {
      testWidgets('escribir $typed', (t) async {
        final r = await run(t, () async {
          await _keys(t, typed);
          await t.sendKeyEvent(LogicalKeyboardKey.enter);
        });
        expect(r, TimeOfDay(hour: h, minute: m));
      });
    }

    testWidgets('flechas y Tab; Esc cancela', (t) async {
      final r = await run(t, () async {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
      });
      expect(r, const TimeOfDay(hour: 16, minute: 5));
      expect(await run(t, () => t.sendKeyEvent(LogicalKeyboardKey.escape)), isNull);
    });

    for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
      testWidgets('con ${kind.name}: girar la rueda y tocar una cifra', (t) async {
        final r = await run(t, () async {
          final hours = find.byType(ListWheelScrollView).first;
          final g = await t.startGesture(t.getCenter(hours), kind: kind);
          for (var i = 0; i < 11; i++) {
            await g.moveBy(const Offset(0, -10));
            await t.pump(const Duration(milliseconds: 40));
          }
          await t.pump(const Duration(milliseconds: 300));
          await g.up();
          await _pump(t);
          await t.tapAt(t.getCenter(find.byType(ListWheelScrollView).last) + const Offset(0, 44), kind: kind);
          await _pump(t);
          await t.tap(find.text('Elegir'), kind: kind);
        });
        expect(r!.hour, inInclusiveRange(15, 17));
        expect(r.minute, 11);
      });
    }

    testWidgets('con la rueda del ratón', (t) async {
      final r = await run(t, () async {
        final p = TestPointer(9, PointerDeviceKind.mouse)..hover(t.getCenter(find.byType(ListWheelScrollView).first));
        await t.sendEventToBinding(p.scroll(const Offset(0, 100)));
        await _pump(t);
        await t.tap(find.text('Elegir'));
      });
      expect(r!.hour, greaterThan(14));
      expect(r.minute, 10);
    });

    testWidgets('trazar con el dedo: mantener y arrastrar', (t) async {
      await _boot(t, home: SingleChildScrollView(child: SizedBox(height: 700, child: DayHours(day: dateOnly(DateTime.now())))));
      final sc = t.state<ScrollableState>(find.byType(Scrollable).last);
      sc.position.jumpTo(600);
      await t.pump();
      final top = t.getTopLeft(find.byWidget(sc.widget)).dy - sc.position.pixels;
      final g = await t.startGesture(Offset(300, top + 10 * _hour + 2));
      await t.pump(const Duration(milliseconds: 400));
      for (var i = 1; i <= 16; i++) {
        await g.moveTo(Offset(300, top + (10 + i / 16) * _hour));
        _state!.setSetting('ruido', 'd$i');
        await t.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _pump(t);
      expect(_marks(t), '10:00 – 11:00');
      await _end(t);
    });

    testWidgets('duración y fecha', (t) async {
      late BuildContext ctx;
      await _boot(t, home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox.expand();
      }));
      int? len;
      pickLengthSq(context: ctx, initial: 60).then((v) => len = v);
      await _pump(t);
      await _keys(t, '1:30');
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await _pump(t);
      expect(len, 90);
      DateTime? day;
      pickDateSq(context: ctx, initialDate: DateTime(2026, 5, 30), firstDate: DateTime(2000), lastDate: DateTime(2100)).then((v) => day = v);
      await _pump(t);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await _pump(t);
      expect(day, DateTime(2026, 6, 7));
      await _end(t);
    });
  });

  testWidgets('los atajos del día no salen cortados', (t) async {
    late BuildContext ctx;
    await _boot(t, home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox.expand();
    }));
    pickDateSq(context: ctx, firstDate: DateTime(2000), lastDate: DateTime(2100));
    await _pump(t);
    for (final x in ['Hoy', 'Mañana', 'Lunes', 'En una semana']) {
      expect(t.widget<Text>(find.text(x)).overflow, isNot(TextOverflow.ellipsis), reason: x);
    }
    await _end(t);
  });

  group('avisos', () {
    testWidgets('varios, uno propio con unidad y su hora exacta', (t) async {
      late BuildContext ctx;
      await _boot(t, home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox.expand();
      }));
      final n = DateTime.now();
      final due = DateTime(n.year, n.month, n.day + 3, 18, 30);
      List<int>? out;
      pickReminders(ctx, current: const [10], allDay: false, due: due).then((v) => out = v);
      await _pump(t);
      expect(find.textContaining('18:20'), findsOneWidget);
      await t.tap(find.text('1 hora antes'));
      await t.enterText(find.byType(TextField), '2');
      await t.tap(find.text('horas'));
      await _pump(t);
      expect(find.textContaining('Sonaría'), findsOneWidget);
      await t.tap(find.text('Añadir'));
      await _pump(t);
      expect(find.text('2 horas antes'), findsOneWidget);
      await t.tap(find.text('Guardar 3 avisos'));
      await _pump(t);
      expect(out, [10, 60, 120]);
      await _end(t);
    });

    testWidgets('se programan de verdad y saltan a su hora', (t) async {
      await t.runAsync(_load);
      final now = DateTime(2026, 3, 2, 10);
      final task = Task(id: 'aviso', title: 'Entregar', due: DateTime(2026, 3, 2, 12), hasTime: true, reminders: [10, 60, 120], createdAt: now, updatedAt: now);
      _state!.addTask(task);
      Iterable<DateTime> mine(List<Alert> l) => l.where((a) => a.taskId == 'aviso').map((a) => a.at);
      expect(mine(Reminders.instance.upcoming(now.subtract(const Duration(minutes: 1)))), [DateTime(2026, 3, 2, 10), DateTime(2026, 3, 2, 11), DateTime(2026, 3, 2, 11, 50)]);
      expect(mine(Reminders.instance.due(DateTime(2026, 3, 2, 10, 59))), [DateTime(2026, 3, 2, 10)]);
      expect(mine(Reminders.instance.due(DateTime(2026, 3, 2, 11, 50))).length, 3);
      _state!.tasks.remove('aviso');
      await t.pump(const Duration(seconds: 10));
    });
  });

  group('volver', () {
    Future<Subject> subject(WidgetTester t) async {
      final n = DateTime.now();
      final s = Subject(id: 'mates', name: 'Mates de prueba', exams: [Exam(id: 'x1', title: 'Parcial raro', date: DateTime(n.year, n.month + 1, 12))]);
      Vault.instance.subjects[s.id] = s;
      Vault.instance.saveSubject(s);
      return s;
    }

    testWidgets('del parcial al calendario tal como estaba', (t) async {
      Nav.instance.goRoot(Dest.today);
      CalendarView.debugMode = CalMode.month;
      addTearDown(() => CalendarView.debugMode = null);
      await t.runAsync(_load);
      await subject(t);
      await _boot(t);
      Nav.instance.go(Dest.calendar);
      await _pump(t);
      await t.tap(find.byTooltip('Siguiente').first);
      await _pump(t);
      await t.tap(find.textContaining('Parcial raro').first);
      await _pump(t, 20);
      expect(Nav.instance.dest, Dest.study);
      expect(find.text('Evaluación'), findsWidgets);
      CalendarView.debugMode = CalMode.week;
      await t.tap(find.text('Calendario').last);
      await _pump(t, 20);
      expect(Nav.instance.dest, Dest.calendar);
      expect(find.textContaining('Parcial raro'), findsWidgets);
      Nav.instance.forward();
      await _pump(t, 20);
      expect(find.text('Mates de prueba'), findsWidgets);
      Nav.instance.go(Dest.calendar);
      await _pump(t, 20);
      Nav.instance.back();
      await _pump(t, 20);
      expect(find.text('Evaluación'), findsWidgets, reason: 'se vuelve a la asignatura, no a la lista');
      await _end(t);
    });

    testWidgets('abierta desde Estudios, vuelve a Estudios', (t) async {
      await t.runAsync(_load);
      await subject(t);
      Nav.instance.goRoot(Dest.today);
      await _boot(t);
      Nav.instance.go(Dest.study);
      await _pump(t, 20);
      await t.tap(find.text('Mates de prueba').first);
      await _pump(t, 20);
      await t.tap(find.text('Estudios').last);
      await _pump(t, 20);
      expect(Nav.instance.dest, Dest.study);
      await _end(t);
    });

    testWidgets('cada sección devuelve a la de antes, con su botón de atrás', (t) async {
      await t.runAsync(_load);
      Nav.instance.goRoot(Dest.today);
      await _boot(t);
      final nav = Nav.instance;
      for (final from in Dest.values.where((d) => destOn(d) && d != Dest.home)) {
        final to = from == Dest.calendar ? Dest.today : Dest.calendar;
        nav.goRoot(from);
        await _pump(t, 10);
        nav.go(to);
        await _pump(t, 10);
        expect(nav.backTo, from);
        await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await _pump(t, 10);
        expect(nav.dest, from, reason: 'volver a ${from.name}');
        expect(t.takeException(), isNull, reason: from.name);
      }
      await _end(t);
    });

    testWidgets('Estadísticas vuelve al periodo que se miraba', (t) async {
      await t.runAsync(_load);
      Nav.instance.goRoot(Dest.stats);
      await _boot(t);
      Object? days() => (t.state(find.byType(StatsView)) as KeepsPlace).readPlace();
      expect(days(), 7);
      (t.state(find.byType(StatsView)) as KeepsPlace).restorePlace(30);
      Nav.instance.go(Dest.calendar);
      await _pump(t, 20);
      Nav.instance.back();
      await _pump(t, 20);
      expect(days(), 30);
      await _end(t);
    });

    testWidgets('Archivos vuelve con el archivo abierto', (t) async {
      await t.runAsync(_load);
      final f = File('${Directory.systemTemp.createTempSync('tiqo_v').path}/hola.txt')..writeAsStringSync('Hola desde el archivo');
      Nav.instance.goRoot(Dest.files);
      await _boot(t);
      Future<void> wait() async {
        for (var i = 0; i < 8; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          await _pump(t, 4);
        }
      }

      FilesNav.open = f.path;
      await wait();
      expect(find.byType(FileViewer), findsOneWidget);
      Nav.instance.go(Dest.calendar);
      await _pump(t, 20);
      Nav.instance.back();
      await wait();
      expect(find.byType(FileViewer), findsOneWidget);
      await _end(t);
    });

    test('cada pestaña tiene su camino', () {
      final n = Nav.instance..goRoot(Dest.today);
      n.go(Dest.calendar);
      n.newTab(Dest.notes);
      expect(n.canBack, isFalse);
      n.go(Dest.stats);
      n.back();
      expect(n.dest, Dest.notes);
      n.closeTab(n.tab);
      expect(n.dest, Dest.calendar);
      n.back();
      expect(n.dest, Dest.today);
      n.forward();
      expect(n.dest, Dest.calendar);
    });
  });

  testWidgets('Hoy: el día por horas se quita, se recuerda y vuelve', (t) async {
    Nav.instance.goRoot(Dest.calendar);
    await _boot(t);
    Nav.instance.go(Dest.today);
    await _pump(t, 20);
    _state!.setSetting('todayHours', true);
    await _pump(t);
    expect(find.byType(DayHours), findsOneWidget);
    await t.tap(find.byTooltip('Ocultar'));
    await _pump(t);
    expect(find.byType(DayHours), findsNothing);
    expect(_state!.setting('todayHours', true), isFalse);
    await t.tap(find.byTooltip('Ver el día por horas'));
    await _pump(t);
    expect(find.byType(DayHours), findsOneWidget);
    await _end(t);
  });

  testWidgets('la tarjeta de fecha en reposo no pide fotogramas', (t) async {
    late BuildContext ctx;
    await _boot(t, home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox.expand();
    }));
    pickDue(ctx, due: DateTime.now(), hasTime: true, duration: 30, reminders: const [10]);
    await _pump(t, 30);
    final a = t.getRect(find.byType(DayGrid));
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(t.getRect(find.byType(DayGrid)), a);
    }
    await _end(t);
  });
}
