import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:desktop_drop/desktop_drop.dart';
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
import 'package:tiqo/ui/ai/project_know.dart';
import 'package:tiqo/ui/ai/project_page.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';

void main() {
  late AppState s;
  final v = Vault.instance;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AsciiMotion.enabled = false;
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_projc')).path);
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

  testWidgets('el panel sale junto al chat, se cierra, se acuerda y deja sitio para leer', (t) async {
    final p = one();
    v.newChat(project: p.id);
    v.chat.add(ChatMsg('user', 'otra pregunta'));
    v.saveChat();
    await show(t, size: const Size(1500, 900));
    expect(find.byType(ProjectSide), findsOneWidget);
    expect(find.text('Otros chats'), findsOneWidget);
    expect(t.getSize(find.byType(ChatComposer)).width, 720);
    final other = projectChats(v, p).firstWhere((x) => x != v.thread);
    await tap(t, find.descendant(of: find.byType(ProjectSide), matching: find.text(other.title)));
    expect(v.thread, other);

    await tap(t, find.byTooltip('Ocultar lo que sabe el proyecto'));
    expect(find.byType(ProjectSide), findsNothing);
    await show(t, size: const Size(1500, 900));
    expect(find.byType(ProjectSide), findsNothing, reason: 'se acuerda');
    await tap(t, find.byTooltip('Lo que sabe el proyecto'));
    expect(find.byType(ProjectSide), findsOneWidget);

    await show(t, size: const Size(1160, 900));
    expect(find.byType(ProjectSide), findsOneWidget);
    expect(t.getSize(find.byType(ChatComposer)).width, greaterThan(500));
    await bye(t);
  });

  testWidgets('donde no cabe se abre en una hoja', (t) async {
    one();
    for (final (z, compact) in const [(Size(900, 700), false), (Size(412, 915), false), (Size(360, 700), true)]) {
      await show(t, size: z, compact: compact);
      expect(find.byType(ProjectSide), findsNothing);
      final b = t.getRect(find.byTooltip('Lo que sabe el proyecto')), c = t.getRect(find.byType(ChatComposer));
      expect(b.center.dx + 8, moreOrLessEquals(c.right - (compact ? 8 : 0), epsilon: 1.5), reason: 'el botón acaba donde el cuadro, $z');
      await tap(t, find.byTooltip('Lo que sabe el proyecto'));
      expect(find.byType(ProjectBrief), findsOneWidget, reason: '$z');
      expect(t.takeException(), isNull, reason: '$z');
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pump(const Duration(seconds: 1));
    }
    await bye(t);
  });

  testWidgets('soltar encima del panel es para el proyecto', (t) async {
    final p = one();
    await show(t, size: const Size(1500, 900));
    void over(Offset at) => t.widget<DropTarget>(find.byType(DropTarget).first).onDragUpdated!(DropEventDetails(localPosition: at, globalPosition: at));
    double seen(String s) => t.widget<Opacity>(find.ancestor(of: find.text(s), matching: find.byType(Opacity)).first).opacity;
    over(t.getCenter(find.byType(ProjectSide)));
    await t.pump();
    expect(seen('Suéltalo en ${p.name}'), 1);
    expect(seen('Suéltalo y pregunta'), lessThan(1));
    over(t.getCenter(find.byType(ChatComposer)));
    await t.pump();
    expect(seen('Suéltalo y pregunta'), 1);
    await bye(t);
  });

  testWidgets('los archivos se buscan, se ordenan y se fijan', (t) async {
    final p = one();
    p.files
      ..clear()
      ..addAll([for (final (i, n) in ['Zeta.pdf', 'Beta.pdf', 'Alfa.pdf', 'Gama.pdf', 'Delta.pdf', 'Eta.pdf', 'Iota.pdf'].indexed) KnowFile(id: 'k$i', name: n, chars: 1000 * (i + 1))]);
    List<String> names(KnowSort by) => [for (final f in sortKnowledge(v, p.files, by)) f.name];
    expect(names(KnowSort.added).first, 'Iota.pdf');
    expect(names(KnowSort.size).first, 'Iota.pdf');
    expect(names(KnowSort.name).first, 'Alfa.pdf');
    p.files.first.pinned = true;
    expect(names(KnowSort.name).take(2), ['Zeta.pdf', 'Alfa.pdf']);
    expect(KnowFile.fromJson(p.files.first.toJson()).pinned, isTrue);
    expect(KnowFile.fromJson({'id': 'x', 'n': 'viejo'}).pinned, isFalse);

    await show(t, size: const Size(1500, 900));
    await tap(t, find.text('Últimos primero'));
    await tap(t, find.text('Nombre').last);
    expect(t.getTopLeft(find.text('Alfa.pdf')).dy, lessThan(t.getTopLeft(find.text('Beta.pdf')).dy));
    expect(t.getTopLeft(find.text('Zeta.pdf')).dy, lessThan(t.getTopLeft(find.text('Alfa.pdf')).dy));
    await t.enterText(find.descendant(of: find.byType(ProjectSide), matching: find.byType(TextField)), 'gam');
    await t.pump();
    expect(find.text('Gama.pdf'), findsOneWidget);
    expect(find.text('Beta.pdf'), findsNothing);
    await bye(t);
  });

  testWidgets('unas instrucciones largas se desvanecen y unas cortas no', (t) async {
    final p = one()..rules = 'Corta';
    Finder mask() => find.descendant(of: find.byType(FadedText), matching: find.byType(ShaderMask));
    await show(t, size: const Size(1500, 900));
    expect(find.byType(FadedText), findsOneWidget);
    expect(mask(), findsNothing);
    p.rules = 'Una regla bastante larga. ' * 40;
    await show(t, size: const Size(1500, 900));
    expect(mask(), findsOneWidget);
    await bye(t);
  });
}
