import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/look.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/settings/about.dart';

double _ratio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + .05) / (min(x, y) + .05);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_tema')).path);
  });

  test('en todos los temas se lee todo, en claro y en oscuro', () {
    for (final k in skins) {
      for (final (mode, p) in [('claro', k.light), ('oscuro', k.dark)]) {
        void reads(String what, Color ink, Color on, double least) => expect(_ratio(ink, on), greaterThanOrEqualTo(least), reason: '${k.id} $mode: $what');
        for (final (name, on) in [('hoja', p.s2), ('panel', p.s1)]) {
          reads('texto en $name', p.text, on, 12);
          reads('segundo en $name', p.text2, on, 9);
          reads('apagado en $name', p.muted, on, 6);
          reads('tenue en $name', p.faint, on, 4.5);
          reads('casi invisible en $name', p.dim, on, 4.3);
        }
        reads('elegido', p.text, p.picked, 5.5);
        reads('botón', p.onPrimary, p.primary, 4.5);
        reads('botón encima', p.onPrimary, p.primaryHot, 3.8);
      }
    }
    expect({for (final k in skins) k.id}.length, skins.length);
  });

  test('de fábrica es blanco y negro; el elegido se guarda y uno que ya no existe no rompe nada', () {
    addTearDown(() => Look.setSkin(skins.first));
    expect(Look.wantsSkin.id, 'mono');
    for (final c in [Dk.bg, Dk.s2, Dk.picked, Dk.primary, Lt.bg, Lt.s2, Lt.picked, Lt.primary]) {
      expect(toLch(c).c, lessThan(.01), reason: '$c');
    }
    Look.setSkin(skinOf('girasol'));
    expect(AppState.instance.setting<String?>('skin', null), 'girasol');
    expect(C.primary, skinOf('girasol').dark.primary);
    AppState.instance.setSetting('skin', 'uno_que_no_esta');
    Look.refresh();
    expect(C.skin, skins.first);
  });

  testWidgets('los cuadros usados salen recogidos y se despliegan', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: Wallpaper.instance,
      child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: const Scaffold(body: SingleChildScrollView(child: ArtFold()))),
    ));
    expect(find.byType(FocusCredits), findsNothing);
    await t.tap(find.byType(Text).first);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(FocusCredits), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
