import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/postits/postit_paper.dart';
import 'package:tiqo/ui/postits/postits.dart';

void main() {
  late AppState s;
  final v = Vault.instance;
  Task add(String title) => s.addTask(Task(id: newId(), title: title, createdAt: DateTime.now(), updatedAt: DateTime.now()));

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_postit')).path);
    await v.load();
    seedDemoStudy(v);
  });

  setUp(() {
    for (final p in [...s.postIts.values]) {
      s.deletePostIt(p);
    }
  });

  group('datos', () {
    test('se guarda en su caja y vuelve igual', () {
      final p = s.addPostIt('Traer la bata', tone: 3, on: 's:x');
      final back = PostIt.fromJson(jsonDecode(Hive.box<String>('postits').get(p.id)!) as Map);
      expect((back.text, back.tone, back.on), ('Traer la bata', 3, 's:x'));
      expect(back.at, p.at);
    });

    test('un dato raro o a medias no rompe la carga', () {
      final p = PostIt.fromJson({'id': 'a', 'tone': 99, 'on': 7});
      expect((p.text, p.tone, p.on), ('', PostIt.tones - 1, null));
    });

    test('va en la copia, y una copia antigua sin post-its entra igual', () {
      final p = s.addPostIt('En la copia', tone: 2);
      final all = jsonDecode(s.exportJson()) as Map<String, dynamic>;
      expect([for (final x in all['postits'] as List) (x as Map)['text']], ['En la copia']);
      s.deletePostIt(p);
      s.importJson(jsonEncode(all));
      expect(s.postIts[p.id]?.tone, 2);
      s.importJson(jsonEncode({...all}..remove('postits')));
      expect(s.tasks, isNotNull);
    });

    test('al borrar la tarea vuelve a la bandeja, y al deshacer se pega otra vez', () {
      final t = add('Informe');
      final p = s.addPostIt('Gráfica en la página 3', on: 't:${t.id}');
      expect(s.loosePostIts, isEmpty);
      s.trash([t]);
      expect(s.loosePostIts.single.id, p.id);
      s.undo();
      expect(s.loosePostIts, isEmpty);
      expect(s.postItsOn('t:${t.id}').single.id, p.id);
    });

    test('lo mismo con una asignatura y sus exámenes', () {
      final x = v.subjects.values.firstWhere((x) => x.exams.isNotEmpty);
      s
        ..addPostIt('Tutoría', on: 's:${x.id}')
        ..addPostIt('Calculadora', on: 'e:${x.exams.first.id}');
      expect(s.loosePostIts, isEmpty);
      v.subjects.remove(x.id);
      expect(s.loosePostIts.length, 2);
      v.subjects[x.id] = x;
      expect(s.loosePostIts, isEmpty);
    });

    test('borrar, despegar y cambiar se deshacen', () {
      final t = add('Otra');
      final p = s.addPostIt('Uno', on: 't:${t.id}');
      s.deletePostIt(p);
      expect(s.postIts[p.id], isNull);
      s.undo();
      expect(s.postIts[p.id]?.on, 't:${t.id}');
      s.stickPostIt(s.postIts[p.id]!, null);
      expect(s.loosePostIts.single.id, p.id);
      s.undo();
      expect(s.postItsOn('t:${t.id}').single.id, p.id);
      s.editPostIt(s.postIts[p.id]!, text: 'Dos', tone: 4);
      s.undo();
      expect(s.postIts[p.id]?.text, 'Uno');
    });

    test('la tinta se lee en los cinco papeles, en claro y en oscuro', () {
      double l(Color c) {
        double f(double x) => x <= .03928 ? x / 12.92 : pow((x + .055) / 1.055, 2.4) as double;
        return .2126 * f(c.r) + .7152 * f(c.g) + .0722 * f(c.b);
      }

      for (final b in Brightness.values) {
        buildTheme(b, s.accent, s.style);
        for (var i = 0; i < PostIt.tones; i++) {
          expect((l(postTone(i)) + .05) / (l(postInk) + .05), greaterThan(5.5), reason: '$b $i');
        }
      }
    });
  });

  group('en pantalla', () {
    Future<void> show(WidgetTester t, Widget child, {Size size = const Size(1000, 800)}) async {
      t.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      addTearDown(() => PostItTray.open.value = false);
      await t.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: v), ChangeNotifierProvider.value(value: Nav.instance)],
        child: MaterialApp(navigatorKey: Nav.instance.navigatorKey, theme: buildTheme(Brightness.dark, s.accent, s.style), home: Scaffold(body: PostItLayer(child: child))),
      ));
      await t.pump(const Duration(seconds: 1));
    }

    Future<void> rest(WidgetTester t) async {
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(seconds: 8));
      await t.pump(const Duration(seconds: 1));
    }

    Widget place(String id) => Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 300, child: Column(mainAxisSize: MainAxisSize.min, children: [PostItTarget(place: id, mark: true, child: const SizedBox(width: 300, height: 90, child: Text('Destino'))), PostItStrip(place: id)])),
        );

    testWidgets('se arrastra de la bandeja a un sitio y de vuelta', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final task = add('Destino');
      final on = 't:${task.id}';
      final p = s.addPostIt('Pégame');
      await show(t, place(on));
      PostItTray.open.value = true;
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      Future<void> drag(Offset to) async {
        final g = await t.startGesture(t.getCenter(find.byType(PostItCard)), kind: PointerDeviceKind.mouse);
        await g.moveBy(const Offset(-20, -20));
        await t.pump(const Duration(milliseconds: 50));
        await g.moveTo(to);
        await t.pump(const Duration(milliseconds: 200));
        await g.up();
        await g.removePointer();
        await rest(t);
      }

      await drag(t.getCenter(find.text('Destino').first));
      expect(s.postIts[p.id]?.on, on);
      expect(find.byType(PostItCard), findsOneWidget);
      expect(PostItFx.held.value, isNull);
      await drag(const Offset(860, 740));
      expect(s.postIts[p.id]?.on, isNull);
      expect(t.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('la bandeja deja libre la ficha de la tarea y se aparta con la mano', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final task = add('Con ficha');
      s.addPostIt('Suelto');
      addTearDown(() => Nav.instance.openTask = null);
      addTearDown(() => PostItTray.moved.value = Offset.zero);
      await show(t, const SizedBox(), size: const Size(1440, 900));
      PostItTray.open.value = true;
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      final title = find.text('Post-its');
      final home = t.getTopLeft(title);
      Nav.instance.open(task.id);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(t.getTopRight(find.byTooltip('Cerrar')).dx, lessThan(1440 - 360));
      Nav.instance.open(null);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(t.getTopLeft(title), home);
      await t.drag(title, const Offset(-300, -100), kind: PointerDeviceKind.mouse);
      await t.pump();
      expect(t.getTopLeft(title).dx, closeTo(home.dx - 300, 25));
      await t.drag(title, const Offset(-3000, -3000), kind: PointerDeviceKind.mouse);
      await t.pump();
      expect(t.getTopLeft(title).dx, greaterThan(0));
      expect(t.getTopLeft(title).dy, greaterThan(0));
      await rest(t);
      expect(t.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('escribir uno lo guarda; vacío no deja nada', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await show(t, const SizedBox());
      for (final (text, n) in [('', 0), ('Pilas nuevas', 1)]) {
        newPostIt(Nav.instance.navigatorKey.currentContext!);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        if (text.isNotEmpty) await t.enterText(find.byType(TextField), text);
        Nav.instance.navigatorKey.currentState!.pop();
        await rest(t);
        expect(s.postIts.length, n);
      }
      expect(s.loosePostIts.single.text, 'Pilas nuevas');
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('en el móvil, mantener pulsado deja pegarlo sin arrastrar', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final x = v.subjects.values.first;
      final p = s.addPostIt('Desde el móvil');
      await show(t, const SizedBox(), size: const Size(390, 844));
      PostItTray.show(Nav.instance.navigatorKey.currentContext!);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.longPress(find.byType(PostItCard));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Pegar en…').last);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text(x.name).first);
      await rest(t);
      expect(s.postIts[p.id]?.on, 's:${x.id}');
      expect(t.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
