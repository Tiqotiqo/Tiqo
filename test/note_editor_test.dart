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
import 'package:tiqo/logic/note_refs.dart';
import 'package:tiqo/ui/notes/look_picker.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/notes/slash_menu.dart';

final _body = find.byWidgetPredicate((w) => w is TextField && w.maxLines == null && w.expands);

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    final dir = await Directory.systemTemp.createTemp('tiqo_editor');
    await AppState.load(path: dir.path);
    await Vault.instance.load();
    Vault.instance.books['b1'] = Book(id: 'b1', title: 'Rayuela', author: 'Cortázar', pages: 600);
  });

  Future<TextEditingController> open(WidgetTester t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final n = Vault.instance.newNote(title: 'Prueba', body: 'x');
    NoteNav.instance
      ..openNote(n.id)
      ..mode = 'edit';
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: AppState.instance),
        ChangeNotifierProvider.value(value: Vault.instance),
        ChangeNotifierProvider.value(value: NoteNav.instance),
        ChangeNotifierProvider.value(value: Nav.instance),
      ],
      child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: const Scaffold(body: NotesView())),
    ));
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(_body);
    await t.pump(const Duration(milliseconds: 500));
    return t.widget<TextField>(_body).controller!;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> slash(WidgetTester t, String text) async {
    await t.enterText(_body, text);
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
  }

  testWidgets('tab walks a table while writing and enter keeps a quote going', (t) async {
    final c = await open(t);
    await t.enterText(_body, '| A | B |\n| --- | --- |\n| 1 |  |');
    c.selection = const TextSelection.collapsed(offset: 3);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(c.selection.baseOffset, 7);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(c.text, '| A | B |\n| --- | --- |\n| 1 |  |\n|  |  |');
    expect(t.widget<TextField>(_body).focusNode!.hasFocus, isTrue);

    await t.enterText(_body, '> una');
    await t.enterText(_body, '> una\n');
    expect(c.text, '> una\n> ');
    await t.enterText(_body, '> una\n> \n');
    expect(c.text, '> una\n\n');
    await close(t);
  });

  testWidgets('the new orders write what they promise', (t) async {
    final c = await open(t);
    await slash(t, '/tabla 2x3');
    expect(c.text.split('\n').length, 4);
    expect(c.text, startsWith('| Columna 1 | Columna 2 |'));

    await slash(t, 'Leo /libro');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(LookPicker), findsOneWidget, reason: 'antes de ponerlo se elige cómo se ve');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    expect(c.text, 'Leo [Rayuela](tiqo-book:b1#small)');

    await t.enterText(_body, 'Leo /libro raY');
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    expect(c.text, 'Leo \n\n[Rayuela](tiqo-book:b1#big)');
    expect(lastLook('book'), RefForm.big, reason: 'la próxima vez ya viene elegido');
    keepLook('book', RefForm.small);

    await slash(t, 'Son las -hora');
    expect(c.text, matches(RegExp(r'^Son las \d{1,2}:\d\d')));
    await t.enterText(_body, '- hora');
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(SlashPanel), findsNothing);

    await slash(t, '/python');
    expect(c.text, '```python\n\n```');
    expect(c.selection.baseOffset, 10);

    await slash(t, '/desplegable');
    expect(c.text, '> [!toggle]- \n> ');

    await slash(t, 'Hoy /tarea');
    await t.enterText(_body, 'Hoy /entregar práctica mañana 17:00');
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 300));
    final task = AppState.instance.tasks.values.firstWhere((x) => x.title.toLowerCase() == 'entregar práctica');
    expect(task.hasTime, isTrue);
    expect(task.notes, contains('[[Prueba]]'));
    expect(c.text, 'Hoy [${task.title}](tiqo-task:${task.id}#small)');
    await close(t);
  });
}
