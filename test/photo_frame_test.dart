import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/photo_frame.dart';

import 'hard_photos.dart';

const _id = 'cover:prueba';
late String _wide, _tall;

Future<void> _load(WidgetTester t) => t.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('tiqo_frame');
      await AppState.load(path: dir.path);
      await Vault.instance.load();
      _wide = await hardPhoto('ancha');
      _tall = await hardPhoto('alta');
    });

Future<void> _wait(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

late BuildContext _ctx;

Future<void> _show(WidgetTester t, {bool banner = true}) async {
  await t.pumpWidget(MaterialApp(
    home: Scaffold(body: Builder(builder: (c) {
      _ctx = c;
      return Column(children: [
        const SizedBox(height: 100),
        if (banner) SizedBox(width: 600, height: 160, child: FramedPhoto(id: _id, image: MemoryImage(base64Decode(Vault.instance.blob(_id)!)), banner: true)),
      ]);
    })),
  ));
  await _wait(t);
  reframePhoto(_ctx, _id).ignore();
  await t.pump();
  await _wait(t);
}

void main() {
  test('por mucho que se mueva o se acerque nunca deja un hueco', () {
    final rnd = Random(2);
    for (final photo in const [Size(2000, 420), Size(500, 1100), Size(600, 160), Size(90, 60)]) {
      for (final box in const [Size(600, 160), Size(1080, 240), Size(380, 208), Size(96, 300)]) {
        var f = PhotoFrame.center;
        for (var i = 0; i < 300; i++) {
          f = rnd.nextBool()
              ? f.dragged(Offset(rnd.nextDouble() * 900 - 450, rnd.nextDouble() * 900 - 450), photo, box)
              : f.zoomed(rnd.nextDouble() * 6, Offset(rnd.nextDouble() * box.width, rnd.nextDouble() * box.height), photo, box);
          final r = f.place(photo, box);
          expect(f.zoom, inInclusiveRange(1, PhotoFrame.closest));
          expect(r.left <= .01 && r.top <= .01 && r.right >= box.width - .01 && r.bottom >= box.height - .01, isTrue, reason: '$photo $box $r');
        }
      }
    }
  });

  test('arrastrar sigue al dedo y acercar no mueve lo que hay debajo', () {
    const photo = Size(500, 1100), box = Size(600, 160);
    final a = PhotoFrame.center.place(photo, box), b = PhotoFrame.center.dragged(const Offset(0, 37), photo, box).place(photo, box);
    expect(b.top - a.top, closeTo(37, .01));
    const at = Offset(200, 70);
    final c = PhotoFrame.center.zoomed(2, at, photo, box).place(photo, box);
    expect((at.dy - a.top) / a.height, closeTo((at.dy - c.top) / c.height, .001));
  });

  testWidgets('sin nada guardado se ve igual que antes, y otra foto no hereda el encuadre', (t) async {
    await _load(t);
    final v = Vault.instance;
    v.setBlob(_id, _tall);
    expect(PhotoFrame.of(_id), PhotoFrame.center);
    PhotoFrame.save(_id, const PhotoFrame(0, -.5, 2));
    expect(PhotoFrame.of(_id), const PhotoFrame(0, -.5, 2));
    expect(v.blob(_id), _tall, reason: 'la foto no se toca');
    v.setBlob(_id, _wide);
    expect(PhotoFrame.of(_id), PhotoFrame.center);
    v.setBlob('frame:$_id', '{roto');
    expect(PhotoFrame.of(_id), PhotoFrame.center);
    PhotoFrame.save(_id, PhotoFrame.center);
    expect(v.blob('frame:$_id'), isNull);
  });

  testWidgets('arrastrar y Listo guarda; la cabecera no cambia de tamaño', (t) async {
    await _load(t);
    Vault.instance
      ..setBlob(_id, _tall)
      ..setBlob('frame:$_id', null);
    await _show(t);
    final before = t.getRect(find.byType(FramedPhoto));
    expect(t.getRect(find.byKey(const ValueKey('photo-place'))), before, reason: 'se recoloca en su propio sitio');
    await t.drag(find.byKey(const ValueKey('photo-place')), const Offset(0, 60));
    await t.pump();
    expect(livePhotoFrame.value!.$2.y, lessThan(0));
    await t.tap(find.text('Listo'));
    await _wait(t);
    expect(find.text('Listo'), findsNothing);
    expect(PhotoFrame.of(_id).y, lessThan(0));
    expect(livePhotoFrame.value, isNull);
    expect(t.getRect(find.byType(FramedPhoto)), before);
  });

  testWidgets('teclado: flechas, más y menos, cero, Escape e Intro', (t) async {
    await _load(t);
    Vault.instance
      ..setBlob(_id, _tall)
      ..setBlob('frame:$_id', null);
    await _show(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
    await t.pump();
    expect(livePhotoFrame.value!.$2.y, lessThan(0));
    expect(livePhotoFrame.value!.$2.zoom, greaterThan(1));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await _wait(t);
    expect(find.text('Listo'), findsNothing);
    expect(PhotoFrame.of(_id), PhotoFrame.center, reason: 'cancelar no guarda');

    reframePhoto(_ctx, _id).ignore();
    await _wait(t);
    await t.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await _wait(t);
    expect(PhotoFrame.of(_id).zoom, greaterThan(1));

    reframePhoto(_ctx, _id).ignore();
    await _wait(t);
    await t.sendKeyEvent(LogicalKeyboardKey.digit0, character: '0');
    await _wait(t);
    expect(livePhotoFrame.value!.$2, PhotoFrame.center);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await _wait(t);
    expect(Vault.instance.blob('frame:$_id'), isNull);
  });

  testWidgets('sin cabecera a la vista sale en el centro; en móvil cabe, y la rueda y la barra acercan', (t) async {
    await _load(t);
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Vault.instance
      ..setBlob(_id, _wide)
      ..setBlob('frame:$_id', null);
    await _show(t, banner: false);
    expect(t.takeException(), isNull);
    final at = t.getRect(find.byKey(const ValueKey('photo-place')));
    expect(at.left >= 0 && at.right <= 360, isTrue);
    await t.sendEventToBinding(PointerScrollEvent(position: at.center, scrollDelta: const Offset(0, -200)));
    await t.pump();
    final wheel = livePhotoFrame.value!.$2.zoom;
    expect(wheel, greaterThan(1));
    await t.drag(find.byType(Slider), const Offset(60, 0));
    await t.pump();
    expect(livePhotoFrame.value!.$2.zoom, isNot(wheel));
    await t.tap(find.text('Cancelar'));
    await _wait(t);
    expect(PhotoFrame.of(_id), PhotoFrame.center);
  });

  testWidgets('pellizcar acerca', (t) async {
    await _load(t);
    Vault.instance
      ..setBlob(_id, _tall)
      ..setBlob('frame:$_id', null);
    await _show(t);
    final c = t.getCenter(find.byKey(const ValueKey('photo-place')));
    final a = await t.startGesture(c - const Offset(30, 0)), b = await t.startGesture(c + const Offset(30, 0));
    for (var i = 0; i < 6; i++) {
      await a.moveBy(const Offset(-10, 0));
      await b.moveBy(const Offset(10, 0));
    }
    await t.pump();
    expect(livePhotoFrame.value!.$2.zoom, inInclusiveRange(1.5, 3.5));
    await a.up();
    await b.up();
    await t.tap(find.text('Cancelar'));
    await _wait(t);
  });
}
