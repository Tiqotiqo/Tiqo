import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/tiqo_context.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ai/tiqo_views.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/board/board_view.dart';
import 'package:tiqo/ui/common.dart';
import 'package:tiqo/ui/database/db_view.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/note_face.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/search/command_palette.dart';
import 'package:tiqo/ui/tasks/task_detail.dart';

AppState? _state;

Future<void> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return;
  await initializeDateFormatting();
  final dir = await Directory.systemTemp.createTemp('tiqo_flows');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(_state!);
  seedDemoNotes(Vault.instance);
  seedDemoDbs(Vault.instance);
  seedDemoBoard(Vault.instance);
}

Future<void> _pump(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 80));
  }
}

Future<void> _boot(WidgetTester t, Dest d) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  await t.runAsync(_load);
  t.view.physicalSize = const Size(1300, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  Nav.instance
    ..dest = Dest.home
    ..openTask = null;
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: _state!),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ],
    child: const TiqoApp(),
  ));
  await _pump(t);
  Nav.instance.go(d);
  await _pump(t);
}

Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
  debugDefaultTargetPlatformOverride = null;
}

final _body = find.byWidgetPredicate((w) => w is TextField && w.expands);

void main() {
  final v = Vault.instance;

  testWidgets('una lista que encoge mientras está abajo no rompe el desvanecido', (t) async {
    final n = ValueNotifier(60);
    await t.pumpWidget(MaterialApp(
      home: ValueListenableBuilder(
        valueListenable: n,
        builder: (_, k, _) => EdgeFade(child: ListView(children: [for (var i = 0; i < k; i++) SizedBox(height: 40, child: Text('$i'))])),
      ),
    ));
    await t.drag(find.byType(ListView), const Offset(0, -3000));
    await t.pumpAndSettle();
    for (final k in [30, 4, 50, 1, 60]) {
      n.value = k;
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
    }
    expect(t.takeException(), isNull);
    n.dispose();
  });

  testWidgets('una nota cerrada nada más escribir no pierde nada', (t) async {
    await _boot(t, Dest.notes);
    final n = v.newNote(title: 'Prisa');
    NoteNav.instance
      ..mode = 'edit'
      ..openNote(n.id);
    await _pump(t);
    await t.enterText(_body, 'Lo último que escribí');
    NoteNav.instance.close();
    await _pump(t);
    expect(v.notes[n.id]!.body, 'Lo último que escribí');
    final a = v.newNote(title: 'Condenada');
    NoteNav.instance.openNote(a.id);
    await _pump(t);
    await t.enterText(_body, 'algo');
    v.deleteNote(a);
    await _pump(t);
    expect(v.notes.containsKey(a.id), isFalse, reason: 'guardar al cerrar no la resucita');
    await _end(t);
  });

  testWidgets('mirar un tablero no lo cambia; tocarlo sí', (t) async {
    await _boot(t, Dest.home);
    final b = v.boards.values.first;
    final was = b.updated;
    BoardNav.open = b.id;
    Nav.instance.go(Dest.board);
    await _pump(t);
    Nav.instance.go(Dest.tasks);
    await _pump(t);
    expect(b.updated, was);
    BoardNav.open = b.id;
    Nav.instance.go(Dest.board);
    await _pump(t);
    await t.enterText(find.byWidgetPredicate((w) => w is TextField && w.controller?.text == b.title), 'Otro nombre');
    Nav.instance.go(Dest.tasks);
    await _pump(t);
    expect(b.title, 'Otro nombre');
    await _end(t);
  });

  testWidgets('el título de una tarea se guarda aunque la cierres al momento', (t) async {
    await _boot(t, Dest.tasks);
    final task = _state!.addTask(Task(id: newId(), title: 'Título viejo', createdAt: DateTime.now(), updatedAt: DateTime.now()));
    openTask(Nav.instance.navigatorKey.currentContext!, task);
    await _pump(t);
    await t.enterText(find.byWidgetPredicate((w) => w is TextField && w.controller?.text == 'Título viejo').last, 'Título nuevo');
    Nav.instance.go(Dest.matrix);
    await _pump(t);
    expect(_state!.tasks[task.id]!.title, 'Título nuevo');
    expect(t.takeException(), isNull);
    await _end(t);
  });

  testWidgets('Tiqo ve lo que hay delante y deja de verlo al cerrarlo', (t) async {
    await _boot(t, Dest.notes);
    final n = v.newNote(title: 'Mitosis', body: 'Profase, metafase');
    NoteNav.instance
      ..mode = 'edit'
      ..openNote(n.id);
    await _pump(t);
    expect(TiqoContext.current?.title, 'Mitosis');
    await t.enterText(_body, 'Profase, metafase y anafase');
    expect(TiqoContext.current?.text, contains('anafase'));
    NoteNav.instance.close();
    await _pump(t);
    expect(TiqoContext.current, isNull);

    final d = v.dbs.values.first;
    openDbPage(d.id);
    await _pump(t);
    expect(TiqoContext.current?.title, d.name);
    expect(TiqoContext.current?.text, contains(d.titleProp.name));

    Nav.instance.go(Dest.tasks);
    await _pump(t);
    expect(TiqoContext.current, isNull);
    final task = _state!.addTask(Task(id: newId(), title: 'Comprar cartulinas', notes: 'Para plástica', createdAt: DateTime.now(), updatedAt: DateTime.now()));
    openTask(Nav.instance.navigatorKey.currentContext!, task);
    await _pump(t);
    expect(TiqoContext.current?.title, 'Comprar cartulinas');
    expect(TiqoContext.current?.text, contains('Para plástica'));
    Nav.instance.openTask = null;

    BoardNav.open = v.boards.values.first.id;
    Nav.instance.go(Dest.board);
    await _pump(t);
    expect(TiqoContext.current?.title, v.boards.values.first.title);
    await _end(t);
    expect(TiqoContext.current, isNull);
  });

  testWidgets('en la paleta la fila elegida siempre se ve, y se busca sin tildes', (t) async {
    await _boot(t, Dest.tasks);
    showCommandPalette(Nav.instance.navigatorKey.currentContext!);
    await _pump(t);
    final list = find.descendant(of: find.byType(Dialog).evaluate().isEmpty ? find.byType(Overlay).first : find.byType(Dialog), matching: find.byType(ListView)).last;
    for (var i = 0; i < 26; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _pump(t, 4);
      final hint = find.text('Abrir  ↵').evaluate().where((e) => e.findAncestorWidgetOfExactType<AnimatedOpacity>()?.opacity == 1).toList();
      expect(hint, hasLength(1), reason: 'paso $i');
      final row = t.getRect(find.byElementPredicate((e) => e == hint.first));
      final box = t.getRect(list);
      expect(row.top, greaterThanOrEqualTo(box.top), reason: 'paso $i');
      expect(row.bottom, lessThanOrEqualTo(box.bottom), reason: 'paso $i');
    }
    await t.enterText(find.byType(TextField).last, 'algebra');
    await _pump(t, 4);
    expect(find.textContaining('Álgebra lineal', findRichText: true), findsWidgets);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await _pump(t);
    await _end(t);
  });

  testWidgets('cambiar de vista una y otra vez con la lista abajo no deja errores', (t) async {
    await _boot(t, Dest.tasks);
    Nav.instance.select(const Sel.smart(SmartList.all));
    await _pump(t);
    for (final k in ['list', 'kanban', 'timeline', 'list', 'timeline', 'kanban', 'list']) {
      _state!.setView(Nav.instance.sel, k);
      await _pump(t, 5);
      final s = find.byType(Scrollable).last;
      await t.drag(s, const Offset(0, -400), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 30));
    }
    Nav.instance.openSplit(Dest.notes);
    await _pump(t);
    Nav.instance.go(Dest.matrix);
    await _pump(t);
    Nav.instance.closeSplit();
    await _pump(t);
    final e = t.takeException();
    expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : '$e');
    await _end(t);
  });

  testWidgets('con una tarea abierta al lado, ninguna vista se sale de su sitio', (t) async {
    await _boot(t, Dest.tasks);
    final bad = <String>{};
    final old = FlutterError.onError;
    FlutterError.onError = (x) => bad.add('${t.view.physicalSize.width} ${Nav.instance.dest.name}/${_state!.viewOf(Nav.instance.sel)} ${x.exceptionAsString().split('\n').first} ${x.toDiagnosticsNode().toStringDeep().split('\n').where((l) => l.contains('.dart:')).take(2).join(' ')}');
    for (final w in [900.0, 1100.0, 1300.0]) {
      t.view.physicalSize = Size(w, 860);
      Nav.instance.select(const Sel.smart(SmartList.all));
      Nav.instance.open(_state!.tasks.values.first.id);
      for (final k in ['list', 'kanban', 'timeline']) {
        _state!.setView(Nav.instance.sel, k);
        await _pump(t, 6);
      }
      for (final split in [Dest.notes, Dest.data, Dest.files]) {
        Nav.instance.openSplit(split);
        await _pump(t, 6);
        for (final d in [Dest.matrix, Dest.board, Dest.canvas]) {
          Nav.instance.go(d);
          await _pump(t, 6);
        }
      }
      Nav.instance.closeSplit();
      await _pump(t, 6);
    }
    FlutterError.onError = old;
    Nav.instance.openTask = null;
    await _end(t);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('una nota que solo enlaza se cuenta por sus enlaces, sin corchetes ni etiquetas', () async {
    await _load();
    final n = v.newNote(title: 'Ramas', body: '[[Cálculo]] [[Física|la física]] #tema');
    final l = faceLines(n.id, n.body);
    expect([for (final x in l) x.kind], everyElement(FaceKind.link));
    expect(noteGist(n), 'Cálculo, la física');
    final m = v.newNote(title: 'Texto', body: '# Título\n\nLa **masa** no es el peso.\n\n```dart\nx\n```');
    expect(noteGist(m), 'La masa no es el peso.');
  });

  test('cada carpeta tiene un color y las subcarpetas lo heredan', () async {
    await _load();
    v.newNote(title: 'a', folder: 'Estudios/Tema 1');
    expect(folderColor('Estudios/Tema 1'), folderColor('Estudios'));
    expect(folderColor('Personal'), isNot(folderColor('Estudios')));
  });

  test('el tablero se cuenta con palabras: tarjetas y flechas', () {
    final b = Board(id: 'x', title: 'Plan', canvas: {
      'nodes': [
        {'id': 'a', 'type': 'text', 'text': '# Estudiar', 'x': 0, 'y': 0},
        {'id': 'b', 'type': 'text', 'text': 'Aprobar', 'x': 0, 'y': 0},
      ],
      'edges': [
        {'fromNode': 'a', 'toNode': 'b', 'label': 'para'},
      ],
    });
    expect(boardView(b).text, contains('Estudiar → Aprobar (para)'));
  });

  test('una base larga solo cuenta sus primeras filas y dice cuántas faltan', () {
    final d = Database.blank(name: 'Larga')..rows.clear();
    for (var i = 0; i < 90; i++) {
      d.addRow();
    }
    final x = dbTiqoView(d, d.views.first);
    expect(x.text.split('\n').length, 43);
    expect(x.text, contains('50 filas más'));
  });
}
