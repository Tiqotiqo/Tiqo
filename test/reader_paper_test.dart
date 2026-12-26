import 'dart:ui' as ui;
import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart' show dayKey;
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/epub.dart';
import 'package:tiqo/ui/library/book_art.dart';
import 'package:tiqo/ui/library/library_view.dart' show tapBook;
import 'package:tiqo/ui/reader/blank_book.dart';
import 'package:tiqo/ui/reader/book_open.dart' show openBlank;
import 'package:tiqo/ui/reader/book_scene.dart';
import 'package:tiqo/ui/reader/marker.dart' show markerOn;
import 'package:tiqo/ui/reader/marker.dart';
import 'package:tiqo/ui/reader/page_curl.dart';
import 'package:tiqo/ui/reader/pdf_body.dart' show beforeNight, joinLines;
import 'package:tiqo/ui/reader/paper.dart';
import 'package:tiqo/ui/reader/read_marks.dart';
import 'package:tiqo/ui/reader/reader_page.dart';
import 'package:tiqo/ui/reader/reader_panel.dart';
import 'package:tiqo/ui/reader/reader_skin.dart';
import 'package:tiqo/ui/reader/ruler.dart';

import 'epub_fixture.dart';

void main() {
  late AppState state;
  late EpubBook e;
  late String path;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    final dir = await Directory.systemTemp.createTemp('tiqo_paper');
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
  tearDown(() => C.light = false);

  Book book({double at = .4}) {
    final (k, c) = e.placeAt((e.length * at).round());
    return Vault.instance.newBook()
      ..title = e.title
      ..author = e.author
      ..pages = 200
      ..page = (200 * at).round()
      ..file = path
      ..fileName = 'luz.epub'
      ..place = '$k:$c'
      ..status = BookStatus.reading;
  }

  Widget app(Widget home) => MultiProvider(
        providers: [ChangeNotifierProvider.value(value: state), ChangeNotifierProvider.value(value: Vault.instance)],
        child: MaterialApp(theme: buildTheme(Brightness.dark, C.blue, AppStyle.values.first), home: home),
      );

  Future<void> open(WidgetTester t, Book b, {Size size = const Size(400, 800)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(ReaderPage(book: b, path: path)));
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
  }

  Future<void> close(WidgetTester t) async {
    await t.pump(const Duration(seconds: 15));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  }

  int here(Book b) => e.offsetOf(readPlace(b.place)!.$1, readPlace(b.place)!.$2);

  BookScene scene(double t, {bool two = true, Size screen = const Size(1440, 900), double read = .4}) => BookScene(
        t: t,
        from: (origin: const Offset(200, 300), scale: 280, shape: BookShape(ratio: .66, depth: .12), tone: Colors.brown, face: const SizedBox(), printed: false, mark: .4, image: null),
        screen: screen,
        two: two,
        read: read,
        skin: ReaderSkin.of(PaperTone.paper),
      );

  test('al terminar de abrirse, la página del libro es justo la pantalla', () {
    for (final (two, screen) in const [(true, Size(1440, 900)), (false, Size(412, 915)), (false, Size(900, 700))]) {
      final s = scene(1, two: two, screen: screen);
      for (final p in [Offset.zero, Offset(screen.width, 0), Offset(screen.width, screen.height), screen.center(Offset.zero)]) {
        expect((MatrixUtils.transformPoint(s.sheet, p) - p).distance, lessThan(.01), reason: '$screen $p');
      }
      expect(s.window, Offset.zero & screen);
      expect(s.leaves.every((a) => a == pi), isTrue);
    }
  });

  test('al empezar, la tapa está donde estaba en la balda', () {
    final s = scene(0);
    final shelf = s.from.shape.front(280, const Offset(200, 300));
    for (final p in const [Offset.zero, Offset(184.8, 0), Offset(184.8, 280)]) {
      expect((MatrixUtils.transformPoint(s.front, p) - MatrixUtils.transformPoint(shelf, p)).distance, lessThan(.5));
    }
  });

  test('la apertura no da saltos: entre dos instantes seguidos nada se mueve de golpe', () {
    var old = scene(0);
    for (var i = 1; i <= 400; i++) {
      final s = scene(i / 400);
      expect((s.see(0, s.tall / 2) - old.see(0, old.tall / 2)).distance, lessThan(18), reason: 'lomo en $i');
      expect((s.tall - old.tall).abs(), lessThan(14), reason: 'alto en $i');
      for (var l = 0; l < s.leaves.length; l++) {
        expect((s.leaves[l] - old.leaves[l]).abs(), lessThan(.12));
      }
      old = s;
    }
  });

  test('una hoja plana no lleva ni sombra ni brillo, y una curva sí', () {
    for (final dark in [true, false]) {
      expect(sheetShade(0, dark).a, lessThan(.002));
      expect(sheetShade(pi, dark).a, lessThan(.002));
      expect(sheetShade(pi / 2, dark).a, greaterThan(.1));
    }
    final eye = Eye(at: const Offset(0, 50), pivot: 0, cy: 50, far: 1000);
    final flat = Sheet(wide: 100, tall: 100, bend: (_, _) => 0, see: eye.see);
    expect(flat.at(flat.cols, 1), offsetMoreOrLessEquals(const Offset(100, 100), epsilon: .01));
    expect(flat.cells(front: false), isEmpty);
  });

  test('cada papel se lee bien, con la app en claro y en oscuro', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (max(x, y) + .05) / (min(x, y) + .05);
    }

    for (final light in [true, false]) {
      C.light = light;
      for (final t in PaperTone.values) {
        final s = ReaderSkin.of(t);
        expect(ratio(s.ink, s.page), greaterThan(7), reason: '$t');
        for (final c in [s.soft, s.faint]) {
          expect(ratio(c, s.page), greaterThanOrEqualTo(4.5), reason: '$t');
          expect(ratio(c, s.bar), greaterThanOrEqualTo(4.5), reason: '$t barra');
        }
        for (var i = 0; i < markInks.length; i++) {
          expect(ratio(s.ink, Color.alphaBlend(markerOn(i, s.dark), s.page)), greaterThanOrEqualTo(4.5), reason: '$t rotulador $i');
        }
      }
    }
  });

  test('en un PDF las cajas de cada palabra se juntan en un trazo por línea', () {
    final l = joinLines(const [
      Rect.fromLTRB(10, 10, 40, 22),
      Rect.fromLTRB(38, 11, 80, 22),
      Rect.fromLTRB(84, 10, 120, 23),
      Rect.fromLTRB(10, 28, 60, 40),
      Rect.fromLTRB(300, 28, 340, 40),
    ]);
    expect(l, const [Rect.fromLTRB(10, 10, 120, 23), Rect.fromLTRB(10, 28, 60, 40), Rect.fromLTRB(300, 28, 340, 40)]);
  });

  test('de noche, el rotulador del PDF acaba en el mismo color que el del EPUB', () {
    for (final tone in [PaperTone.night, PaperTone.black]) {
      final page = ReaderSkin.of(tone).page;
      for (var i = 0; i < 4; i++) {
        final want = Color.alphaBlend(markerOn(i, true), page), x = beforeNight(want, tone);
        final t = tone == PaperTone.night ? const Color(0xFFDDD5C8) : const Color(0xFFDCDCE0);
        final r = (.57 * x.r - 1.43 * x.g - .14 * x.b + 1).clamp(0, 1) * t.r;
        final g = (-.43 * x.r - .43 * x.g - .14 * x.b + 1).clamp(0, 1) * t.g;
        final b = (-.43 * x.r - 1.43 * x.g + .86 * x.b + 1).clamp(0, 1) * t.b;
        expect(max(r, page.r), closeTo(want.r, .04), reason: '$tone $i');
        expect(max(g, page.g), closeTo(want.g, .04), reason: '$tone $i');
        expect(max(b, page.b), closeTo(want.b, .04), reason: '$tone $i');
      }
    }
  });

  testWidgets('la hoja sigue al dedo y cae del otro lado', (t) async {
    final b = book();
    await open(t, b);
    final was = here(b);
    final g = await t.startGesture(const Offset(370, 600));
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(-25, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    final curl = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CurlPainter);
    expect(curl, findsOneWidget);
    final p = t.widget<CustomPaint>(curl).painter! as CurlPainter;
    expect((p.two, p.tilt), (false, 1));
    expect(p.turned, inInclusiveRange(.3, .55));
    await g.up();
    await t.pumpAndSettle();
    expect(curl, findsNothing);
    expect(here(b), greaterThan(was));
    await close(t);
  });

  testWidgets('soltar pronto devuelve la hoja a su sitio', (t) async {
    final b = book();
    await open(t, b);
    final was = here(b);
    final g = await t.startGesture(const Offset(370, 200));
    for (var i = 0; i < 4; i++) {
      await g.moveBy(const Offset(-14, 0));
      await t.pump(const Duration(milliseconds: 60));
    }
    await t.pump(const Duration(milliseconds: 300));
    await g.up();
    await t.pumpAndSettle();
    expect(here(b), was);
    await close(t);
  });

  testWidgets('con ratón, el margen coge la hoja y el texto se elige', (t) async {
    final b = book();
    await open(t, b, size: const Size(1200, 800));
    final was = here(b);
    final g = await t.startGesture(const Offset(1190, 600), kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(-60, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect((t.widget<CustomPaint>(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CurlPainter)).painter! as CurlPainter).two, isTrue);
    await g.up();
    await t.pumpAndSettle();
    expect(here(b), greaterThan(was));
    expect(find.text('Copiar'), findsNothing);
    await close(t);
  });

  testWidgets('con el ratón en el margen la hoja se despega un poco, y al irse vuelve', (t) async {
    final b = book();
    await open(t, b, size: const Size(1200, 800));
    final was = here(b), curl = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CurlPainter);
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: const Offset(600, 400));
    addTearDown(g.removePointer);
    await g.moveTo(const Offset(1190, 400));
    await t.pumpAndSettle();
    expect((t.widget<CustomPaint>(curl).painter! as CurlPainter).turned, closeTo(.06, .001));
    await g.moveTo(const Offset(600, 400));
    await t.pumpAndSettle();
    expect(curl, findsNothing);
    expect(here(b), was);
    await g.moveTo(const Offset(1190, 400));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect(here(b), greaterThan(was));
    await close(t);
  });

  testWidgets('en una ventana muy baja la página cabe entera', (t) async {
    for (final size in const [Size(1200, 260), Size(700, 220), Size(640, 340)]) {
      final b = book();
      await open(t, b, size: size);
      for (final x in find.byType(CustomPaint).evaluate()) {
        final p = (x.widget as CustomPaint).painter;
        if (p == null || !'${p.runtimeType}'.contains('_SlicePainter')) continue;
        final r = t.getRect(find.byWidget(x.widget));
        expect(r.top >= 0 && r.bottom <= size.height, isTrue, reason: '$size $r');
      }
      await close(t);
    }
  });

  test('el rotulador pinta solo el tramo pedido, también al borrar', () async {
    Future<List<bool>> inked(double from, double to) async {
      final rec = ui.PictureRecorder();
      drawMarker(Canvas(rec), const [Rect.fromLTWH(10, 10, 100, 20), Rect.fromLTWH(10, 40, 100, 20)], 0, dark: false, from: from, drawn: to);
      final im = await rec.endRecording().toImage(120, 70);
      final d = (await im.toByteData())!;
      bool at(int x, int y) => d.getUint8((y * 120 + x) * 4 + 3) > 0;
      return [at(20, 20), at(100, 20), at(20, 50), at(100, 50)];
    }

    expect(await inked(0, 1), [true, true, true, true]);
    expect(await inked(0, .25), [true, false, false, false]);
    expect(await inked(0, .75), [true, true, true, false]);
    expect(await inked(.75, 1), [false, false, false, true]);
    expect(await inked(1, 1), [false, false, false, false]);
  });

  testWidgets('en deslizar no hay papel curvo', (t) async {
    const ReaderPrefs().but(curl: false).save();
    final b = book();
    await open(t, b);
    final was = here(b);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CurlPainter), findsNothing);
    await t.pumpAndSettle();
    expect(here(b), greaterThan(was));
    await close(t);
  });

  testWidgets('pasar muy deprisa no se come hojas', (t) async {
    final b = book(at: .2);
    await open(t, b);
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump(const Duration(milliseconds: 40));
    }
    await t.pumpAndSettle();
    final five = here(b);
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pumpAndSettle();
    }
    expect(here(b), lessThan(five));
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
    }
    expect(here(b), five);
    await close(t);
  });

  testWidgets('N cambia el papel, R pone la regla y G va a una página', (t) async {
    final b = book();
    await open(t, b);
    await t.sendKeyEvent(LogicalKeyboardKey.keyN);
    await t.pump(const Duration(milliseconds: 200));
    expect(ReaderPrefs.load().tone, PaperTone.paper);
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.keyR);
    await t.pumpAndSettle();
    expect(find.byType(ReadingRuler), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.keyR);
    await t.pumpAndSettle();
    expect(find.byType(ReadingRuler), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.keyG);
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText).last, '150');
    await t.tap(find.text('Ir'));
    await t.pumpAndSettle();
    expect(here(b) / e.length, closeTo(.745, .06));
    await close(t);
  });

  testWidgets('el panel ofrece los cinco papeles y las formas de leer', (t) async {
    ReaderPrefs p = const ReaderPrefs();
    await t.pumpWidget(app(Scaffold(body: SingleChildScrollView(child: SizedBox(width: 344, child: StatefulBuilder(builder: (_, set) => TypePanel(prefs: p, pdf: false, onChanged: (n) => set(() => p = n))))))));
    for (final n in ['Auto', 'Claro', 'Sepia', 'Noche', 'Negro']) {
      expect(find.text(n), findsOneWidget);
    }
    expect((p.curl, p.scroll), (true, false));
    await t.tap(find.text('Deslizar'));
    await t.pumpAndSettle();
    expect((p.curl, p.scroll), (false, false));
    await t.tap(find.text('Hacia abajo'));
    await t.pumpAndSettle();
    expect((p.curl, p.scroll), (false, true));
    await t.tap(find.text('Libro abierto'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hoja'));
    await t.pumpAndSettle();
    expect((p.curl, p.scroll), (true, false));
    expect(t.takeException(), isNull);
  });

  testWidgets('tocar un subrayado deja cambiarle el color y borrarlo', (t) async {
    final b = book();
    final (k, _) = readPlace(b.place)!;
    var at = k;
    while (e.blocks[at].text.length < 80) {
      at++;
    }
    b.place = '$at:0';
    b.marks = [ReadMark(block: at, char: 0, endBlock: at, endChar: e.blocks[at].text.length, text: e.blocks[at].text).toJson()];
    await open(t, b);
    Offset? spot;
    for (var y = 60.0; y < 500 && spot == null; y += 14) {
      await t.tapAt(Offset(200, y));
      await t.pumpAndSettle();
      if (find.byTooltip('Quitar subrayado').evaluate().isNotEmpty) spot = Offset(200, y);
    }
    expect(spot, isNotNull);
    await t.tap(find.bySemanticsLabel('Subrayar').at(3));
    await t.pumpAndSettle();
    expect(marksOf(b).single.ink, 3);
    await t.tapAt(spot!);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Quitar subrayado'));
    await t.pumpAndSettle();
    expect(b.marks, isEmpty);
    await close(t);
  });

  testWidgets('todo lo subrayado pasa a la nota una sola vez, por capítulos', (t) async {
    final b = book();
    b.marks = [
      ReadMark(block: 9, char: 0, endBlock: 9, endChar: 12, text: 'Segundo trozo', ink: 1, chapter: 'Capítulo 2').toJson(),
      ReadMark(block: 3, char: 0, endBlock: 3, endChar: 12, text: 'Primer trozo', note: 'Entra en el examen', chapter: 'Capítulo 1').toJson(),
      ReadMark(flag: true, block: 4, text: 'Un marcador', chapter: 'Capítulo 1').toJson(),
    ];
    await open(t, b, size: const Size(1200, 800));
    if (find.byTooltip('Índice').hitTestable().evaluate().isEmpty) {
      await t.tapAt(const Offset(600, 400));
      await t.pumpAndSettle();
    }
    await t.tap(find.byTooltip('Índice'));
    await t.pumpAndSettle();
    await t.tap(find.text('Subrayado'));
    await t.pumpAndSettle();
    expect(find.text('2 subrayados · 1 marcador'), findsOneWidget);
    await t.tap(find.text('Todo a la nota del libro'));
    await t.pumpAndSettle();
    final body = Vault.instance.notes[b.noteId]!.body;
    expect(body, contains('### Capítulo 1'));
    expect(body.indexOf('Primer trozo'), lessThan(body.indexOf('Segundo trozo')));
    expect(body, contains('Entra en el examen'));
    expect(body, isNot(contains('Un marcador')));
    await t.tap(find.text('Todo a la nota del libro'));
    await t.pumpAndSettle();
    expect(Vault.instance.notes[b.noteId]!.body, body);
    await close(t);
  });

  testWidgets('un libro sin archivo se abre en blanco, y en papel va directo a la página', (t) async {
    t.view.physicalSize = const Size(1200, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final b = Vault.instance.newBook()
      ..title = 'En papel'
      ..pages = 200;
    await t.pumpWidget(app(const Scaffold(body: SizedBox.expand())));
    final at = t.element(find.byType(SizedBox).first);
    tapBook(at, b);
    await t.pumpAndSettle();
    expect(find.byType(ReaderPage), findsNothing);
    expect(find.text('Este libro aún no tiene páginas aquí'), findsOneWidget);
    expect(find.text('Añadir el archivo para leerlo aquí'), findsOneWidget);
    await t.tap(find.text('Lo leo en papel'));
    await t.pumpAndSettle();
    expect(find.textContaining('desde ahí empiezo a contar'), findsOneWidget);
    await t.enterText(find.byType(TextField), '42');
    await t.tap(find.text('Apuntar página'));
    await t.pumpAndSettle();
    expect((b.page, b.format, b.status, b.log.isEmpty), (42, 'paper', BookStatus.reading, true));
    expect(find.textContaining('Cuento desde la página 42'), findsOneWidget);
    await t.tap(find.byTooltip('Cerrar el libro'));
    await t.pumpAndSettle();

    b.log[dayKey(DateTime.now().subtract(const Duration(days: 1)))] = 12;
    tapBook(at, b);
    await t.pumpAndSettle();
    expect(find.text('Lo leo en papel'), findsNothing);
    await t.enterText(find.byType(TextField), '60');
    await t.tap(find.text('Apuntar página'));
    await t.pumpAndSettle();
    expect((b.page, b.log[dayKey(DateTime.now())]), (60, 18));
    expect(find.text('15 páginas'), findsOneWidget);
    expect(find.text('Últimos 7 días'), findsNothing);
    expect(find.text('Leer'), findsNothing);

    await t.enterText(find.byType(TextField), '200');
    await t.tap(find.text('Apuntar página'));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(b.status, BookStatus.finished);
    await close(t);
  });

  testWidgets('la hoja en blanco cabe en un móvil estrecho con letra grande', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final b = Vault.instance.newBook()..title = 'Un título larguísimo que no cabe en una sola línea de la hoja';
    await t.pumpWidget(app(const Scaffold(body: SizedBox.expand())));
    openBlank(t.element(find.byType(SizedBox).first), b);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Lo leo en papel'));
    await t.tap(find.text('Lo leo en papel'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final now = DateTime.now();
    b
      ..pages = 1200
      ..page = 640
      ..log.addAll({for (var i = 0; i < 20; i++) dayKey(now.subtract(Duration(days: i))): 90 + i * 3});
    Navigator.pop(t.element(find.byType(BlankBook)));
    await t.pumpAndSettle();
    openBlank(t.element(find.byType(SizedBox).first), b);
    await t.pumpAndSettle();
    expect(find.text('Tu mejor día'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });
}
