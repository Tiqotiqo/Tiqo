import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/epub.dart';
import 'package:tiqo/ui/library/book_intake.dart';
import 'package:tiqo/ui/library/library_view.dart';
import 'package:tiqo/ui/reader/read_marks.dart';
import 'package:tiqo/ui/reader/reader_page.dart';
import 'package:tiqo/ui/reader/reader_skin.dart';
import 'package:tiqo/ui/reader/sheet_book.dart';
import 'package:tiqo/ui/reader/sheet_scroll.dart';
import 'package:tiqo/ui/reader/sheets.dart';

import 'epub_fixture.dart';

Uint8List _sheet(int w, int h, int i) => img.encodeJpg(img.fill(img.Image(width: w, height: h), color: img.ColorRgb8(40 + i * 7 % 200, 90, 160)));

Uint8List cbz(int n, {int w = 60, int h = 90, bool manga = false, Set<int> wide = const {}, Set<int> torn = const {}}) {
  final a = Archive(), one = _sheet(w, h, 1), two = _sheet(w * 2, h, 2);
  if (manga) {
    final x = '<ComicInfo><Series>Gato</Series><Number>2</Number><Writer>Ana</Writer><Manga>YesAndRightToLeft</Manga></ComicInfo>'.codeUnits;
    a.addFile(ArchiveFile('ComicInfo.xml', x.length, x));
  }
  for (var i = 1; i <= n; i++) {
    final b = torn.contains(i) ? Uint8List.fromList(List.filled(300, 7)) : (wide.contains(i) ? two : one);
    a.addFile(ArchiveFile('c${(i - 1) ~/ 100 + 1}/$i.jpg', b.length, b));
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}

void main() {
  late AppState state;
  late Directory dir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    dir = await Directory.systemTemp.createTemp('tiqo_ways');
    state = await AppState.load(path: '${dir.path}/data');
    await Vault.instance.load();
  });
  tearDownAll(() => dir.deleteSync(recursive: true));
  setUp(() => const ReaderPrefs().save());

  Widget app(Widget w) => MultiProvider(
        providers: [ChangeNotifierProvider.value(value: state), ChangeNotifierProvider.value(value: Vault.instance)],
        child: MaterialApp(theme: buildTheme(Brightness.dark, C.blue, AppStyle.values.first), home: w),
      );

  Future<void> calm(WidgetTester t) => t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));

  Future<Book> open(WidgetTester t, String name, Uint8List bytes, {Size size = const Size(1440, 900), String place = ''}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final path = '${dir.path}/$name';
    File(path).writeAsBytesSync(bytes);
    final b = Vault.instance.newBook()
      ..title = name
      ..file = path
      ..fileName = name
      ..place = place
      ..status = BookStatus.reading;
    if (b.isComic) {
      await t.runAsync(() => ComicDesk.open(path));
    } else {
      EpubDesk.put(path, parseEpub(bytes));
    }
    await t.pumpWidget(app(ReaderPage(book: b, path: path)));
    await calm(t);
    return b;
  }

  Future<void> close(WidgetTester t) async {
    await t.pump(const Duration(seconds: 15));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  }

  Future<void> key(WidgetTester t, LogicalKeyboardKey k) async {
    await t.sendKeyEvent(k);
    await calm(t);
  }

  List<int> seen(WidgetTester t) => (t.widgetList<SheetPicture>(find.byType(SheetPicture)).map((p) => p.page).toList()..sort());

  test('la portada va sola, las dobles no se parten', () {
    expect(pairSheets(8, (i) => i == 3 ? .7 : 1.5, two: true), [[0], [1, 2], [3], [4, 5], [6, 7]]);
    expect(pairSheets(3, (_) => 1.5, two: false), [[0], [1], [2]]);
  });

  test('el sitio exacto dentro de una página se escribe y se lee; el antiguo sigue valiendo', () {
    expect(readSheet(sheetPlace(12, .35)), (12, .35));
    expect(readSheet('12'), (12, 0));
    expect(readSheet('7:240'), (7, 0));
    expect(placeFits('12@0.350', pdf: true), isTrue);
  });

  testWidgets('un cómic se abre como libro, pasa de dos en dos y cambia de forma sin perder el sitio', (t) async {
    final b = await open(t, 'gato.cbz', cbz(300));
    expect(find.byType(SheetBook), findsOneWidget);
    expect(b.pages, 300);
    for (var i = 0; i < 4; i++) {
      await key(t, LogicalKeyboardKey.arrowRight);
    }
    expect((b.place, b.page), ('8', 9));
    expect(seen(t), [7, 8]);
    await key(t, LogicalKeyboardKey.keyV);
    expect(find.byType(SheetScroll), findsOneWidget);
    expect((b.view, readSheet(b.place).$1), ('scroll', 8));
    final r = [for (final e in find.byType(SheetPicture).evaluate()) t.getRect(find.byWidget(e.widget))]..sort((a, z) => a.top.compareTo(z.top));
    for (var i = 1; i < r.length; i++) {
      expect(r[i].top, r[i - 1].bottom);
    }
    expect(r.first.width, 1440);
    expect(r.length, lessThan(6));
    await t.drag(find.byType(SheetScroll), const Offset(0, -900));
    await calm(t);
    await t.pump(const Duration(milliseconds: 300));
    final deep = b.place;
    expect(readSheet(deep).$2, greaterThan(0));
    await key(t, LogicalKeyboardKey.keyV);
    expect(seen(t), contains(readSheet(deep).$1 - 1));
    expect(b.place, deep);
    await key(t, LogicalKeyboardKey.keyV);
    await t.pump(const Duration(milliseconds: 300));
    expect(b.place, deep);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('en un manga la siguiente está a la izquierda', (t) async {
    final b = await open(t, 'manga.cbz', cbz(12, manga: true));
    await key(t, LogicalKeyboardKey.arrowLeft);
    expect(seen(t), [1, 2]);
    double x(int p) => t.getCenter(find.byWidgetPredicate((w) => w is SheetPicture && w.page == p)).dx;
    expect(x(1), greaterThan(x(2)));
    await key(t, LogicalKeyboardKey.space);
    expect(seen(t), [3, 4]);
    await key(t, LogicalKeyboardKey.arrowRight);
    expect(b.place, '2');
    await t.dragFrom(const Offset(300, 450), const Offset(700, 0), kind: PointerDeviceKind.touch);
    await calm(t);
    expect(b.place, '4');
    await close(t);
  });

  testWidgets('las tiras largas se abren hacia abajo y una lámina rota no estropea las demás', (t) async {
    await open(t, 'tira.cbz', cbz(6, w: 40, h: 200, torn: {2}), size: const Size(412, 915));
    expect(find.byType(SheetScroll), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('cientos de láminas: de punta a punta solo se montan las de cerca', (t) async {
    final b = await open(t, 'largo.cbz', cbz(900), size: const Size(412, 915));
    await key(t, LogicalKeyboardKey.keyV);
    await key(t, LogicalKeyboardKey.end);
    expect(readSheet(b.place).$1, greaterThan(890));
    expect(seen(t).length, lessThan(9));
    await key(t, LogicalKeyboardKey.home);
    expect(readSheet(b.place).$1, 1);
    await close(t);
  });

  testWidgets('un EPUB va y vuelve entre libro y hacia abajo sin moverse', (t) async {
    final raw = goodEpub(chapters: 5, paras: 24), e = parseEpub(raw);
    int at(String p) => e.offsetOf(readPlace(p)!.$1, readPlace(p)!.$2);
    final (k, c) = e.placeAt(e.length ~/ 2);
    final b = await open(t, 'luz.epub', raw, place: '$k:$c');
    final first = at(b.place);
    for (var i = 0; i < 6; i++) {
      await key(t, LogicalKeyboardKey.keyV);
      await t.pump(const Duration(milliseconds: 300));
    }
    expect((at(b.place) - first).abs(), lessThan(90));
    expect(b.view, 'book');
    await close(t);
  });

  testWidgets('al ir a un resultado, la lista de la búsqueda sigue ahí', (t) async {
    final b = await open(t, 'busca.epub', goodEpub(chapters: 5, paras: 24));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyF);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await calm(t);
    await t.enterText(find.byType(EditableText).last, 'la');
    await t.pump(const Duration(milliseconds: 400));
    await calm(t);
    final hits = find.textContaining(RegExp(' veces|200 primeras'));
    expect(hits, findsWidgets);
    await t.tapAt(t.getTopLeft(hits.first) + const Offset(60, 220));
    await calm(t);
    expect(hits, findsWidgets);
    await key(t, LogicalKeyboardKey.escape);
    expect(hits, findsNothing);
    await key(t, LogicalKeyboardKey.keyV);
    expect(b.view, 'scroll');
    await close(t);
  });

  testWidgets('la forma de leer se recuerda en cada libro', (t) async {
    final b = await open(t, 'uno.cbz', cbz(5));
    await key(t, LogicalKeyboardKey.keyV);
    await close(t);
    expect(Book.fromJson(b.toJson()).view, 'scroll');
    await open(t, 'dos.cbz', cbz(5));
    expect(find.byType(SheetBook), findsOneWidget);
    await close(t);
  });

  testWidgets('un manga entra en la balda con su título, su autor y su sentido', (t) async {
    late BuildContext c;
    await t.pumpWidget(app(Scaffold(body: Builder(builder: (x) {
      c = x;
      return const SizedBox();
    }))));
    final f = File('${dir.path}/entra.cbz')..writeAsBytesSync(cbz(9, manga: true));
    final bad = File('${dir.path}/roto.azw3')..writeAsBytesSync(List.filled(4000, 3));
    late List<Book> l;
    await t.runAsync(() async => l = await takeBooks(c, [(f.path, 'entra.cbz'), (bad.path, 'roto.azw3')]));
    final b = l.single;
    expect((b.title, b.author, b.pages, b.way, Vault.instance.blob(b.coverKey) != null), ('Gato 2', 'Ana', 9, 'rtl', true));
    await t.pump(const Duration(seconds: 8));
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
  });

  test('arriba va el último leído, y lo fijado manda', () {
    Book at(String id, {int? read, int started = 0}) => Book(id: id, status: BookStatus.reading, readAt: read == null ? null : DateTime(2026, 12, read), started: DateTime(2026, 11, 1 + started), added: DateTime(2026));
    final a = at('a', read: 20), b = at('b', started: 9), c = at('c', read: 22);
    expect([for (final x in readingOrder([a, b, c])) x.id], ['c', 'a', 'b']);
    state.setSetting('libPin', 'b');
    expect([for (final x in readingOrder([a, b, c])) x.id], ['b', 'c', 'a']);
    state.setSetting('libPin', '');
  });
}
