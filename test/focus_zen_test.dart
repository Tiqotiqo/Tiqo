import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show Intl;
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_faces.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/mascot.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

AppState? _state;

Future<AppState> _load() async {
  if (_state != null) return _state!;
  AsciiMotion.enabled = false;
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  final dir = await Directory.systemTemp.createTemp('tiqo_enfoque');
  final s = _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(s);
  return s;
}

Future<void> _calm(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<AppState> _boot(WidgetTester t, {String look = 'dark', String face = 'dots'}) async {
  late AppState s;
  await t.runAsync(() async => s = await _load());
  t.view.physicalSize = const Size(1440, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  s.setSettingQuiet('look', look);
  s.setSettingQuiet('focusFace', face);
  s.setSettingQuiet('focusBgScene', '');
  FocusController.instance.reset();
  Nav.instance.dest = Dest.focus;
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

Future<void> _close(WidgetTester t) async {
  FocusController.instance.reset();
  _state!.setSettingQuiet('look', 'dark');
  C.light = false;
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 8));
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  final walking = find.descendant(of: find.byType(MascotPet), matching: find.byType(Mascot));

  testWidgets('en Zen solo está el Tiqo del botón, y al salir vuelve el de paseo', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await _boot(t);
    expect(walking, findsOneWidget);

    openZen(t.element(find.byType(FocusView)));
    await _calm(t);
    expect(walking, findsNothing);
    expect(find.byType(Mascot), findsOneWidget);
    expect((t.getCenter(find.byType(Mascot)).dx - t.getCenter(find.byType(PlayButton)).dx).abs(), lessThan(1));

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await _calm(t);
    expect(MascotStage.zen.value, isFalse);
    expect(walking, findsOneWidget);
    expect(t.takeException(), isNull);
    await _close(t);
  });

  testWidgets('en Zen nada se pisa, sea cual sea el reloj y la ventana', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _boot(t);
    openZen(t.element(find.byType(FocusView)));
    await _calm(t);
    final bad = <String>[];
    var cards = 0;
    for (final size in const [Size(1920, 1080), Size(1440, 900), Size(1280, 720), Size(1255, 800), Size(1100, 620), Size(900, 700), Size(760, 560), Size(390, 844), Size(360, 640)]) {
      t.view.physicalSize = size;
      for (final (face, _) in focusFaces) {
        s.setSetting('focusFace', face);
        await _calm(t);
        final ex = t.takeException();
        if (ex != null) bad.add('$face a $size: ${'$ex'.split('\n').first}');
        final clock = t.getRect(find.byType(FocusClock)), play = t.getRect(find.byType(PlayButton));
        final tiqo = t.getRect(find.byType(Mascot));
        final card = find.byKey(const ValueKey('zen-tasks'));
        if (clock.left < 0 || clock.top < 0 || clock.right > size.width) bad.add('$face a $size: el reloj se sale $clock');
        if (clock.overlaps(play) || clock.overlaps(tiqo)) bad.add('$face a $size: el reloj pisa los botones $clock $tiqo');
        if (card.evaluate().isEmpty) continue;
        cards++;
        final r = t.getRect(card).inflate(12);
        if (r.overlaps(clock) || r.overlaps(play)) bad.add('$face a $size: la tarjeta $r toca el reloj $clock');
      }
    }
    expect(bad, isEmpty);
    expect(cards, 7 * focusFaces.length);
    s.setSetting('focusFace', 'dots');
    await _close(t);
  });

  testWidgets('en el móvil, solo el reloj: los botones se van solos, vuelven con un toque y nada se pisa', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final s = await _boot(t);
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method.contains('SystemUIMode') || c.method.contains('Orientations')) calls.add('${c.method} ${c.arguments}');
      return null;
    });
    t.view.physicalSize = const Size(412, 892);
    await _calm(t);
    openZen(t.element(find.byType(FocusView)));
    await _calm(t);
    expect(calls.join(), contains('immersiveSticky'));
    expect(find.byType(Mascot), findsNothing);
    final f = FocusController.instance;
    final play = find.byType(PlayButton);
    double seen() => t.widget<AnimatedOpacity>(find.ancestor(of: play, matching: find.byType(AnimatedOpacity)).first).opacity;
    final bad = <String>[];
    for (final size in const [Size(412, 892), Size(360, 640), Size(320, 568), Size(892, 412), Size(640, 360), Size(568, 320)]) {
      t.view.physicalSize = size;
      for (final (face, _) in focusFaces) {
        s.setSetting('focusFace', face);
        await _calm(t);
        final ex = t.takeException();
        if (ex != null) bad.add('$face a $size: ${'$ex'.split('\n').first}');
        final clock = t.getRect(find.byType(FocusClock));
        if (clock.left < 0 || clock.top < 0 || clock.right > size.width) bad.add('$face a $size: el reloj se sale $clock');
        if (clock.overlaps(t.getRect(play))) bad.add('$face a $size: el reloj pisa los botones $clock');
      }
    }
    expect(bad, isEmpty);
    s.setSetting('focusFace', 'dots');
    t.view.physicalSize = const Size(412, 892);
    await _calm(t);
    await t.tap(play);
    expect(f.running, isTrue);
    await t.pump(const Duration(seconds: 5));
    expect(seen(), 0);
    await t.tapAt(const Offset(200, 120));
    await t.pump(const Duration(milliseconds: 600));
    expect(seen(), 1);
    await t.tap(play);
    await t.pump(const Duration(seconds: 6));
    expect((f.running, seen()), (false, 1), reason: 'en pausa los botones se quedan');
    calls.clear();
    await t.tap(find.byTooltip('Girar la pantalla'));
    expect(calls.join(), contains('landscape'));
    await t.tap(find.byTooltip('Salir'));
    await _calm(t);
    expect(play, findsOneWidget);
    expect(calls.join(), contains('edgeToEdge'));
    expect(MascotStage.zen.value, isFalse);
    f.reset();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
    await _close(t);
  });

  testWidgets('la sugerencia elige y pone el reloj en marcha en un toque; en el descanso no se pregunta nada', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await _boot(t);
    final f = FocusController.instance..setTask(null)..setStudy(null);
    await _calm(t);
    await t.tap(find.byKey(const ValueKey('focus-hint')));
    await _calm(t);
    expect(f.running, isTrue);
    expect(f.taskId ?? f.subjectId, isNotNull);
    expect(find.byKey(const ValueKey('focus-hint')), findsNothing);
    f.skip();
    await _calm(t);
    expect(f.phase, FocusPhase.shortBreak);
    expect(find.text('¿En qué vas a trabajar?'), findsNothing);
    expect(find.byKey(const ValueKey('focus-hint')), findsNothing);
    f
      ..phase = FocusPhase.work
      ..setTask(null)
      ..setStudy(null)
      ..reset();
    await _close(t);
  });

  testWidgets('a 900x700 el reloj deja a la vista en qué vas a trabajar', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _boot(t);
    t.view.physicalSize = const Size(900, 700);
    for (final (face, _) in focusFaces) {
      s.setSetting('focusFace', face);
      await _calm(t);
      expect(t.getRect(find.text('¿En qué vas a trabajar?')).bottom, lessThan(620), reason: face);
    }
    await _close(t);
  });

  testWidgets('las láminas cambian con el modo y sobre una escena van oscuras', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _boot(t, face: 'cards');
    Color digits() => t.widgetList<Text>(find.descendant(of: find.byType(CardsFace), matching: find.byType(Text))).first.style!.color!;
    expect(digits().computeLuminance(), greaterThan(.6));
    s.setSetting('look', 'light');
    await _calm(t);
    expect(digits().computeLuminance(), lessThan(.1));
    s.setSetting('focusBgScene', 'desk/cabin_rain');
    await _calm(t);
    expect(digits().computeLuminance(), greaterThan(.6), reason: 'sobre una escena van en oscuro');
    s.setSetting('focusBgScene', '');
    await _close(t);
  });

  testWidgets('el selector de reloj se asienta con el reloj parado', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final s = await _boot(t);
    s.setSetting('mascot', false);
    editFocusLook(t.element(find.byType(FocusView)));
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    expect(find.text('Estilo del reloj'), findsOneWidget);
    expect(find.byType(CardsFace), findsOneWidget);
    expect(t.takeException(), isNull);
    s.setSetting('mascot', true);
    await _close(t);
  });
}
