import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/mobile/m_quick.dart';

late AppState s;
late Set<String> welcome;

Future<void> open(WidgetTester t, {Size size = const Size(390, 844), double kb = 300, double text = 1, Sel sel = const Sel.smart(SmartList.inbox)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.viewInsets = FakeViewPadding(bottom: kb);
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.dark, s.accent, s.style),
    home: Builder(builder: (c) => Scaffold(resizeToAvoidBottomInset: false, body: Center(child: TextButton(onPressed: () => showMQuickAdd(c, sel), child: const Text('abrir'))))),
  ));
  await t.tap(find.text('abrir'), warnIfMissed: false);
  await rest(t);
}

Future<void> rest(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 8));
}

final field = find.byType(EditableText, skipOffstage: false);
String written(WidgetTester t) => t.widget<EditableText>(field).controller.text;
Set<String> titles() => {for (final x in s.tasks.values) if (x.deletedAt == null && !welcome.contains(x.id)) x.title};
Task by(String title) => s.tasks.values.firstWhere((x) => x.deletedAt == null && x.title == title);

const four = '- Regar las plantas\n- Montar la maqueta\n    - Cortar cartón\n    - Pegar piezas\n';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es');
    Intl.defaultLocale = 'es';
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_pegar')).path);
    welcome = {...s.tasks.keys};
  });
  tearDown(() {
    while (s.canUndo) {
      s.undo();
    }
  });

  testWidgets('pegar varias líneas enseña la lista y no escribe nada', (t) async {
    await open(t);
    await t.enterText(field, four);
    await rest(t);
    expect(find.text('Añadir 4'), findsOneWidget);
    expect(find.text('Cortar cartón'), findsOneWidget);
    expect(written(t), isEmpty);
    expect(titles(), isEmpty);
    expect(t.widget<EditableText>(field).focusNode.hasFocus, isTrue, reason: 'el teclado sigue abierto');
    await close(t);
  });

  testWidgets('pegar con el menú del sistema también pasa por la lista', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async => c.method == 'Clipboard.getData' ? {'text': four} : null);
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(t);
    await t.state<EditableTextState>(field).pasteText(SelectionChangedCause.toolbar);
    await rest(t);
    expect(find.text('Añadir 4'), findsOneWidget);
    await close(t);
  });

  testWidgets('crea todas, cuelga las sangradas y un solo deshacer se las lleva', (t) async {
    await open(t);
    await t.enterText(field, four);
    await rest(t);
    await t.tap(find.text('Añadir 4'));
    await rest(t);
    expect(titles(), {'Regar las plantas', 'Montar la maqueta', 'Cortar cartón', 'Pegar piezas'});
    expect(by('Cortar cartón').parentId, by('Montar la maqueta').id);
    expect(by('Pegar piezas').parentId, by('Montar la maqueta').id);
    expect(by('Regar las plantas').parentId, isNull);
    expect(find.text('4 añadidas'), findsOneWidget);
    s.undo();
    expect(titles(), isEmpty);
    await close(t);
  });

  testWidgets('el botón del teclado también las añade', (t) async {
    await open(t);
    await t.enterText(field, four);
    await rest(t);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await rest(t);
    expect(titles().length, 4);
    await close(t);
  });

  testWidgets('la fecha de la hoja vale para las que no dicen la suya', (t) async {
    final today = dateOnly(DateTime.now());
    await open(t, sel: const Sel.smart(SmartList.today));
    await t.enterText(field, 'Barrer\nFregar mañana');
    await rest(t);
    await t.tap(find.text('Añadir 2'));
    await rest(t);
    expect(by('Barrer').due, today);
    expect(dateOnly(by('Fregar').due!), addDays(today, 1));
    await close(t);
  });

  testWidgets('Solo una las junta con lo que ya había escrito', (t) async {
    await open(t);
    await t.enterText(field, 'Comprar ');
    await rest(t);
    await t.enterText(field, 'Comprar pan\nleche');
    await rest(t);
    expect(find.text('Añadir 2'), findsOneWidget);
    await t.tap(find.text('Solo una'));
    await rest(t);
    expect(written(t), 'Comprar pan leche');
    expect(titles(), isEmpty);
    await close(t);
  });

  testWidgets('cancelar deja la hoja como estaba', (t) async {
    await open(t);
    await t.enterText(field, 'Comprar ');
    await t.enterText(field, 'Comprar pan\nleche');
    await rest(t);
    await t.tap(find.byTooltip('Cancelar'));
    await rest(t);
    expect(find.text('Solo una'), findsNothing);
    expect(written(t), 'Comprar ');
    await close(t);
  });

  testWidgets('una sola línea se pega como siempre, sin viñeta ni salto', (t) async {
    await open(t);
    await t.enterText(field, '- Regar las plantas\n- [x] Ya hecha');
    await rest(t);
    expect(find.text('Solo una'), findsNothing);
    expect(written(t), 'Regar las plantas');
    await t.enterText(field, 'Escribir a mano');
    expect(written(t), 'Escribir a mano');
    await close(t);
  });

  for (final (size, kb, text) in const [(Size(390, 844), 336.0, 1.0), (Size(360, 640), 300.0, 1.3), (Size(844, 390), 190.0, 1.0)]) {
    testWidgets('con 30 líneas cabe encima del teclado a ${size.width.toInt()}x${size.height.toInt()}', (t) async {
      await open(t, size: size, kb: kb, text: text);
      await t.enterText(field, [for (var i = 1; i <= 30; i++) 'Ejercicio $i'].join('\n'));
      await rest(t);
      final add = t.getRect(find.text('Añadir 30'));
      expect(add.bottom, lessThan(size.height - kb));
      expect(t.getRect(find.text('Solo una')).top, greaterThanOrEqualTo(0));
      expect(find.text('Ejercicio 1').hitTestable(), findsOneWidget);
      await t.dragUntilVisible(find.text('Ejercicio 30'), find.byType(ListView).first, const Offset(0, -60));
      expect(t.takeException(), isNull);
      await close(t);
    });
  }
}
