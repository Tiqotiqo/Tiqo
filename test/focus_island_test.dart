import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/float_room.dart';
import 'package:tiqo/app/focus_island.dart';
import 'package:tiqo/app/island.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/study/study_view.dart';

AppState? _state;

Future<void> _load() async {
  if (_state != null) return;
  await initializeDateFormatting('es');
  final dir = await Directory.systemTemp.createTemp('tiqo_isla_focus');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(_state!);
  seedDemoStudy(Vault.instance);
}

final _pill = find.byKey(const ValueKey('focus-island'));
final _f = FocusController.instance;
Subject get _fis => Vault.instance.subjects.values.firstWhere((s) => s.name == 'Física');

Future<void> _wait(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _boot(WidgetTester t, Size size) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  AsciiMotion.enabled = true;
  await t.runAsync(_load);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _f.reset();
  _f.setStudy(null);
  StudyNav.session.value = null;
  _state!.setSettingQuiet('mascot', false);
  Nav.instance.dest = Dest.study;
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: _state!),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: _f),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ],
    child: const TiqoApp(),
  ));
  await _wait(t);
}

Future<void> _bye(WidgetTester t) async {
  _f.reset();
  StudyNav.session.value = null;
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 20));
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  for (final w in [1440.0, 1000.0, 760.0]) {
    testWidgets('a ${w.round()} px, al salir sin parar baja y se queda; desde ella se pausa, se vuelve y se termina', (t) async {
      await _boot(t, Size(w, 860));
      expect(_pill, findsNothing);
      openStudy(_fis, topic: _fis.topics.first);
      await _wait(t);
      expect(_pill, findsNothing, reason: 'el reloj entero ya está delante');
      await t.tap(find.byTooltip('Salir sin parar (Esc)'));
      var last = -1.0, seen = 0;
      for (var i = 0; i < 90; i++) {
        await t.pump(const Duration(milliseconds: 16));
        if (_pill.evaluate().isEmpty) continue;
        seen++;
        final y = t.getRect(_pill).center.dy;
        expect(y, greaterThanOrEqualTo(last - 2), reason: 'baja sin dar saltos hacia arriba, fotograma $i');
        last = y;
      }
      expect(seen, greaterThan(20));
      await _wait(t);
      expect(StudyNav.session.value, isNull);
      expect(_f.running, isTrue);
      final r = t.getRect(_pill);
      expect(r.bottom, lessThan(860));
      expect(r.width, lessThan(480));
      expect(floatRoom.value, greaterThan(40));

      await t.tap(find.descendant(of: _pill, matching: find.byTooltip('Pausar')));
      await _wait(t);
      expect(_f.running, isFalse);
      expect(_pill, findsOneWidget);
      await _bye(t);
    });
  }

  testWidgets('en pausa sigue ahí, quieta, y volver no la pone en marcha', (t) async {
    await _boot(t, const Size(1440, 900));
    _state!.setSetting('focusState', '0|600||${DateTime.now().subtract(const Duration(minutes: 10)).toIso8601String()}|0|0|0|||${_fis.id}|${_fis.topics.first.id}');
    _f.restore();
    await _wait(t);
    expect(find.descendant(of: _pill, matching: find.text(_fis.topics.first.name)), findsOneWidget);
    expect(find.descendant(of: _pill, matching: find.text('15:00')), findsOneWidget);
    Nav.instance.go(Dest.tasks);
    await _wait(t, 40);
    expect(_pill, findsOneWidget);
    expect(t.binding.hasScheduledFrame, isFalse, reason: 'quieta no pide fotogramas');
    await t.tap(find.byKey(const ValueKey('focus-island-time')));
    await _wait(t);
    expect(StudyNav.session.value?.subjectId, _fis.id);
    expect(_f.running, isFalse);
    expect(_pill, findsNothing);
    Nav.instance.go(Dest.today);
    await _wait(t);
    final before = _state!.sessions.length;
    await t.tap(find.descendant(of: _pill, matching: find.text('Terminar')));
    await _wait(t, 5);
    expect(_state!.sessions.length, before + 1);
    expect(find.textContaining('Guardado: 10 min'), findsOneWidget);
    await _wait(t);
    expect(_pill, findsNothing);
    expect(FocusIsland.live, isFalse);
    await _bye(t);
  });

  testWidgets('en un teléfono no sale', (t) async {
    await _boot(t, const Size(412, 860));
    openStudy(_fis);
    await _wait(t);
    StudyNav.session.value = null;
    await _wait(t);
    expect(_pill, findsNothing);
    await _bye(t);
  });

  testWidgets('en un teléfono la app no pone nada arriba con el Focus en marcha: de eso se encarga el sistema', (t) async {
    await _boot(t, const Size(412, 860));
    FocusController.instance.start();
    Nav.instance.go(Dest.today);
    await _wait(t);
    expect(AppIsland.resting.value, isFalse);
    expect(t.getSize(find.byType(AppIsland)), Size.zero);
    FocusController.instance.reset();
    await _bye(t);
  });
}
