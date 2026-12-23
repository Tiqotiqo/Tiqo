import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/projects.dart';
import 'package:tiqo/ui/ai/project_edit.dart';
import 'package:tiqo/ui/kit.dart';

void main() {
  final v = Vault.instance;
  late Project p;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_projs')).path);
    await v.load();
    seedDemoStudy(v);
  });
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    v.projects.clear();
    p = Project(id: v.newId(), name: 'Biología', memory: '- Uno\n- Dos', rules: 'Breve');
    v.saveProject(p);
  });

  Future<List<bool>> open(WidgetTester t, {Size size = const Size(1200, 800), ProjectPart part = ProjectPart.general}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final out = <bool>[];
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: AppState.instance), ChangeNotifierProvider.value(value: v)],
      child: MaterialApp(
        theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style),
        home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => unawaited(projectSettings(c, p, part: part).then(out.add)), child: const Text('abrir')))),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    return out;
  }

  Finder field(String text) => find.byWidgetPredicate((w) => w is TextField && w.controller?.text == text);

  Future<void> bye(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> later(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('el nombre se guarda solo, y vacío se queda el de antes', (t) async {
    await open(t);
    await t.enterText(field('Biología'), 'Bio 2');
    final was = p.updated;
    await later(t);
    expect(p.name, 'Bio 2');
    expect(p.updated.isAfter(was), isTrue, reason: 'ha llegado al disco');
    await t.enterText(field('Bio 2'), '  ');
    await later(t);
    expect(p.name, 'Bio 2');
    await bye(t);
  });

  testWidgets('la asignatura se enlaza y se suelta', (t) async {
    final s = v.subjects.values.first;
    await open(t);
    await t.tap(find.widgetWithText(Btn, 'Elegir'));
    await later(t);
    await t.tap(find.text(s.name).last);
    await later(t);
    expect(p.subjectId, s.id);
    await t.tap(find.widgetWithText(Btn, s.name));
    await later(t);
    await t.tap(find.text('Ninguna').last);
    await later(t);
    expect(p.subjectId, '');
    await bye(t);
  });

  testWidgets('las instrucciones cuentan letras y no pasan del tope', (t) async {
    await open(t, part: ProjectPart.rules);
    await t.enterText(field('Breve'), 'a' * (maxRules + 5));
    await later(t);
    expect(p.rules.length, maxRules);
    expect(find.textContaining('Lo que sobra se queda fuera'), findsOneWidget);
    await bye(t);
  });

  testWidgets('la memoria se cambia por líneas, se apaga y recoge lo que llega de fuera', (t) async {
    await open(t, part: ProjectPart.memory);
    await t.enterText(field('Uno'), 'Uno y medio');
    await t.tap(find.byIcon(Ic.x).last);
    await later(t);
    expect(p.memories, ['Uno y medio']);
    await t.enterText(field('').last, 'Tres');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await later(t);
    expect(p.memories, ['Uno y medio', 'Tres']);
    await t.tap(find.byType(Toggle));
    await later(t);
    expect(p.remembers, isFalse);
    v.saveProject(p..memory = '${p.memory}\n- De Tiqo');
    await later(t);
    expect(field('De Tiqo'), findsOneWidget);
    await bye(t);
  });

  testWidgets('borrar y archivar cierran la ventana y se deshacen', (t) async {
    final out = await open(t);
    await t.enterText(field('Biología'), 'Otro');
    await t.tap(find.text('Borrar'));
    await later(t);
    expect(out, [true]);
    expect(v.projects, isEmpty);
    await later(t);
    await t.tap(find.text('Deshacer').last);
    await later(t);
    expect(v.projects.values.single.name, 'Otro');
    await t.tap(find.text('abrir'));
    await later(t);
    await t.tap(find.text('Archivar'));
    await later(t);
    expect(p.archived, isTrue);
    await bye(t);
  });

  testWidgets('cabe en ventanas pequeñas y en el móvil', (t) async {
    p.name = 'Un nombre larguísimo que no cabe en ningún sitio de verdad';
    for (final part in ProjectPart.values) {
      for (final z in const [Size(360, 640), Size(720, 480), Size(1200, 800)]) {
        debugDefaultTargetPlatformOverride = z.width < 600 ? TargetPlatform.android : TargetPlatform.linux;
        await open(t, size: z, part: part);
        expect(t.takeException(), isNull, reason: '$part $z');
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 2));
      }
    }
    await bye(t);
  });
}
