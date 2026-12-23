import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/desk/app.dart';
import 'package:tiqo/app/desk/host.dart';
import 'package:tiqo/app/desk/live.dart';
import 'package:tiqo/app/desk/panel.dart';
import 'package:tiqo/app/desk/shape.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/live_cards.dart';
import 'package:tiqo/logic/reminders.dart';
import 'package:tiqo/ui/alerts.dart';
import 'package:tiqo/ui/focus/focus_view.dart';

void main() {
  late AppState s;
  final f = FocusController.instance;
  final r = Reminders.instance;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es');
    final dir = await Directory.systemTemp.createTemp('tiqo_isla');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
    s.setSettingQuiet('reminderSound', false);
    s.setSettingQuiet('systemNotify', false);
  });

  setUp(() {
    f.phase = FocusPhase.work;
    f.reset();
    r.pending.clear();
    s.tasks.clear();
    Vault.instance.subjects.clear();
    C.light = false;
    DeskIslandHost.notch.value = 0;
  });

  Task task(String title, DateTime due, {bool time = true}) {
    final t = Task(id: title, title: title, due: due, hasTime: time, createdAt: due, updatedAt: due);
    s.tasks[t.id] = t;
    return t;
  }

  Subject subject(DateTime now, int from, int to) {
    final m = now.hour * 60 + now.minute;
    final x = Subject(id: 'fis', name: 'Física')..slots.add(StudySlot(now.weekday, m + from, m + to));
    x.room = 'Aula 2.4';
    return Vault.instance.subjects[x.id] = x;
  }

  // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
  void tell() => r.notifyListeners();

  Widget app(Widget child) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: s),
          ChangeNotifierProvider.value(value: Nav.instance),
          ChangeNotifierProvider.value(value: f),
          ChangeNotifierProvider.value(value: Vault.instance),
        ],
        child: child,
      );

  Future<void> desk(WidgetTester t) async {
    t.view.physicalSize = IslandShape.window;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(const DeskIslandApp()));
    await t.pump(const Duration(milliseconds: 50));
  }

  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> bye(WidgetTester t) async {
    r.stop();
    f.reset();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  group('qué enseña', () {
    final noon = DateTime(2026, 12, 22, 12);

    test('el aviso va delante del Focus y el Focus delante de la clase', () {
      subject(noon, -20, 30);
      f.elapsed = 60;
      expect(liveNow(s, f, noon).map((x) => x.kind), [LiveKind.focus, LiveKind.now]);
      final a = Alert(key: 'a', title: 'Llamar', body: '', at: noon);
      expect(liveNow(s, f, noon, alerts: [a]).first.kind, LiveKind.alert);
    });

    test('lo que empieza en menos de diez minutos adelanta a la clase en marcha', () {
      subject(noon, -20, 30);
      task('Entregar', noon.add(const Duration(minutes: 5)));
      expect(liveNow(s, f, noon).map((x) => x.kind), [LiveKind.next, LiveKind.now]);
      s.tasks.clear();
      task('Entregar', noon.add(const Duration(minutes: 40)));
      expect(liveNow(s, f, noon).map((x) => x.kind), [LiveKind.now, LiveKind.next]);
    });

    test('la clase dice cuánto lleva', () {
      subject(noon, -30, 30);
      final x = liveNow(s, f, noon).single;
      expect(x.progress(noon), closeTo(.5, .001));
      expect(x.minutesTo(x.end!, noon), 30);
    });
  });

  group('forma', () {
    test('la burbuja sale por la derecha sin tocar la isla', () {
      final x = IslandShape.centered(const Size(312, 36), 18, bubble: 1);
      expect(x.bubbleRect.left, greaterThan(x.body.right + IslandShape.shoulder * 2));
      expect(x.path().contains(x.bubbleRect.center), isTrue);
      expect(x.path().contains(Offset(x.body.right + IslandShape.bubbleGap / 2, 30)), isFalse);
    });

    test('el hueco para el ratón cubre las dos piezas y nada más', () {
      final x = IslandShape.centered(const Size(312, 36), 18, bubble: 1);
      final p = x.region(1);
      final path = Path()..addPolygon([for (var i = 0; i < p.length; i += 2) Offset(p[i].toDouble(), p[i + 1].toDouble())], true);
      expect(path.contains(x.body.center), isTrue);
      expect(path.contains(x.bubbleRect.center), isTrue);
      expect(path.contains(Offset(x.body.right + IslandShape.bubbleGap / 2, 30)), isFalse);
      expect(path.contains(const Offset(20, 20)), isFalse);
      expect(path.contains(Offset(x.body.center.dx, 80)), isFalse);
    });
  });

  group('escritorio', () {
    testWidgets('sale el aviso, se marca hecho y la isla se recoge', (t) async {
      final x = task('Llamar a Ana', DateTime.now());
      r.pending.add(Alert(key: 'a', title: x.title, body: '', at: DateTime.now(), taskId: x.id));
      await desk(t);
      await rest(t);
      expect(find.text('Hecho'), findsOneWidget);
      await t.tap(find.text('Hecho'));
      await rest(t);
      expect(x.isDone, isTrue);
      expect(r.pending, isEmpty);
      expect(find.text('Hecho'), findsNothing);
      await bye(t);
    });

    testWidgets('posponer lo quita y lo deja para dentro de diez minutos', (t) async {
      final x = task('Llamar a Ana', DateTime.now());
      r.pending.add(Alert(key: 'a', title: x.title, body: '', at: DateTime.now(), taskId: x.id));
      await desk(t);
      await rest(t);
      await t.tap(find.text('10 min'));
      await rest(t);
      expect(r.pending, isEmpty);
      final until = DateTime.parse(s.setting<String>('snooze:${x.id}', ''));
      expect(until.difference(DateTime.now()).inMinutes, inInclusiveRange(9, 10));
      await bye(t);
    });

    testWidgets('dos avisos: al resolver uno entra el otro', (t) async {
      for (final n in ['Uno', 'Dos']) {
        final x = task(n, DateTime.now());
        r.pending.add(Alert(key: n, title: n, body: '', at: DateTime.now(), taskId: x.id));
      }
      await desk(t);
      await rest(t);
      expect(find.text('Uno'), findsOneWidget);
      await t.tap(find.text('Hecho'));
      await rest(t);
      expect(find.text('Dos'), findsOneWidget);
      await bye(t);
    });

    testWidgets('pedir apuntar abre las tareas; Intro apunta y Escape cierra', (t) async {
      await desk(t);
      DeskIslandHost.capture.value++;
      await rest(t);
      expect(find.byType(IslPanel), findsOneWidget);
      await t.enterText(find.byType(TextField), 'repasar mañana 17:00');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await rest(t);
      final x = s.tasks.values.single;
      expect(x.title, 'repasar');
      expect(x.due!.hour, 17);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await rest(t);
      expect(find.byType(IslPanel), findsNothing);
      await bye(t);
    });

    testWidgets('soltar texto crea la tarea para hoy', (t) async {
      await desk(t);
      DeskIslandHost.drag.value = const Offset(340, 20);
      await rest(t);
      DeskIslandHost.drop.value = const IslandDrop(files: [], text: 'Comprar folios', at: Offset(340, 60));
      DeskIslandHost.drag.value = null;
      await rest(t);
      final x = s.tasks.values.single;
      expect(x.title, 'Comprar folios');
      expect(dateOnly(x.due!), dateOnly(DateTime.now()));
      await bye(t);
    });

    testWidgets('en modo claro no hay ni un texto oscuro sobre el negro', (t) async {
      C.light = true;
      subject(DateTime.now(), -20, 30);
      task('Entregar', DateTime.now().add(const Duration(minutes: 40)));
      for (final tab in IslTab.values) {
        DeskIsland.debugMode = tab.name;
        await desk(t);
        await rest(t);
        for (final e in find.byType(RichText).evaluate()) {
          final w = e.widget as RichText;
          final chip = e.findAncestorWidgetOfExactType<AnimatedContainer>()?.decoration;
          final on = chip is BoxDecoration && (chip.color?.computeLuminance() ?? 0) > .5;
          final c = w.text.style?.color;
          if (c == null || on) continue;
          expect(c.computeLuminance(), greaterThan(.05), reason: '${tab.name}: «${w.text.toPlainText()}»');
        }
        await t.pumpWidget(const SizedBox());
      }
      expect(C.light, isTrue);
      DeskIsland.debugMode = null;
      await bye(t);
    });

    testWidgets('en Focus, 50 cambia la duración; en marcha ya no', (t) async {
      s.setSettingQuiet('pomoWork', 25);
      Widget panel() => app(MaterialApp(
            theme: buildTheme(Brightness.dark, s.accent, s.style),
            home: Center(
              child: SizedBox.fromSize(
                size: IslPanel.size,
                child: Material(
                  color: Colors.black,
                  child: IslPanel(tab: IslTab.focus, add: FocusNode(), onTab: (_) {}, onTyping: (_) {}, onEscape: () {}, onOpen: ([_, _]) {}, onItem: (_) {}),
                ),
              ),
            ),
          ));
      await t.pumpWidget(panel());
      await t.tap(find.text('50'));
      await rest(t);
      expect(find.text('50:00'), findsOneWidget);
      f.start();
      f.elapsed = 600;
      await t.pump();
      await t.tap(find.text('15'), warnIfMissed: false);
      await t.pump();
      expect(f.workMin, 50);
      expect(f.running, isTrue);
      s.setSettingQuiet('pomoWork', 25);
      await bye(t);
    });

    testWidgets('en modo estricto no ofrece parar ni saltar; en descanso sí', (t) async {
      s.setSettingQuiet('pomoStrict', true);
      addTearDown(() {
      s.setSettingQuiet('pomoStrict', false);
    });
      await t.pumpWidget(app(MaterialApp(
        theme: buildTheme(Brightness.dark, s.accent, s.style),
        home: Center(
          child: SizedBox.fromSize(
            size: IslPanel.size,
            child: Material(child: IslPanel(tab: IslTab.focus, add: FocusNode(), onTab: (_) {}, onTyping: (_) {}, onEscape: () {}, onOpen: ([_, _]) {}, onItem: (_) {})),
          ),
        ),
      )));
      f.elapsed = 120;
      f.start();
      await t.pump();
      final skip = find.byTooltip(tr('Skip phase', 'Saltar fase'));
      expect(skip, findsNothing);
      f.phase = FocusPhase.shortBreak;
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      f.notifyListeners();
      await t.pump();
      expect(skip, findsOneWidget);
      await bye(t);
    });

    testWidgets('con movimiento reducido llega sin pasos intermedios', (t) async {
      s.setSettingQuiet('reduceMotion', true);
      await desk(t);
      await t.tapAt(Offset(IslandShape.window.width / 2, 18));
      await t.pump();
      await t.pump();
      expect(find.byType(IslPanel), findsOneWidget);
      expect(t.hasRunningAnimations, isFalse);
      s.setSettingQuiet('reduceMotion', false);
      await bye(t);
    });

    testWidgets('quieta no pide fotogramas', (t) async {
      await desk(t);
      await rest(t);
      expect(t.hasRunningAnimations, isFalse);
      await bye(t);
    });
  });

  group('en el móvil', () {
    Future<void> phone(WidgetTester t, {double scale = 1}) async {
      t.view.physicalSize = const Size(360, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(app(MaterialApp(
        theme: buildTheme(Brightness.dark, s.accent, s.style),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: const AlertLayer(child: Scaffold(body: SafeArea(child: Align(alignment: Alignment.topLeft, child: Text('Contenido'))))),
      )));
      r.stop();
      r.pending.clear();
      await t.pump();
    }

    testWidgets('se monta y se desmonta sin haber salido nunca', (t) async {
      await phone(t);
      await t.pumpWidget(const SizedBox());
      expect(t.takeException(), isNull);
      await bye(t);
    });

    testWidgets('el aviso sale arriba, con letra grande y nombre largo, y se marca hecho', (t) async {
      await phone(t, scale: 1.3);
      final x = task('Preparar la presentación oral de historia contemporánea con todas las diapositivas', DateTime.now());
      r.pending.add(Alert(key: 'a', title: x.title, body: 'Trabajo de clase', at: DateTime.now(), taskId: x.id));
      tell();
      await rest(t);
      expect(t.takeException(), isNull);
      final a = t.getRect(find.text('Hecho')), b = t.getRect(find.text('Abrir'));
      expect(a.center.dy, closeTo(b.center.dy, .5));
      await t.tap(find.text('Hecho'));
      await rest(t);
      expect(x.isDone, isTrue);
      expect(find.text('Hecho'), findsNothing);
      await bye(t);
    });

    testWidgets('si no se toca, se recoge y la app le hace sitio', (t) async {
      await phone(t);
      final before = t.getTopLeft(find.text('Contenido')).dy;
      final x = task('Llamar', DateTime.now());
      r.pending.add(Alert(key: 'a', title: x.title, body: '', at: DateTime.now(), taskId: x.id));
      tell();
      await rest(t);
      await t.pump(const Duration(seconds: 10));
      await rest(t);
      expect(r.pending, hasLength(1));
      expect(t.getTopLeft(find.text('Contenido')).dy, greaterThan(before + 34));
      await t.tapAt(const Offset(180, 18));
      await rest(t);
      expect(t.getTopLeft(find.text('Contenido')).dy, before);
      await t.tap(find.text('10 min'));
      await rest(t);
      expect(r.pending, isEmpty);
      await bye(t);
    });

    testWidgets('al acabar el Focus propone descansar', (t) async {
      await phone(t);
      Nav.instance.dest = Dest.today;
      f.doneCount++;
      f.phase = FocusPhase.shortBreak;
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      f.notifyListeners();
      await rest(t);
      expect(find.text('Descansar'), findsOneWidget);
      await t.tap(find.text('Ahora no'));
      await rest(t);
      expect(find.text('Descansar'), findsNothing);
      await bye(t);
    });
  });

  group('notificación en curso', () {
    test('lo tocado con la app cerrada se aplica al Focus guardado', () {
      final at = DateTime(2026, 12, 22, 12);
      const state = '1|60|2026-12-22T11:50:00.000||0|2|0|t1||fis|';
      final paused = LiveCards.merged(state, {'running': false, 'elapsed': 480, 'since': at.millisecondsSinceEpoch}).split('|');
      expect(paused.take(3), ['0', '480', '']);
      expect(paused.skip(3), state.split('|').skip(3));
      final going = LiveCards.merged(state, {'running': true, 'elapsed': 480, 'since': at.millisecondsSinceEpoch}).split('|');
      expect(DateTime.parse(going[2]), at);
      expect(LiveCards.merged('roto', {'running': true}), 'roto');
    });

    test('las clases de la semana salen en orden y con su hora', () {
      final noon = DateTime(2026, 12, 22, 12);
      subject(noon, 60, 120);
      final x = LiveCards.classCards(noon);
      final items = x['items'] as List;
      expect(items, hasLength(1));
      expect(DateTime.fromMillisecondsSinceEpoch((items.single as Map)['start'] as int), DateTime(2026, 12, 22, 13));
      expect(jsonDecode(jsonEncode(x)), isA<Map>());
    });

    test('el Focus viaja con su duración y su asignatura', () {
      subject(DateTime.now(), 0, 10);
      f.subjectId = 'fis';
      f.elapsed = 90;
      final x = LiveCards.focusCard(f, DateTime.now());
      expect(x['title'], 'Física');
      expect(x['total'], f.total);
      expect(x['elapsed'], 90);
      expect(x['color'], isA<int>());
      expect((x['color'] as int).abs(), lessThan(1 << 31));
      f.reset();
    });
  });

  test('la isla sigue siendo negra si se cambia de modo', () {
    C.light = true;
    final a = DeskIslandApp.themeFor(s.accent, s.style, 'Inter');
    expect(a.brightness, ui.Brightness.dark);
    expect(C.light, isTrue);
  });
}
