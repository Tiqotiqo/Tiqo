import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/reminders.dart';
import 'package:tiqo/ui/board/board_view.dart';
import 'package:tiqo/ui/canvas/draw_board.dart';
import 'package:tiqo/ui/library/book_blocks.dart';
import 'package:tiqo/ui/library/book_links.dart';

const _png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

void main() {
  final v = Vault.instance;
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_links');
    await AppState.load(path: dir.path);
    await v.load();
  });
  setUp(v.books.clear);

  Future<void> open(WidgetTester t, Widget w, {Size size = const Size(1440, 900)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: v), ChangeNotifierProvider.value(value: AppState.instance)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: Scaffold(body: w)),
    ));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> wait(WidgetTester t) async {
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('a book goes onto the board as a live card', (t) async {
    final b = v.newBook(title: 'Dune', author: 'Frank Herbert');
    final board = v.newBoard();
    await open(t, BoardEditor(board: board, onBack: () {}));
    await t.tap(find.byIcon(Ic.book2).first);
    await wait(t);
    await t.tap(find.text('Dune').last);
    await wait(t);
    expect(find.byType(BookBlock), findsOneWidget);
    expect(t.takeException(), isNull);
    expect(fencedBook(bookFence(b)), b.id);
    await t.pumpWidget(const SizedBox());
    await wait(t);
  });

  testWidgets('a book goes onto the canvas with its cover and details', (t) async {
    final b = v.newBook(title: 'Dune', author: 'Frank Herbert')..pages = 700;
    v.setBlob(b.coverKey, _png);
    final sketch = v.newSketch();
    await open(t, DrawBoard(sketch: sketch, onBack: () {}));
    await t.tap(find.byIcon(Ic.book2).first);
    await wait(t);
    await t.tap(find.text('Dune').last);
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pumpWidget(const SizedBox());
    await wait(t);
    final scene = jsonDecode(sketch.scene!) as Map;
    final kinds = [for (final e in scene['elements'] as List) (e as Map)['type']];
    expect(kinds, containsAll(['image', 'text']));
    expect(sketch.scene, contains('Frank Herbert'));
    expect(scene['files'], isNotEmpty);
  });

  testWidgets('a book you leave alone speaks up, and saying you read calms it', (t) async {
    final now = DateTime.now();
    final b = v.newBook(title: 'Dune', status: BookStatus.reading)
      ..nudge = 2
      ..page = 40
      ..started = now.subtract(const Duration(days: 9))
      ..log = {dayKey(now.subtract(const Duration(days: 4))): 40};
    final a = Reminders.instance.upcoming(now).where((a) => a.bookId == b.id).toList();
    expect(a, hasLength(1));
    expect(a.single.body, contains('40'));
    v.readToday(b.id);
    expect(Reminders.instance.upcoming(now).singleWhere((a) => a.bookId == b.id).at.day, now.add(const Duration(days: 2)).day);
  });

  testWidgets('ticking off reading time counts as a day read, and finishing clears it', (t) async {
    final s = AppState.instance;
    final b = v.newBook(title: 'Dune', status: BookStatus.reading);
    final now = DateTime.now();
    final task = s.addTask(Task(id: newId(), title: 'Leer', createdAt: now, updatedAt: now)
      ..bookId = b.id
      ..due = now
      ..recurrence = const Recurrence(freq: RepeatFreq.daily));
    expect(Task.fromJson(task.toJson()).bookId, b.id);
    s.complete(task);
    expect(b.log, contains(dayKey(now)));
    expect(readingPlan(b)?.id, task.id);
    late BuildContext at;
    await open(t, Builder(builder: (c) {
      at = c;
      return const SizedBox();
    }));
    endPlan(at, b);
    expect(readingPlan(b), isNull);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(seconds: 1));
    }
  });
}
