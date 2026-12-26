import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/pdf_writer.dart';
import 'package:tiqo/ui/files/files_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart' show NoteNav;
import 'package:tiqo/ui/files/pdf_edit.dart';
import 'package:tiqo/ui/files/pdf_marks.dart';

Uint8List _pdf([int pages = 2]) {
  final w = PdfWriter(title: 'x');
  for (var i = 0; i < pages; i++) {
    w.addPage(rgb: Uint8List.fromList(List.filled(12, 255)), w: 2, h: 2, x: 0, y: 0, width: 100, height: 100);
  }
  return w.close();
}

void main() {
  final lib = '${Platform.environment['HOME']}/.local/share/tiqotiqo-app/lib/libpdfium.so';
  final hasLib = File(lib).existsSync();
  if (hasLib) Pdfrx.pdfiumModulePath = lib;
  late Directory dir;
  late AppState s;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = await Directory.systemTemp.createTemp('tiqo_pdf');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
    await Lang.apply('es');
  });

  Future<PdfInk> open(WidgetTester t, Uint8List bytes) async {
    t.view.physicalSize = const Size(1200, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: Nav.instance), ChangeNotifierProvider.value(value: Vault.instance), ChangeNotifierProvider.value(value: NoteNav.instance)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, s.accent, s.style), home: Scaffold(body: FileViewer(name: 'x.pdf', bytes: bytes, onBack: () {}))),
    ));
    for (var i = 0; i < 150 && find.byType(PdfEditLayer).evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 50));
    }
    return t.widget<PdfEditLayer>(find.byType(PdfEditLayer)).ink;
  }

  Future<void> key(WidgetTester t, LogicalKeyboardKey k, {bool ctrl = false, bool shift = false}) async {
    if (ctrl) await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(k);
    if (shift) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    if (ctrl) await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }

  final field = find.byKey(const ValueKey('pdf-text'));

  for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
    testWidgets('texto: escribir, mover, agrandar, editar, duplicar y borrar (${kind.name})', skip: !hasLib, (t) async {
      MarkBook.forget();
      final bytes = _pdf(kind == PointerDeviceKind.mouse ? 2 : 3);
      final ink = await open(t, bytes);
      Offset at() => t.getCenter(find.byType(PdfEditLayer));
      ink.useTool(MarkKind.text);
      await t.pump();
      expect(find.textContaining('donde quieras escribir'), findsOneWidget);
      final o = at();
      await t.tapAt(o, kind: kind);
      await t.pump();
      expect(field, findsOneWidget);
      await t.enterText(field, 'Hola mundo');
      await t.pump();
      await t.tapAt(o + const Offset(0, 200), kind: kind);
      await t.pump(const Duration(milliseconds: 500));
      expect(field, findsNothing);
      final a = ink.book.marks.single;
      expect(a.text, 'Hola mundo');

      final inside = o + const Offset(20, 0);
      await t.tapAt(inside, kind: kind);
      await t.pump(const Duration(milliseconds: 500));
      expect(ink.picked?.id, a.id);
      await t.dragFrom(inside, const Offset(80, 60), kind: kind);
      await t.pump(const Duration(milliseconds: 500));
      final b = ink.book.marks.single;
      expect(b.rect.left, greaterThan(a.rect.left + 20));
      expect(b.rect.top, greaterThan(a.rect.top + 15));
      expect(b.rect.width, closeTo(a.rect.width, .01));

      final k = t.widget<PdfEditLayer>(find.byType(PdfEditLayer)).pdf;
      Offset screen(Offset p, int page) {
        final r = MatrixUtils.transformRect(k.value, k.layout.pageLayouts[page - 1]);
        return t.getTopLeft(find.byType(PdfEditLayer)) + r.topLeft + p * (r.height / k.pages[page - 1].height);
      }

      await t.dragFrom(screen(b.rect.bottomRight, b.page) + const Offset(4, 4), const Offset(90, 30), kind: kind);
      await t.pump(const Duration(milliseconds: 500));
      final c = ink.book.marks.single;
      expect(c.size, greaterThan(b.size + 2));
      expect(c.rect.topLeft, offsetMoreOrLessEquals(b.rect.topLeft, epsilon: .1));

      final mid = screen(c.rect.center, c.page);
      await t.tapAt(mid, kind: kind);
      await t.pump(const Duration(milliseconds: 60));
      await t.tapAt(mid, kind: kind);
      await t.pump();
      expect(field, findsOneWidget);
      await t.enterText(field, 'Otra cosa');
      await key(t, LogicalKeyboardKey.escape);
      expect(ink.book.marks.single.text, 'Otra cosa');
      expect(ink.picked, isNotNull);

      await key(t, LogicalKeyboardKey.keyD, ctrl: true);
      expect(ink.book.marks, hasLength(2));
      await key(t, LogicalKeyboardKey.arrowRight, shift: true);
      await key(t, LogicalKeyboardKey.delete);
      expect(ink.book.marks, hasLength(1));
      for (var i = 0; i < 7; i++) {
        await key(t, LogicalKeyboardKey.keyZ, ctrl: true);
      }
      expect(ink.book.marks, isEmpty);
      await key(t, LogicalKeyboardKey.keyZ, ctrl: true, shift: true);
      expect(ink.book.marks.single.text, 'Hola mundo');
      await close(t);

      MarkBook.forget();
      expect(MarkBook.of(bytes).marks.single.text, 'Hola mundo');
    });
  }

  testWidgets('subrayar, dibujar y enmarcar; se mueven y cambian de tamaño', skip: !hasLib, (t) async {
    MarkBook.forget();
    final ink = await open(t, _pdf(4));
    final o = t.getCenter(find.byType(PdfEditLayer));
    for (final (i, k) in [MarkKind.box, MarkKind.ink, MarkKind.frame].indexed) {
      ink.useTool(k);
      await t.pump();
      await t.dragFrom(o + Offset(-100, -150.0 + i * 90), const Offset(120, 50), kind: PointerDeviceKind.mouse);
      await t.pump();
    }
    expect([for (final m in ink.book.marks) m.kind], [MarkKind.box, MarkKind.ink, MarkKind.frame]);
    ink.useTool(null);
    ink.pick(ink.book.marks.first.id);
    await t.pump();
    final was = ink.picked!;
    await t.dragFrom(o + const Offset(-40, -125), const Offset(30, 0), kind: PointerDeviceKind.mouse);
    await t.pump();
    expect(ink.picked!.rect.left, greaterThan(was.rect.left + 5));
    expect(ink.picked!.rect.size.width, closeTo(was.rect.width, .01));
    ink.paint(markColors[2]);
    expect(ink.picked!.color, markColors[2]);
    await close(t);
  });

  testWidgets('buscando en el PDF, Supr y Ctrl+Z son del buscador', skip: !hasLib, (t) async {
    MarkBook.forget();
    final ink = await open(t, _pdf(5));
    ink.book.put(PdfMark(id: 1, page: 1, kind: MarkKind.box, rect: const Rect.fromLTWH(10, 10, 50, 20), color: markColors[0]));
    ink.pick(1);
    await t.pump();
    await t.tap(find.byTooltip('Buscar (Ctrl+F)'));
    await t.pump(const Duration(milliseconds: 300));
    await key(t, LogicalKeyboardKey.delete);
    await key(t, LogicalKeyboardKey.keyZ, ctrl: true);
    expect(ink.book.marks, hasLength(1));
    await close(t);
  });

  test('lo guardado va y vuelve, y lo raro no rompe', () {
    final m = PdfMark.stroke(2, const [Offset(10, 10), Offset(20, 30), Offset(40, 15)], inkColors[1]);
    final b = PdfMark.fromJson(jsonDecode(jsonEncode(m.toJson())))!;
    expect((b.page, b.kind, b.color, b.points.length), (2, MarkKind.ink, inkColors[1], 3));
    expect(b.rect, m.rect);
    expect(PdfMark.fromJson({'k': 'xx'}), isNull);
    expect(PdfMark.fromJson(null), isNull);
  });
}
