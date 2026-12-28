import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/focus/focus_scene.dart';
import 'package:tiqo/ui/focus/focus_view.dart';

void main() {
  test('las escenas de antes pasan a un cuadro que existe', () {
    for (final k in ['night_city', 'street_lamp', 'lantern_tree', 'frog_pond', 'valley_river', 'forest_cabin', 'desk/cabin_rain', 'desk/fireplace_room', 'desk/girl_study', 'desk/cat_fireplace']) {
      expect(focusPainting(focusSceneNow(k)), isNotNull, reason: k);
    }
    expect(focusSceneNow(''), '');
    expect(focusSceneNow('custom'), 'custom');
  });

  test('el cuadro cubre la pantalla en cualquier forma', () {
    for (final p in focusPaintings) {
      for (final s in const [Size(390, 844), Size(1440, 900), Size(2560, 1080)]) {
        final b = sceneBox(s, 1920, 1300, p.focus);
        expect(b.left <= .01 && b.top <= .01 && b.right >= s.width - .01 && b.bottom >= s.height - .01, isTrue, reason: '${p.id} $s $b');
      }
    }
  });

  testWidgets('el tiempo de los cuadros solo corre si alguien lo mira, y frena despacio', (t) async {
    final c = SceneClock.instance, who = Object();
    void on() {}
    c.addListener(on);
    c.want(who, true);
    await t.pump(const Duration(seconds: 3));
    final at = c.time;
    expect(at, greaterThan(1.5));
    c.want(who, false);
    await t.pump(const Duration(seconds: 3));
    expect(c.ticking, isFalse);
    expect(c.time - at, inInclusiveRange(.2, 1.2));
    final still = c.time;
    await t.pump(const Duration(seconds: 5));
    expect(c.time, still);
    c.removeListener(on);
  });

  testWidgets('cada cuadro se ve entero y la letra se lee encima', (t) async {
    double lin(double v) => v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();
    for (final size in const [Size(1440, 900), Size(390, 844)]) {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final spots = [for (var y = .1; y < .95; y += .2) for (final x in const [.25, .5, .75]) Rect.fromCenter(center: Offset(size.width * x, size.height * y), width: 80, height: 18)];
      for (final p in focusPaintings) {
        final key = GlobalKey();
        Future<ByteData> shot(bool shade) async {
          await t.pumpWidget(Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: key,
              child: SceneScope(
                image: sceneImage(p),
                focus: p.focus,
                dim: .5,
                child: Stack(fit: StackFit.expand, children: [
                  Builder(builder: (c) => SceneScope.of(c)!.ready ? CustomPaint(painter: _Still(p)) : const SizedBox()),
                  const SceneShadeLayer(),
                  if (shade) for (final r in spots) Positioned.fromRect(rect: r, child: const SceneShade(child: SizedBox.expand())),
                ]),
              ),
            ),
          ));
          for (var i = 0; i < 40 && !SceneScope.of(t.element(find.byType(Stack).last))!.ready; i++) {
            await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
            await t.pump();
          }
          await t.pump();
          await t.pump(const Duration(seconds: 1));
          await t.pump(const Duration(seconds: 1));
          late ByteData b;
          await t.runAsync(() async {
            final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
            b = (await img.toByteData())!;
            img.dispose();
          });
          return b;
        }

        await t.runAsync(() => _Still.load(p));
        double at(ByteData b, int x, int y) {
          final i = (y * size.width.toInt() + x) * 4;
          double v(int k) => lin(b.getUint8(i + k) / 255);
          return .2126 * v(0) + .7152 * v(1) + .0722 * v(2);
        }

        final bare = await shot(false), dark = await shot(true);
        for (final r in spots) {
          var bad = 0, n = 0;
          for (var y = r.top.ceil(); y < r.bottom; y += 2) {
            for (var x = r.left.ceil(); x < r.right; x += 2) {
              n++;
              if (1.05 / (at(dark, x, y) + .05) < 3) bad++;
            }
          }
          expect(bad / n, lessThan(.35), reason: '${p.id} $size $r');
        }
        final kept = <double>[];
        for (var y = 5; y < size.height; y += 9) {
          for (var x = 5; x < size.width; x += 9) {
            final i = (y * size.width.toInt() + x) * 4;
            if (bare.getUint8(i) > 90) kept.add(dark.getUint8(i) / bare.getUint8(i));
          }
        }
        if (kept.isNotEmpty) {
          expect(kept.reduce(max) - kept.reduce(min), lessThan(.04), reason: '${p.id} con manchas');
          expect(kept.reduce(min), greaterThan(.5), reason: '${p.id} tapado');
        }
      }
    }
  });

  testWidgets('el cuadro se mueve en sesión y se para en pausa, oculto o con menos movimiento', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_scene')).path));
    final f = FocusController.instance..reset();
    Widget app(bool on) => MultiProvider(
          providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: f)],
          child: TickerMode(enabled: on, child: LivingPainting(painting: focusPaintings.first)),
        );
    f.start();
    await t.pumpWidget(app(true));
    for (var i = 0; i < 60 && !SceneClock.instance.ticking; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 33));
    }
    final c = SceneClock.instance;
    Future<void> still(String why) async {
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      expect(c.ticking, isFalse, reason: why);
    }

    Future<void> moves(String why) async {
      await t.pump();
      expect(c.ticking, isTrue, reason: why);
    }

    await moves('en marcha');
    final from = c.time;
    var n = 0;
    void count() => n++;
    c.addListener(count);
    await t.pump(const Duration(seconds: 3));
    c.removeListener(count);
    expect(n, inInclusiveRange(85, 92));
    expect(c.time, greaterThan(from));
    f.pause();
    await still('en pausa');
    f.start();
    await moves('al seguir');
    await t.pumpWidget(app(false));
    await still('tapado');
    await t.pumpWidget(app(true));
    await moves('al volver');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await still('ventana oculta');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await moves('ventana a la vista');
    s.setSetting('reduceMotion', true);
    await still('menos movimiento');
    s.setSetting('reduceMotion', false);
    f.reset();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    expect(c.ticking, isFalse);
  });
}

class _Still extends CustomPainter {
  _Still(this.p);
  final FocusPainting p;
  static final _img = <String, ui.Image>{};

  static Future<void> load(FocusPainting p) async {
    if (_img[p.id] != null) return;
    final codec = await ui.instantiateImageCodec(await File(p.asset).readAsBytes(), targetWidth: 1920);
    _img[p.id] = (await codec.getNextFrame()).image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final i = _img[p.id]!, w = i.width * 1.0, h = i.height * 1.0;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawImageRect(i, Offset.zero & Size(w, h), sceneBox(size, w, h, p.focus), Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_Still o) => false;
}
