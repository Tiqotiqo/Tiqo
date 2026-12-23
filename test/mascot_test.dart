import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/kit.dart';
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
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  for (final (z, os) in const [(Size(800, 1280), TargetPlatform.android), (Size(800, 360), TargetPlatform.android), (Size(1024, 768), TargetPlatform.iOS)]) {
    testWidgets('en tableta o con el móvil tumbado no pasea sobre la barra: $z', (t) async {
      t.view
        ..physicalSize = z
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      s.setSetting('mascot', true);
      s.setSetting('mascotWalk', true);
      await t.pumpWidget(host(const MascotPet()));
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(Mascot), findsNothing);
      await t.pumpWidget(const SizedBox());
    }, variant: TargetPlatformVariant.only(os));
  }

  testWidgets('en una ventana baja se aparta de los botones, o se agacha si no hay sitio', (t) async {
    t.view
      ..physicalSize = const Size(900, 640)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    s.setSetting('mascot', true);
    s.setSetting('mascotWalk', true);
    Future<Rect> stand(double busy) async {
      await t.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: FocusController.instance)],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark, s.accent, s.style),
          home: Stack(children: [
            Positioned(left: 0, bottom: 0, width: busy, height: 60, child: Row(children: [for (var i = 0; i < busy ~/ 100; i++) const Expanded(child: Padding(padding: EdgeInsets.all(4), child: DecoratedBox(decoration: BoxDecoration(color: Colors.red), child: SizedBox.expand())))])),
            Positioned.fill(child: MascotPet(key: ValueKey(busy))),
          ]),
        ),
      ));
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 60));
      }
      return t.getRect(find.byType(Mascot));
    }

    expect((await stand(600)).left, greaterThan(580));
    expect((await stand(900)).top, greaterThan(600), reason: 'solo asoma');
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('con un diálogo abierto se esconde y al cerrarlo vuelve', (t) async {
    t.view
      ..physicalSize = const Size(1200, 800)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    s.setSetting('mascot', true);
    s.setSetting('mascotWalk', true);
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: FocusController.instance)],
      child: MaterialApp(
        navigatorKey: Nav.instance.navigatorKey,
        theme: buildTheme(Brightness.dark, s.accent, s.style),
        builder: (_, child) => Stack(children: [child!, const Positioned.fill(child: MascotPet())]),
        home: const SizedBox.expand(),
      ),
    ));
    Future<double> seen() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      return t.widget<FadeTransition>(find.ancestor(of: find.byType(Mascot), matching: find.byType(FadeTransition)).first).opacity.value;
    }

    expect(await seen(), 1);
    final ctx = Nav.instance.navigatorKey.currentContext!;
    showSqDialog<void>(ctx, builder: (_) => const SizedBox(height: 300));
    expect(await seen(), 0);
    Nav.instance.navigatorKey.currentState!.pop();
    expect(await seen(), 1);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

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
