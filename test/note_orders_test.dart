import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/note_columns.dart';
import 'package:tiqo/ui/notes/md_blocks.dart';
import 'package:tiqo/ui/notes/note_columns.dart';
import 'package:tiqo/ui/notes/note_md.dart';
import 'package:tiqo/ui/notes/note_table.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/notes/ref_things.dart';
import 'package:tiqo/ui/notes/slash_menu.dart';

final _body = find.byWidgetPredicate((w) => w is TextField && w.maxLines == null && w.expands);

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_orders')).path);
    await Vault.instance.load();
  });

  Future<TextEditingController> open(WidgetTester t, String body, String mode) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final n = Vault.instance.newNote(title: 'Prueba', body: body);
    NoteNav.instance.openNote(n.id);
    NoteNav.instance.setMode(mode);
    await t.pumpWidget(MultiProvider(
      key: ValueKey(n.id),
      providers: [ChangeNotifierProvider.value(value: AppState.instance), ChangeNotifierProvider.value(value: Vault.instance), ChangeNotifierProvider.value(value: NoteNav.instance), ChangeNotifierProvider.value(value: Nav.instance)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: const Scaffold(body: NotesView())),
    ));
    await t.pump(const Duration(milliseconds: 600));
    if (mode == 'read') return TextEditingController();
    await t.tap(_body);
    await t.pump(const Duration(milliseconds: 400));
    return t.widget<TextField>(_body).controller!;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    debugDefaultTargetPlatformOverride = null;
  }

  String shown(WidgetTester t) => [
        for (final md in find.byType(NoteMd).evaluate())
          for (final e in find.descendant(of: find.byWidget(md.widget), matching: find.byType(RichText)).evaluate()) (e.widget as RichText).text.toPlainText(),
      ].join('\n');

  testWidgets('cada orden de «/» que pone un bloque se ve como dice', (t) async {
    final want = <String, Type>{'Callout': Callout, 'Warning': Callout, 'Toggle': Callout, 'Columns': ColumnsView, 'Three columns': ColumnsView, 'To-do': CheckMark};
    final items = [
      ...slashItems.where((i) => i.stage == null),
      ...codeChoices(const []).take(4),
      tableFromQuery('2x3')!,
      const SlashItem(null, 'Shelf', 'Shelf', '```books\nall\n```\n‸', block: true),
    ];
    for (final it in items) {
      for (final around in ['', 'antes\n\n']) {
        final (text, at) = placeSnippet(around, around.length, around.length, slashSnippet(it), block: it.block, inline: it.inline);
        await open(t, '${text.replaceRange(at, at, 'hola')}\n\nfin', 'read');
        final s = shown(t), why = '${it.en} tras «$around»:\n$text\n→ $s';
        expect(t.takeException(), isNull, reason: why);
        expect(s, contains('fin'), reason: why);
        for (final bad in ['‸', '[!', '```', '> ', '{{', '# hola', '[ ]']) {
          expect(s, isNot(contains(bad)), reason: '«$bad» en $why');
        }
        if (want[it.en] case final w?) expect(find.byType(w), findsWidgets, reason: why);
        if (it.snippet.startsWith('```') && !{'Diagram', 'Shelf'}.contains(it.en)) expect(find.byType(CodeBlock), findsOneWidget, reason: why);
        if (it.en.startsWith('Table')) expect(find.byType(NoteTable), findsOneWidget, reason: why);
      }
    }
    await close(t);
  });

  testWidgets('sin nada de ese tipo, la orden dice cómo salir del paso', (t) async {
    final c = await open(t, 'x', 'edit');
    for (final k in refCatalog) {
      await t.enterText(_body, 'x');
      await t.pump(const Duration(milliseconds: 100));
      await t.enterText(_body, 'x /${plainKey(k)} ');
      await t.pump(const Duration(milliseconds: 300));
      final rows = find.descendant(of: find.byType(SlashPanel), matching: find.byType(RichText));
      if (find.byType(SlashPanel).evaluate().isEmpty) fail('${k.kind}: no se abre nada');
      expect(rows, findsWidgets, reason: k.kind);
      if (k.kind != 'task' && k.kind != 'note') expect(t.widget<SlashPanel>(find.byType(SlashPanel)).items, isNotEmpty, reason: k.kind);
    }
    expect(c.text, startsWith('x /'));
    await t.enterText(_body, 'x');
    await t.pump(const Duration(milliseconds: 100));
    await t.enterText(_body, 'x /chat ');
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    expect(c.text, 'x ');
    expect(Nav.instance.dest, Dest.ai);
    await close(t);
  });

  testWidgets('una orden dentro de una columna se queda en ella, y «al lado» la crea', (t) async {
    final c = await open(t, 'uno', 'edit');
    await t.enterText(_body, 'uno\n\n/lado');
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    expect(c.text, '> [!columns]\n> uno\n>\n> ---\n>\n> ');
    expect(c.selection.baseOffset, c.text.length);
    await t.enterText(_body, '${c.text}/python');
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    expect(NoteColumns.parse(c.text)!.cols.last.text, '```python\n\n```');
    await close(t);
  });
}

String plainKey(RefKind k) => k.keys.split(' ').first;
