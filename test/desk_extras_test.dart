import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/look.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/note_html.dart';
import 'package:tiqo/logic/paste_lines.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/marker_layer.dart';
import 'package:tiqo/ui/notes/md_blocks.dart' show highlightLines;
import 'package:tiqo/ui/notes/note_face.dart' show plainLine;
import 'package:tiqo/ui/notes/note_flow.dart';
import 'package:tiqo/ui/notes/note_outline.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/search/command_palette.dart';
import 'package:tiqo/ui/tasks/quick_add.dart';

AppState? _state;

Future<void> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return;
  await initializeDateFormatting();
  final dir = await Directory.systemTemp.createTemp('tiqo_extras');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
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

Future<void> _keys(WidgetTester t, List<LogicalKeyboardKey> held, LogicalKeyboardKey k) async {
  for (final h in held) {
    await t.sendKeyDownEvent(h);
  }
  await t.sendKeyEvent(k);
  for (final h in held.reversed) {
    await t.sendKeyUpEvent(h);
  }
  await _pump(t);
}

void _clipboard(WidgetTester t, String text) {
  final m = t.binding.defaultBinaryMessenger;
  m.setMockMethodCallHandler(SystemChannels.platform, (c) async => switch (c.method) {
        'Clipboard.getData' => {'text': text},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      });
  addTearDown(() => m.setMockMethodCallHandler(SystemChannels.platform, null));
}

void main() {
  test('lo pegado se parte en tareas sin viñetas, números ni lo ya hecho', () {
    final l = pastedTasks('# Compra\r\n- [ ] Pan\r\n  - Integral\r\n- [x] Leche\r\n\r\n2) Huevos\n10 manzanas\n• Café');
    expect([for (final x in l) (x.text, x.depth)], [('Compra', 0), ('Pan', 0), ('Integral', 1), ('Huevos', 0), ('10 manzanas', 0), ('Café', 0)]);
    expect(pastedTasks('Una sola línea\n'), hasLength(1));
    expect(pastedTasks('\n  \n'), isEmpty);
  });

  test('los títulos de una nota salen con su nivel y sin marcas; los de dentro del código no', () {
    const body = '# Uno\n\ntexto\n\n## **Dos** #tag\n\n```\n# no\n```\n\nTres\n---\n\nfin';
    final h = noteHeadings(body);
    expect([for (final x in h) (x.level, x.text)], [(1, 'Uno'), (2, 'Dos'), (2, 'Tres')]);
    expect(body.substring(h[1].start), startsWith('## **Dos**'));
  });

  test('una nota publicada sale siempre en claro y lista para imprimir', () {
    final p = noteHtmlPage('Nota', 'Texto', lang: 'es');
    expect(p, isNot(contains('prefers-color-scheme')));
    expect(p, contains('@media print'));
  });

  test('los huecos de estudio salen marcados y sin llaves al exportar, y el código no se toca', () {
    const body = 'Hierve a {{100 °C}} siempre.\n\n`{{a}}` y \$\\frac{{b}}{c}\$\n\n```\n{{x}}\n```\n\n> [!tip] Ojo\n> La {{célula}}';
    final h = noteBodyHtml(body);
    expect(h, contains('Hierve a <mark class="gap">100 °C</mark> siempre.'));
    expect(h, contains('<mark class="gap">célula</mark>'));
    expect(h, contains('<code>{{a}}</code>'));
    expect(h, contains(r'\frac{{b}}{c}'));
    expect(h, contains('{{x}}'));
    expect(plainLine('El {{núcleo}} de la célula'), 'El núcleo de la célula');
  });

  testWidgets('una nota leída pinta los huecos sin llaves, dentro de su frase', (t) async {
    await _boot(t, Dest.notes);
    final n = Vault.instance.newNote(title: 'Huecos', body: 'Hierve a {{100 **grados**}} siempre.\n\n```\n{{x}}\n```');
    NoteNav.instance
      ..mode = 'read'
      ..openNote(n.id);
    await _pump(t);
    final flow = find.byType(NoteFlow);
    expect(find.descendant(of: flow, matching: find.textContaining('Hierve a \u2009100 grados\u2009 siempre.', findRichText: true)), findsOneWidget);
    expect(find.descendant(of: flow, matching: find.textContaining('{{x}}', findRichText: true)), findsWidgets);
    NoteNav.instance.setMode('edit');
    await _pump(t);
    expect(t.widget<TextField>(find.byWidgetPredicate((w) => w is TextField && w.expands)).controller!.text, contains('{{100 **grados**}}'));
    expect(t.takeException(), isNull);
    await _end(t);
  });

  test('lo subrayado sale como <mark> al exportar, sin tocar código, fórmulas ni comparaciones', () {
    final h = noteBodyHtml('Esto ==es **muy** clave== hoy.\n\nSi a == b y b == c.\n\n`==no==` y \$x==y==z\$\n\n```\n==tampoco==\n```');
    expect(h, contains('Esto <mark>es <strong>muy</strong> clave</mark> hoy.'));
    expect(h, contains('Si a == b y b == c.'));
    expect(h, contains('<code>==no==</code>'));
    expect(h, contains('\$x==y==z\$'));
    expect(h, contains('\n==tampoco==\n'.trim()));
    expect('<mark>'.allMatches(h).length, 1);
    expect(plainLine('Lo ==más **clave**== aquí'), 'Lo más clave aquí');
  });

  testWidgets('el rotulador se dibuja bajo lo subrayado y Ctrl + Mayús + H lo pone', (t) async {
    await _boot(t, Dest.notes);
    final n = Vault.instance.newNote(title: 'Rotulador', body: 'Una ==idea **muy** clave== suelta.\n\n> [!tip] Ojo\n> La ==otra==.\n\n```\n==no==\n```');
    NoteNav.instance
      ..mode = 'read'
      ..openNote(n.id);
    await _pump(t);
    final flow = find.byType(NoteFlow);
    expect(find.descendant(of: flow, matching: find.textContaining('Una idea muy clave suelta.', findRichText: true)), findsOneWidget);
    final strokes = [for (final r in t.renderObjectList<RenderMarkerLayer>(find.byType(MarkerLayer))) ...r.strokes()];
    expect(strokes, hasLength(2));
    expect(strokes.first, hasLength(1));
    expect(strokes.first.first.width, greaterThan(60));
    NoteNav.instance.setMode('edit');
    await _pump(t);
    final field = find.byWidgetPredicate((w) => w is TextField && w.expands);
    final c = t.widget<TextField>(field).controller!;
    await t.tap(field);
    await _pump(t, 3);
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    await _keys(t, [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft], LogicalKeyboardKey.keyH);
    expect(c.text, startsWith('==Una== ==idea'));
    expect(t.takeException(), isNull);
    await _end(t);
  });

  test('un archivo de código se colorea sin perder ni una letra ni una línea', () {
    const code = '/* uno\n dos */\nfinal x = "a";\n\nvoid f() {}\n';
    final l = highlightLines(code, 'dart');
    expect([for (final x in l) x.map((s) => s.text).join()].join('\n'), code);
    expect(l[1].first.style?.color, l[0].first.style?.color);
    expect(l[2].map((s) => s.style?.color).toSet().length, greaterThan(1));
  });

  testWidgets('Ctrl + Mayús + L cambia de modo y vuelve', (t) async {
    await _boot(t, Dest.tasks);
    Look.set(LookMode.dark);
    await _pump(t);
    expect(C.light, isFalse);
    await _keys(t, [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft], LogicalKeyboardKey.keyL);
    expect(Look.mode, LookMode.light);
    expect(C.light, isTrue);
    await _keys(t, [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft], LogicalKeyboardKey.keyL);
    expect(C.light, isFalse);
    expect(t.takeException(), isNull);
    await _end(t);
  });

  testWidgets('el buscador de órdenes ofrece los otros dos modos y los aplica', (t) async {
    await _boot(t, Dest.tasks);
    Look.set(LookMode.dark);
    await _pump(t);
    showCommandPalette(t.element(find.byType(Navigator).first)).ignore();
    await _pump(t);
    await t.enterText(find.byType(TextField).last, 'modo');
    await _pump(t);
    expect(find.text('Modo claro'), findsOneWidget);
    expect(find.text('Seguir al sistema'), findsOneWidget);
    expect(find.text('Modo oscuro'), findsNothing);
    await t.tap(find.text('Modo claro'));
    await _pump(t);
    expect(C.light, isTrue);
    Look.set(LookMode.dark);
    await _pump(t);
    await _end(t);
  });

  testWidgets('pegar varias líneas crea una tarea por línea y se deshace de una vez', (t) async {
    await _boot(t, Dest.tasks);
    final s = _state!;
    _clipboard(t, '- Llamar a Ana mañana\n  - Buscar su número\n- Comprar pan !alta');
    final before = s.tasks.length, depth = s.undoDepth;
    final field = find.descendant(of: find.byType(QuickAdd).first, matching: find.byType(TextField));
    await t.tap(field);
    await _pump(t, 3);
    await _keys(t, [LogicalKeyboardKey.controlLeft], LogicalKeyboardKey.keyV);
    expect(find.text('Añadir 3 tareas'), findsOneWidget);
    expect(s.tasks.length, before);
    await t.tap(find.text('Añadir 3 tareas'));
    await _pump(t);
    expect(s.tasks.length, before + 3);
    final ana = s.tasks.values.firstWhere((x) => x.title == 'Llamar a Ana');
    expect(ana.due, isNotNull);
    expect(s.tasks.values.firstWhere((x) => x.title == 'Buscar su número').parentId, ana.id);
    expect(s.tasks.values.firstWhere((x) => x.title == 'Comprar pan').priority, Priority.high);
    expect(s.undoDepth, depth + 1);
    s.undo();
    expect(s.tasks.length, before);
    await _end(t);
  });

  testWidgets('pegar una línea pega; «Solo una» junta las líneas y Escape las descarta', (t) async {
    await _boot(t, Dest.tasks);
    final field = find.descendant(of: find.byType(QuickAdd).first, matching: find.byType(TextField));
    String text() => t.widget<TextField>(field).controller!.text;
    await t.tap(field);
    await _pump(t, 3);
    _clipboard(t, 'Regar plantas');
    await _keys(t, [LogicalKeyboardKey.controlLeft], LogicalKeyboardKey.keyV);
    expect(text(), 'Regar plantas');
    await t.enterText(field, '');
    _clipboard(t, 'Uno\nDos');
    await _keys(t, [LogicalKeyboardKey.controlLeft], LogicalKeyboardKey.keyV);
    await _keys(t, const [], LogicalKeyboardKey.escape);
    expect(find.text('Solo una'), findsNothing);
    expect(text(), '');
    await _keys(t, [LogicalKeyboardKey.controlLeft], LogicalKeyboardKey.keyV);
    await t.tap(find.text('Solo una'));
    await _pump(t);
    expect(text(), 'Uno Dos');
    await _end(t);
  });

  testWidgets('el índice de la nota lleva a cada título y marca por dónde vas', (t) async {
    await _boot(t, Dest.notes);
    final long = [for (var i = 1; i <= 12; i++) '## Parte $i\n\n${[for (var k = 0; k < 6; k++) 'Un párrafo largo de la parte $i, número $k.'].join('\n\n')}'].join('\n\n');
    final n = Vault.instance.newNote(title: 'Larga', body: long);
    NoteNav.instance
      ..mode = 'read'
      ..openNote(n.id);
    await _pump(t);
    final outline = find.byType(NoteOutline), flow = find.byType(NoteFlow);
    Finder entry(String s) => find.descendant(of: outline, matching: find.text(s));
    Color? tone(String s) => t.widget<Text>(entry(s)).style?.color;
    expect(tone('Parte 1'), C.text);
    await t.tap(entry('Parte 7'));
    await _pump(t, 20);
    final head = find.descendant(of: flow, matching: find.text('Parte 7', findRichText: true));
    expect(head, findsWidgets);
    expect(t.getTopLeft(head.first).dy - t.getTopLeft(flow).dy, inInclusiveRange(0, 80));
    expect(tone('Parte 1'), C.text2);
    NoteNav.instance.setMode('edit');
    await _pump(t);
    await t.tap(entry('Parte 3'));
    await _pump(t);
    final body = t.widget<TextField>(find.byWidgetPredicate((w) => w is TextField && w.expands)).controller!;
    expect(body.text.substring(0, body.selection.baseOffset), endsWith('## Parte 3'));
    expect(t.takeException(), isNull);
    await _end(t);
  });
}
