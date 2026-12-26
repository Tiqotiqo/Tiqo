import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/ui/tasks/quick_add.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/mobile/m_menu.dart';
import 'package:tiqo/mobile/m_kit.dart' show MenuDots;
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/canvas/draw_board.dart';
import 'package:tiqo/ui/board/board_view.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/timeline/timeline_view.dart';
import 'package:tiqo/ui/habits/habits_view.dart';
import 'package:tiqo/ui/settings/settings_view.dart';
import 'package:tiqo/ui/tasks/task_detail.dart';

AppState? _state;

Future<AppState> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return _state!;
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  final geist = FontLoader('Geist');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    geist.addFont(File('fonts/Geist-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await geist.load();
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(File('fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await inter.load();
  final heavy = FontLoader('NunitoHeavy');
  for (final w in ['600', '700', '800', '900']) {
    heavy.addFont(File('fonts/Nunito-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await heavy.load();
  final dir = await Directory.systemTemp.createTemp('tiqo_test');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  return _state!;
}

Future<AppState> _boot(WidgetTester tester, Size size) async {
  late AppState s;
  await tester.runAsync(() async {
    s = await _load();
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  Nav.instance.dest = Dest.today;
  Nav.instance.sel = const Sel.smart(SmartList.today);
  Nav.instance.openTask = null;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: Nav.instance),
        ChangeNotifierProvider.value(value: FocusController.instance),
        ChangeNotifierProvider.value(value: Wallpaper.instance),
        ChangeNotifierProvider.value(value: Vault.instance),
        ChangeNotifierProvider.value(value: NoteNav.instance),
      ],
      child: const TiqoApp(),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
  return s;
}

void main() {
  setUpAll(_load);
  testWidgets('escritorio: crear tarea con lenguaje natural y recorrer todo', (tester) async {
    final s = await _boot(tester, const Size(1400, 900));
    expect(find.text('Hoy'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'Llamar a Ana hoy a las 23:59 ~trabajo #clientes !alta');
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    final t = s.tasks.values.firstWhere((t) => t.title == 'Llamar a Ana');
    expect(t.priority, Priority.high);
    expect(t.tags, ['clientes']);
    expect(s.lists[t.listId]!.name, 'Trabajo');
    expect(find.text('Llamar a Ana'), findsWidgets);

    await tester.tap(find.text('Llamar a Ana').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(Nav.instance.openTask, t.id);

    for (final d in Dest.values) {
      Nav.instance.go(d);
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex is FlutterError) debugPrint(ex.toStringDeep());
      expect(ex, isNull, reason: '$d');
    }
    for (final sm in SmartList.values) {
      Nav.instance.select(Sel.smart(sm));
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    }
    final work = s.lists.values.firstWhere((l) => l.name == 'Trabajo');
    Nav.instance.select(Sel.list(work.id));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    s.updateList(work, (l) => l.view = 'kanban');
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(find.text('Por hacer'), findsWidgets);
    final before = s.tasks.length;
    await tester.tap(find.text('Añadir tarea').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    await tester.enterText(find.descendant(of: find.byType(QuickAdd).last, matching: find.byType(TextField)), 'Tarea desde el tablero');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Añadir').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(s.tasks.length, before + 1, reason: 'el botón del tablero crea la tarea');
    expect(find.text('Tarea desde el tablero'), findsOneWidget);

    s.complete(t);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(s.tasks[t.id]!.isDone, true);
    s.undo();
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(s.tasks[t.id]!.isOpen, true);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('móvil: todas las pantallas', (tester) async {
    await _boot(tester, const Size(400, 860));
    for (final d in Dest.values) {
      Nav.instance.go(d);
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex is FlutterError) debugPrint(ex.toStringDeep());
      expect(ex, isNull, reason: '$d');
    }
    Nav.instance.go(Dest.tasks);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    await tester.tap(find.bySemanticsLabel('Nueva tarea'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('escritorio: vistas nuevas sin errores', (tester) async {
    final s = await _boot(tester, const Size(1500, 950));
    Future<void> settle(String why) async {
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex is FlutterError) debugPrint(ex.toStringDeep());
      expect(ex, isNull, reason: why);
    }

    final now = DateTime.now();
    final a = s.addTask(
      Task(id: newId(), title: 'Bloque A', due: DateTime(now.year, now.month, now.day, 10), hasTime: true, duration: 90, createdAt: now, updatedAt: now),
    );
    s.addTask(
      Task(id: newId(), title: 'Bloque B', due: DateTime(now.year, now.month, now.day, 10, 30), hasTime: true, duration: 30, createdAt: now, updatedAt: now),
    );
    s.addTask(
      Task(
        id: newId(),
        title: 'Varios días',
        start: DateTime(now.year, now.month, now.day),
        due: DateTime(now.year, now.month, now.day + 4),
        dependsOn: [a.id],
        createdAt: now,
        updatedAt: now,
      ),
    );
    for (final mode in [0, 1, 2, 3, 4, 5]) {
      s.setSetting('calMode', mode);
      Nav.instance.go(Dest.stats);
      await settle('salir del calendario');
      Nav.instance.go(Dest.calendar);
      await settle('calendario modo $mode');
    }
    for (final v in ['timeline', 'list']) {
      s.setView(const Sel.smart(SmartList.all), v);
      Nav.instance.select(const Sel.smart(SmartList.all));
      await settle('vista $v');
    }
    for (final g in GroupBy.values) {
      s.setSetting('groupBy', g.index);
      await settle('agrupar $g');
    }
    s.setSetting('groupBy', 0);
    final f = s.saveFilter(SavedFilter(id: newId(), name: 'Todo lo de hoy', when: 'today'));
    Nav.instance.select(Sel.filter(f.id));
    await settle('filtro');
    Nav.instance.open(a.id);
    await settle('detalle con extras');
    s.addComment(a, 'Primer comentario');
    await settle('comentario');
    Nav.instance.go(Dest.stats);
    await settle('estadísticas');
  });

  testWidgets('lienzo: abre markdraw y convierte un dibujo antiguo', (tester) async {
    await _boot(tester, const Size(1400, 900));
    final sk = Sketch(
      id: newId(),
      title: 'Antiguo',
      elements: [
        {'t': 'rect', 'c': 0xFFF4F4F6, 'w': 2.5, 'x1': 10, 'y1': 10, 'x2': 120, 'y2': 80, 's': 3},
        {'t': 'arrow', 'c': 0xFFFF6B5B, 'w': 2.5, 'x1': 130, 'y1': 40, 'x2': 260, 'y2': 40, 's': 4},
        {'t': 'text', 'c': 0xFFF4F4F6, 'x': 20, 'y': 100, 'v': 'Hola', 'sz': 20},
        {
          't': 'pen',
          'c': 0xFFF4F4F6,
          'w': 2.5,
          'p': [0, 0, 10, 10, 20, 5],
          's': 5,
        },
      ],
    );
    Vault.instance.sketches[sk.id] = sk;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: DrawBoard(sketch: sk, onBack: () {}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(sk.scene, isNotNull);
    final els = (jsonDecode(sk.scene!) as Map)['elements'] as List;
    expect(els.map((e) => e['type']).toSet(), containsAll(['rectangle', 'arrow', 'text', 'freedraw']));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('el lápiz traza, se guarda al salir y la goma lo borra', (tester) async {
    await _load();
    final sk = Sketch(id: 'lapiz', title: 'Trazo', elements: []);
    Vault.instance.sketches[sk.id] = sk;
    List alive() => [for (final e in (jsonDecode(sk.scene ?? '{"elements":[]}') as Map)['elements'] as List) if (e['isDeleted'] != true) e['type']];
    for (final (key, left) in [(LogicalKeyboardKey.keyP, ['freedraw']), (LogicalKeyboardKey.keyE, [])]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: DrawBoard(key: UniqueKey(), sketch: sk, onBack: () {}))));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.sendKeyEvent(key);
      await tester.pump();
      final g = await tester.startGesture(const Offset(300, 300), kind: PointerDeviceKind.mouse);
      for (var i = 1; i < 12; i++) {
        await g.moveTo(Offset(300 + i * 12, 300 + i * 6));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(alive(), left);
    }
  });

  test('repetición crea copia hecha y avanza fecha', () async {
    final s = await _load();
    final now = DateTime.now();
    final t = s.addTask(
      Task(
        id: newId(),
        title: 'Regar',
        due: DateTime(now.year, now.month, now.day),
        recurrence: const Recurrence(freq: RepeatFreq.daily),
        createdAt: now,
        updatedAt: now,
      ),
    );
    s.complete(t);
    expect(t.isOpen, true);
    expect(t.due, DateTime(now.year, now.month, now.day + 1));
    expect(s.tasks.values.where((x) => x.title == 'Regar' && x.isDone).length, 1);
  });

  test('tablero por estado: por hacer, en curso, hecho y vuelta', () async {
    final s = await _load();
    final now = DateTime.now();
    final t = s.addTask(Task(id: newId(), title: 'Pintar', createdAt: now, updatedAt: now));
    expect(t.stage, 0);
    s.setStage(t, 1);
    expect((t.stage, t.isOpen), (1, true));
    s.setStage(t, 2);
    expect((t.stage, t.isDone), (2, true));
    s.setStage(t, 1);
    expect((t.stage, t.isOpen, t.completedAt), (1, true, null));
    s.setStage(t, 0);
    expect((t.stage, t.started), (0, false));
    expect(Task.fromJson(jsonDecode(jsonEncode((t..started = true).toJson())) as Map).started, true);
  });

  testWidgets('cronograma: arrastrar una barra, conflicto, deshacer y unir', (tester) async {
    final s = await _boot(tester, const Size(1500, 950));
    Future<void> settle() => tester.pumpAndSettle(const Duration(milliseconds: 16), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
    seedDemoProject(s);
    final l = s.lists.values.firstWhere((x) => x.name == 'Lanzamiento de la app');
    s.setSetting('timelineZoom', 'day');
    Nav.instance.go(Dest.tasks);
    Nav.instance.select(Sel.list(l.id));
    await settle();
    expect(tester.takeException(), isNull);
    expect(find.text('Cronograma'), findsOneWidget);
    expect(find.textContaining('empieza antes de que acabe'), findsWidgets);
    final t = s.tasks.values.firstWhere((x) => x.title == 'Kit de prensa');
    final before = dateOnly(t.due!);
    final bar = find.text('Kit de prensa').last;
    await tester.ensureVisible(bar);
    await settle();
    await tester.timedDrag(bar, const Offset(121, 0), const Duration(milliseconds: 300));
    await settle();
    expect(dateOnly(t.due!).difference(before).inDays, 3);
    expect(find.textContaining('· 10 días'), findsWidgets);
    await tester.tap(find.text('Deshacer'));
    await settle();
    expect(dateOnly(s.tasks[t.id]!.due!), before);
    expect(Task.fromJson(jsonDecode(jsonEncode((t.copy()..milestone = true).toJson())) as Map).milestone, true);
    for (final z in ['Semana', 'Mes', 'Día']) {
      await tester.tap(find.descendant(of: find.byType(TimelineView), matching: find.text(z)));
      await settle();
    }
    for (final g in ['Lista', 'Sin grupos', 'Sección']) {
      await tester.tap(find.descendant(of: find.byType(TimelineView), matching: find.text(g)));
      await settle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('grafo: ajustes, filtros, grupos, local y animación', (tester) async {
    final s = await _boot(tester, const Size(1400, 900));
    Future<void> settle() => tester.pumpAndSettle(const Duration(milliseconds: 16), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 30));
    seedDemoNotes(Vault.instance);
    NoteNav.instance.mode = 'graph';
    Nav.instance.go(Dest.notes);
    await settle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Ajustes del grafo'));
    await settle();
    await tester.tap(find.text('Etiquetas').last);
    await settle();
    expect(s.setting<String?>('graph', null), contains('"tags":true'));
    for (final t in ['Pintar por grupos', 'Colores y líneas']) {
      await tester.ensureVisible(find.text(t));
      await tester.tap(find.text(t));
      await settle();
    }
    await tester.ensureVisible(find.text('Nuevo grupo'));
    await tester.tap(find.text('Nuevo grupo'));
    await settle();
    await tester.enterText(find.widgetWithText(TextFormField, '').last, 'tag:#tema');
    await settle();
    expect(s.setting<String?>('graph', null), contains('tag:#tema'));
    await tester.tap(find.text('Ver cómo creció'));
    await settle();
    NoteNav.instance.lastNote = Vault.instance.byTitle('Física')!.id;
    await tester.ensureVisible(find.text('Alrededor de esta'));
    await tester.tap(find.text('Alrededor de esta'));
    await settle();
    expect(s.setting<String?>('graph', null), contains('"local":true'));
    await tester.ensureVisible(find.text('Restablecer'));
    await settle();
    await tester.tap(find.text('Restablecer'));
    await settle();
    expect(s.setting<String?>('graph', null), isNot(contains('"local":true')));
    expect(tester.takeException(), isNull);
    NoteNav.instance.mode = 'split';
  });

  testWidgets('estudios, lienzo, matriz y archivos: rediseño sin errores', (tester) async {
    final s = await _boot(tester, const Size(1500, 950));
    Future<void> settle(String why) async {
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex is FlutterError) debugPrint(ex.toStringDeep());
      expect(ex, isNull, reason: why);
    }

    final v = Vault.instance;
    final sub = v.newSubject('Física', color: 0xFF6C8CFF, icon: 'physics')
      ..teacher = 'Prof. Ruiz'
      ..room = 'Aula 2.1'
      ..goal = 7
      ..about = 'Mecánica y ondas';
    sub.slots.add(StudySlot(1, 540, 600));
    sub.topics.addAll([Topic(id: v.newId(), name: 'Cinemática', status: 2, last: DateTime.now().subtract(const Duration(days: 9))), Topic(id: v.newId(), name: 'Dinámica')]);
    sub.exams.add(Exam(id: v.newId(), title: 'Parcial 1', date: DateTime.now().add(const Duration(days: 5)), kind: 'Parcial', weight: 40));
    sub.exams.add(Exam(id: v.newId(), title: 'Final', date: DateTime.now().add(const Duration(days: 40)), kind: 'Final', weight: 60));
    sub.items.add(StudyItem(id: v.newId(), kind: 'link', title: 'campus', ref: 'https://example.org', topicId: sub.topics.first.id));
    v.saveSubject(sub);
    v.newSubject('Historia').layout = 'compact';
    Nav.instance.go(Dest.study);
    await settle('estudios: vista general');
    s.setSetting('studyGrid', false);
    await settle('estudios: lista');
    s.setSetting('studyGrid', true);
    await settle('estudios: tarjetas');
    await tester.tap(find.text('Física').first);
    await settle('asignatura: resumen');
    for (final t in ['Temas', 'Materiales', 'Evaluación', 'Tareas', 'Estudiar con IA', 'Tiempo', 'Resumen']) {
      final f = find.text(t).hitTestable();
      await tester.tap((f.evaluate().isEmpty && t == 'Estudiar con IA' ? find.text('IA').hitTestable() : f).first);
      await settle('asignatura: $t');
    }
    await tester.tap(find.text('Temas').hitTestable().first);
    await settle('temas');
    await tester.tap(find.text('Cinemática').hitTestable().first);
    await settle('tema desplegado');
    expect(find.text('campus'), findsOneWidget);

    Nav.instance.go(Dest.canvas);
    await settle('lienzo vacío o galería');
    final sk = v.newSketch(folder: 'Clase');
    v.newSketch().pinned = true;
    await settle('galería con carpetas');
    s.setSetting('canvasGrid', false);
    await settle('galería en lista');
    s.setSetting('canvasGrid', true);
    v.deleteSketch(sk);

    s.addTask(Task(id: newId(), title: 'Urgente de verdad', due: DateTime.now(), priority: Priority.high, createdAt: DateTime.now(), updatedAt: DateTime.now()));
    Nav.instance.go(Dest.matrix);
    await settle('matriz');

    Nav.instance.go(Dest.files);
    await settle('archivos');
  });

  testWidgets('canvas: abre un tablero, pinta tarjetas y deshace', (tester) async {
    await _boot(tester, const Size(1400, 900));
    final v = Vault.instance;
    seedDemoNotes(v);
    final b = seedDemoBoard(v);
    BoardNav.open = b.id;
    Nav.instance.go(Dest.board);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
    expect(find.text('Temas'), findsOneWidget);
    expect(find.text('antes de'), findsOneWidget);
    final before = b.nodes.length;
    final surface = tester.getRect(find.byType(BoardEditor));
    await tester.tapAt(surface.bottomLeft + const Offset(60, -160));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(surface.bottomLeft + const Offset(60, -160));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(surface.topRight + const Offset(-60, 120));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(b.nodes.length, before + 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(b.nodes.length, before);
    final edges = b.edges.length;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('Objetivo')));
    await mouse.moveTo(tester.getCenter(find.text('Objetivo')));
    await tester.pump();
    final handles = find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).shape == BoxShape.circle && (w.decoration as BoxDecoration).border != null && w.constraints?.maxWidth == 10);
    expect(handles, findsNWidgets(4));
    final to = tester.getCenter(find.text('Regla de la cadena con raíces'));
    final from = [for (var i = 0; i < 4; i++) tester.getCenter(handles.at(i))].reduce((a, b) => (a - to).distance <= (b - to).distance ? a : b);
    final drag = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 12; i++) {
      await drag.moveTo(Offset.lerp(from, to, i / 12)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
    expect(b.edges.length, edges + 1);
    await mouse.removePointer();
    Nav.instance.go(Dest.today);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
  });

  testWidgets('móvil con datos: todas las pantallas, detalle, ajustes y menú a 360 y 430', (tester) async {
    final s = await _boot(tester, const Size(360, 780));
    seedDemo(s);
    seedDemoNotes(Vault.instance);
    seedDemoStudy(Vault.instance);
    Future<void> settle(String why) async {
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex is FlutterError) debugPrint(ex.toStringDeep());
      expect(ex, isNull, reason: why);
    }

    for (final size in const [Size(360, 780), Size(430, 930)]) {
      tester.view.physicalSize = size;
      await settle('cambiar a $size');
      for (final d in Dest.values) {
        Nav.instance.go(d);
        await settle('$d a $size');
      }
      for (final sec in ['apariencia', 'general', 'fondo', 'barra', 'secciones', 'tareas', 'avisos', 'asistente', 'organizar', 'seguridad', 'datos', 'atajos', 'acerca']) {
        SettingsView.debugSec = sec;
        Nav.instance.go(Dest.today);
        await settle('salir de ajustes');
        Nav.instance.go(Dest.settings);
        await settle('ajustes $sec a $size');
      }
      SettingsView.debugSec = null;
      for (final h in s.habits.values) {
        HabitNav.open.value = h.id;
        Nav.instance.go(Dest.habits);
        await settle('hábito ${h.name} a $size');
        Nav.instance.go(Dest.today);
        await settle('salir del hábito');
      }
      HabitNav.open.value = null;
      HabitNav.debugNew = true;
      Nav.instance.go(Dest.habits);
      await settle('nuevo hábito a $size');
      expect(find.text('Crear hábito'), findsOneWidget);
      await tester.tap(find.text('Cancelar').last);
      await settle('cerrar nuevo hábito');
      Nav.instance.go(Dest.today);
      await settle('salir de hábitos');
      final project = s.lists.values.firstWhere((l) => l.name == 'Lanzamiento de la app');
      for (final v in ['list', 'kanban', 'timeline']) {
        s.updateList(project, (l) => l.view = v);
        Nav.instance.select(Sel.list(project.id));
        await settle('proyecto en $v a $size');
      }
      Nav.instance.go(Dest.today);
      await settle('hoy');
      Nav.instance.open(s.tasks.values.firstWhere((t) => t.isOpen).id);
      await settle('detalle de tarea a $size');
      expect(find.byType(TaskDetailPage), findsOneWidget);
      expect(Nav.instance.openTask, isNull);
      Navigator.of(tester.element(find.byType(TaskDetailPage))).pop();
      await settle('volver del detalle');
      expect(find.byType(TaskDetailPage), findsNothing);
      await tester.tap(find.byType(MenuDots).first);
      await settle('menú a $size');
      for (final label in ['Hoy', 'Bandeja', 'Calendario', 'Hábitos', 'Notas', 'Listas', 'Más', 'Matriz', 'Estudios']) {
        final f = find.descendant(of: find.byType(MobileMenu), matching: find.text(label));
        await tester.scrollUntilVisible(f, 200, scrollable: find.descendant(of: find.byType(MobileMenu), matching: find.byType(Scrollable)).first);
        expect(f, findsOneWidget, reason: label);
      }
      await tester.tap(find.descendant(of: find.byType(MobileMenu), matching: find.text('Estudios')));
      await settle('ir a Estudios');
      expect(Nav.instance.dest, Dest.study);
    }
    Nav.instance.go(Dest.today);
    await settle('fin');
  });

  testWidgets('escritorio con datos: todas las pantallas a varios anchos sin desbordes', (tester) async {
    final s = await _boot(tester, const Size(1400, 900));
    seedDemo(s);
    seedDemoNotes(Vault.instance);
    seedDemoStudy(Vault.instance);
    Future<void> settle(String why) async {
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex is FlutterError) debugPrint(ex.toStringDeep());
      expect(ex, isNull, reason: why);
    }

    final bad = <String>[];
    for (final size in const [Size(900, 800), Size(1100, 860), Size(1280, 900), Size(1600, 1000), Size(1920, 1080)]) {
      tester.view.physicalSize = size;
      for (final d in Dest.values) {
        Nav.instance.go(d);
        await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
        final ex = tester.takeException();
        if (ex != null) bad.add('$d a $size: ${ex is FlutterError ? ex.toStringDeep().split('\n').where((l) => l.contains('overflowed') || l.contains('lib/ui') || l.contains('lib/app')).take(3).join(' | ') : ex}');
      }
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
    s.setSetting('font', 'Nunito');
    s.setSetting('textScale', 1.3);
    for (final size in const [Size(1100, 860), Size(1400, 900)]) {
      tester.view.physicalSize = size;
      for (final d in Dest.values) {
        Nav.instance.go(d);
        await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
        final ex = tester.takeException();
        if (ex != null) bad.add('grande $d a $size: ${ex is FlutterError ? ex.toStringDeep().split('\n').where((l) => l.contains('overflowed') || l.contains('lib/ui') || l.contains('lib/app')).take(3).join(' | ') : ex}');
      }
    }
    s.setSetting('font', 'Inter');
    s.setSetting('textScale', 1.0);
    s.setSetting('focusBgScene', 'valley_river');
    for (final face in ['ring', 'cards', 'plain', 'dots']) {
      s.setSetting('focusFace', face);
      Nav.instance.go(Dest.focus);
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex != null) bad.add('focus $face: $ex');
    }
    s.setSetting('focusBgScene', '');
    setDestOn(Dest.habits, false);
    Nav.instance.go(Dest.habits);
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(Nav.instance.dest, Dest.today);
    for (final d in Dest.values) {
      Nav.instance.go(d);
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex != null) bad.add('sin hábitos $d: $ex');
    }
    setDestOn(Dest.habits, true);
    expect(bad, isEmpty, reason: bad.join('\n'));
    tester.view.physicalSize = const Size(1400, 900);
    Nav.instance.go(Dest.today);
    await settle('fin');
  });
}
