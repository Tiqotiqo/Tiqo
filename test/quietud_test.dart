import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderDecoratedBox;
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/native/drag_zone.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/calendar/calendar_view.dart';
import 'package:tiqo/ui/calendar/calendars_dialog.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/pickers.dart';
import 'package:tiqo/ui/tasks/due_picker.dart';

void main() {
  late AppState s;
  final when = DateTime(2026, 12, 23, 20);
  const screen = Size(1920, 1080);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_quieto')).path);
  });

  Map<RenderBox, Rect> boxes() {
    final out = <RenderBox, Rect>{};
    void visit(Element e) {
      if (e is RenderObjectElement && e.renderObject is RenderBox) {
        final r = e.renderObject as RenderBox;
        if (r.attached && r.hasSize) out[r] = MatrixUtils.transformRect(r.getTransformTo(null), Offset.zero & r.size);
      }
      e.visitChildren(visit);
    }

    visit(WidgetsBinding.instance.rootElement!);
    return out;
  }

  Future<void> still(WidgetTester t, String what) async {
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    final was = boxes();
    var asked = 0;
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
      if (SchedulerBinding.instance.hasScheduledFrame) asked++;
      final now = boxes();
      expect(now.length, was.length, reason: '$what: aparece o desaparece algo en el cuadro $i');
      for (final e in now.entries) {
        expect(e.value, was[e.key], reason: '$what: se mueve ${e.key.debugCreator} en el cuadro $i');
      }
    }
    expect(SchedulerBinding.instance.transientCallbackCount, 0, reason: '$what: queda una animación viva');
    expect(asked, lessThanOrEqualTo(3), reason: '$what: solo el cursor de texto puede pedir cuadros');
    expect(t.takeException(), isNull);
  }

  void onPixel(WidgetTester t, String what) {
    for (final f in t.renderObjectList<RenderBox>(find.byWidgetPredicate((w) => w is DecoratedBox && w.position == DecorationPosition.background))) {
      final d = (f as RenderDecoratedBox).decoration;
      final shadow = d is ShapeDecoration ? d.shadows : (d is BoxDecoration ? d.boxShadow : null);
      if (shadow == null || shadow.isEmpty || f.size.width < 150) continue;
      final at = f.localToGlobal(Offset.zero);
      expect(at, Offset(at.dx.roundToDouble(), at.dy.roundToDouble()), reason: '$what: cae en medio píxel');
      return;
    }
    fail('$what: no se encuentra su caja');
  }

  void quiet(String what, void Function(BuildContext c) open) => testWidgets('$what se queda quieto', (t) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        AsciiMotion.enabled = true;
        t.view
          ..physicalSize = screen
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        late BuildContext c;
        await t.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: s),
            ChangeNotifierProvider.value(value: Nav.instance),
            ChangeNotifierProvider.value(value: Wallpaper.instance),
          ],
          child: MaterialApp(home: Scaffold(body: Builder(builder: (x) {
            c = x;
            return const SizedBox.expand();
          }))),
        ));
        open(c);
        await still(t, what);
        onPixel(t, what);
        final m = await t.createGesture(kind: PointerDeviceKind.mouse);
        await m.addPointer(location: Offset.zero);
        for (final at in [screen.center(Offset.zero), screen.center(const Offset(-90, -120)), screen.center(const Offset(60, 180))]) {
          await m.moveTo(at);
          await still(t, '$what con el ratón en $at');
        }
        await m.removePointer();
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      });

  quiet('Horario', (c) => pickDue(c, due: when, hasTime: true, duration: 30, reminders: const [10]));
  quiet('Nuevo evento', (c) => editEvent(c, start: when));
  quiet('Nuevo en un hueco', (c) => showNewAt(c, when, near: const Rect.fromLTWH(1100, 420, 300, 46.3)));
  quiet('Elegir día', (c) => pickDateSq(context: c, firstDate: DateTime(2000), lastDate: DateTime(2100)));
  quiet('Elegir hora', (c) => pickTimeSq(context: c, initialTime: const TimeOfDay(hour: 9, minute: 0)));
  quiet('Repetir', (c) => pickRecurrence(c, null, when));
  quiet('Menú', (c) => menuAt<int>(c, screen.center(const Offset(-90, -120)), [for (var i = 0; i < 20; i++) MenuOpt(i, 'Opción $i', selected: i == 6)]));
  quiet('Diálogo largo', (c) => showSqDialog<void>(c, scroll: true, builder: (_) => Column(children: [for (var i = 0; i < 60; i++) SizedBox(width: 300, height: 33.3, child: Text('$i'))])));
  quiet('Diálogo impar', (c) => showSqDialog<void>(c, builder: (_) => const Padding(padding: EdgeInsets.all(20), child: SizedBox(height: 260.4, child: TextField(autofocus: true)))));

  testWidgets('la carga no sale en una espera corta y con menos movimiento se queda quieta', (t) async {
    AsciiMotion.enabled = true;
    s.setSettingQuiet('reduceMotion', true);
    await t.pumpWidget(const MaterialApp(home: Center(child: BlockLoader.page(color: Color(0xFF88AACC)))));
    final size = t.getSize(find.byType(BlockLoader)), paint = find.descendant(of: find.byType(BlockLoader), matching: find.byType(CustomPaint));
    await t.pump(BlockLoader.after - const Duration(milliseconds: 40));
    expect(paint, isNot(paints..path()));
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(paint, paints..path());
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    expect(t.getSize(find.byType(BlockLoader)), size);
    s.setSettingQuiet('reduceMotion', false);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const MaterialApp(home: Center(child: BlockLoader(color: Color(0xFF88AACC)))));
    await t.pump(const Duration(seconds: 1));
    expect(SchedulerBinding.instance.transientCallbackCount, 1);
    await t.pumpWidget(const SizedBox());
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets('las esquinas de la ventana se vacían solo cuando toca', (t) async {
    addTearDown(() => NativeWindow.corner.value = 0);
    final cut = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CornerCut);
    await t.pumpWidget(const WindowCorners(child: ColoredBox(color: Color(0xFF123456))));
    expect(cut, findsNothing);
    NativeWindow.corner.value = 14;
    await t.pump();
    final p = t.widget<CustomPaint>(cut);
    expect((p.painter! as CornerCut).r, 14);
    expect(p.willChange, isTrue);
    NativeWindow.corner.value = 0;
    await t.pump();
    expect(cut, findsNothing);
  }, skip: !Platform.isLinux);
}
