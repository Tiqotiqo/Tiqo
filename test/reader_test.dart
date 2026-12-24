import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/epub.dart';
import 'package:tiqo/logic/tiqo_context.dart';
import 'package:tiqo/ui/library/book_art.dart';
import 'package:tiqo/ui/library/book_intake.dart';
import 'package:tiqo/ui/reader/reader_kit.dart';
import 'package:tiqo/ui/reader/epub_body.dart';
import 'package:tiqo/ui/reader/book_files.dart';
import 'package:tiqo/ui/reader/page_layout.dart';
import 'package:tiqo/ui/reader/read_marks.dart';
import 'package:tiqo/ui/reader/reader_page.dart';
import 'package:tiqo/ui/reader/reader_panel.dart';
import 'package:tiqo/ui/reader/reader_skin.dart';
import 'package:tiqo/ui/tiqo/tiqo_talk.dart';

import 'epub_fixture.dart';

void main() {
  late AppState state;
  late Directory dir;
  late EpubBook e;
  late String path;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    dir = await Directory.systemTemp.createTemp('tiqo_reader');
    state = await AppState.load(path: '${dir.path}/data');
    await Vault.instance.load();
    path = '${dir.path}/luz.epub';
    File(path).writeAsBytesSync(goodEpub(chapters: 5, paras: 24));
    e = parseEpub(File(path).readAsBytesSync());
  });

  setUp(() {
    EpubDesk.put(path, e);
    const ReaderPrefs().save();
  });

  Book book({int page = 0, String place = '', BookStatus status = BookStatus.reading}) {
    final b = Vault.instance.newBook()
      ..title = e.title
      ..author = e.author
      ..pages = e.paperPages
      ..file = path
      ..fileName = 'luz.epub'
      ..page = page
      ..place = place
      ..status = status;
    return b;
  }

  Future<void> open(WidgetTester t, Book b, {Size size = const Size(400, 800), double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: state), ChangeNotifierProvider.value(value: Vault.instance)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, C.blue, AppStyle.values.first), builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!), home: ReaderPage(book: b, path: path)),
    ));
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
  }

  Future<void> close(WidgetTester t) async {
    await t.pump(const Duration(seconds: 15));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  }

  test('un libro viejo se carga sin archivo y uno nuevo guarda por dónde iba', () {
    final old = Book.fromJson({'id': 'a', 'title': 'Viejo', 'page': 12});
    expect((old.hasFile, old.place, old.marks.length), (false, '', 0));
    final b = book(place: '4:20')..marks = [ReadMark(block: 1, char: 2, endBlock: 1, endChar: 9, text: 'hola', ink: 2, note: 'mía').toJson()];
    final back = Book.fromJson(b.toJson());
    expect((back.file, back.fileName, back.place, back.hasFile, back.isPdf), (path, 'luz.epub', '4:20', true, false));
    final m = marksOf(back).single;
    expect((m.block, m.char, m.endBlock, m.endChar, m.text, m.ink, m.note), (1, 2, 1, 9, 'hola', 2, 'mía'));
  });

  for (final size in const [15.0, 19.0, 30.0]) {
    test('las hojas a $size cubren todo el texto, sin huecos ni solapes, y caben', () {
      final type = PageType(prefs: const ReaderPrefs().but(size: size), width: 340, height: 640, scale: 1);
      final set = PageSetter(e, type);
      var at = 0;
      for (var s = 0; s < e.sections.length; s++) {
        final leaves = set.leaves(s);
        expect(leaves, isNotEmpty);
        for (final l in leaves) {
          expect(e.offsetOf(l.block, l.char), at);
          at = e.offsetOf(l.endBlock, l.endChar);
          for (final c in l.slices) {
            expect(c.top + c.height, lessThanOrEqualTo(type.height + .6));
          }
        }
        expect(at, e.starts[e.sectionEnd(s)]);
      }
      expect(at, e.length);
    });
  }

  testWidgets('pasar página apunta lo leído y guarda el sitio', (t) async {
    final b = book(status: BookStatus.toRead);
    await open(t, b);
    for (var i = 0; i < 6; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
    }
    expect(b.status, BookStatus.reading);
    expect(b.place, isNotEmpty);
    expect(b.page, greaterThan(0));
    expect(b.log.values.fold<int>(0, (a, x) => a + x), b.page);
    final (k, c) = readPlace(b.place)!;
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pumpAndSettle();
    expect(e.offsetOf(readPlace(b.place)!.$1, readPlace(b.place)!.$2), lessThan(e.offsetOf(k, c)));
    await close(t);
  });

  testWidgets('saltar por el libro no cuenta como leído', (t) async {
    final b = book();
    await open(t, b);
    await t.sendKeyEvent(LogicalKeyboardKey.end);
    await t.pumpAndSettle();
    expect(b.page, greaterThan(b.pages ~/ 2));
    expect(b.log.values.fold<int>(0, (a, x) => a + x), 0);
    expect(find.text('Volver a donde ibas'), findsOneWidget);
    await t.tap(find.text('Volver a donde ibas'));
    await t.pumpAndSettle();
    expect(readPlace(b.place), (0, 0));
    await close(t);
  });

  testWidgets('cambiar la letra no pierde el sitio', (t) async {
    final (k, c) = e.placeAt(e.length ~/ 2);
    final b = book(place: '$k:$c');
    await open(t, b);
    final here = e.length ~/ 2;
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.equal);
      await t.pumpAndSettle();
    }
    expect(ReaderPrefs.load().size, const ReaderPrefs().size + 5);
    final p = readPlace(b.place)!;
    expect((e.offsetOf(p.$1, p.$2) - here).abs(), lessThan(900));
    final v = TiqoContext.current!;
    expect(v.kind, 'book');
    expect(v.title, contains(e.title));
    expect(v.text, isNotEmpty);
    await close(t);
    expect(TiqoContext.current, isNull);
  });

  testWidgets('arrastrar con el ratón elige texto y se puede subrayar', (t) async {
    final b = book(place: '${e.placeAt(e.length ~/ 3).$1}:0');
    await open(t, b, size: const Size(900, 800));
    final g = await t.startGesture(const Offset(300, 300), kind: PointerDeviceKind.mouse);
    await t.pump();
    await g.moveBy(const Offset(40, 6));
    await g.moveBy(const Offset(160, 40));
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('Copiar'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Subrayar').at(2));
    await t.pumpAndSettle();
    final m = marksOf(b).single;
    expect(m.ink, 2);
    expect(m.text.trim(), isNotEmpty);
    expect(e.offsetOf(m.endBlock, m.endChar), greaterThan(e.offsetOf(m.block, m.char)));
    expect(find.text('Copiar'), findsNothing);
    await close(t);
  });

  testWidgets('Intro en la búsqueda lleva al primer sitio', (t) async {
    const hit = (place: '3:7', length: 4, before: 'un ', found: 'mapa', after: ' sin nombre', where: 'Capítulo 1');
    final ctl = ReaderCtl()..find = (_) async => [hit];
    String? went;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style),
      home: Scaffold(body: ReaderPanel(ctl: ctl, tab: PanelTab.find, marks: () => const [], pageAt: (_) => 1, onGo: (p, {length}) => went = p, onErase: (_) {}, onExport: () {})),
    ));
    await t.enterText(find.byType(EditableText), 'mapa');
    await t.testTextInput.receiveAction(TextInputAction.done);
    expect(went, isNull);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(went, '3:7');
    await close(t);
  });

  testWidgets('la tarjeta y la cita van a la nota del libro', (t) async {
    final b = book(place: '${e.placeAt(e.length ~/ 3).$1}:0');
    await open(t, b);
    await t.longPressAt(const Offset(200, 400));
    await t.pumpAndSettle();
    await t.tap(find.text('Tarjeta'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText).first, '¿Quién dejó los cuadernos?');
    await t.tap(find.text('Crear'));
    await t.pumpAndSettle();
    final n = Vault.instance.notes[b.noteId]!;
    expect(n.body, contains('¿Quién dejó los cuadernos?'));
    await t.longPressAt(const Offset(200, 400));
    await t.pumpAndSettle();
    await t.tap(find.text('A su nota'));
    await t.pumpAndSettle();
    expect(n.body, contains('\n> '));
    await close(t);
  });

  testWidgets('después de la última hoja llega el final y el libro queda leído', (t) async {
    final b = book(place: '${e.blocks.length - 1}:0');
    await open(t, b);
    for (var i = 0; i < 3 && b.status != BookStatus.finished; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
    }
    expect(b.status, BookStatus.finished);
    expect(find.text('Lo has terminado'), findsOneWidget);
    await close(t);
  });

  testWidgets('en scroll seguido se abre por donde ibas', (t) async {
    const ReaderPrefs().but(scroll: true).save();
    final (k, _) = e.placeAt(e.length ~/ 2);
    final b = book(place: '$k:0');
    await open(t, b);
    expect(readPlace(b.place)!.$1, inInclusiveRange(k - 1, k + 1));
    await t.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(readPlace(b.place)!.$1, greaterThan(k));
    await close(t);
  });

  Future<void> press(WidgetTester t, String tip) async {
    if (find.byTooltip(tip).hitTestable().evaluate().isEmpty) {
      await t.tapAt(t.getCenter(find.byType(ReaderPage)));
      await t.pumpAndSettle();
    }
    await t.tap(find.byTooltip(tip).hitTestable().first);
    await t.pumpAndSettle();
  }

  for (final (w, s) in const [(360.0, 1.3), (720.0, 1.0), (1440.0, 1.0)]) {
    testWidgets('a ${w.round()} y letra x$s cabe todo', (t) async {
      final b = book(place: '30:0')..title = 'Un título larguísimo que no acaba nunca y que además lleva subtítulo dentro';
      await open(t, b, size: Size(w, 760), scale: s);
      expect(t.takeException(), isNull);
      await press(t, 'Letra y hoja');
      expect(find.text('Sepia'), findsOneWidget);
      expect(t.takeException(), isNull);
      await close(t);
    });

    testWidgets('a ${w.round()} y letra x$s cabe la lista de subrayados', (t) async {
      final b = book(place: '30:0')
        ..marks = [
          for (var i = 0; i < 12; i++) ReadMark(block: i, char: 0, endBlock: i, endChar: 5, text: 'Un trozo subrayado bastante largo ' * 6, ink: i % 4, note: i.isEven ? 'Lo que escribí al lado, también largo' : '', chapter: 'Un capítulo con un nombre muy largo').toJson(),
        ];
      await open(t, b, size: Size(w, 760), scale: s);
      await press(t, 'Índice');
      await t.tap(find.text('Subrayado'));
      await t.pumpAndSettle();
      expect(find.text('Todo a la nota del libro').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
      await close(t);
    });
  }

  for (final size in const [Size(360, 640), Size(412, 915)]) {
    testWidgets('a ${size.width.round()} las barras no tapan la primera ni la última línea', (t) async {
      await open(t, book(place: '30:0'), size: size);
      final page = find.byType(EpubBody);
      if (t.widget<AnimatedScale>(find.ancestor(of: page, matching: find.byType(AnimatedScale)).first).scale == 1) {
        await t.tapAt(size.center(Offset.zero));
        await t.pump(const Duration(milliseconds: 400));
        await t.pump(const Duration(milliseconds: 400));
      }
      final box = t.renderObject<RenderBox>(page), insets = t.widget<EpubBody>(page).insets;
      expect(box.localToGlobal(Offset(0, insets.top)).dy, greaterThan(t.getRect(find.byTooltip('Volver a la Biblioteca')).bottom + 4));
      expect(box.localToGlobal(Offset(0, size.height - insets.bottom)).dy, lessThan(t.getRect(find.byType(ReadTrack)).top - 8));
      await t.tapAt(size.center(Offset.zero));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(box.localToGlobal(Offset.zero).dy, closeTo(0, .1), reason: 'sin barras, la hoja vuelve a su tamaño');
      await close(t);
    });
  }

  test('los nombres de archivo se leen como títulos', () {
    expect(nameFromFile('/a/b/el_nombre-del-viento.epub'), 'el nombre del viento');
    expect(nameFromFile('Tema 3 - Células.pdf'), 'Tema 3 - Células');
    expect(sameBook([Book(id: '1', title: '¡El Nombre del viento!')], 'el nombre del viento')?.id, '1');
    expect(sameBook([Book(id: '1', title: 'X', fileName: 'x.pdf')], 'x'), isNull);
  });

  test('adjuntar copia el archivo pequeño y sobrevive a que borren el original', () async {
    final from = File('${dir.path}/otro.epub')..writeAsBytesSync(oldEpub());
    final b = Vault.instance.newBook();
    expect(await BookFiles.attach(b, from.path, 'otro.epub'), isTrue);
    expect(b.hasFile, isTrue);
    from.deleteSync();
    final kept = BookFiles.locate(b)!;
    expect(kept, isNot(from.path));
    expect(parseEpub(BookFiles.readNow(kept)).title, 'Cartas');
    await BookFiles.forget(b.id);
    expect(BookFiles.locate(b), isNull);
  });

  testWidgets('soltar un EPUB lo pone en la balda con su autor y su portada', (t) async {
    await t.pumpWidget(ChangeNotifierProvider.value(value: state, child: MaterialApp(theme: buildTheme(Brightness.dark, C.blue, AppStyle.values.first), home: const Scaffold(body: SizedBox()))));
    final c = t.element(find.byType(SizedBox).first);
    final f = '${dir.path}/suelto.epub';
    late List<Book> l;
    await t.runAsync(() async {
      File(f).writeAsBytesSync(goodEpub(chapters: 2, paras: 4));
      EpubDesk.put(f, parseEpub(File(f).readAsBytesSync()));
      l = await takeBooks(c, [(f, 'suelto.epub')]);
    });
    expect(l.single.title, 'El desván de la luz');
    expect(l.single.author, 'Marina Ferrer');
    expect(Vault.instance.blob(l.single.coverKey), isNotNull);
    await t.runAsync(() async => l = await takeBooks(c, [(f, 'suelto.epub')]));
    expect(Vault.instance.books.values.where((b) => b.file == f), hasLength(1));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 8));
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('lo que se suelta sobre Tiqo no entra en la Biblioteca', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => TiqoTalk.catching = false);
    try {
      await t.pumpWidget(ChangeNotifierProvider.value(value: state, child: MaterialApp(theme: buildTheme(Brightness.dark, C.blue, AppStyle.values.first), home: const Scaffold(body: BookDrop(child: SizedBox.expand())))));
      final zone = t.widget<DropTarget>(find.byType(DropTarget));
      final f = '${dir.path}/para-tiqo.epub';
      EpubDesk.put(f, e);
      final at = DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero);
      final drop = DropDoneDetails(files: [DropItemFile(f)], localPosition: Offset.zero, globalPosition: Offset.zero);
      final before = Vault.instance.books.length;

      zone.onDragEntered!(at);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Suéltalo en la balda'), findsOneWidget);
      TiqoTalk.catching = true;
      zone.onDragUpdated!(at);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Suéltalo en la balda'), findsNothing);
      await t.runAsync(() async => zone.onDragDone!(drop));
      await t.pump(const Duration(seconds: 1));
      expect(Vault.instance.books, hasLength(before));

      TiqoTalk.catching = false;
      await t.runAsync(() async {
        File(f).writeAsBytesSync(goodEpub(chapters: 1, paras: 2));
        zone.onDragDone!(drop);
        for (var i = 0; i < 50 && !Vault.instance.books.values.any((b) => b.file == f); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      expect(Vault.instance.books.values.where((b) => b.file == f), hasLength(1));
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(seconds: 8));
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('la tapa de frente ocupa justo su hueco', (t) async {
    final s = BookShape(ratio: .7, depth: .1, turn: 0);
    final m = s.front(200, const Offset(300, 300));
    final a = MatrixUtils.transformPoint(m, Offset.zero), z = MatrixUtils.transformPoint(m, const Offset(140, 200));
    expect((a - const Offset(230, 200)).distance, lessThan(.01));
    expect((z - const Offset(370, 400)).distance, lessThan(.01));
  });
}
