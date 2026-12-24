import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/note_refs.dart';
import 'package:tiqo/ui/library/book_blocks.dart';
import 'package:tiqo/ui/library/book_links.dart' show bookFocus;
import 'package:tiqo/ui/library/library_view.dart' show BookCover;
import 'package:tiqo/ui/notes/md_blocks.dart';
import 'package:tiqo/ui/notes/note_md.dart';
import 'package:tiqo/ui/notes/note_refs.dart';
import 'package:tiqo/ui/notes/note_table.dart';
import 'package:tiqo/ui/notes/notes_view.dart' show portableMd;
import 'package:tiqo/ui/notes/ref_things.dart';

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_refs');
    await AppState.load(path: dir.path);
    await Vault.instance.load();
    Vault.instance.books['b1'] = Book(id: 'b1', title: 'Rayuela', author: 'Cortázar', pages: 600);
  });

  const link = '[Rayuela](tiqo-book:b1)';

  test('a book changes shape and stays plain Markdown', () {
    expect(refLink('book', 'b1', 'A [b]\nc'), '[A b c](tiqo-book:b1)');
    const s = 'Leo $link y `$link` y $link hoy';
    expect(withRefForm(s, 1, RefForm.text), 'Leo $link y `$link` y [Rayuela](tiqo-book:b1#name) hoy');
    expect(withRefForm(link, 0, RefForm.block), '```book\nb1\n```');
    expect(withRefForm('Leo $link', 0, RefForm.block), 'Leo [Rayuela](tiqo-book:b1#name)\n\n```book\nb1\n```');
    expect(plainRefs(s), 'Leo Rayuela y `Rayuela` y Rayuela hoy');
    expect(onlyBooks('$link $link'), isTrue);
    expect(onlyBooks('Leo $link'), isFalse);
  });

  test('forms, names and odd ids survive the trip', () {
    expect(refLink('file', '/a b/x (1).pdf', 'x', form: RefForm.big), '[x](tiqo-file:%2Fa%20b%2Fx%20%281%29.pdf#big)');
    expect(refRawId('%2Fa%20b%2Fx%20%281%29.pdf'), '/a b/x (1).pdf');
    const one = '[Mar](tiqo-sketch:k1#small)';
    expect(withRefForm(one, 0, RefForm.big), '[Mar](tiqo-sketch:k1#big)');
    expect(withRefForm('Ver $one ya', 0, RefForm.big), 'Ver [Mar](tiqo-sketch:k1#name) ya\n\n[Mar](tiqo-sketch:k1#big)');
    expect(withRefForm(one, 0, RefForm.block), '```sketch\nk1\n```');
    final own = withRefName('Ver $one', 0, RefName.own, 'aquí');
    expect(own, 'Ver [aquí](tiqo-sketch:k1#small.own)');
    expect(refNameOf(refRe.firstMatch(own)![4]!), RefName.own);
    expect(plainRefs(numberRefs(own)), 'Ver aquí');
  });

  Future<void> show(WidgetTester t, String data, {void Function(String)? onSource}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view.physicalSize = const Size(1000, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var text = data;
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: AppState.instance), ChangeNotifierProvider.value(value: Vault.instance), ChangeNotifierProvider.value(value: Nav.instance)],
      child: MaterialApp(
        theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, set) => Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 700, child: NoteMd(text, raw: text.startsWith('```'), onSource: (s, _) => set(() => onSource?.call(text = s)))),
            ),
          ),
        ),
      ),
    ));
    await t.pump();
  }

  testWidgets('the little book sits in the sentence, opens the Library and changes from its menu', (t) async {
    var out = '';
    await show(t, 'Leo $link hoy', onSource: (s) => out = s);
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(BookCover)).height, 38);
    await t.tap(find.byType(BookCover));
    expect(bookFocus.value, 'b1');
    expect(Nav.instance.dest, Dest.library);

    await t.tap(find.byType(BookCover), buttons: kSecondaryButton);
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Solo texto'));
    await t.pump(const Duration(milliseconds: 400));
    expect(out, 'Leo [Rayuela](tiqo-book:b1#name) hoy');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(BookCover), findsNothing);
    expect(find.text('Rayuela'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('alone it is bigger, the old card still works and a lost book keeps its name', (t) async {
    await show(t, link);
    expect(t.getSize(find.byType(BookCover)).height, 122);
    await show(t, '```book\nb1\n```');
    await t.pumpWidget(const SizedBox());
    await show(t, '```book\nb1\n```');
    expect(find.byType(BookBlock), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await show(t, 'Leo [Perdido](tiqo-book:nope) hoy');
    expect(find.text('Perdido'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('every kind shows small, big and as text, and nothing breaks when it is gone', (t) async {
    final s = AppState.instance, v = Vault.instance, now = DateTime.now();
    final sub = v.subjects['s1'] = Subject(id: 's1', name: 'Física', exams: [Exam(id: 'e1', title: 'Parcial', date: now.add(const Duration(days: 3)))], slots: [StudySlot(2, 540, 600)]);
    s.countdowns['c1'] = Countdown(id: 'c1', title: 'Viaje', date: now.add(const Duration(days: 9)));
    s.sessions['f1'] = FocusSession(id: 'f1', start: now, minutes: 25);
    v.notes['n1'] = Note(id: 'n1', title: 'Olas', body: 'Agua', folder: 'Mar');
    final k = v.newSketch(), b = v.newBoard();
    final all = {'subject': sub.id, 'exam': 'e1', 'class': 's1.2.540', 'cards': 's1', 'count': 'c1', 'focus': 'f1', 'note': 'n1', 'sketch': k.id, 'board': b.id, 'book': 'b1'};
    for (final MapEntry(key: kind, value: id) in all.entries) {
      expect(refThing(kind, id), isNotNull, reason: kind);
      expect(refChoices(kind).map((t) => t.id), kind == 'cards' ? isEmpty : contains(id), reason: kind);
      for (final f in [RefForm.small, RefForm.big, RefForm.text]) {
        await t.pumpWidget(const SizedBox());
        await show(t, 'Ver ${refLink(kind, id, 'x', form: f)} hoy');
        expect(t.takeException(), isNull, reason: '$kind $f');
        await t.pumpWidget(const SizedBox());
        await show(t, 'Ver ${refLink(kind, 'nope', 'Perdido', form: f)} hoy');
        expect(find.textContaining('Perdido', findRichText: true), findsWidgets, reason: '$kind $f');
        expect(t.takeException(), isNull);
      }
    }
    expect(v.backlinks(v.notes['n1']!), isEmpty);
    v.notes['n2'] = Note(id: 'n2', title: 'Otra', body: refLink('note', 'n1', 'x', form: RefForm.small));
    expect(v.backlinks(v.notes['n1']!).single.id, 'n2');
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('outside the app a note still says what it links', (t) async {
    final v = Vault.instance, s = AppState.instance;
    s.countdowns['c2'] = Countdown(id: 'c2', title: 'Viaje', date: DateTime.now().add(const Duration(days: 9)));
    final k = v.newSketch()..thumb = 'iVBORw0KGgo=';
    final n = Note(id: 'x', title: 'X', body: 'Ver ${refLink('book', 'b1', 'Rayuela', form: RefForm.small)}.\n\n${refLink('count', 'c2', 'Viaje', form: RefForm.big)}\n\n${refLink('sketch', k.id, 'Mar', form: RefForm.big)}\n\n[40 %](tiqo-progress:40)');
    final md = portableMd(n);
    expect(md, contains('Ver Rayuela.'));
    expect(md, matches(RegExp(r'\*\*Viaje\*\* · .*9')));
    expect(md, contains('![Mar](data:image/png;base64,iVBORw0KGgo=)'));
    expect(md, contains('40 %'));
    expect(md, isNot(contains('tiqo-')));
  });

  testWidgets('progress stays where it is touched and the timer starts and stops', (t) async {
    var out = '';
    await show(t, 'Llevo [40 %](tiqo-progress:40) y [5 min](tiqo-timer:5)', onSource: (s) => out = s);
    final bar = find.byWidgetPredicate((w) => w is SizedBox && w.width == NoteProgress.width);
    await t.tapAt(t.getTopLeft(bar) + const Offset(NoteProgress.width * .8, 5));
    await t.pump(const Duration(milliseconds: 300));
    expect(out, 'Llevo [80 %](tiqo-progress:80) y [5 min](tiqo-timer:5)');
    await t.tap(find.byType(NoteTimer));
    await t.pump(const Duration(seconds: 1));
    expect(NoteTimers.instance.left(5), isNotNull);
    await t.tap(find.byType(NoteTimer));
    await t.pump();
    expect(NoteTimers.instance.left(5), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a task in a note is ticked from the note', (t) async {
    final s = AppState.instance, now = DateTime.now();
    final task = Task(id: 't1', createdAt: now, updatedAt: now, title: 'Entregar práctica');
    s.addTask(task);
    await show(t, 'Pendiente: [Entregar práctica](tiqo-task:t1)');
    await t.tap(find.byType(CheckMark));
    await t.pump();
    expect(s.tasks['t1']!.isOpen, isFalse);
    await t.pump(const Duration(seconds: 5));
    await t.tap(find.byType(CheckMark));
    await t.pump(const Duration(seconds: 5));
    expect(s.tasks['t1']!.isOpen, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a table is written where it is read', (t) async {
    var out = '';
    await show(t, '| A | B |\n| --- | --- |\n| 1 | - |', onSource: (s) => out = s);
    expect(find.byType(NoteTable), findsOneWidget);
    expect(find.text('-'), findsNothing);
    await t.tap(find.text('1'));
    await t.pump();
    await t.pump();
    await t.enterText(find.byType(TextField), 'uno');
    expect(out, '| A | B |\n| --- | --- |\n| uno | - |');
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.pump();
    expect(out, '| A | B |\n| --- | --- |\n| uno | - |\n|  |  |');
    await t.enterText(find.byType(TextField), 'dos');
    await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await t.pump();
    expect(out, '| A | B |\n| --- | --- |\n| dos |  |\n| uno | - |');
    await t.tap(find.text('Columna'));
    await t.pump();
    expect(out.split('\n').first, '| A | B |  |');
    await t.pump(const Duration(seconds: 1));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a toggle opens, columns split, and code inside does not break them', (t) async {
    await show(t, '> [!toggle]- Detalles\n> dentro\n>\n> ```python\n> x = 1\n> ```');
    expect(find.byType(CodeBlock), findsNothing);
    await t.tap(find.text('Detalles'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(CodeBlock), findsOneWidget);
    expect(find.text('dentro'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await show(t, '> [!columns]\n> izq\n>\n> ---\n>\n> der');
    expect(t.getTopLeft(find.text('izq')).dy, t.getTopLeft(find.text('der')).dy);
    debugDefaultTargetPlatformOverride = null;
  });
}
