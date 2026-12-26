import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/note_blocks.dart';
import 'package:tiqo/logic/note_columns.dart';
import 'package:tiqo/logic/note_html.dart';
import 'package:tiqo/logic/note_inks.dart';
import 'package:tiqo/ui/common.dart';
import 'package:tiqo/ui/notes/graph_view.dart';
import 'package:tiqo/ui/notes/ink_bar.dart';
import 'package:tiqo/ui/notes/marker_layer.dart';
import 'package:tiqo/ui/notes/md_blocks.dart';
import 'package:tiqo/ui/notes/note_columns.dart';
import 'package:tiqo/ui/notes/note_flow.dart';
import 'package:tiqo/ui/notes/note_history.dart';
import 'package:tiqo/ui/notes/note_md.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

final _body = find.byWidgetPredicate((w) => w is TextField && w.maxLines == null && w.expands);

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_aside')).path);
    await Vault.instance.load();
    Vault.instance.books['b1'] = Book(id: 'b1', title: 'Rayuela', author: 'Cortázar', pages: 600);
  });

  Future<Note> open(WidgetTester t, String body, String mode, {Size size = const Size(1400, 900), TargetPlatform os = TargetPlatform.linux}) async {
    debugDefaultTargetPlatformOverride = os;
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final n = Vault.instance.newNote(title: 'Prueba', body: body);
    NoteNav.instance.openNote(n.id);
    NoteNav.instance.setMode(mode);
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: AppState.instance), ChangeNotifierProvider.value(value: Vault.instance), ChangeNotifierProvider.value(value: NoteNav.instance), ChangeNotifierProvider.value(value: Nav.instance)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: const Scaffold(body: NotesView())),
    ));
    await t.pump(const Duration(milliseconds: 600));
    return n;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    debugDefaultTargetPlatformOverride = null;
  }

  String textOf(Note n) {
    flushSaves('n:${n.id}');
    return n.body;
  }

  Finder grip(String text) {
    final stacks = find.ancestor(of: find.text(text), matching: find.byType(Stack));
    for (var i = 0; i < stacks.evaluate().length; i++) {
      final g = find.descendant(of: stacks.at(i), matching: find.byType(BlockGrip));
      if (g.evaluate().isNotEmpty) return g;
    }
    return find.byType(BlockGrip);
  }

  Future<TestGesture> lift(WidgetTester t, Finder f) async {
    final g = await t.startGesture(t.getCenter(f.first), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(3, 3));
    await t.pump(const Duration(milliseconds: 50));
    return g;
  }

  Future<void> drop(WidgetTester t, TestGesture g, Offset to) async {
    await g.moveTo(to);
    await t.pump(const Duration(milliseconds: 200));
    await g.up();
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('arrastrar a un lado hace columnas, se deshace, y de vuelta a su línea', (t) async {
    final n = await open(t, 'uno\n\ndos\n\ntres', 'read');
    final flow = t.getRect(find.byType(NoteFlow)), text = t.getRect(find.text('uno'));
    final one = Rect.fromLTRB(text.left, text.top, flow.right - (text.left - flow.left), text.bottom);
    var g = await lift(t, grip('dos'));
    await g.moveTo(Offset(one.left - 16, one.center.dy + 2));
    await t.pump(const Duration(milliseconds: 200));
    expect(t.getSize(find.byType(AnimatedPositioned).last).height, 7);
    await drop(t, g, Offset(one.right - 20, one.center.dy));
    expect(textOf(n), '> [!columns]\n> uno\n>\n> ---\n>\n> dos\n\ntres');
    expect(t.getTopLeft(find.text('uno')).dy, t.getTopLeft(find.text('dos')).dy);
    expect(t.getTopLeft(find.text('uno')).dx, t.getTopLeft(find.text('tres')).dx, reason: 'la primera columna cuadra con el texto');
    expect(AppState.instance.setting('notesAside', false), isTrue);

    await t.tap(find.byIcon(Ic.undo2));
    await t.pump(const Duration(milliseconds: 500));
    expect(textOf(n), 'uno\n\ndos\n\ntres');
    await t.tap(find.byIcon(Ic.redo2));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(ColumnsView), findsOneWidget);

    g = await lift(t, grip('dos'));
    final three = t.getRect(find.text('tres'));
    await drop(t, g, Offset(three.left - 16, three.bottom + 8));
    expect(textOf(n), 'uno\n\ntres\n\ndos');
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('dentro de las columnas: mover entre ellas, casillas y ancho', (t) async {
    final n = await open(t, '> [!columns]\n> a\n>\n> b\n>\n> ---\n>\n> - [ ] c\n\nfin', 'read');
    final g = await lift(t, grip('b'));
    final c = t.getRect(find.byType(CheckMark));
    await drop(t, g, Offset(c.left + 200, c.bottom + 8));
    expect(NoteColumns.parse(splitBlocks(textOf(n)).first.source)!.cols.map((c) => c.text), ['a', '- [ ] c\n\nb']);
    await t.tap(find.byType(CheckMark));
    await t.pump(const Duration(milliseconds: 300));
    expect(textOf(n), contains('> - [x] c'));
    final edge = find.byWidgetPredicate((w) => w is MouseRegion && w.cursor == SystemMouseCursors.resizeColumn);
    await t.timedDrag(edge, const Offset(-120, 0), const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 400));
    final w = NoteColumns.parse(splitBlocks(textOf(n)).first.source)!.cols.map((c) => c.width).toList();
    expect(w.first! < 45 && w.first! + w.last! == 100, isTrue, reason: '$w');
    await close(t);
  });

  testWidgets('el menú del bloque hace y deshace las columnas', (t) async {
    final n = await open(t, 'uno\n\ndos', 'read');
    await t.tap(grip('dos'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.textContaining('Poner al lado'));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(ColumnsView), findsOneWidget);
    await t.tap(find.byWidgetPredicate((w) => w is BlockGrip && w.flat));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.textContaining('Volver a una'));
    await t.pump(const Duration(milliseconds: 600));
    expect(textOf(n), 'uno\n\ndos');
    await close(t);
  });

  testWidgets('en el móvil se apilan y no se desborda nada', (t) async {
    await open(t, '> [!columns] 70/30\n> a\n>\n> ---\n>\n> b', 'read', size: const Size(390, 800), os: TargetPlatform.android);
    expect(t.getTopLeft(find.text('a')).dx, t.getTopLeft(find.text('b')).dx);
    expect(t.getTopLeft(find.text('a')).dy, lessThan(t.getTopLeft(find.text('b')).dy));
    expect(find.textContaining('70/30'), findsNothing);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('escribir, casillas y Ctrl+Z comparten historial', (t) async {
    final n = await open(t, 'x\n\n- [ ] tarea', 'split');
    expect(t.widget<UndoRedoBtns>(find.byType(UndoRedoBtns)).steps.value!.history.canUndo, isFalse);
    await t.tap(_body);
    await t.pump(const Duration(milliseconds: 400));
    final c = t.widget<TextField>(_body).controller!;
    await t.enterText(_body, 'hola mundo\n\n- [ ] tarea');
    await t.pump(const Duration(milliseconds: 700));
    await t.tap(find.byType(CheckMark));
    await t.pump(const Duration(milliseconds: 700));
    expect(c.text, 'hola mundo\n\n- [x] tarea');
    Future<void> press(LogicalKeyboardKey k, {bool shift = false}) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyEvent(k);
      if (shift) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pump(const Duration(milliseconds: 300));
    }

    await t.tap(_body);
    await t.pump(const Duration(milliseconds: 400));
    await press(LogicalKeyboardKey.keyZ);
    expect(c.text, 'hola mundo\n\n- [ ] tarea');
    await press(LogicalKeyboardKey.keyZ);
    expect(c.text, 'x\n\n- [ ] tarea');
    await press(LogicalKeyboardKey.keyZ, shift: true);
    expect(c.text, 'hola mundo\n\n- [ ] tarea');
    await t.tap(find.byIcon(Ic.redo2));
    await t.pump(const Duration(milliseconds: 300));
    expect(textOf(n), 'hola mundo\n\n- [x] tarea');
    await close(t);
  });

  test('escribir seguido es un paso; al parar o cambiar de sentido, otro', () {
    final c = TextEditingController(text: 'a');
    final h = NoteHistory(c);
    void type(String s) => c.value = TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
    for (final s in ['ab', 'abc', 'abcd']) {
      h.runNextTurn();
      type(s);
    }
    h.runNextTurn();
    type('abc');
    expect(h.undo(), isTrue);
    expect(c.text, 'abcd');
    h.undo();
    expect(c.text, 'a');
    expect(h.undo(), isFalse);
    h.redo();
    expect(c.text, 'abcd');
    type('otra cosa');
    expect(h.canRedo, isFalse);
  });

  test('marcar se pone y se quita, línea a línea y sin comerse espacios', () {
    expect(wrapRange('uno dos tres', 4, 8, '**'), ('uno **dos** tres', 6, 9));
    expect(wrapRange('uno **dos** tres', 6, 9, '**'), ('uno dos tres', 4, 7));
    expect(wrapRange('**dos**', 2, 5, '*').$1, '***dos***');
    expect(wrapRange('- a\n- b', 0, 7, '==').$1, '- ==a==\n- ==b==');
    expect(paintRange('a ==b== c', 4, 5).$1, 'a b c');
    expect(paintRange('a ==b== c', 2, 7).$1, 'a b c');
  });

  testWidgets('el color y el amarillo se dan con pincel también donde se escribe', (t) async {
    await open(t, 'a ==uno== b <mark style="background:#C4563A">dos</mark>', 'split');
    final all = [for (final r in t.renderObjectList<RenderMarkerLayer>(find.byType(MarkerLayer))) r.strokes().length]..sort();
    expect(all.where((n) => n == 2), hasLength(2), reason: '$all');
    await close(t);
  });

  testWidgets('la tarjeta de color tiene lo mismo en cada fila, y el amarillo se quita', (t) async {
    final n = await open(t, 'uno dos tres', 'edit');
    await t.tap(_body);
    await t.pump(const Duration(milliseconds: 400));
    final c = t.widget<TextField>(_body).controller!;
    c.selection = const TextSelection(baseOffset: 4, extentOffset: 7);
    await t.pump(const Duration(milliseconds: 700));
    await t.pump(const Duration(milliseconds: 400));
    final rows = find.descendant(of: find.byType(InkBar), matching: find.byType(Row));
    expect([for (final r in t.widgetList<Row>(rows)) r.children.length], [7, 7, 7]);
    await t.tap(find.byType(MarkerSwatch));
    await t.pump(const Duration(milliseconds: 500));
    expect(textOf(n), 'uno ==dos== tres');
    await t.tap(find.byType(MarkerSwatch));
    await t.pump(const Duration(milliseconds: 500));
    expect(textOf(n), 'uno dos tres');
    await close(t);
  });

  testWidgets('el panel del grafo se restablece y se puede deshacer', (t) async {
    Map saved() => jsonDecode(AppState.instance.setting<String>('graph', '{}')) as Map;
    AppState.instance.setSetting('graph', '{"repelForce":14,"groups":[{"query":"x","color":4283404524}]}');
    NoteGraph.debugPanel = true;
    await open(t, 'x', 'graph');
    await t.tap(find.text('Flechas'));
    await t.pump(const Duration(milliseconds: 300));
    final before = saved();
    expect((before['arrows'], before['repelForce']), (true, 14));
    await t.ensureVisible(find.text('Restablecer'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Restablecer'));
    await t.pump(const Duration(milliseconds: 500));
    expect((saved()['arrows'], saved()['repelForce'], (saved()['groups'] as List).length), (false, 10, 1));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.tap(find.text('Deshacer'));
    await t.pump(const Duration(milliseconds: 500));
    expect(saved(), before);
    expect(t.takeException(), isNull);
    NoteGraph.debugPanel = false;
    await close(t);
  });

  testWidgets('lo de dentro de un desplegable también se toca', (t) async {
    final n = await open(t, '> [!toggle]+ Lista\n> - [ ] una\n> - [ ] dos\n>\n> con <span style="color:#C4563A">color</span>', 'read');
    expect(find.textContaining('span', findRichText: true), findsNothing);
    await t.tap(find.byType(CheckMark).last);
    await t.pump(const Duration(milliseconds: 300));
    expect(textOf(n), contains('> - [ ] una\n> - [x] dos'));
    expect(t.widget<Callout>(find.byType(Callout)).kind, 'toggle');
    await close(t);
  });

  test('lo que se pone dentro de una columna se queda en ella', () {
    const t = '> [!columns]\n> a\n>\n> ---\n>\n> /';
    final (s, at) = placeSnippet(t, t.length - 1, t.length, '```books\nall\n```\n‸', block: true);
    expect(NoteColumns.parse(s)!.cols.last.text, '```books\nall\n```');
    expect(at, s.length);
    final (b, c) = besideAbove('uno\n\n', 5);
    expect(b.substring(0, c), '> [!columns]\n> uno\n>\n> ---\n>\n> ');
    expect(besideAbove('', 0).$2, -1);
  });

  test('las columnas salen en la web una al lado de otra', () {
    final h = noteBodyHtml('> [!columns] 70/30\n> **a**\n>\n> ---\n>\n> b\n\nc');
    expect(h, contains('<div style="flex:70 1 0"><p><strong>a</strong></p></div>'));
    expect(h, isNot(contains('70/30')));
  });
}
