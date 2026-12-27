import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/native/glass.dart';
import 'package:tiqo/app/shell.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/app/veil_map.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';

import 'wallpaper_probe.dart';

class _Board extends StatelessWidget {
  const _Board({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Wallpaper.instance,
        builder: (context, _) {
          Widget words(String where) => Wrap(children: [
                for (final (n, c) in [('texto', C.text), ('segundo', C.text2), ('apagado', C.muted), ('tenue', C.faint), ('tarde', C.late), ('azul', C.blue), ('verde', C.green), ('ámbar', C.ink(const Color(0xFFF0C64C)))])
                  for (var i = 0; i < 6; i++) Padding(padding: const EdgeInsets.all(5), child: Text('$where $n $i', style: TextStyle(color: c, fontSize: 12))),
              ]);
          return Stack(fit: StackFit.expand, children: [
            const Backdrop(),
            Column(children: [
              Expanded(child: words('fuera')),
              Expanded(child: cardFill(Wallpaper.instance, words('panel'))),
            ]),
          ]);
        },
      );
}

void main() {
  for (final light in [false, true]) {
    testWidgets('se lee sobre cualquier imagen, en ${light ? 'claro' : 'oscuro'}', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(640, 400);
      addTearDown(t.view.reset);
      final w = Wallpaper.instance;
      await t.runAsync(() async => AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_veil')).path));
      C.light = light;
      addTearDown(() => C.light = false);
      for (final wall in ['blanco', 'negro', 'ajedrez', 'contraste', 'amarillo', 'mitades']) {
        final old = w.image;
        await t.runAsync(() async {
          await w.setCustom(await hardWall(wall, w: 640, h: 400));
          for (var i = 0; i < 100 && w.image == old; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        });
        expect(w.image, isNot(old));
        for (final (show, soft) in [(0.0, 4.0), (1.0, 0.0)]) {
          w.set('bdShow', show);
          w.set('bdSoft', soft);
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await t.pumpWidget(MaterialApp(home: Material(type: MaterialType.transparency, child: _Board(key: UniqueKey()))));
          await t.pump(const Duration(milliseconds: 400));
          final got = await probe(t);
          expect(got.length, greaterThan(60), reason: '$wall $show');
          expect(got.where((x) => !x.ok), isEmpty, reason: '$wall, intensidad $show');
        }
      }
      await t.runAsync(() => w.setKind('solid'));
      expect(C.over, isFalse);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('la ventana transparente aguanta blanco y negro detrás', (t) async {
    await t.runAsync(() async => AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_veil')).path));
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tiqo/window'), (c) async => true);
    WindowGlass.supported.value = true;
    addTearDown(() => C.light = false);
    for (final light in [false, true]) {
      C.light = light;
      await WindowGlass.set(GlassMode.soft);
      final (frame, card) = (1 - WindowGlass.frame, 1 - WindowGlass.card);
      await WindowGlass.set(GlassMode.clear);
      expect(1 - WindowGlass.frame, greaterThan(frame * 2), reason: 'claro=$light $frame');
      expect(1 - WindowGlass.card, greaterThan(card * 2), reason: 'claro=$light $card');
      expect(card, greaterThan(.05));
    }
    for (final mode in [GlassMode.soft, GlassMode.clear]) {
      await WindowGlass.set(mode);
      for (final light in [false, true]) {
        C.light = light;
        for (final behind in [Colors.white, Colors.black]) {
          for (final (veil, a) in [(C.bg, WindowGlass.frame), (C.s1, WindowGlass.card)]) {
            final under = Color.lerp(behind, veil, a)!.computeLuminance();
            for (final c in [C.text, C.text2, C.muted, C.faint, C.late, C.blue, C.green]) {
              expect(contrast(c.computeLuminance(), under), greaterThanOrEqualTo(4.5), reason: '$mode claro=$light sobre $behind: $c');
            }
          }
        }
      }
    }
    C.light = false;
    await WindowGlass.set(GlassMode.solid);
    WindowGlass.supported.value = false;
  });

  test('el velo tapa lo justo y no menos', () {
    for (final light in [false, true]) {
      final veil = light ? Lt.s2 : Dk.bg;
      for (final c in [Colors.white, Colors.black, const Color(0xFFFFE600), const Color(0xFF7A8FA0)]) {
        final limit = veilLimit(light: light, panel: false, show: 1), a = veilOver(c, veil, limit, light: light);
        final lum = Color.lerp(c, veil, a)!.computeLuminance(), to = pow((limit + .055) / 1.055, 2.4);
        light ? expect(lum, greaterThan(to - .01)) : expect(lum, lessThan(to + .01));
        if (light ? c == Colors.white : c == Colors.black) expect(a, 0);
      }
    }
  });
}
