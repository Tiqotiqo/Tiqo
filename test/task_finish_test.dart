import 'dart:io';
import 'dart:math' as math;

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
import 'package:tiqo/mobile/m_today.dart';
import 'package:tiqo/mobile/m_upcoming.dart';
import 'package:tiqo/ui/calendar/calendar_view.dart';
import 'package:tiqo/ui/common.dart';
import 'package:tiqo/ui/dust.dart' show deleteTasks;
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/home/home_view.dart';
import 'package:tiqo/ui/matrix/matrix_view.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/ui/tasks/priority_mark.dart';
import 'package:tiqo/ui/tasks/quick_add.dart';
import 'package:tiqo/ui/tasks/task_detail.dart';
import 'package:tiqo/ui/tasks/task_fx.dart';
import 'package:tiqo/ui/tasks/task_tile.dart';
import 'package:tiqo/ui/tasks/tasks_view.dart';
import 'package:tiqo/ui/today/day_sentence.dart';
import 'package:tiqo/ui/today/today_view.dart';
import 'package:tiqo/ui/today/upcoming_view.dart';

void main() {
  late AppState s;
  final nav = Nav.instance;
  final today = dateOnly(DateTime.now());

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es');
    final dir = await Directory.systemTemp.createTemp('tiqo_hechas');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  Task put(String id, String title, {DateTime? due, String? parent, Recurrence? rec, double order = 0}) => s.addTask(Task(
      id: id, title: title, due: due ?? today, parentId: parent, recurrence: rec, order: order, createdAt: DateTime(2026, 1, 1, 0, order.toInt()), updatedAt: DateTime(2026)));

  void seed() {
    for (final t in s.tasks.values.toList()) {
      s.purge(t);
    }
    s.setSetting('startCard', false);
    s.setSetting('todaySummary', false);
    s.setSetting('showCompleted', true);
    put('a', 'Primera de todas', order: 1);
    put('b', 'La de en medio', order: 2);
    put('c', 'Última de la lista', order: 3);
  }

  Future<void> open(WidgetTester t, Widget view, {bool wide = true}) async {
    t.view.physicalSize = wide ? const Size(1280, 860) : const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    nav.wide = wide;
    nav.openTask = null;
    nav.selected.clear();
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: nav),
        ChangeNotifierProvider.value(value: Vault.instance),
        ChangeNotifierProvider.value(value: FocusController.instance),
      ],
      child: MaterialApp(theme: buildTheme(Brightness.dark, s.accent, s.style), home: Scaffold(body: view)),
    ));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }

  Finder row(String title) => find.byWidgetPredicate((w) => w is Text && w.data == title);
  Finder check(String title) => find.descendant(of: find.ancestor(of: row(title).first, matching: find.byType(Row)), matching: find.byType(CheckBurst)).first;

  double seen(Element e) {
    var v = 1.0;
    e.visitAncestorElements((x) {
      final w = x.widget;
      if (w is Opacity) v *= w.opacity;
      if (w is FadeTransition) v *= w.opacity.value;
      if (w is AnimatedOpacity) return true;
      return true;
    });
    return v;
  }

  Future<void> watch(WidgetTester t, String title, {int ms = 4200, List<String> others = const []}) async {
    final y = {for (final x in [title, ...others]) x: t.getTopLeft(row(x).first)};
    for (var at = 0; at < ms; at += 16) {
      await t.pump(const Duration(milliseconds: 16));
      for (final e in y.entries) {
        expect(row(e.key), findsWidgets, reason: '«${e.key}» desaparece a los $at ms');
        final now = t.getTopLeft(row(e.key).first);
        expect((now - e.value).distance, lessThan(1.5), reason: '«${e.key}» se mueve a los $at ms: ${e.value} > $now');
        expect(seen(t.element(row(e.key).first)), greaterThan(.3), reason: '«${e.key}» se apaga a los $at ms');
      }
    }
  }

  void place(Dest d, [Sel sel = const Sel.smart(SmartList.all)]) {
    nav.dest = d;
    nav.sel = sel;
    nav.notifyListeners();
  }

  final views = <(String, Dest, bool, Widget Function(), void Function())>[
    ('Hoy', Dest.today, true, () => const TodayView(), () {}),
    ('Próximos por días', Dest.upcoming, true, () => const UpcomingView(), () => s.setSetting('upcomingColumns', true)),
    ('Próximos en lista', Dest.upcoming, true, () => const UpcomingView(), () => s.setSetting('upcomingColumns', false)),
    ('Agenda', Dest.calendar, true, () => const CalendarView(), () => s.setSetting('calMode', CalMode.agenda.index)),
    ('Lista', Dest.tasks, true, () => const TasksView(), () => s.setView(nav.sel, 'list')),
    ('Tablero', Dest.tasks, true, () => const TasksView(), () => s.setView(nav.sel, 'kanban')),
    ('Hoy en el móvil', Dest.today, false, () => const MToday(), () {}),
    ('Lista en el móvil', Dest.tasks, false, () => const TasksView(), () => s.setView(nav.sel, 'list')),
  ];

  for (final (name, dest, wide, view, prep) in views) {
    testWidgets('$name: la hecha se queda quieta y se recoge al volver', (t) async {
      seed();
      place(dest);
      prep();
      await open(t, view(), wide: wide);
      await t.tap(check('La de en medio'));
      await watch(t, 'La de en medio', others: ['Primera de todas', 'Última de la lista']);
      expect(s.tasks['b']!.isDone, isTrue);

      await t.tap(check('La de en medio'));
      await watch(t, 'La de en medio', ms: 900, others: ['Primera de todas', 'Última de la lista']);
      expect(s.tasks['b']!.isOpen, isTrue, reason: 'otro toque la reabre');

      await t.tap(check('La de en medio'));
      await t.pump(const Duration(seconds: 1));
      final before = t.getTopLeft(row('Última de la lista').first).dy;
      place(Dest.stats);
      place(dest);
      await open(t, const SizedBox(), wide: wide);
      await open(t, view(), wide: wide);
      expect(t.getTopLeft(row('Última de la lista').first).dy, lessThan(before), reason: 'al volver ya no hace hueco');
      expect(s.tasks['b']!.shownOpen, isFalse);
      await t.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('Próximos en el móvil: también se queda', (t) async {
    seed();
    final tomorrow = addDays(today, 1);
    for (final x in s.tasks.values) {
      x.due = tomorrow;
    }
    place(Dest.upcoming);
    await open(t, const MUpcoming(), wide: false);
    await t.tap(check('La de en medio'));
    await watch(t, 'La de en medio', others: ['Última de la lista']);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('con las hechas ocultas se queda durante la visita y luego no sale', (t) async {
    seed();
    s.setSetting('showCompleted', false);
    s.setSetting('upcomingColumns', true);
    place(Dest.upcoming);
    await open(t, const UpcomingView());
    await t.tap(check('La de en medio'));
    await watch(t, 'La de en medio', others: ['Última de la lista']);
    place(Dest.today);
    place(Dest.upcoming);
    await t.pump(const Duration(seconds: 1));
    s.setSetting('x', 1);
    await t.pump(const Duration(seconds: 1));
    expect(row('La de en medio'), findsNothing);
    s.setSetting('showCompleted', true);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('una subtarea hecha tampoco se mueve', (t) async {
    seed();
    put('h1', 'Hija primera', parent: 'a', order: 1);
    put('h2', 'Hija segunda', parent: 'a', order: 2);
    s.setSetting('showCompleted', false);
    place(Dest.today);
    await open(t, const TodayView());
    await t.tap(check('Hija primera'));
    await watch(t, 'Hija primera', others: ['Hija segunda', 'La de en medio']);
    s.setSetting('showCompleted', true);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('una que se repite se queda hecha y otro toque deshace la repetición entera', (t) async {
    seed();
    s.update(s.tasks['b']!, (x) => x.recurrence = const Recurrence(freq: RepeatFreq.daily));
    place(Dest.today);
    await open(t, const TodayView());
    await t.tap(check('La de en medio'));
    await watch(t, 'La de en medio', others: ['Primera de todas', 'Última de la lista']);
    expect(s.tasks['b']!.due, addDays(today, 1));
    expect(s.tasks.values.where((x) => x.title == 'La de en medio').length, 2);
    await t.tap(check('La de en medio'));
    await t.pump(const Duration(seconds: 1));
    expect(s.tasks['b']!.due, today);
    expect(s.tasks.values.where((x) => x.title == 'La de en medio').length, 1, reason: 'no deja copias');
    await t.pump(const Duration(seconds: 6));
  });


  Future<void> run(WidgetTester t, int ms, [void Function(int at)? each]) async {
    for (var at = 0; at < ms; at += 16) {
      await t.pump(const Duration(milliseconds: 16));
      each?.call(at);
    }
  }

  void wipe(WidgetTester t, String id) => deleteTasks(t.element(find.byType(Scaffold).first), [s.tasks[id]!]);

  for (final (name, dest, wide, view, prep) in views) {
    testWidgets('$name: al borrar, lo de abajo sube a la vez y nada se monta', (t) async {
      seed();
      put('d', 'Otra más al final', order: 4);
      place(dest);
      prep();
      await open(t, view(), wide: wide);
      final below = ['Última de la lista', 'Otra más al final'];
      final add = find.byType(QuickAdd);
      final addBelow = add.evaluate().isNotEmpty && t.getTopLeft(add.last).dy > t.getTopLeft(row(below.last).first).dy && (t.getTopLeft(add.last).dx - t.getTopLeft(row(below.last).first).dx).abs() < 120;
      var last = {for (final x in below) x: t.getTopLeft(row(x).first).dy};
      final start = Map.of(last);
      var lastAdd = addBelow ? t.getTopLeft(add.last).dy : 0.0;
      final gap = lastAdd - last[below.last]!;
      wipe(t, 'b');
      var most = 0.0;
      await run(t, 1300, (at) {
        for (final x in below) {
          final y = t.getTopLeft(row(x).first).dy;
          expect(y, lessThanOrEqualTo(last[x]! + .1), reason: '«$x» baja a los $at ms');
          most = math.max(most, last[x]! - y);
          last[x] = y;
        }
        expect(last[below[0]]! - t.getTopLeft(row('Primera de todas').first).dy, greaterThan(20), reason: 'se montan a los $at ms');
        if (addBelow) {
          final y = t.getTopLeft(add.last).dy;
          expect(y - last[below.last]!, closeTo(gap, .5), reason: 'añadir va por su cuenta a los $at ms');
          lastAdd = y;
        }
      });
      expect(start[below[0]]! - last[below[0]]!, greaterThan(20), reason: 'el hueco se cierra');
      expect(most, lessThan(10), reason: 'sube sin saltos');
      expect(s.tasks['b']!.inTrash, isTrue);
      expect(find.text('Movida a la papelera'), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
      await t.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('el aviso sale siempre: borrar, deshacer y volver a borrar', (t) async {
    seed();
    place(Dest.upcoming);
    s.setSetting('upcomingColumns', true);
    await open(t, const UpcomingView());
    for (var i = 0; i < 4; i++) {
      final early = i.isOdd;
      wipe(t, 'b');
      await run(t, early ? 560 : 1200);
      expect(find.text('Deshacer'), findsOneWidget, reason: 'vez ${i + 1}');
      expect(s.tasks['b']!.inTrash, !early, reason: 'se borra al acabar el polvo, vez ${i + 1}');
      await t.tap(find.text('Deshacer'));
      await run(t, 1000);
      expect(s.tasks['b']!.inTrash, isFalse, reason: 'vez ${i + 1}');
      expect(row('La de en medio'), findsOneWidget);
      expect(find.text('Deshacer'), findsNothing);
    }
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('varias seguidas se juntan y Deshacer las devuelve todas, y solo esas', (t) async {
    seed();
    put('h1', 'Hija primera', parent: 'b', order: 1);
    put('h2', 'Hija segunda', parent: 'b', order: 2);
    s.trash([s.tasks['h2']!]);
    put('n', 'Nieta', parent: 'h1', order: 1);
    place(Dest.today);
    await open(t, const TodayView());
    wipe(t, 'b');
    await run(t, 200);
    wipe(t, 'c');
    await run(t, 1000);
    expect(find.text('2 a la papelera'), findsOneWidget);
    expect(s.tasks['n']!.inTrash, isTrue, reason: 'la nieta va con ella');
    s.update(s.tasks['a']!, (x) => x.title = 'Cambiada entre medias');
    await t.tap(find.text('Deshacer'));
    await run(t, 600);
    expect([for (final id in ['b', 'c', 'h1', 'n']) s.tasks[id]!.inTrash], everyElement(isFalse));
    expect(s.tasks['h2']!.inTrash, isTrue, reason: 'esa se borró aparte');
    expect(s.tasks['a']!.title, 'Cambiada entre medias', reason: 'lo otro no se toca');
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Ctrl Z a media animación deshace el borrado y no lo de antes', (t) async {
    seed();
    s.update(s.tasks['a']!, (x) => x.title = 'Con otro título');
    place(Dest.today);
    await open(t, const TodayView());
    wipe(t, 'b');
    await run(t, 100);
    s.undo();
    await run(t, 1000);
    expect(s.tasks['b']!.inTrash, isFalse);
    expect(s.tasks['a']!.title, 'Con otro título');
    await t.pump(const Duration(seconds: 6));
  });


  Finder inList(String title) => find.descendant(
      of: find.byWidgetPredicate((w) => w is TaskTile || '${w.runtimeType}' == '_NowRow'), matching: find.byWidgetPredicate((w) => w is Text && w.data == title));

  for (final (name, dest, wide, view) in <(String, Dest, bool, Widget Function())>[
    ('Inicio', Dest.home, true, () => const HomeView()),
    ('Hoy', Dest.today, true, () => const TodayView()),
    ('Hoy en el móvil', Dest.today, false, () => const MToday()),
  ]) {
    testWidgets('$name de serie: hacerlas todas, una tras otra, no mueve ninguna fila', (t) async {
      seed();
      s.setSetting('startCard', true);
      s.setSetting('todaySummary', true);
      put('d', 'Una con un título bastante más largo que las otras, de los que ocupan dos líneas enteras en la tarjeta', order: 4);
      put('e', 'Quinta', order: 5);
      place(dest);
      await open(t, view(), wide: wide);
      final order = [for (final id in ['e', 'd', 'c', 'b', 'a']) s.tasks[id]!.title].where((x) => inList(x).evaluate().isNotEmpty).toList();
      expect(order.length, greaterThanOrEqualTo(3));
      for (final title in order) {
        if (dest != Dest.home) {
          await Scrollable.ensureVisible(t.element(inList(title).first), alignment: .5);
          await t.pump(const Duration(seconds: 1));
        }
        final rows = [for (final x in order) if (inList(x).evaluate().isNotEmpty) x];
        final y = {for (final x in rows) x: t.getTopLeft(inList(x).first)};
        final mid = t.getCenter(inList(title).first).dy;
        if (dest == Dest.home) {
          await t.tapAt(Offset(t.getRect(find.ancestor(of: inList(title).first, matching: find.byType(Row)).first).left + 11, mid));
        } else {
          await t.tap(find.descendant(of: find.ancestor(of: inList(title).first, matching: find.byType(TaskTile)).first, matching: find.byType(CheckBurst)).first);
        }
        var worst = 0.0, mom = 0, who = '';
        for (var at = 0; at < 1500; at += 16) {
          await t.pump(const Duration(milliseconds: 16));
          for (final x in rows) {
            if (inList(x).evaluate().isEmpty) fail('«$x» desaparece a los $at ms de hacer «$title»');
            final d = (t.getTopLeft(inList(x).first) - y[x]!).distance;
            if (d > worst) (worst, mom, who) = (d, at, x);
          }
        }
        expect(worst, lessThan(1.5), reason: 'al hacer «$title», «$who» se mueve $worst a los $mom ms');
        expect(s.tasks.values.firstWhere((x) => x.title == title).isDone, isTrue);
      }
      await t.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('Inicio: la hecha desde la propuesta no reaparece debajo, y la siguiente sube con calma', (t) async {
    seed();
    s.setSetting('startCard', true);
    put('d', 'Cuarta', order: 4);
    place(Dest.home);
    await open(t, const HomeView());
    final titles = ['Primera de todas', 'La de en medio', 'Última de la lista', 'Cuarta'];
    final picked = titles.firstWhere((x) => inList(x).evaluate().isEmpty);
    final below = titles.where((x) => x != picked).toList();
    final y = {for (final x in below) x: t.getTopLeft(inList(x).first).dy};
    await t.tap(find.text('Hecha'));
    for (var at = 0; at < 2500; at += 16) {
      await t.pump(const Duration(milliseconds: 16));
      expect(inList(picked), findsNothing, reason: 'sale debajo a los $at ms');
      for (final x in below) {
        if (inList(x).evaluate().isEmpty) continue;
        final now = t.getTopLeft(inList(x).first).dy;
        expect((now - y[x]!).abs(), lessThan(10), reason: '«$x» salta a los $at ms');
        y[x] = now;
      }
    }
    expect(s.tasks.values.firstWhere((x) => x.title == picked).isDone, isTrue);
    await t.tap(find.text('Deshacer'));
    await run(t, 1500);
    expect(s.tasks.values.firstWhere((x) => x.title == picked).isOpen, isTrue);
    expect(inList(picked), findsNothing);
    expect(row(picked), findsOneWidget, reason: 'vuelve a la propuesta');
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Inicio: borrar desde la ficha hace polvo la fila y Deshacer la devuelve, las veces que haga falta', (t) async {
    seed();
    s.setSetting('startCard', true);
    put('d', 'Cuarta', order: 4);
    place(Dest.home);
    await open(t, const HomeView());
    final titles = ['Primera de todas', 'La de en medio', 'Última de la lista', 'Cuarta'].where((x) => inList(x).evaluate().isNotEmpty).toList();
    final gone = titles.first, id = s.tasks.values.firstWhere((x) => x.title == gone).id;
    for (var i = 0; i < 4; i++) {
      var y = t.getTopLeft(inList(titles.last).first).dy;
      final start = y;
      wipe(t, id);
      await run(t, 1300, (at) {
        final now = t.getTopLeft(inList(titles.last).first).dy;
        expect((now - y).abs(), lessThan(10), reason: 'salta a los $at ms, vez ${i + 1}');
        y = now;
      });
      expect(start - y, greaterThan(20));
      expect(s.tasks[id]!.inTrash, isTrue);
      expect(find.text('Deshacer'), findsOneWidget, reason: 'vez ${i + 1}');
      await t.tap(find.text('Deshacer'));
      await run(t, 1000);
      expect(s.tasks[id]!.inTrash, isFalse, reason: 'vez ${i + 1}');
      expect(t.getTopLeft(inList(titles.last).first).dy, closeTo(start, 1));
    }
    await t.pump(const Duration(seconds: 6));
  });

  final others = <(String, Dest, CalMode?, Widget Function())>[
    ('Cronograma', Dest.tasks, null, () => const TasksView()),
    ('Matriz', Dest.matrix, null, () => const MatrixView()),
    for (final m in [CalMode.month, CalMode.week, CalMode.day]) ('Calendario ${m.name}', Dest.calendar, m, () => const CalendarView()),
  ];
  for (final (name, dest, mode, view) in others) {
    testWidgets('$name: hacerla no mueve nada; borrar y deshacer, tres veces seguidas, tampoco falla', (t) async {
      seed();
      s.setView(nav.sel, dest == Dest.tasks ? 'timeline' : 'list');
      CalendarView.debugMode = mode;
      place(dest);
      await open(t, view());
      Finder at(String x) => find.textContaining(x);
      const all = ['Primera de todas', 'La de en medio', 'Última de la lista'];
      final y = {for (final x in all) if (at(x).evaluate().isNotEmpty) x: t.getTopLeft(at(x).first)};
      expect(y.length, greaterThan(1), reason: 'se ven: ${y.keys}');
      final id = y.containsKey('La de en medio') ? 'b' : 'a', title = s.tasks[id]!.title;
      finishTask(t.element(find.byType(Scaffold).first), s.tasks[id]!);
      await run(t, 2500, (ms) {
        for (final e in y.entries) {
          expect(at(e.key), findsWidgets, reason: '«${e.key}» desaparece a los $ms ms');
          expect((t.getTopLeft(at(e.key).first) - e.value).distance, lessThan(1.5), reason: '«${e.key}» se mueve a los $ms ms');
        }
      });
      expect(s.tasks[id]!.isDone, isTrue);
      await t.pump(const Duration(seconds: 5));
      await run(t, 600);
      for (var i = 0; i < 3; i++) {
        wipe(t, id);
        await run(t, 1300);
        expect(s.tasks[id]!.inTrash, isTrue, reason: 'vez ${i + 1}');
        expect(at(title), findsNothing, reason: 'vez ${i + 1}');
        await t.tap(find.text('Deshacer').last);
        await run(t, 1000);
        expect(s.tasks[id]!.inTrash, isFalse, reason: 'vez ${i + 1}');
        for (final e in y.entries) {
          expect((t.getTopLeft(at(e.key).first) - e.value).distance, lessThan(1.5), reason: '«${e.key}» no vuelve a su sitio, vez ${i + 1}');
        }
      }
      CalendarView.debugMode = null;
      s.setView(nav.sel, 'list');
      await t.pump(const Duration(seconds: 6));
    });
  }

  for (final kind in ['list', 'kanban']) {
    testWidgets('$kind en el móvil: la frase de arriba puede quedarse corta, pero la lista no sube', (t) async {
      seed();
      s.update(s.tasks['a']!, (x) => x.priority = Priority.high);
      put('v', 'Una vencida', due: addDays(today, -3), order: 0);
      put('w', 'Otra sin fecha', order: 5);
      s.update(s.tasks['w']!, (x) => x.due = null);
      place(Dest.tasks);
      s.setView(nav.sel, kind);
      await open(t, const TasksView(), wide: false);
      final talk = t.getSize(find.byType(SentenceText).first).height;
      for (final x in ['Una vencida', 'Primera de todas']) {
        await t.tap(check(x));
        await watch(t, x, ms: 1600, others: ['La de en medio']);
      }
      expect(t.getSize(find.byType(SentenceText).first).height, lessThan(talk), reason: 'si no, no prueba nada');
      s.setView(nav.sel, 'list');
      await t.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('soltarla en «Hecho» sí la mueve ya', (t) async {
    seed();
    s.setStage(s.tasks['b']!, 2);
    expect(s.tasks['b']!.isDone, isTrue);
    expect(s.tasks['b']!.shownOpen, isFalse);
  });

  for (final os in [TargetPlatform.linux, TargetPlatform.android]) {
    testWidgets('${os.name}: la X y los botones de la ficha caen en los bordes de lo de debajo', (t) async {
    debugDefaultTargetPlatformOverride = os;
    seed();
    s.update(s.tasks['a']!, (x) => x.priority = Priority.high);
    await open(t, Align(alignment: Alignment.topLeft, child: SizedBox(width: 360, child: TaskDetail(id: 'a', onClose: () {}))));
    final x = t.getRect(find.byIcon(Ic.mCloseRounded).first), dots = t.getRect(find.byIcon(Ic.ellipsis).first);
    final ring = t.getRect(find.byType(CheckBurst).first), note = t.getRect(find.widgetWithText(TextField, 'Escribe una nota…').first);
    expect(x.center.dx - 5.5, closeTo(note.left, 1), reason: 'X $x, nota $note');
    expect(ring.center.dx, closeTo(note.left + 10, 1), reason: 'círculo $ring');
    expect(dots.center.dx + 7.5, closeTo(note.right, 1.5), reason: 'puntos $dots');
    expect(find.byType(PriorityMark), findsWidgets);
    await t.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  });
  }

  testWidgets('una hecha se abre desde la tarjeta del día, no detrás de ella', (t) async {
    seed();
    s.complete(s.tasks['b']!);
    await open(t, const SizedBox());
    showDayCard(t.element(find.byType(Scaffold)), day: today, from: Offset.zero, tasks: () => [s.tasks['a']!, s.tasks['b']!], onOpenDay: () {});
    await run(t, 800);
    await t.tap(row('La de en medio').first);
    await run(t, 800);
    expect(nav.openTask, 'b');
    expect(find.text('La de en medio'), findsNothing, reason: 'la tarjeta se quita');
    nav.openTask = null;
  });

  for (final mode in [CalMode.month, CalMode.week, CalMode.day, CalMode.agenda]) {
    testWidgets('calendario ${mode.name}: una hecha se abre a la derecha, con hora y sin ella', (t) async {
      seed();
      final now = DateTime.now();
      s.addTask(Task(id: 'h', title: 'Con hora ya hecha', due: DateTime(now.year, now.month, now.day, now.hour), hasTime: true, duration: 60, createdAt: now, updatedAt: now));
      s.complete(s.tasks['h']!);
      s.complete(s.tasks['a']!);
      CalendarView.debugMode = mode;
      await open(t, const CalendarView());
      var hits = 0;
      for (final (id, title) in [('h', 'Con hora ya hecha'), ('a', 'Primera de todas')]) {
        final f = find.textContaining(title).hitTestable();
        if (f.evaluate().isEmpty) {
          debugPrint('${mode.name}: «$title» no se ve');
          continue;
        }
        hits++;
        await t.tap(f.first);
        await run(t, 500);
        expect(nav.openTask, id, reason: title);
        nav.open(null);
        await run(t, 300);
      }
      expect(hits, greaterThan(0), reason: 'alguna hecha se tiene que ver');
      debugPrint('${mode.name}: $hits hechas tocadas');
      CalendarView.debugMode = null;
      await t.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('en la agenda del móvil una con hora hecha no rompe la fila', (t) async {
    seed();
    final now = DateTime.now();
    for (final (id, h) in [('h', now.hour), ('i', now.hour)]) {
      s.addTask(Task(id: id, title: 'Con hora $id', due: DateTime(now.year, now.month, now.day, h), hasTime: true, createdAt: now, updatedAt: now));
    }
    place(Dest.today);
    await open(t, const MToday(), wide: false);
    final y = t.getRect(row('Con hora i').first);
    s.complete(s.tasks['h']!);
    await run(t, 800);
    expect(t.takeException(), isNull);
    expect(t.getRect(row('Con hora i').first), y);
    await t.pump(const Duration(seconds: 6));
  });
}
