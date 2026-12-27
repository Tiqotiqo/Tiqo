import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/native/glass.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';

Future<Uint8List> _photo(Color a, Color b) async {
  final rec = ui.PictureRecorder();
  Canvas(rec)
    ..drawRect(const Rect.fromLTWH(0, 0, 320, 200), Paint()..color = a)
    ..drawRect(const Rect.fromLTWH(0, 120, 320, 80), Paint()..color = b);
  final img = await rec.endRecording().toImage(320, 200);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

bool _near(Color a, Color b) => ((toLch(a).h - toLch(b).h + 540) % 360 - 180).abs() < 20;

const _grey = Color(0xFF9C9A96), _rust = Color(0xFFB4472E), _sea = Color(0xFF2B6FA8);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_acento')).path);
  });

  testWidgets('el acento sale del fondo, cambia con él y vuelve al del usuario', (t) async {
    await t.runAsync(() async {
      final s = AppState.instance, w = Wallpaper.instance;
      final own = s.accent;
      w.set('accentAuto', true);
      expect(s.accent, own, reason: 'sin fondo no hay de dónde sacarlo');
      await w.setCustom(await _photo(_grey, _rust));
      expect(_near(s.accent, _rust), isTrue, reason: '${s.accent}');
      await w.setCustom(await _photo(_grey, _sea));
      expect(_near(s.accent, _sea), isTrue, reason: '${s.accent}');
      await w.setKind('art:trouville');
      expect(toLch(s.accent).h, inInclusiveRange(165, 205));
      await w.setKind('launch');
      expect(w.kind, 'solid');
      expect(s.accent, own);
      await w.setCustom(await _photo(_grey, const Color(0xFF404040)));
      expect(s.accent, own);
      await w.setKind('art:pond');
      expect(s.accent, isNot(own));
      w.set('accentAuto', false);
      expect(s.accent, own);
      await w.setKind('solid');
    });
  });

  testWidgets('con la ventana transparente sale del fondo del escritorio', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tiqo/window'), (_) async => true);
    await t.runAsync(() async {
      final s = AppState.instance, w = Wallpaper.instance;
      final f = File('${(await Directory.systemTemp.createTemp('tiqo_mesa')).path}/fondo.png')..writeAsBytesSync(await _photo(_grey, _rust));
      w.desktopPath = f.path;
      WindowGlass.supported.value = true;
      w.set('accentAuto', true);
      await WindowGlass.set(GlassMode.soft);
      for (var i = 0; i < 100 && s.liveAccent == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(_near(s.accent, _rust), isTrue, reason: '${s.accent}');
      await WindowGlass.set(GlassMode.solid);
      for (var i = 0; i < 100 && s.liveAccent != null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(s.liveAccent, isNull);
      w.set('accentAuto', false);
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
