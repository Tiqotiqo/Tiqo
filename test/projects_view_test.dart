import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/projects.dart';
import 'package:tiqo/ui/ai/ai_view.dart';
import 'package:tiqo/ui/ai/chat_composer.dart';
import 'package:tiqo/ui/ai/project_folder.dart';
import 'package:tiqo/ui/ai/project_page.dart';
import 'package:tiqo/ui/ai/send_button.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/tiqo/tiqo_ground.dart';

void main() {
  late AppState s;
  final v = Vault.instance;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AsciiMotion.enabled = false;
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_projv')).path);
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

  Project one() {
    if (v.projects.isEmpty) {
      final p = projectFrom(v, v.subjects.values.first);
      v.saveProject(p);
      v.newChat(project: p.id);
      v.chat.add(ChatMsg('user', 'hola'));
      v.saveChat();
    }
    return v.projects.values.single;
  }

  Future<void> bye(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('del vacío a preguntar dentro de un proyecto, y lo escrito no se pierde', (t) async {
    final sub = v.subjects.values.firstWhere((x) => subjectNotes(v, x).isNotEmpty);
    await show(t);
    await tap(t, find.text('Proyectos').first);
    expect(find.text('Un sitio para cada tema'), findsOneWidget);
    await tap(t, find.text(sub.name).first);
    final p = v.projects.values.single;
    expect(p.files.length, subjectNotes(v, sub).length);
    expect(find.byType(ProjectPage), findsOneWidget);

    await t.enterText(find.descendant(of: find.byType(ChatComposer), matching: find.byType(TextField)), 'a medias');
    await t.pump(const Duration(seconds: 1));
    await tap(t, find.text('Chat nuevo').first);
    expect(find.text('a medias'), findsNothing);
    await tap(t, find.text('Proyectos').first);
    await tap(t, find.byType(ProjectFolder).first);
    expect(find.text('a medias'), findsOneWidget);

    await t.enterText(find.descendant(of: find.byType(ChatComposer), matching: find.byType(TextField)), '¿Qué tengo hoy?');
    await t.pump();
    await tap(t, find.byType(SendButton).last);
    expect(v.thread.project, p.id);
    expect(v.chat.first.text, '¿Qué tengo hoy?');
    expect(find.byType(ProjectPage), findsNothing);
    await tap(t, find.text('Chat nuevo').first);
    expect(v.thread.project, '', reason: 'un chat nuevo es suelto');
    await bye(t);
  });

  testWidgets('en la página, el cuadro y los chats comparten borde y lo de al lado llega al suyo', (t) async {
    one();
    await show(t, size: const Size(1500, 900));
    await tap(t, find.text('Proyectos').first);
    final p = one();
    final first = t.getRect(find.byType(ProjectFolder).first);
    await tap(t, find.byType(ProjectFolder).first);
    final box = t.getRect(find.byType(ChatComposer)), side = t.getRect(find.byType(ProjectSide));
    expect(t.getRect(find.text(projectChats(v, p).first.title).last).left, box.left);
    expect(side.top, box.top);
    expect(side.left - box.right, Sp.xl);
    expect(first.left, box.left, reason: 'la rejilla y la página empiezan en el mismo sitio');
    await bye(t);
  });

  testWidgets('«Nuevo chat aquí» deja el cuadro listo y el chat nace dentro', (t) async {
    final p = one(), had = projectChats(v, p).length;
    await show(t);
    await tap(t, find.text('Proyectos').first);
    await t.tapAt(t.getCenter(find.byType(ProjectFolder).first), buttons: 2);
    await t.pump(const Duration(seconds: 1));
    await tap(t, find.text('Nuevo chat aquí'));
    final field = find.descendant(of: find.byType(ChatComposer), matching: find.byType(TextField));
    expect(find.byType(InsideFolder), findsOneWidget);
    expect(t.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    await t.enterText(field, '¿Qué tengo hoy?');
    await t.pump();
    await tap(t, find.byType(SendButton).last);
    expect(v.thread.project, p.id);
    expect(projectChats(v, p), hasLength(had + 1));
    await bye(t);
  });

  testWidgets('un chat se arrastra de la lista a una carpeta y se deshace', (t) async {
    final p = one();
    v.newChat();
    v.chat.add(ChatMsg('user', 'chat suelto'));
    v.saveChat();
    final loose = v.thread;
    await show(t);
    final hand = await t.startGesture(t.getCenter(find.text('chat suelto').first), kind: PointerDeviceKind.mouse);
    await hand.moveBy(const Offset(12, -12));
    await t.pump(const Duration(milliseconds: 50));
    await hand.moveTo(t.getCenter(find.text('Proyectos').first));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byType(ProjectFolder), findsNothing);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(ProjectFolder), findsOneWidget, reason: 'esperar encima enseña las carpetas');
    await hand.moveTo(t.getCenter(find.byType(ProjectFolder)));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Suelta el chat aquí'), findsOneWidget);
    await t.runAsync(() async => hand.up());
    await t.pump();
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(loose.project, p.id);
    await tap(t, find.text('Deshacer').last);
    expect(loose.project, '');
    await bye(t);
  });

  testWidgets('borrar y archivar desde el menú, con deshacer', (t) async {
    final p = one();
    await show(t);
    await tap(t, find.text('Proyectos').first);
    Future<void> menu(String what) async {
      await t.tapAt(t.getCenter(find.byType(ProjectFolder).first), buttons: 2);
      await t.pump(const Duration(seconds: 1));
      await tap(t, find.text(what));
    }

    await menu('Archivar');
    expect(p.archived, isTrue);
    expect(find.byType(ProjectFolder), findsNothing);
    await tap(t, find.text('Archivados'));
    await menu('Sacar del archivo');
    expect(p.archived, isFalse);
    await menu('Borrar');
    expect(v.projects, isEmpty);
    await tap(t, find.text('Deshacer').last);
    expect(v.projects.values.single, p);
    await bye(t);
  });

  testWidgets('cabe en todos los anchos, con letra grande y nombres largos', (t) async {
    final p = one()
      ..name = 'Un nombre de proyecto larguísimo que no cabe en ningún sitio'
      ..about = 'Una descripción también muy larga ' * 3
      ..rules = 'Regla larga ' * 40
      ..memory = List.generate(9, (i) => '- Recuerdo número $i con bastante texto para que doble la línea').join('\n');
    p.files.add(KnowFile(id: 'no-esta', name: 'archivo ${'largo ' * 12}.pdf', chars: 900000));
    await t.runAsync(() async => v.saveProject(p));
    for (final light in [false, true]) {
      C.light = light;
      for (final (z, compact) in const [(Size(360, 640), false), (Size(412, 915), false), (Size(360, 700), true), (Size(700, 700), false), (Size(900, 700), false), (Size(1900, 900), false)]) {
        await show(t, size: z, scale: 1.3, compact: compact);
        if (find.text('Proyectos').evaluate().isEmpty) await tap(t, find.byTooltip('Chats y proyectos'));
        await tap(t, find.text('Proyectos').first);
        expect(t.takeException(), isNull, reason: 'rejilla $z');
        await tap(t, find.byType(ProjectFolder).first);
        expect(find.byType(ProjectPage), findsOneWidget);
        final bad = t.takeException();
        if (bad is FlutterError) debugPrint(bad.toStringDeep());
        expect(bad, isNull, reason: 'dentro $z $compact');
      }
    }
    C.light = false;
    await bye(t);
  });

  testWidgets('Tiqo busca el suelo que no tiene letras', (t) async {
    debugDefaultTargetPlatformOverride = null;
    t.view
      ..physicalSize = const Size(1000, 600)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Widget word(double x, double w) => Positioned(left: x, bottom: 10, width: w, height: 30, child: Text('una fila escrita ' * 9, maxLines: 1));
    Future<List<(double, double)>> scan(List<Widget> kids) async {
      await t.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: Stack(children: kids)));
      return TiqoGround.free(WidgetsBinding.instance.rootElement!.findRenderObject()!, const Rect.fromLTRB(70, 540, 990, 600), 64);
    }

    final some = await scan([word(80, 300), word(700, 290)]);
    expect(some, hasLength(1));
    expect(some.single.$1, greaterThan(360));
    expect(some.single.$2 + 64, lessThan(720));
    expect(await scan([word(0, 1000)]), isEmpty);
    expect(await scan([Offstage(child: SizedBox(width: 1000, height: 600, child: Stack(children: [word(0, 1000)])))]), hasLength(1));
    expect(await scan([const Positioned(left: 0, top: 0, width: 1000, height: 100, child: Text('arriba'))]), [(70.0, 926.0)]);
  });
}
