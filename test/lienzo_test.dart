import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdraw/markdraw.dart' as md;
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/canvas/canvas_view.dart';
import 'package:tiqo/ui/canvas/draw_board.dart';
import 'package:tiqo/ui/canvas/draw_kit.dart';
import 'package:tiqo/ui/canvas/draw_library.dart';
import 'package:tiqo/ui/canvas/draw_panel.dart';
import 'package:tiqo/ui/canvas/sketch_folder.dart';

String box({double x = 300, double y = 200, double angle = 0}) => jsonEncode({
      'type': 'excalidraw', 'version': 2, 'source': 't', //
      'elements': [
        {
          'id': 'caja', 'type': 'rectangle', 'x': x, 'y': y, 'width': 160, 'height': 90, 'angle': angle, 'strokeColor': '#e03131', 'backgroundColor': '#a5d8ff', //
          'fillStyle': 'solid', 'strokeWidth': 2, 'strokeStyle': 'solid', 'roughness': 0, 'opacity': 100, 'groupIds': [], 'frameId': null, 'index': 'a0', //
          'roundness': null, 'seed': 7, 'version': 1, 'versionNonce': 1, 'isDeleted': false, 'boundElements': [], 'updated': 1, 'link': null, 'locked': false,
        },
      ],
      'appState': {'viewBackgroundColor': '#ffffff'}, 'files': {},
    });

void main() {
  final v = Vault.instance;
  late final AppState st;
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_lienzo');
    st = await AppState.load(path: dir.path);
    await v.load();
  });
  setUp(() {
    v.sketches.clear();
    v.setSketchFolders([]);
    st.setSetting('canvasGrid', true);
    st.setSetting('sketchShapes', '');
  });

  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  Future<void> open(WidgetTester t, Widget w, {Size size = const Size(1200, 800)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: v), ChangeNotifierProvider.value(value: st)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, st.accent, st.style), home: Scaffold(body: w)),
    ));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }

  md.MarkdrawController ctl(WidgetTester t) => t.widget<md.MarkdrawEditor>(find.byType(md.MarkdrawEditor)).controller!;
  Offset canvas(WidgetTester t) => t.getTopLeft(find.byType(md.EditorCanvas));
  List<md.Element> alive(WidgetTester t) => ctl(t).editorState.scene.activeElements;

  for (final grid in [true, false]) {
    testWidgets('un lienzo se arrastra a una carpeta y se deshace (${grid ? 'cuadrícula' : 'lista'})', (t) async {
      st.setSetting('canvasGrid', grid);
      v.setSketchFolders(['Clase']);
      final s = v.newSketch(title: 'Célula', scene: box());
      final when = s.updated;
      await open(t, const CanvasView());
      final g = await t.startGesture(t.getCenter(find.text('Célula')), kind: PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 40));
      await g.moveBy(const Offset(12, 12));
      await t.pump(const Duration(milliseconds: 40));
      final to = t.getCenter(find.byType(grid ? SketchFolder : SketchFolderRow));
      await g.moveTo(to);
      await t.pump(const Duration(milliseconds: 40));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Suéltalo aquí'), findsOneWidget);
      await g.up();
      await t.pump(const Duration(milliseconds: 600));
      expect(s.folder, 'Clase');
      expect(s.updated, when);
      expect(find.text('Célula'), findsNothing);
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.text('Deshacer'));
      await t.pump(const Duration(milliseconds: 600));
      expect(s.folder, '');
      expect(find.text('Célula'), findsOneWidget);
      await close(t);
    }, variant: linux);
  }

  testWidgets('se entra en la carpeta, se crea dentro y se sale', (t) async {
    v.setSketchFolders(['Clase']);
    v.newSketch(title: 'Suelto');
    v.newSketch(title: 'De clase', folder: 'Clase');
    await open(t, const CanvasView());
    expect(find.text('De clase'), findsNothing);
    await t.tap(find.byType(SketchFolder));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('De clase'), findsOneWidget);
    expect(find.text('Suelto'), findsNothing);
    await t.tap(find.byTooltip('Salir de la carpeta'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Suelto'), findsOneWidget);
    await t.tap(find.byType(SketchFolder));
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Nuevo lienzo'));
    await t.pump(const Duration(seconds: 1));
    expect(v.sketches.values.where((s) => s.folder == 'Clase').length, 2);
    await close(t);
  }, variant: linux);

  testWidgets('abrir y cerrar no toca lo guardado', (t) async {
    final s = v.newSketch(scene: box());
    final before = s.scene, when = s.updated;
    await open(t, DrawBoard(sketch: s, onBack: () {}));
    await close(t);
    expect(s.scene, before);
    expect(s.updated, when);
  }, variant: linux);

  testWidgets('un dibujo que queda fuera se trae a la vista', (t) async {
    await open(t, DrawBoard(sketch: v.newSketch(scene: box(x: 4000, y: 3000)), onBack: () {}));
    final c = ctl(t), seen = c.editorState.viewport.visibleRect(c.lastCanvasSize!);
    expect(seen.contains(const Offset(4000, 3000)), isTrue);
    expect(c.editorState.viewport.zoom, 1);
    await close(t);
  }, variant: linux);

  testWidgets('el botón derecho abre el menú y no dibuja', (t) async {
    await open(t, DrawBoard(sketch: v.newSketch(scene: box()), onBack: () {}));
    await t.sendKeyEvent(LogicalKeyboardKey.keyP);
    await t.pump();
    await t.tapAt(canvas(t) + const Offset(380, 245), buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 500));
    expect(alive(t).length, 1);
    expect(ctl(t).selectedElements.length, 1);
    expect(find.text('Duplicar'), findsOneWidget);
    await t.tap(find.text('Duplicar'));
    await t.pump(const Duration(milliseconds: 500));
    expect(alive(t).length, 2);
    await close(t);
  }, variant: linux);

  testWidgets('dos dedos acercan y mueven, no dibujan', (t) async {
    await open(t, DrawBoard(sketch: v.newSketch(scene: box()), onBack: () {}), size: const Size(412, 915));
    final c = ctl(t)..switchTool(md.ToolType.freedraw);
    await t.pump();
    final o = canvas(t), was = c.editorState.viewport;
    final a = await t.startGesture(o + const Offset(120, 200), pointer: 1);
    await a.moveBy(const Offset(4, 4));
    await t.pump(const Duration(milliseconds: 16));
    final b = await t.startGesture(o + const Offset(260, 200), pointer: 2);
    await t.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 8; i++) {
      await a.moveBy(const Offset(0, 20));
      await b.moveBy(const Offset(0, 20));
      await t.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await t.pump(const Duration(milliseconds: 100));
    expect(alive(t).length, 1);
    expect(c.editorState.viewport.offset.dy, lessThan(was.offset.dy - 60));
    expect(c.editorState.viewport.zoom, closeTo(was.zoom, .1));
    await close(t);
  });

  testWidgets('el panel sale con lo seleccionado, cambia el trazo y la opacidad es un solo paso', (t) async {
    await open(t, DrawBoard(sketch: v.newSketch(scene: box()), onBack: () {}));
    expect(find.byType(StyleFields), findsNothing);
    ctl(t).applyResult(md.SetSelectionResult({const md.ElementId('caja')}));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Rectángulo'), findsOneWidget);
    await t.tap(find.byTooltip('Verde'));
    await t.pump(const Duration(milliseconds: 300));
    expect(alive(t).first.strokeColor, '#2f9e44');
    final g = await t.startGesture(t.getCenter(find.byType(Slider)));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(-8, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await t.pump(const Duration(milliseconds: 300));
    expect(alive(t).first.opacity, lessThan(.8));
    ctl(t).undo();
    expect(alive(t).first.opacity, 1);
    expect(alive(t).first.strokeColor, '#2f9e44');
    await close(t);
  }, variant: linux);

  testWidgets('las formas guardadas siguen en otro lienzo, y borrarlas se deshace', (t) async {
    await open(t, DrawBoard(sketch: v.newSketch(scene: box()), onBack: () {}));
    ctl(t).applyResult(md.SetSelectionResult({const md.ElementId('caja')}));
    await t.pump(const Duration(milliseconds: 400));
    saveShape(ctl(t));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(ShapeThumb), findsOneWidget);
    await close(t);
    await open(t, DrawBoard(key: UniqueKey(), sketch: v.newSketch(), onBack: () {}));
    final c = ctl(t);
    expect(c.libraryItems.map((i) => i.name), ['Rectángulo']);
    c.showLibraryPanel = true;
    await t.pump(const Duration(milliseconds: 500));
    await t.tapAt(t.getCenter(find.byType(ShapeThumb)), buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Borrar'));
    await t.pump(const Duration(milliseconds: 500));
    expect(c.libraryItems, isEmpty);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.text('Deshacer'));
    await t.pump(const Duration(milliseconds: 500));
    expect(c.libraryItems.length, 1);
    await close(t);
  }, variant: linux);

  testWidgets('la miniatura sale al cerrar, lleva las imágenes y se vacía con el dibujo', (t) async {
    final s = v.newSketch(scene: box());
    await open(t, DrawBoard(sketch: s, onBack: () {}));
    final c = ctl(t);
    await t.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawColor(const Color(0xFF00FF00), BlendMode.src);
      final img = await rec.endRecording().toImage(80, 80);
      final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      await c.importImage(png, 'verde.png', c.room);
      c.resolveImages();
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pump();
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    expect(s.thumb, isNotNull);
    await t.runAsync(() async {
      final img = await decodeImageFromList(base64Decode(s.thumb!));
      final px = (await img.toByteData())!.buffer.asUint8List();
      var green = 0;
      for (var i = 0; i < px.length; i += 4) {
        if (px[i] < 40 && px[i + 1] > 220 && px[i + 2] < 40) green++;
      }
      expect(green, greaterThan(1000));
    });
    await open(t, DrawBoard(key: UniqueKey(), sketch: s, onBack: () {}));
    ctl(t).resetCanvas();
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    expect(s.thumb, isNull);
    await close(t);
  }, variant: linux);

  testWidgets('con el dibujo borrado desde fuera, cerrar no lo resucita', (t) async {
    final s = v.newSketch(scene: box());
    await open(t, DrawBoard(sketch: s, onBack: () {}));
    ctl(t).canvasBackgroundColor = '#fffce8';
    v.deleteSketch(s);
    await close(t);
    expect(v.sketches, isEmpty);
  }, variant: linux);

  testWidgets('dibujar no rehace los paneles', (t) async {
    await open(t, DrawBoard(sketch: v.newSketch(), onBack: () {}));
    final c = ctl(t)..switchTool(md.ToolType.freedraw);
    await t.pump(const Duration(milliseconds: 500));
    final panel = t.widget(find.byType(StyleFields));
    final o = canvas(t), g = await t.startGesture(o + const Offset(500, 200), kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(9, 5));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(identical(t.widget(find.byType(StyleFields)), panel), isTrue);
    await g.up();
    await t.pump();
    expect(c.editorState.scene.activeElements.length, 1);
    await close(t);
  }, variant: linux);

  test('una flecha dibujada hacia la izquierda cabe entera en su miniatura', () {
    final a = md.ArrowElement(id: const md.ElementId('atras'), x: 300, y: 80, width: 200, height: 40, points: const [md.Point(0, 0), md.Point(-200, 40)]);
    final b = md.ExportBounds.compute(md.Scene().addElement(a), padding: 0)!;
    expect((b.left, b.top, b.size.width, b.size.height), (100, 80, 200, 40));
  });

  test('lo girado cabe en la imagen y los colores van y vuelven del papel oscuro', () {
    final scene = md.Scene().addElement(md.RectangleElement(id: const md.ElementId('r'), x: 0, y: 0, width: 200, height: 20, angle: 1.5707963));
    final b = md.ExportBounds.compute(scene, padding: 0)!;
    expect(b.size.height, closeTo(200, 1));
    md.ExTheme.dark = true;
    for (final h in strokeInks) {
      final a = md.parseColor(h), z = md.parseColor(savedFromPaper(seenOnPaper(h)));
      expect((a.r - z.r).abs() + (a.g - z.g).abs() + (a.b - z.b).abs(), lessThan(.5), reason: h);
    }
    md.ExTheme.dark = false;
  });
}
