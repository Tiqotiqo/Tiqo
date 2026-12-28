import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/book_lookup.dart';
import 'package:tiqo/ui/library/book_art.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/library/book_links.dart';
import 'package:tiqo/ui/library/library_view.dart';

final _reply = jsonEncode({
  'docs': [
    {
      'title': '三体',
      'author_name': ['刘慈欣'],
      'author_alternative_name': ['Лю Цысинь', 'Cixin Liu; Liu Cixin', 'Cixin Liu'],
      'first_publish_year': 2008,
      'number_of_pages_median': 416,
      'cover_i': 1,
      'editions': {
        'docs': [
          {'title': 'El problema de los tres cuerpos', 'cover_i': 7}
        ]
      },
    },
    {
      'title': 'Atomic Habits',
      'author_name': ['James Clear'],
      'cover_i': 5,
      'editions': {
        'docs': [
          {'title': 'HABITOS ATOMICOS', 'number_of_pages': 328}
        ]
      },
    },
    {'title': 'Atomic habits', 'author_name': ['James Clear'], 'editions': {'docs': []}},
    {'title': 'atomic habits', 'author_name': ['James Clear']},
    {'author_name': ['Nobody']},
  ]
});

void main() {
  group('catalog', () {
    test('prefers the edition in the reader\'s language and a readable author', () {
      final hits = BookLookup.parse(_reply);
      expect(hits.map((h) => h.title), ['El problema de los tres cuerpos', 'Habitos atomicos', 'Atomic habits']);
      expect(hits.first.author, 'Cixin Liu');
      expect((hits.first.pages, hits.first.year, hits.first.cover), (416, 2008, 7));
      expect((hits[1].pages, hits[1].cover), (328, 5));
      expect((hits[2].pages, hits[2].year, hits[2].cover), (0, 0, 0));
    });

    test('recognises an ISBN however it is written', () {
      expect(BookLookup.isbn('978-84-9992-622-3'), '9788499926223');
      expect(BookLookup.isbn('842392100x'), '842392100X');
      expect(BookLookup.isbn('1984'), isNull);
      expect(BookLookup.searchUrl('978-84-9992-622-3').queryParameters['q'], 'isbn:9788499926223');
      expect(BookLookup.searchUrl('cien años & más').queryParameters['q'], 'cien años & más');
    });

    test('the edition follows the language you type in, unless you choose one', () {
      expect(BookLookup.searchUrl('der prozess').queryParameters.containsKey('lang'), isFalse);
      expect(BookLookup.searchUrl('der prozess', 'fr').queryParameters['lang'], 'fr');
      final body = jsonEncode({
        'docs': [
          {
            'title': 'Cien años de soledad',
            'author_name': ['Gabriel García Márquez'],
            'number_of_pages_median': 432,
            'cover_i': 1,
            'editions': {
              'docs': [
                {'title': 'Bai nian gu du', 'cover_i': 2, 'number_of_pages': 360}
              ]
            },
          }
        ]
      });
      final typed = BookLookup.parse(body, q: 'cien años de soledad').single;
      expect((typed.title, typed.cover, typed.pages), ('Cien años de soledad', 1, 432));
      expect(BookLookup.parse(body).single.title, 'Bai nian gu du');
    });

    test('keeps the author as written when the title is in the same script', () {
      final h = BookLookup.parse(jsonEncode({
        'docs': [
          {
            'title': 'ノルウェイの森',
            'author_name': ['村上春樹'],
            'author_alternative_name': ['Haruki Murakami'],
          }
        ]
      }));
      expect((h.single.title, h.single.author), ('ノルウェイの森', '村上春樹'));
    });

    test('errors come back as a sentence, never as an exception', () async {
      for (final r in [(0, 'sin red'), (429, ''), (500, ''), (200, '<html>')]) {
        BookLookup.fetchText = (_) async => r;
        final got = await BookLookup.search('algo');
        expect(got.hits, isEmpty);
        expect(got.error, isNotEmpty);
      }
    });
  });

  group('catalog pages and covers', () {
    test('knows when there are more results', () async {
      final asked = <String>[];
      BookLookup.fetchText = (u) async {
        asked.add(u);
        return (200, jsonEncode({'numFound': 20, 'docs': [{'key': '/works/OL1W', 'title': 'Uno'}]}));
      };
      final first = await BookLookup.search('algo'), second = await BookLookup.search('algo', page: 2);
      expect((first.more, second.more, first.hits.single.work), (true, false, '/works/OL1W'));
      expect(asked.last, contains('page=2'));
    });

    test('covers in your language come first, without repeats', () async {
      BookLookup.fetchText = (_) async => (200, jsonEncode({'entries': [
        {'covers': [3], 'languages': [{'key': '/languages/ger'}]},
        {'covers': [5, 6], 'languages': [{'key': '/languages/${Lang.es ? 'spa' : 'eng'}'}]},
        {'covers': [-1]},
        {'covers': [3]},
        {},
      ]}));
      expect(await BookLookup.covers('/works/OL1W'), [5, 3]);
      expect(await BookLookup.covers('../evil'), isEmpty);
    });
  });

  group('book', () {
    test('half stars, tags and the rest survive a round trip', () {
      final b = Book(id: 'a', rating: 4.5, tags: ['Para releer'], series: 'Dune 1', format: 'audio', lent: 'Ana', ref: '/works/OL1W', nudge: 3, log: {'2026-01-02': 20});
      final c = Book.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map<String, dynamic>);
      expect((c.rating, c.tags.single, c.series, c.format, c.lent, c.ref, c.nudge, c.log['2026-01-02']), (4.5, 'Para releer', 'Dune 1', 'audio', 'Ana', '/works/OL1W', 3, 20));
      expect(Book(id: 'a', rating: 4).toJson()['rating'], isA<int>());
    });

    test('the day\'s pages add up and going back never subtracts', () {
      final b = Book(id: 'a', pages: 300, status: BookStatus.reading), d = DateTime(2026, 1, 5, 22);
      b.readTo(20, d);
      b.readTo(50, d);
      b.readTo(40, d);
      expect((b.page, b.log['2026-01-05']), (40, 50));
      b.readTo(900, DateTime(2026, 1, 6));
      expect((b.page, b.log['2026-01-06'], b.lastRead), (300, 260, DateTime(2026, 1, 6)));
    });

    test('the nudge comes after the days chosen and again if you still don\'t read', () {
      final b = Book(id: 'a', status: BookStatus.reading, nudge: 3, started: DateTime(2026, 1, 1), log: {'2026-01-05': 10});
      expect(b.nudgeAfter(DateTime(2026, 1, 6), 1200), DateTime(2026, 1, 8, 20));
      expect(b.nudgeAfter(DateTime(2026, 1, 8, 21), 1200), DateTime(2026, 1, 11, 20));
      b.status = BookStatus.finished;
      expect(b.nudgeAfter(DateTime(2026, 1, 6), 1200), isNull);
    });

    test('reading time starts on the next chosen day', () {
      final now = DateTime(2026, 1, 7, 22);
      expect(firstReading({}, 1260, now), DateTime(2026, 1, 8, 21));
      expect(firstReading({1, 5}, 1260, now), DateTime(2026, 1, 9, 21));
    });

    test('a board card that holds a book is told apart from text', () {
      expect(fencedBook(bookFence(Book(id: 'x1'))), 'x1');
      expect(fencedBook('hola\n```book\nx1\n```'), isNull);
    });

    test('each half of a star counts', () => expect([for (final x in [2.0, 15.0, 85.0, 99.0, 200.0]) BookStars.at(x, 20)], [.5, 1, 4.5, 5, 5]));

    test('finishing fills the dates and pages, going back clears them', () {
      final b = Book(id: 'a', pages: 300, page: 120, status: BookStatus.reading, started: DateTime(2026, 1, 1));
      b.moveTo(BookStatus.finished, DateTime(2026, 2, 1));
      expect((b.page, b.finished, b.started), (300, DateTime(2026, 2, 1), DateTime(2026, 1, 1)));
      b.moveTo(BookStatus.reading, DateTime(2026, 3, 1));
      expect((b.page, b.finished), (0, null));
    });

    test('days left follow the reading pace', () {
      final b = Book(id: 'a', pages: 300, page: 100, status: BookStatus.reading, started: DateTime(2026, 1, 1));
      expect(b.daysLeft(DateTime(2026, 1, 11)), 20);
      expect(b.daysLeft(DateTime(2026, 1, 1, 5)), isNull);
      b.page = 0;
      expect(b.daysLeft(DateTime(2026, 1, 11)), isNull);
    });

    test('short shelves share a row only when they fit', () {
      Shelf s(int n) => (title: '$n', sub: '', books: [for (var i = 0; i < n; i++) Book(id: '$n$i')]);
      String pack(List<int> l, int cols) => packShelves([for (final n in l) s(n)], cols).map((b) => b.map((x) => x.title).join('+')).join(' ');
      expect(pack([3, 2, 2, 20, 1], 8), '3+2+2 20 1');
      expect(pack([3, 2], 0), '3 2');
    });

    test('shelves can be sorted', () {
      final l = [Book(id: '1', title: 'b', author: 'Z', rating: 2), Book(id: '2', title: 'A', rating: 5), Book(id: '3', title: 'c', author: 'y')];
      String by(BookSort s) => (l.toList()..sort((a, b) => compareBooks(a, b, s))).map((b) => b.id).join();
      expect((by(BookSort.title), by(BookSort.author), by(BookSort.rating)), ('213', '312', '213'));
    });

    test('year survives a round trip', () => expect(Book.fromJson(Book(id: 'a', year: 1967).toJson()).year, 1967));

    test('finished books are shelved by year, newest first', () {
      Book f(String id, DateTime? d, int pages) => Book(id: id, status: BookStatus.finished, finished: d, pages: pages);
      final s = finishedShelves([f('a', DateTime(2025, 3), 100), f('b', DateTime(2026, 1), 200), f('c', DateTime(2026, 5), 1000), f('d', null, 0), Book(id: 'e')]);
      expect(s.map((x) => x.books.map((b) => b.id).join()), ['cb', 'a', 'd']);
      expect(s.first.sub, contains(Lang.es ? '1.200 páginas' : '1,200 pages'));
    });
  });

  test('the drawn book stays inside its bounds and gets thicker with pages', () {
    final thin = BookShape.of(Book(id: 'a', pages: 90), .66), thick = BookShape.of(Book(id: 'b', pages: 900), .66);
    expect(thick.bounds.width, greaterThan(thin.bounds.width));
    for (final s in [thin, thick]) {
      final m = s.front(200, const Offset(90, 120));
      for (final c in [Offset.zero, const Offset(132, 0), const Offset(132, 200), const Offset(0, 200)]) {
        final a = MatrixUtils.transformPoint(m, c), e = s.at(c.dx / 200, c.dy / 200, 0) * 200 + const Offset(90, 120);
        expect((a - e).distance, lessThan(.01));
      }
    }
  });

  group('screens', () {
    final v = Vault.instance;
    setUpAll(() async {
      final dir = await Directory.systemTemp.createTemp('tiqo_library');
      await AppState.load(path: dir.path);
      await v.load();
    });
    setUp(v.books.clear);

    Future<void> open(WidgetTester t, {double text = 1, Size size = const Size(412, 915)}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: v), ChangeNotifierProvider.value(value: AppState.instance)],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style),
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
          home: const Scaffold(body: LibraryView()),
        ),
      ));
      await t.pump(const Duration(seconds: 1));
    }

    for (final size in const [Size(320, 640), Size(412, 915), Size(800, 700), Size(1440, 900)]) {
      for (final text in [1.0, 1.4]) {
        testWidgets('fits ${size.width.toInt()} wide at $text', (t) async {
          for (final s in BookStatus.values) {
            for (var i = 0; i < 3; i++) {
              v.newBook(title: 'Un título bastante largo para un libro número $i', author: 'Nombre Apellido Larguísimo')
                ..pages = 1200
                ..page = 1150
                ..rating = 4
                ..moveTo(s);
            }
          }
          await open(t, text: text, size: size);
          expect(t.takeException(), isNull);
          await t.drag(find.byType(CustomScrollView), const Offset(0, -900));
          await t.pump(const Duration(seconds: 1));
          await t.pump(const Duration(seconds: 1));
          expect(t.takeException(), isNull);
        });
      }
    }

    for (final size in const [Size(320, 640), Size(412, 915), Size(1440, 900)]) {
      testWidgets('hundreds of books keep their place at ${size.width.toInt()}', (t) async {
        for (var i = 0; i < 300; i++) {
          v.newBook(title: 'Libro $i', author: 'Autor ${i % 20}')
            ..pages = i * 7
            ..moveTo(BookStatus.values[i % 4], DateTime(2020 + i % 6));
        }
        await open(t, size: size);
        for (final (label, _) in [(Lang.es ? 'Por leer' : 'To read', 0), (Lang.es ? 'Leídos' : 'Finished', 0)]) {
          await t.tap(find.text(label).first);
          await t.pump(const Duration(milliseconds: 120));
          expect(t.takeException(), isNull);
          await t.pump(const Duration(seconds: 1));
          await t.pump(const Duration(seconds: 1));
          for (var k = 0; k < 4; k++) {
            final tiles = [for (final e in find.byType(BookCover).evaluate()) e.renderObject! as RenderBox];
            final rects = [for (final b in tiles) b.localToGlobal(Offset.zero) & b.size];
            expect(rects, isNotEmpty);
            for (var i = 0; i < rects.length; i++) {
              expect(rects[i].left, greaterThanOrEqualTo(0));
              expect(rects[i].right, lessThanOrEqualTo(size.width));
              for (var j = i + 1; j < rects.length; j++) {
                expect(rects[i].deflate(.5).overlaps(rects[j].deflate(.5)), isFalse);
              }
            }
            await t.drag(find.byType(CustomScrollView), const Offset(0, -700));
            await t.pump(const Duration(seconds: 1));
            await t.pump(const Duration(seconds: 1));
          }
          expect(t.takeException(), isNull);
        }
      });
    }

    testWidgets('only the books that open here carry the mark', (t) async {
      v.newBook(title: 'Con archivo', author: 'Uno').fileName = 'a.epub';
      v.newBook(title: 'Sin archivo', author: 'Dos');
      await open(t, size: const Size(1440, 900));
      expect(find.bySemanticsLabel(RegExp('EPUB')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('removing the cover removes it', (t) async {
      final b = v.newBook(title: 'Dune');
      v.setBlob(b.coverKey, base64Encode(File('assets/icon.png').existsSync() ? File('assets/icon.png').readAsBytesSync() : List.filled(500, 1)));
      await open(t);
      editBook(t.element(find.byType(LibraryView)), b);
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      final remove = find.text(Lang.es ? 'Quitar' : 'Remove');
      await t.tap(remove);
      await t.pump(const Duration(seconds: 1));
      expect(remove, findsNothing);
      expect(t.widgetList<BookCover>(find.byType(BookCover)).last.bare, isTrue);
      final save = find.text(Lang.es ? 'Guardar' : 'Save');
      await t.ensureVisible(save);
      await t.pump(const Duration(seconds: 1));
      await t.tap(save);
      await t.pump(const Duration(seconds: 1));
      expect(v.blob(b.coverKey), isNull);
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('a long menu fades, scrolls and opens on the chosen one', (t) async {
      await open(t, size: const Size(1440, 900));
      final at = t.element(find.byType(LibraryView));
      int? got;
      menuAt<int>(at, Offset.zero, [for (var i = 0; i < 30; i++) MenuOpt(i, 'Opción $i', selected: i == 20)], anchor: const Rect.fromLTWH(1300, 40, 100, 30), maxHeight: 264).then((r) => got = r);
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Opción 20').hitTestable(), findsOneWidget);
      expect(t.getRect(find.text('Opción 20')).right, lessThan(1440));
      await t.drag(find.text('Opción 20'), const Offset(0, -600));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Opción 29'));
      await t.pump(const Duration(seconds: 1));
      expect(got, 29);
    });

    testWidgets('search, pick and save fills the book in', (t) async {
      BookLookup.fetchText = (_) async => (200, _reply);
      final asked = <String>[];
      BookLookup.fetchBytes = (u) async {
        asked.add(u);
        return (200, Uint8List.fromList(List.filled(500, 1)));
      };
      await open(t);
      editBook(t.element(find.byType(LibraryView)), null);
      await t.pump(const Duration(seconds: 1));
      await t.enterText(find.byType(EditableText).last, 'tres cuerpos');
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('El problema de los tres cuerpos'));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(asked.last, contains('/7-L.jpg'));
      final add = find.text(Lang.es ? 'Añadir' : 'Add');
      await t.ensureVisible(add);
      await t.pump(const Duration(seconds: 1));
      await t.tap(add);
      await t.pump(const Duration(seconds: 1));
      final b = v.books.values.single;
      expect((b.title, b.author, b.pages, b.year), ('El problema de los tres cuerpos', 'Cixin Liu', 416, 2008));
      expect(v.blob(b.coverKey), isNotNull);
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('finishing a book asks for its rating', (t) async {
      final b = v.newBook(title: 'Dune', author: 'Frank Herbert', status: BookStatus.reading)..pages = 700;
      await open(t);
      final done = find.text(Lang.es ? 'Lo he terminado' : 'Finished it');
      await t.ensureVisible(done);
      await t.tap(done);
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      final stars = t.getRect(find.byWidgetPredicate((w) => w is BookStars && w.onTap != null));
      await t.tapAt(Offset(stars.left + stars.width * .65, stars.center.dy));
      await t.pump(const Duration(seconds: 1));
      expect((b.status, b.page, b.rating), (BookStatus.finished, 700, 3.5));
      await t.pump(const Duration(seconds: 1));
    });

    for (final size in const [Size(320, 640), Size(1440, 900)]) {
      testWidgets('empty shelf fits ${size.width.toInt()} wide', (t) async {
        await open(t, text: 1.4, size: size);
        expect(t.takeException(), isNull);
        expect(find.byType(BookCover), findsNWidgets(size.width < 600 ? 3 : 4), reason: 'los clásicos se ven en la balda');
        expect(Vault.instance.books, isEmpty, reason: 'la balda vacía no trae libros de nadie');
        expect(find.text(Lang.es ? 'Tus archivos no salen de tu dispositivo.' : 'Your files never leave your device.'), findsOneWidget);
        await t.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('without a connection it can still be written by hand', (t) async {
      BookLookup.fetchText = (_) async => (0, 'Sin internet');
      await open(t);
      editBook(t.element(find.byType(LibraryView)), null);
      await t.pump(const Duration(seconds: 1));
      await t.enterText(find.byType(EditableText).last, 'Mi libro');
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Sin internet'), findsOneWidget);
      await t.tap(find.text(Lang.es ? 'Escribirlo a mano' : 'Write it myself'));
      await t.pump(const Duration(seconds: 1));
      expect(t.widgetList<EditableText>(find.byType(EditableText)).any((e) => e.controller.text == 'Mi libro'), isTrue);
      await t.pump(const Duration(seconds: 1));
    });
  });
}
