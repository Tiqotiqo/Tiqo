import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/dock.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/native/plasma_io.dart';
import 'package:tiqo/app/sidebar.dart' show destIcons;
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/ui/common.dart' show EmptyState;
import 'package:tiqo/ui/empty.dart';
import 'package:tiqo/ui/settings/wallpaper_section.dart';
import 'package:tiqo/ui/focus/focus_art_clocks.dart';
import 'package:tiqo/ui/today/day_empty.dart';

void main() {
  late Directory tmp;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tmp = Directory.systemTemp.createTempSync('icons');
    await AppState.load(path: tmp.path);
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  test('cada apartado lleva el mismo icono en la barra, las pestañas y el móvil', () {
    for (final e in destIcons.entries) {
      expect(destLine(e.key), e.value.$1, reason: e.key.name);
    }
    final rail = File('lib/app/rail.dart').readAsStringSync();
    for (final m in RegExp(r'_RailItem\(Dest\.(\w+), Ic\.(\w+), IcF\.(\w+)').allMatches(rail)) {
      expect(m[2], m[3], reason: 'el lleno y el de línea de ${m[1]}');
      final d = Dest.values.byName(m[1]!);
      final src = File('lib/app/dock.dart').readAsStringSync();
      expect(src, contains('Dest.${d.name} => Ic.${m[2]},'), reason: d.name);
    }
  });

  test('dos apartados no comparten icono', () {
    final seen = <IconData, Dest>{};
    for (final e in destIcons.entries) {
      expect(seen[e.value.$1], isNull, reason: '${e.key.name} repite el de ${seen[e.value.$1]?.name}');
      seen[e.value.$1] = e.key;
    }
  });

  testWidgets('el vacío se pinta una vez y se queda quieto', (t) async {
    for (final i in [Ic.files, Ic.database, Ic.board, Ic.sketch, Ic.sun, Ic.notebook, Ic.student, Ic.trash2, Ic.circleCheck, Ic.hourglass, Ic.calendarDays]) {
      await t.pumpWidget(MaterialApp(home: Center(child: EmptyArt(key: ValueKey(i.codePoint), icon: i))));
      await t.runAsync(() => precacheImage(t.widget<Image>(find.byType(Image)).image, t.element(find.byType(Image))));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(t.getSize(find.byType(EmptyArt)).height, closeTo(132 * EmptyArt.ratio, .01));
    }
  });

  testWidgets('una búsqueda sin nada no lleva dibujo', (t) async {
    await t.pumpWidget(const MaterialApp(home: Material(child: EmptyState(icon: Ic.search, title: 'Nada con «x»'))));
    await t.pumpAndSettle();
    expect(find.byType(EmptyArt), findsNothing);
    expect(find.text('Nada con «x»'), findsOneWidget);
  });

  testWidgets('acabar pronto deja el día por delante, y acabar tarde, el atardecer', (t) async {
    addTearDown(() => DayEmpty.debugHour = null);
    for (final (hour, from, to) in [(11, .2, .5), (21, .75, .95), (1, 1.0, 1.0)]) {
      DayEmpty.debugHour = hour;
      await t.pumpWidget(MaterialApp(home: Material(child: DayEmpty(key: ValueKey(hour), day: DateTime.now(), isToday: true, finished: true))));
      await t.pumpAndSettle();
      expect(t.widget<DayArt>(find.byType(DayArt)).progress, inInclusiveRange(from, to));
    }
  });

  test('cada paisaje tiene su lienzo', () {
    for (final s in EmptyScene.values) {
      expect(File(s.asset).existsSync(), isTrue, reason: s.name);
    }
  });

  testWidgets('la miniatura del escritorio enseña la imagen, y avisa si no se puede abrir', (t) async {
    Future<void> show(String path) async {
      await t.pumpWidget(MaterialApp(home: SizedBox(width: 160, height: 100, child: FileThumb(path))));
      bool done() => find.byIcon(Ic.gallery).evaluate().isNotEmpty || find.byType(RawImage).evaluate().any((e) => (e.widget as RawImage).image != null);
      for (var i = 0; i < 8 || (i < 120 && !done()); i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pump();
      }
    }

    await show('${Directory.current.path}/assets/art/pond.webp');
    expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    expect(find.byIcon(Ic.gallery), findsNothing);
    await show('${tmp.path}/no-existe.jpg');
    expect(find.byIcon(Ic.gallery), findsOneWidget);
  });

  test('de un paquete de fondos se elige una foto, no el SVG', () {
    final img = Directory('${tmp.path}/Pack/contents/images')..createSync(recursive: true);
    File('${img.path}/grande.svg').writeAsStringSync('x' * 900);
    File('${img.path}/1920x1080.png').writeAsStringSync('x' * 90);
    final cfg = File('${tmp.path}/plasma')
      ..writeAsStringSync('[Containments][1]\nwallpaperplugin=org.kde.image\nlastScreen=0\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://${tmp.path}/Pack/\n');
    expect(plasmaWallpaper(config: cfg.path), endsWith('1920x1080.png'));
  });
}
