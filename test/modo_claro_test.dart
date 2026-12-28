import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show Intl;
import 'package:provider/provider.dart';
import 'package:tiqo/app/dock.dart';
import 'package:tiqo/app/look.dart';
import 'package:tiqo/app/look_curtain.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/mobile/m_kit.dart';
import 'package:tiqo/mobile/m_sheet.dart';
import 'package:tiqo/mobile/m_widgets.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/calendar/blocks.dart';
import 'package:tiqo/ui/calendar/calendar_view.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/settings/look_picker.dart';
import 'package:tiqo/ui/settings/settings_view.dart';

AppState? _state;

Future<AppState> _load() async {
  if (_state != null) return _state!;
  AsciiMotion.enabled = false;
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  final dir = await Directory.systemTemp.createTemp('tiqo_claro');
  final s = _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(s);
  return s;
}

Future<AppState> _boot(WidgetTester t, Dest d, {Size size = const Size(400, 860), CalMode? mode, String? sec}) async {
  late AppState s;
  await t.runAsync(() async => s = await _load());
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  CalendarView.debugMode = mode;
  SettingsView.debugSec = sec;
  addTearDown(() {
    CalendarView.debugMode = null;
    SettingsView.debugSec = null;
    s.setSettingQuiet('look', 'dark');
    C.light = false;
  });
  Nav.instance.dest = d;
  Nav.instance.openTask = null;
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: s),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ],
    child: const TiqoApp(),
  ));
  await _calm(t);
  return s;
}

Future<void> _calm(WidgetTester t, [int n = 15]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _back(WidgetTester t, String method, [double progress = 0]) async {
  final data = const StandardMethodCodec().encodeMethodCall(MethodCall(method, method.startsWith('c') ? null : <String, Object?>{'touchOffset': [5.0, 300.0], 'progress': progress, 'swipeEdge': 0}));
  await t.binding.defaultBinaryMessenger.handlePlatformMessage('flutter/backgesture', data, (_) {});
  await t.pump();
}

void main() {
  testWidgets('tocar Claro en Apariencia cambia toda la app con una transición y sin perder el sitio', (t) async {
    await _boot(t, Dest.settings, sec: 'apariencia');
    expect(find.byType(LookMini), findsNWidgets(4));
    expect(C.light, isFalse);
    await t.tap(find.text('Claro'));
    await t.pump();
    expect(C.light, isTrue);
    expect(Look.mode, LookMode.light);
    final curtain = t.state<LookCurtainState>(find.byType(LookCurtain));
    expect(curtain.running, isTrue);
    expect(Theme.of(t.element(find.byType(LookPicker))).brightness, Brightness.light);
    expect(find.text('Claro'), findsOneWidget);
    await _calm(t);
    expect(curtain.running, isFalse);
    expect(t.takeException(), null);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('con Sistema, la app sigue al móvil', (t) async {
    await _boot(t, Dest.today);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await _calm(t, 6);
    expect(C.light, isFalse, reason: 'con Oscuro elegido manda la app');
    Look.set(LookMode.system);
    await _calm(t, 8);
    expect(C.light, isTrue);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await _calm(t, 8);
    expect(C.light, isFalse);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('en claro, los iconos de las barras del sistema son oscuros', (t) async {
    await _boot(t, Dest.today);
    SystemUiOverlayStyle style() => t.widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(find.byType(AnnotatedRegion<SystemUiOverlayStyle>)).first.value;
    expect(style().statusBarIconBrightness, Brightness.light);
    Look.flip();
    await _calm(t, 8);
    expect(style().statusBarIconBrightness, Brightness.dark);
    expect(style().systemNavigationBarIconBrightness, Brightness.dark);
    await t.pump(const Duration(seconds: 8));
  });

  for (final (name, under) in [('negro', Colors.black), ('blanco', Colors.white), ('rojo', Color(0xFFB00020))]) {
    testWidgets('el cristal claro deja leer los iconos sobre $name', (t) async {
      C.light = true;
      addTearDown(() => C.light = false);
      final key = GlobalKey();
      await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 300,
              height: 160,
              child: Stack(children: [
                Positioned.fill(child: ColoredBox(color: under)),
                const Center(child: DockGlass(width: 220, height: 58, child: SizedBox.expand())),
              ]),
            ),
          ),
        ),
      ));
      late Color px;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        final b = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final i = (80 * 300 + 150) * 4;
        px = Color.fromARGB(255, b.getUint8(i), b.getUint8(i + 1), b.getUint8(i + 2));
      });
      final ink = Color.alphaBlend(Lt.text.withValues(alpha: .74), px);
      final ratio = (px.computeLuminance() + .05) / (ink.computeLuminance() + .05);
      expect(ratio, greaterThan(3), reason: '$px');
    });
  }

  test('una columna estrecha nunca corta letras: parte por sílabas o abrevia', () {
    double wide(String s) => s.length * 6;
    expect(narrowLines('Llamar a Ana', 40, 3, wide), ['Llamar', 'a Ana']);
    expect(narrowLines('Matemáticas', 40, 3, wide), ['Mate-', 'máti-', 'cas']);
    expect(narrowLines('Matemáticas', 40, 1, wide), ['Matem.']);
    for (final w in ['Entregar práctica', 'Terminar la navegación', 'Responsabilidades', 'Homework', 'Ecuaciones diferenciales']) {
      for (final max in [24.0, 36.0, 42.0]) {
        for (final n in [1, 2, 4]) {
          final l = narrowLines(w, max, n, wide);
          expect(l.length, lessThanOrEqualTo(n));
          expect(l.every((x) => wide(x) <= max), isTrue, reason: '$w $max $n $l');
        }
      }
    }
  });

  testWidgets('el gesto atrás de Android asoma la hoja y la cierra al soltar', (t) async {
    await _boot(t, Dest.today);
    final ctx = Nav.instance.navigatorKey.currentContext!;
    showMActions<int>(ctx, const [MAction(1, 'Una'), MAction(2, 'Otra')], title: 'Hoja');
    await _calm(t);
    final y = t.getRect(find.text('Hoja')).top;
    await _back(t, 'startBackGesture');
    await _back(t, 'updateBackGestureProgress', .8);
    expect(t.getRect(find.text('Hoja')).top, greaterThan(y + 8));
    await _back(t, 'cancelBackGesture');
    await _calm(t);
    expect(t.getRect(find.text('Hoja')).top, closeTo(y, .6));
    await _back(t, 'startBackGesture');
    await _back(t, 'updateBackGestureProgress', .9);
    await _back(t, 'commitBackGesture');
    await _calm(t);
    expect(find.text('Hoja'), findsNothing);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('el calendario sigue al dedo: un poco vuelve, bastante cambia de día', (t) async {
    await _boot(t, Dest.calendar, mode: CalMode.day);
    String title() => t.widgetList<Text>(find.textContaining(RegExp(r'^\d+ de '))).first.data!;
    final was = title();
    final at = t.getCenter(find.byType(CalendarView)) + const Offset(0, 200);
    var g = await t.startGesture(at);
    for (var i = 0; i < 5; i++) {
      await g.moveBy(const Offset(-10, 0));
      await t.pump(const Duration(milliseconds: 60));
    }
    await t.pump(const Duration(milliseconds: 400));
    await g.up();
    await _calm(t);
    expect(title(), was);
    g = await t.startGesture(at);
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(-12, 0));
      await t.pump(const Duration(milliseconds: 60));
    }
    await t.pump(const Duration(milliseconds: 400));
    await g.up();
    await _calm(t);
    expect(title(), isNot(was));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('en una tableta la barra se recoge en el centro', (t) async {
    await _boot(t, Dest.today, size: const Size(800, 1280));
    final bar = t.getRect(find.byType(DockGlass).first);
    expect(bar.width, lessThan(dockMax));
    expect(bar.left, closeTo((800 - dockMax) / 2, .6));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('lo que se toca con el dedo mide 44 o más', (t) async {
    await _boot(t, Dest.today);
    for (final f in [find.byType(MRound), find.byType(MLink), find.byType(MenuDots)]) {
      for (final e in f.evaluate()) {
        final s = e.size!;
        expect(s.height, greaterThanOrEqualTo(44), reason: '${e.widget}');
        expect(s.width, greaterThanOrEqualTo(44), reason: '${e.widget}');
      }
    }
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('Avisos trae Focus y clase fuera de la app, y se van con los avisos del sistema', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final s = await _boot(t, Dest.settings, sec: 'avisos');
    expect(find.text('Clase fuera de la app'), findsOneWidget);
    await t.tap(find.text('Focus fuera de la app'));
    await _calm(t, 5);
    expect(s.setting('liveFocus', true), isFalse);
    expect(s.setting('liveClass', true), isTrue);
    s.setSetting('systemNotify', false);
    await _calm(t, 5);
    expect(find.text('Focus fuera de la app'), findsNothing);
    s.setSetting('systemNotify', true);
    s.setSetting('liveFocus', true);
    await t.pump(const Duration(seconds: 8));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('en iPhone los widgets usan el grupo de su extensión y no ofrecen lo que solo hay en Android', (t) async {
    await t.runAsync(_load);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final calls = <MethodCall>[];
    const channel = MethodChannel('home_widget');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    t.binding.defaultBinaryMessenger.setMockStreamHandler(const EventChannel('home_widget/updates'), MockStreamHandler.inline(onListen: (_, _) {}));
    expect(HomeWidgets.supported, isTrue);
    expect([for (final g in HomeWidgets.gallery) g.$1], ['today', 'week', 'focus', 'countdown']);
    expect(await HomeWidgets.pin('today'), isFalse);
    expect(await HomeWidgets.configureId(), isNull);
    expect(calls, isEmpty);
    await HomeWidgets.init();
    expect(calls.first.method, 'setAppGroupId');
    expect((calls.first.arguments as Map)['groupId'], 'group.app.inlitx.tiqo');
    HomeWidgets.dispose();
    await t.pump(const Duration(seconds: 1));
    debugDefaultTargetPlatformOverride = null;
    await t.pump(const Duration(seconds: 8));
  });

  test('un widget automático guarda de día y de noche; uno de color, solo uno', () {
    const auto = WStyle('auto', 100);
    expect([for (final f in auto.faces(LookMode.system)) (f.$1, f.$2.bg)], [('', 'papel'), ('_n', 'grafito')]);
    expect([for (final f in auto.faces(LookMode.light)) f.$2.bg], ['papel']);
    expect([for (final f in auto.faces(LookMode.dark)) f.$2.bg], ['grafito']);
    expect(WStyle.parse('oceano:100').faces(LookMode.system), hasLength(1));
    expect(WStyle.base.auto, isTrue);
    expect(WStyle.parse('auto:80').auto, isTrue);
    expect(debugDefaultTargetPlatformOverride, null);
  });
}
