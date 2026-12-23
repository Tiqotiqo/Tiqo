import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/note_templates.dart';
import 'package:tiqo/ui/notes/note_md.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_peek');
    await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  testWidgets('resting the mouse on a link shows the note; leaving hides it; nothing opens or is created', (t) async {
    final v = Vault.instance;
    v.newNote(title: 'Mitosis', body: 'Four **phases** in a row', silent: true);
    final before = v.notes.length;
    NoteNav.instance.open = null;
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: v), ChangeNotifierProvider.value(value: AppState.instance)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: const Scaffold(body: Align(alignment: Alignment.topLeft, child: NoteMd('See [[Mitosis|how it splits]] and [[Nowhere]].')))),
    ));
    final p = t.renderObjectList<RenderParagraph>(find.byType(RichText)).firstWhere((r) => r.text.toPlainText().startsWith('See'));
    Offset at(String s) {
      final i = p.text.toPlainText().indexOf(s);
      return p.localToGlobal(p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + s.length)).first.toRect().center);
    }

    final peek = find.textContaining('in a row', findRichText: true);
    final m = await t.createGesture(kind: PointerDeviceKind.mouse);
    await m.addPointer(location: const Offset(700, 500));
    await m.moveTo(at('how'));
    await t.pump(const Duration(milliseconds: 100));
    expect(peek, findsNothing);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(peek, findsWidgets);

    await m.moveTo(at('Nowhere'));
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 400));
    expect(peek, findsNothing);
    expect(v.notes.length, before);
    expect(NoteNav.instance.open, isNull);
    await m.removePointer();
    await t.pumpWidget(const SizedBox());
  });

  test('saving a template keeps the note and never repeats a title', () {
    final v = Vault.instance;
    final n = v.newNote(title: 'Class', body: '{{date}}', silent: true);
    final a = saveAsNoteTemplate(n), b = saveAsNoteTemplate(n);
    expect(a.title, isNot(b.title));
    expect(noteTemplates().map((x) => x.id), containsAll([a.id, b.id]));
    expect(v.notes[n.id]!.body, '{{date}}');
  });
}
