import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/ai/ai_view.dart';
import 'package:tiqo/ui/ai/project_folder.dart';
import 'package:tiqo/ui/ai/ai_parts.dart';
import 'package:tiqo/ui/ai/chat_composer.dart';
import 'package:tiqo/ui/ai/chat_wait.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';

void main() {
  late AppState s;
  final v = Vault.instance;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AsciiMotion.enabled = false;
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_ailist')).path);
    await v.load();
    seedDemoStudy(v);
    v.newNote(title: 'Apuntes', body: 'La célula', folder: 'Estudios/${v.subjects.values.first.name}');
    s
      ..setSetting('aiProvider', 'anthropic')
      ..setSetting('aiKey:anthropic', '');
  });

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.linux);

  Future<void> show(WidgetTester t, {Size size = const Size(1300, 900), double scale = 1, bool compact = false}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: v),
        ChangeNotifierProvider.value(value: Nav.instance),
        ChangeNotifierProvider.value(value: Wallpaper.instance),
      ],
      child: MaterialApp(
        theme: buildTheme(Brightness.dark, s.accent, s.style),
        home: MediaQuery(data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)), child: Scaffold(body: AiView(key: UniqueKey(), compact: compact))),
      ),
    ));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.runAsync(() async {
      await t.tap(f);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  Project mk(String name, {bool pin = false, bool old = false, int day = 1}) {
    final p = Project(id: v.newId(), name: name, pinned: pin, archived: old, created: DateTime(2026, 1, day), updated: DateTime(2026, 2, 28 - day));
    v.saveProject(p, touch: false);
    return p;
  }

  Future<void> bye(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  setUp(() {
    v.projects.clear();
    s
      ..setSettingQuiet('chatFolds', null)
      ..setSettingQuiet('projectSort', null);
  });

  testWidgets('un proyecto fijado sale en la lista, se pliega y se recuerda', (t) async {
    mk('Biología', pin: true);
    mk('Suelto');
    await show(t);
    expect(find.text('Fijados'), findsOneWidget);
    expect(find.text('Biología'), findsOneWidget);
    expect(find.text('Suelto'), findsNothing);
    await tap(t, find.text('Fijados'));
    expect(find.text('Biología'), findsNothing);
    await show(t);
    expect(find.text('Biología'), findsNothing, reason: 'se recuerda');
    await tap(t, find.text('Fijados'));
    await t.tapAt(t.getCenter(find.text('Biología')), buttons: 2);
    await t.pump(const Duration(seconds: 1));
    await tap(t, find.text('Dejar de fijar'));
    expect(find.text('Fijados'), findsNothing);
    await bye(t);
  });

  Future<TestGesture> hover(WidgetTester t, Finder f) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(f));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    return mouse;
  }

  void talk(String title, {Duration ago = Duration.zero}) {
    v.newChat();
    v.chat.addAll([ChatMsg('user', title), ChatMsg('assistant', 'vale')]);
    v.saveChat();
    v.thread.updated = DateTime.now().subtract(ago);
  }

  testWidgets('un solo «Recientes» que se pliega y se recuerda; se fija con un clic', (t) async {
    v.threads.clear();
    talk('Viejo', ago: const Duration(days: 60));
    talk('Nuevo');
    await show(t);
    expect(find.text('Recientes'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Antes'), findsOneWidget);
    expect(find.text('Fijados'), findsNothing);
    final mouse = await hover(t, find.text('Viejo'));
    await tap(t, find.byTooltip('Fijar'));
    expect(v.threads.values.singleWhere((x) => x.pinned).title, 'Viejo');
    expect(find.text('Fijados'), findsOneWidget);
    expect(find.text('Antes'), findsNothing, reason: 'los fijados no llevan fecha');
    await mouse.removePointer();
    await tap(t, find.text('Recientes'));
    expect(find.text('Hoy'), findsNothing);
    await show(t);
    expect(find.text('Hoy'), findsNothing, reason: 'se recuerda');
    expect(find.text('Viejo'), findsOneWidget);
    v.threads.clear();
    await bye(t);
  });

  testWidgets('con muchos chats solo se montan los que se ven', (t) async {
    v.threads.clear();
    for (var i = 0; i < 80; i++) {
      talk('Duda $i', ago: Duration(hours: i));
    }
    await show(t);
    final up = find.textContaining(RegExp(r'^Duda \d+$')).evaluate().length;
    expect(up, inInclusiveRange(10, 60));
    v.threads.clear();
    await bye(t);
  });

  testWidgets('la espera dice en qué anda y deja su sitio al texto', (t) async {
    expect(waitLine(const []), 'Déjame pensar…');
    expect(waitLine(const [], ask: ChatMsg('user', 'x', files: [ChatFile(name: 'a.pdf', text: 'x')])), 'Leyendo a.pdf…');
    expect(waitLine(const [ChatStep('read', 'list_calendar', ''), ChatStep('note', 'files', '')]), 'Mirando tu calendario…');
    expect(waitLine(const [ChatStep('read', 'search_project', '')], project: mk('Física')), 'Leyendo lo que hay en Física…');
    expect(waitLine(const [], slow: true), contains('Sigo en ello'));

    Future<void> put(Widget? text) => t.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.dark, s.accent, s.style),
          home: Align(alignment: Alignment.topLeft, child: Column(mainAxisSize: MainAxisSize.min, children: [WaitThenText(text: text), const Text('debajo')])),
        ));
    await put(null);
    await t.pump(const Duration(milliseconds: 500));
    final from = t.getTopLeft(find.text('debajo')).dy;
    expect(from, WaitPaint.height);
    await put(const Text('Hola'));
    await t.pump();
    expect(t.getTopLeft(find.text('Hola')).dy, 0);
    expect(t.getTopLeft(find.text('debajo')).dy, moreOrLessEquals(from, epsilon: 1), reason: 'sin salto');
    await t.pump(const Duration(milliseconds: 400));
    expect(t.getTopLeft(find.text('debajo')).dy, lessThan(from));
    expect(find.byType(WaitPaint), findsNothing);
    await bye(t);
  });

  testWidgets('a 900 px el botón del panel acaba donde la columna', (t) async {
    final p = mk('Física');
    v.newChat();
    v.chat.addAll([ChatMsg('user', 'hola'), ChatMsg('assistant', 'vale')]);
    v.saveChat();
    v.moveChat(v.thread, p.id);
    await show(t, size: const Size(900, 700));
    expect(t.getCenter(find.byIcon(Ic.panelRight)).dx + 8, moreOrLessEquals(t.getRect(find.byType(ChatComposer)).right, epsilon: 1));
    await bye(t);
  });

  testWidgets('pestañas, orden, búsqueda y fijar desde la carpeta', (t) async {
    mk('Bravo', day: 3);
    mk('Alfa', day: 1);
    mk('Charlie', day: 2);
    mk('Viejo', old: true);
    await show(t);
    await tap(t, find.text('Proyectos').first);
    List<String> names() => [for (final e in find.byType(ProjectFolder).evaluate()) (e.widget as ProjectFolder).p.name];
    expect(names(), ['Alfa', 'Charlie', 'Bravo']);
    await tap(t, find.byIcon(Ic.arrowDownUp).last);
    await tap(t, find.text('Nombre'));
    expect(names(), ['Alfa', 'Bravo', 'Charlie']);
    await tap(t, find.byIcon(Ic.arrowDownUp).last);
    await tap(t, find.text('Fecha de creación'));
    expect(names(), ['Bravo', 'Charlie', 'Alfa']);
    await tap(t, find.text('Archivados'));
    expect(names(), ['Viejo']);
    await tap(t, find.text('Tus proyectos'));
    await tap(t, find.byTooltip('Buscar proyectos'));
    await t.enterText(find.byType(TextField).last, 'vie');
    await t.pump(const Duration(seconds: 1));
    expect(names(), ['Viejo'], reason: 'busca también en el archivo');
    await tap(t, find.byTooltip('Cerrar la búsqueda'));
    expect(names(), hasLength(3));

    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(find.byType(ProjectFolder).last));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await tap(t, find.byTooltip('Fijar'));
    expect(v.projects.values.singleWhere((p) => p.pinned).name, 'Alfa');
    expect(names().first, 'Alfa');
    await mouse.removePointer();
    await bye(t);
  });

  testWidgets('una pregunta larga sale plegada, se copia entera y no mueve la lectura', (t) async {
    final long = List.generate(40, (i) => 'Línea $i de una pregunta larga').join('\n');
    v.newChat();
    v.chat.addAll([ChatMsg('user', 'corta'), ChatMsg('assistant', 'vale'), ChatMsg('user', long), ChatMsg('assistant', 'respuesta')]);
    v.saveChat();
    await show(t, size: const Size(1300, 700));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    final q = find.byType(ChatQuestion).last;
    expect(find.text('Mostrar más'), findsOneWidget);
    expect(t.getSize(q).height, lessThan(320));
    final top = t.getTopLeft(q).dy;
    await tap(t, find.text('Mostrar más'));
    expect(t.getTopLeft(find.byType(ChatQuestion).last).dy, top);
    expect(t.getSize(find.byType(ChatQuestion).last).height, greaterThan(700));

    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    final list = find.ancestor(of: find.byType(ChatQuestion).last, matching: find.byType(Scrollable)).first;
    final pos = t.state<ScrollableState>(list).position;
    final off = t.getRect(find.byType(ChatQuestion).last).bottom - t.getRect(list).bottom;
    await t.runAsync(() async => pos.jumpTo((pos.pixels + off).clamp(0, pos.maxScrollExtent)));
    await t.pump(const Duration(seconds: 1));
    final btn = t.getTopLeft(find.text('Mostrar menos')).dy;
    await tap(t, find.text('Mostrar menos'));
    final max = t.state<ScrollableState>(list).position;
    if (max.pixels > max.minScrollExtent && max.pixels < max.maxScrollExtent) expect(t.getTopLeft(find.text('Mostrar más')).dy, moreOrLessEquals(btn, epsilon: 2));
    expect(find.text('Mostrar más'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(ChatQuestion).last, matching: find.byTooltip('Copiar')), warnIfMissed: false);
    await t.pump(const Duration(seconds: 1));
    expect(copied, long);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
    await bye(t);
  });
}
