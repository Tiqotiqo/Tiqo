import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/search/command_palette.dart';

late AppState s;
bool _loaded = false;

Task _task(String title) => Task(id: title, title: title, createdAt: DateTime(2026), updatedAt: DateTime(2026));

Future<void> _open(WidgetTester t) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  await t.runAsync(() async {
    if (_loaded) return;
    _loaded = true;
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_palette')).path);
    final v = Vault.instance;
    await v.load();
    for (final n in v.notes.values.toList()) {
      v.deleteNote(n);
    }
    v.newSubject('Física');
    v.newNote(title: 'Repaso de física', silent: true);
    v.newNote(title: 'Tema 3', body: '# Células\n\nLa **mitosis** tiene cuatro fases', silent: true);
    s.addTask(_task('Examen de física'));
    s.addTask(_task('Comprar pan'));
    for (var i = 0; i < 9; i++) {
      s.addTask(_task('Ficha $i'));
    }
  });
  t.view.physicalSize = const Size(1300, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  Nav.instance.wide = true;
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: Nav.instance), ChangeNotifierProvider.value(value: Vault.instance)],
    child: MaterialApp(navigatorKey: Nav.instance.navigatorKey, home: const Scaffold()),
  ));
  showCommandPalette(Nav.instance.navigatorKey.currentContext!).ignore();
  await t.pumpAndSettle();
}

Future<void> _type(WidgetTester t, String q) async {
  await t.enterText(find.byType(TextField), q);
  await t.pumpAndSettle();
}

Future<void> _close(WidgetTester t) async {
  if (find.byType(TextField).evaluate().isNotEmpty) Navigator.of(t.element(find.byType(TextField))).pop();
  await t.pump(const Duration(seconds: 8));
  await t.pumpAndSettle();
  debugDefaultTargetPlatformOverride = null;
}

Finder _row(String text) => find.text(text, findRichText: true);

void main() {
  testWidgets('sin tildes y con erratas da con las cosas, y Tab se queda con un tipo', (t) async {
    await _open(t);
    await _type(t, 'fisica');
    expect(_row('Física'), findsOneWidget);
    expect(_row('Repaso de física'), findsOneWidget);
    expect(t.getTopLeft(_row('Física')).dy, lessThan(t.getTopLeft(_row('Tarea: fisica')).dy), reason: 'si existe, va delante de crear');

    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
    expect(_row('Tarea: fisica'), findsNothing);
    expect(_row('Repaso de física'), findsNothing);
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pumpAndSettle();
    expect(_row('Repaso de física'), findsOneWidget);

    await _type(t, 'exmen');
    expect(_row('Examen de física'), findsOneWidget);
    await _type(t, 'mitosis');
    expect(_row('Tema 3'), findsOneWidget);
    expect(find.textContaining('tiene cuatro fases'), findsOneWidget, reason: 'enseña dónde sale');
    await _close(t);
  });

  testWidgets('algo nuevo con fecha lo primero es crearlo, aunque se parezca a otra cosa', (t) async {
    await _open(t);
    await _type(t, 'examen mañana 17:00');
    final n = s.tasks.length;
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(s.tasks.length, n + 1);
    await _close(t);
  });

  testWidgets('ver todas, quedarse sin nada y volver a buscar en todo', (t) async {
    await _open(t);
    await _type(t, 'ficha');
    expect(_row('Ver las 9'), findsOneWidget);
    await t.tap(_row('Ver las 9'));
    await t.pumpAndSettle();
    for (var i = 0; i < 9; i++) {
      expect(_row('Ficha $i'), findsOneWidget);
    }
    await _type(t, 'zzqx');
    expect(find.text('Buscar en todo'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.text('Buscar en todo'));
    await t.pumpAndSettle();
    expect(_row('Tarea: zzqx'), findsOneWidget);
    await _close(t);
  });

  testWidgets('lo abierto sale en Reciente, y lo borrado deja de salir', (t) async {
    await _open(t);
    await _type(t, 'tema 3');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    final note = Vault.instance.notes.values.firstWhere((n) => n.title == 'Tema 3');
    expect(NoteNav.instance.open, note.id);
    await _open(t);
    expect(find.text('Reciente'), findsOneWidget);
    expect(_row('Tema 3'), findsOneWidget);
    Vault.instance.deleteNote(note);
    await _type(t, 'x');
    await _type(t, '');
    expect(find.text('Reciente'), findsNothing);
    await _close(t);
  });
}
