import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/study_now.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/home/start_card.dart';
import 'package:tiqo/ui/tiqo/tiqo_mind.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 3, 10, 17), day = dateOnly(now);
  late AppState s;

  setUpAll(() async {
    await initializeDateFormatting();
    final dir = await Directory.systemTemp.createTemp('tiqo_start');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
    Lang.es = true;
  });

  setUp(() {
    s.tasks.clear();
    s.sessions.clear();
  });

  Task add(String title, {DateTime? due, bool time = false, Priority p = Priority.none, String? parent, int? mins, double order = 0}) =>
      s.addTask(Task(id: newId(), title: title, due: due, hasTime: time, priority: p, parentId: parent, duration: mins, createdAt: now, updatedAt: now, order: order));

  List<StartPick> picks() => startPicks(s, const [], const [], now);

  group('por dónde empezar', () {
    test('manda lo que toca a esta hora; lo que tiene su hora más tarde no se adelanta a lo de hoy', () {
      add('Correr', due: day.add(const Duration(hours: 20)), time: true, p: Priority.high);
      add('Redactar informe', due: day, p: Priority.high);
      expect(picks().first.title, 'Redactar informe');
      add('Tutoría', due: day.add(const Duration(hours: 17, minutes: 10)), time: true);
      expect(picks().first.title, 'Tutoría');
      expect(picks().first.why, contains('10 min'));
    });

    test('lo ya empezado pasa delante, y lo que espera a otra no sale', () {
      add('Nueva', due: day);
      final a = add('Medias', due: day)..started = true;
      final b = add('Bloqueada', due: day, p: Priority.high)..dependsOn.add(a.id);
      expect(picks().first.task, a);
      expect(picks().map((x) => x.task), isNot(contains(b)));
    });

    test('el primer paso sale del título, y una subtarea manda sobre él', () {
      final t = add('Leer el tema 4', due: day);
      expect(firstStep(s, t).$1, contains('una página'));
      final x = add('Buscar el libro', parent: t.id);
      expect(firstStep(s, t).$1, 'Buscar el libro');
      s.complete(x);
      expect(firstStep(s, t).$1, contains('una página'));
      expect(picks().single.task, t, reason: 'las subtareas no se proponen sueltas');
    });

    test('algo más pequeño baja de tamaño y no repite', () {
      add('Escribir el ensayo', due: day, p: Priority.high);
      add('Llamar a Ana', due: day);
      add('Repasar Historia', due: day);
      final all = picks(), first = all.first, seen = {first.key};
      final next = smallerPick(all, first, seen)!;
      expect(next.minutes, lessThan(first.minutes));
      expect(next.title, 'Llamar a Ana');
      expect(smallerPick(all, next, seen..add(next.key)), isNull);
    });
  });

  test('repartir lo vencido llena primero lo libre y pone antes lo importante', () {
    for (var i = 0; i < 2; i++) {
      add('Hoy $i', due: day);
    }
    final late = [for (var i = 0; i < 6; i++) add('Vieja $i', due: addDays(day, -3 - i), p: i == 5 ? Priority.high : Priority.none)];
    final plan = spreadPlan(s, late, now);
    expect(plan[late[5]], day);
    expect(plan.values.where((d) => d == day).length, 1);
    expect(plan.values.where((d) => d == addDays(day, 1)).length, 3);
    expect(plan.length, 6);
  });

  test('replanificar: pocas a hoy, muchas repartidas, y se deshace de una vez', () {
    final hoy = dateOnly(DateTime.now());
    final late = [for (var i = 0; i < 5; i++) add('Vieja $i', due: addDays(hoy, -2))];
    List<Task> mine() => [for (final t in late) s.tasks[t.id]!];
    int on(int d) => mine().where((t) => t.due == addDays(hoy, d)).length;
    replan(mine().take(2).toList());
    expect((on(0), on(-2)), (2, 3));
    s.undo();
    expect(on(-2), 5);
    s.tasks.removeWhere((id, _) => !late.any((t) => t.id == id));
    replan(mine());
    expect((on(0), on(1)), (3, 2));
    s.undo();
    expect(on(-2), 5);
  });

  test('al pasar a hoy, una hora que ya pasó se quita y una que viene se queda', () {
    final a = add('A', due: DateTime(2026, 3, 8, 9), time: true), b = add('B', due: DateTime(2026, 3, 8, 19), time: true);
    moveKeepingTime(a, day, now);
    moveKeepingTime(b, day, now);
    expect((a.hasTime, a.due), (false, day));
    expect((b.hasTime, b.due), (true, DateTime(2026, 3, 10, 19)));
  });

  test('solo ordenar se nota tras un rato, y deja de contar al hacer algo', () {
    final real = DateTime.now();
    for (var i = 0; i < 12; i++) {
      add('T$i').history
        ..clear()
        ..add(TaskEvent(real.subtract(Duration(minutes: 1 + i)), 'Editada'));
    }
    for (final t in s.tasks.values) {
      t.updatedAt = real;
    }
    expect(onlyTidying(s, real), isTrue);
    expect(tiqoTip()?.id, 'start');
    s.setSetting('mascotTips', false);
    expect(tiqoTip(), isNull, reason: 'se apaga con los avisos de Tiqo');
    s.setSetting('mascotTips', true);
    tipSeen('start');
    expect(tiqoTip()?.id, isNot('start'), reason: 'una vez al día como mucho');
    expect(onlyTidying(s, real, focusing: true), isFalse);
    s.complete(s.tasks.values.first);
    expect(onlyTidying(s, DateTime.now()), isFalse);
  });

  group('la tarjeta', () {
    Future<void> show(WidgetTester t, {Size size = const Size(1000, 700)}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: s),
          ChangeNotifierProvider.value(value: Vault.instance),
          ChangeNotifierProvider.value(value: FocusController.instance),
        ],
        child: MaterialApp(theme: buildTheme(Brightness.dark, s.accent, s.style), home: const Scaffold(body: SingleChildScrollView(child: StartCard()))),
      ));
      await t.pumpAndSettle();
    }

    Future<void> tap(WidgetTester t, Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    testWidgets('empieza en un toque con el reloj hacia arriba y deja el modo como estaba', (t) async {
      final x = add('Leer el tema', due: dateOnly(DateTime.now()));
      final f = FocusController.instance;
      expect(f.stopwatch, isFalse);
      await show(t);
      await t.tap(find.text('Empezar, 5 min'));
      await t.pump();
      expect((f.running, f.stopwatch, f.taskId, x.started), (true, true, x.id, true));
      expect(Nav.instance.dest, Dest.focus);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Volver a ella'), findsOneWidget);
      f.stop();
      await t.pumpAndSettle();
      expect((f.running, f.stopwatch), (false, false));
    });

    testWidgets('algo más pequeño acaba en abrirlo dos minutos, y se puede volver', (t) async {
      final d = dateOnly(DateTime.now());
      add('Escribir el ensayo', due: d, p: Priority.high);
      add('Llamar a Ana', due: d);
      await show(t);
      expect(find.text('Escribir el ensayo'), findsOneWidget);
      await tap(t, find.text('Algo más pequeño'));
      expect(find.text('Llamar a Ana'), findsOneWidget);
      await tap(t, find.text('Volver a la primera'));
      expect(find.text('Escribir el ensayo'), findsOneWidget);
    });

    testWidgets('un primer paso propio se guarda como subtarea y se marca ahí mismo', (t) async {
      final x = add('Trabajo de Lengua', due: dateOnly(DateTime.now()));
      await show(t);
      await tap(t, find.byTooltip('Escribir otro primer paso'));
      await t.enterText(find.byType(EditableText), 'Abrir el enunciado');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(s.subtasksOf(x.id).single.title, 'Abrir el enunciado');
      expect(find.text('Abrir el enunciado'), findsOneWidget);
      await tap(t, find.bySemanticsLabel('Completar el paso'));
      expect(s.subtasksOf(x.id).single.isOpen, isFalse);
      await t.pump(const Duration(seconds: 4));
    });

    testWidgets('cabe en un móvil estrecho con letra grande', (t) async {
      add('Un título larguísimo de una tarea que no cabe en una sola línea de ninguna manera', due: dateOnly(DateTime.now()), p: Priority.high);
      t.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await show(t, size: const Size(340, 700));
      expect(t.takeException(), isNull);
    });
  });
}
