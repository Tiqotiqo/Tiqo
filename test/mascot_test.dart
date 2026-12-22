import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/theme.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/mascot.dart';

void main() {
  late AppState s;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    MascotMotion.inTests = true;
    final dir = await Directory.systemTemp.createTemp('tiqo_mascot');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  testWidgets('la mascota pinta todas sus acciones sin fallar', (t) async {
    for (final m in TiqoMood.values) {
      await t.pumpWidget(MaterialApp(home: Center(child: Mascot(mood: m, size: 140))));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 270));
      }
      expect(t.takeException(), isNull, reason: m.name);
    }
  });

  Widget host(Widget child) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: s),
          ChangeNotifierProvider.value(value: FocusController.instance),
        ],
        child: MaterialApp(theme: buildTheme(Brightness.dark, s.accent, s.style), home: Stack(children: [const SizedBox.expand(), Positioned.fill(child: child)])),
      );

  testWidgets('pasea por abajo, celebra al completar y al tocarlo te pregunta qué necesitas', (t) async {
    s.setSetting('mascot', true);
    s.setSetting('mascotWalk', true);
    await t.pumpWidget(host(const MascotPet()));
    await t.pump(const Duration(milliseconds: 100));
    final pet = find.byType(Mascot);
    expect(pet, findsOneWidget);
    final x0 = t.getTopLeft(pet).dx;
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.getTopLeft(pet).dx, isNot(x0));
    MascotCheer.fire();
    await t.pump(const Duration(milliseconds: 50));
    expect(t.widget<Mascot>(pet).mood, TiqoMood.happy);
    await t.tap(pet);
    await t.pump(const Duration(milliseconds: 50));
    expect([TiqoMood.happy, TiqoMood.wave, TiqoMood.dance, TiqoMood.love], contains(t.widget<Mascot>(pet.first).mood));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final ask = find.bySemanticsLabel('¿Qué necesitas?');
    expect(ask, findsOneWidget);
    Navigator.of(t.element(ask), rootNavigator: true).pop();
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.bySemanticsLabel('¿Qué necesitas?'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('el icono de arriba celebra y se apaga desde Ajustes', (t) async {
    s.setSetting('mascot', true);
    await t.pumpWidget(host(const Align(alignment: Alignment.topLeft, child: MascotBadge())));
    MascotCheer.fire();
    await t.pump(const Duration(milliseconds: 50));
    expect(t.widget<Mascot>(find.byType(Mascot)).mood, TiqoMood.happy);
    await t.pump(const Duration(seconds: 2));
    expect(t.widget<Mascot>(find.byType(Mascot)).mood, TiqoMood.idle);
    s.setSetting('mascot', false);
    await t.pump();
    expect(find.byType(Mascot), findsNothing);
    s.setSetting('mascot', true);
  });
}
