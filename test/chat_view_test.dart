import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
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
import 'package:tiqo/logic/tiqo_context.dart';
import 'package:tiqo/ui/ai/ai_parts.dart';
import 'package:tiqo/ui/ai/ai_view.dart';
import 'package:tiqo/ui/ai/chat_composer.dart';
import 'package:tiqo/ui/ai/mcp_panel.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/tiqo/tiqo_talk.dart';

void main() {
  late AppState s;
  final v = Vault.instance;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AsciiMotion.enabled = false;
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_chatv')).path);
    await v.load();
    seedDemoStudy(v);
  });

  Future<void> show(WidgetTester t, {Size size = const Size(1200, 900), double scale = 1, bool compact = false}) async {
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
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: AiView(key: UniqueKey(), compact: compact)),
        ),
      ),
    ));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> talk(WidgetTester t, List<ChatMsg> msgs) => t.runAsync(() async {
        v.newChat();
        v.chat.addAll(msgs);
        v.saveChat();
      });

  void ai(bool on) => s
    ..setSetting('aiProvider', 'anthropic')
    ..setSetting('aiKey:anthropic', on ? 'x' : '');

  Future<void> bye(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  testWidgets('la respuesta, la pregunta y el cuadro comparten los dos bordes', (t) async {
    ai(true);
    await talk(t, [ChatMsg('user', 'hola'), ChatMsg('assistant', 'buenas')]);
    await show(t);
    final box = t.getRect(find.byType(ChatComposer)), a = t.getRect(find.byType(ChatAnswer)), q = t.getRect(find.byType(ChatQuestion));
    expect(a.left, box.left);
    expect(a.right, box.right);
    expect(q.right, box.right);
    expect(box.width, 720);
    await bye(t);
  });

  testWidgets('los botones del cuadro miden lo mismo', (t) async {
    await talk(t, []);
    v.newChat();
    await show(t);
    final h = find.descendant(of: find.byType(ChatComposer), matching: find.byType(IconBtn));
    final tall = {for (final e in h.evaluate()) t.getSize(find.byWidget(e.widget)).height, t.getSize(find.descendant(of: find.byType(ChatComposer), matching: find.byIcon(Icons.arrow_upward_rounded)).first).height > 0 ? t.getSize(h.first).height : 0};
    expect(tall, hasLength(1));
    await bye(t);
  });

  testWidgets('corregir la última pregunta quita lo que venía detrás al enviar', (t) async {
    ai(false);
    await talk(t, [ChatMsg('user', 'una'), ChatMsg('assistant', 'r1'), ChatMsg('user', 'dso'), ChatMsg('assistant', 'r2')]);
    await show(t);
    await t.tap(find.byTooltip('Editar y volver a preguntar').last, warnIfMissed: false);
    await t.pump();
    expect(find.text('Corrigiendo tu pregunta'), findsOneWidget);
    expect(v.chat, hasLength(4), reason: 'hasta enviar no se pierde nada');
    await t.enterText(find.byType(TextField).last, '¿Qué tengo hoy?');
    await t.pump();
    await t.runAsync(() async {
      await t.tap(find.byIcon(Icons.arrow_upward_rounded).last);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await t.pump(const Duration(seconds: 1));
    expect(v.chat.map((m) => m.role), ['user', 'assistant', 'user', 'assistant']);
    expect(v.chat[2].text, '¿Qué tengo hoy?');
    await bye(t);
  });

  testWidgets('subir a leer no te arrastra y el botón vuelve abajo', (t) async {
    await talk(t, [for (var i = 0; i < 30; i++) ChatMsg(i.isEven ? 'user' : 'assistant', 'línea $i\n\n' * 4)]);
    await show(t);
    final sc = t.state<ScrollableState>(find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await t.pump(const Duration(milliseconds: 100));
    expect(sc.position.pixels, closeTo(sc.position.maxScrollExtent, 60));
    await t.drag(find.byType(ListView).last, const Offset(0, 900));
    await t.pump(const Duration(seconds: 1));
    final at = sc.position.pixels;
    v.saveChat();
    await t.pump(const Duration(seconds: 1));
    expect(sc.position.pixels, at);
    await t.tap(find.byTooltip('Ir a lo último'));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(sc.position.pixels, greaterThan(at));
    await bye(t);
  });

  testWidgets('una fórmula larga cabe en la celda de una tabla en el móvil', (t) async {
    ai(true);
    await talk(t, [ChatMsg('user', 'x'), ChatMsg('assistant', '| a | b | c |\n|---|---|---|\n| uno | \$f(x) = a_1 + a_2 + a_3 + a_4 + a_5 + a_6 + a_7\$ | tres |')]);
    await show(t, size: const Size(360, 740));
    expect(t.takeException(), isNull);
    expect(find.byType(FittedBox), findsWidgets);
    await bye(t);
  });

  testWidgets('los pasos se pliegan y se abren', (t) async {
    await talk(t, [ChatMsg('user', 'x'), ChatMsg('assistant', 'ya', steps: const [ChatStep('read', 'a', 'Mirar A'), ChatStep('read', 'b', 'Mirar B'), ChatStep('act', 'c', 'Creada C')])]);
    await show(t);
    expect(find.text('Creada C'), findsOneWidget);
    expect(find.text('Mirar A'), findsNothing);
    await t.tap(find.text('Ha mirado 2 cosas'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Mirar A'), findsOneWidget);
    await bye(t);
  });

  testWidgets('el panel enseña lo que tienes delante y se puede quitar', (t) async {
    final owner = Object();
    TiqoContext.show(owner, () => const TiqoView(kind: 'nota', title: 'Mi nota', text: 'x'));
    addTearDown(() => TiqoContext.hide(owner));
    await talk(t, []);
    v.newChat();
    await show(t, size: const Size(380, 800), compact: true);
    expect(find.text('Mi nota'), findsWidgets);
    await t.tap(find.byTooltip('No enseñárselo'));
    await t.pump();
    expect(find.descendant(of: find.byType(ChatComposer), matching: find.text('Mi nota')), findsNothing);
    await bye(t);
  });

  testWidgets('un enlace o una imagen de la respuesta no piden nada fuera', (t) async {
    await talk(t, [ChatMsg('user', 'x'), ChatMsg('assistant', 'Mira ![robo](https://malo.example/?d=secreto)')]);
    await show(t);
    expect(find.descendant(of: find.byType(ChatMarkdown), matching: find.byType(Image)), findsNothing);
    expect(t.takeException(), isNull);
    await bye(t);
  });

  testWidgets('pegar un texto larguísimo lo adjunta y uno corto lo escribe', (t) async {
    var clip = 'corto';
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async => c.method == 'Clipboard.getData' ? {'text': clip} : null);
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    v.newChat();
    await show(t);
    Future<void> paste() async {
      await t.tap(find.byType(TextField).last);
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyV);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pump(const Duration(milliseconds: 100));
    }

    await paste();
    expect(find.text('corto'), findsOneWidget);
    clip = 'largo ' * 2000;
    await paste();
    expect(find.byType(FileChip), findsOneWidget);
    expect(find.text('corto'), findsOneWidget);
    await t.tap(find.byTooltip('Quitar'));
    await t.enterText(find.byType(TextField).last, '');
    await bye(t);
  });

  testWidgets('lo que se suelta sobre Tiqo no entra también en el chat', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    ai(true);
    v.newChat();
    await show(t);
    DropTarget zone() => t.widget<DropTarget>(find.descendant(of: find.byType(AiView), matching: find.byType(DropTarget)));
    final at = DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero);
    Future<void> drop() async {
      await t.runAsync(() async {
        zone().onDragDone!(DropDoneDetails(files: [DropItemFile.fromData(utf8.encode('hola'), name: 'a.txt', path: 'a.txt')], localPosition: Offset.zero, globalPosition: Offset.zero));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await t.pump();
    }

    zone().onDragEntered!(at);
    await t.pump();
    expect(find.text('Suéltalo y pregunta'), findsOneWidget);
    TiqoTalk.catching = true;
    addTearDown(() => TiqoTalk.catching = false);
    zone().onDragUpdated!(at);
    await t.pump();
    expect(find.text('Suéltalo y pregunta'), findsNothing);
    await drop();
    expect(find.byType(FileChip), findsNothing);
    TiqoTalk.catching = false;
    await drop();
    expect(find.byType(FileChip), findsOneWidget);
    await t.tap(find.byTooltip('Quitar'));
    debugDefaultTargetPlatformOverride = null;
    await bye(t);
  });

  testWidgets('cabe a 360 px y con letra grande, con y sin IA', (t) async {
    for (final on in [true, false]) {
      ai(on);
      for (final full in [false, true]) {
        await talk(t, full ? [ChatMsg('user', 'Palabra' * 12, files: [ChatFile(name: 'nombre larguísimo ' * 5, text: 'x', size: 9)], view: ChatView(kind: 'n', title: 'Título muy largo ' * 6, text: '')), ChatMsg('assistant', 'Vale', steps: [ChatStep('act', 'x', 'Creada: ${'larga ' * 20}')], error: 'Error 500: ${'x ' * 60}')] : []);
        if (!full) v.newChat();
        for (final z in const [Size(360, 640), Size(412, 915), Size(700, 600), Size(1000, 640)]) {
          await show(t, size: z, scale: 1.3, compact: z.width == 360 && full);
          expect(t.takeException(), isNull, reason: '$z ia:$on lleno:$full');
        }
      }
    }
    await bye(t);
  });

  testWidgets('la pantalla de otras apps cabe y cambia el permiso', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view
      ..physicalSize = const Size(360, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(value: s, child: MaterialApp(theme: buildTheme(Brightness.dark, s.accent, s.style), home: const MediaQuery(data: MediaQueryData(size: Size(360, 900), textScaler: TextScaler.linear(1.3)), child: Scaffold(body: McpPanel(side: 16))))));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
    await t.tap(find.byType(Toggle).last);
    await t.pump(const Duration(seconds: 1));
    expect(s.setting('mcpWrite', true), isFalse);
    debugDefaultTargetPlatformOverride = null;
    await bye(t);
  });
}
