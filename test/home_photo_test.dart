import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/home/home_view.dart';
import 'package:tiqo/ui/photo_frame.dart';

import 'dart:io';

import 'hard_photos.dart';
import 'wallpaper_probe.dart';

void main() {
  for (final light in [false, true]) {
    testWidgets('sobre cualquier foto la cabecera de Inicio se lee, en ${light ? 'claro' : 'oscuro'}', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      AsciiMotion.enabled = false;
      final was = C.light;
      C.light = light;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final bad = <String>[];
      final photos = <String, String>{};
      late AppState s;
      await t.runAsync(() async {
        await initializeDateFormatting();
        final dir = await Directory.systemTemp.createTemp('tiqo_home_photo');
        s = await AppState.load(path: dir.path);
        await Vault.instance.load();
        for (final k in ['homeRecent', 'homeNow', 'homeQuickAdd']) {
          s.setSettingQuiet(k, false);
        }
        for (final k in ['blanca', 'negra', 'mitad', 'cuadros', 'bosque', 'alta', 'mini', 'alps', 'judith', 'newport', 'pond', 'seinebank', 'starrking', 'trouville', 'winter']) {
          photos[k] = await hardPhoto(k);
        }
      });
      for (final w in [900.0, 1440.0, 1900.0, 390.0]) {
        t.view.physicalSize = Size(w, 900);
        Nav.instance.wide = w > 700;
        for (final e in photos.entries) {
          Vault.instance.setBlob(momentPhotoKey, e.value);
          await t.pumpWidget(MultiProvider(
            providers: [ChangeNotifierProvider<AppState>.value(value: s), ChangeNotifierProvider.value(value: Nav.instance), ChangeNotifierProvider.value(value: Vault.instance), ChangeNotifierProvider.value(value: FocusController.instance)],
            child: MaterialApp(home: Scaffold(backgroundColor: C.s1, body: HomeView(key: ValueKey('${e.key}$w')))),
          ));
          bool shown() => find.byType(FramedPhoto).evaluate().isNotEmpty && t.widget<AnimatedOpacity>(find.ancestor(of: find.byType(FramedPhoto), matching: find.byType(AnimatedOpacity)).first).opacity == 1;
          for (var i = 0; i < 9 || (i < 200 && !shown()); i++) {
            await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
            await t.pump(const Duration(milliseconds: 120));
          }
          await t.pump(const Duration(seconds: 1));
          expect(find.byType(FramedPhoto), findsOneWidget);
          expect(t.widget<AnimatedOpacity>(find.ancestor(of: find.byType(FramedPhoto), matching: find.byType(AnimatedOpacity)).first).opacity, 1, reason: 'la foto ya se ve');
          final seen = (await probe(t)).where((x) => x.rect.bottom < 268 && x.kind != 'icono').toList();
          expect(seen, isNotEmpty);
          for (final x in seen) {
            if (!x.ok) bad.add('${e.key} $w $x');
          }
        }
      }
      C.light = was;
      debugDefaultTargetPlatformOverride = null;
      expect(bad, isEmpty, reason: bad.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
