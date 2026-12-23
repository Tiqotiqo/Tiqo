import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/native/plasma_io.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/ui/settings/wallpaper_section.dart';

double _lin(double v) => v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();
double _contrast(double a, double b) {
  final x = _lin(a), y = _lin(b);
  return (max(x, y) + .05) / (min(x, y) + .05);
}

double _l(dynamic c) => .299 * c.r + .587 * c.g + .114 * c.b;

void main() {
  test('el velo deja leer el texto sobre cualquier cuadro', () {
    for (final light in [true, false]) {
      for (final (low, high) in [(.02, .3), (.05, .97), (.6, .98), (.1, .6)]) {
        for (final show in [0.0, .5, 1.0]) {
          for (final panel in [true, false]) {
            final a = autoVeil(light: light, low: low, high: high, show: show, panel: panel);
            final from = light ? low : high;
            final under = from * (1 - a) + (light ? _l(Lt.s2) : 0) * a;
            expect(_contrast(under, _l(light ? Lt.text : Dk.text)), greaterThan(7), reason: '$light $low $high $show $panel');
            expect(_contrast(under, _l(light ? Lt.muted : Dk.muted)), greaterThan(3), reason: 'muted $light $low $high $show $panel');
          }
        }
      }
    }
  });

  test('los cuadros existen y pesan poco', () {
    final all = [for (final p in paintings) File(p.asset)];
    expect(all.every((f) => f.existsSync()), isTrue);
    expect(all.fold<int>(0, (n, f) => n + f.lengthSync()), lessThan(1600 * 1024));
  });

  test('lee el fondo de Plasma de la primera pantalla', () async {
    final d = await Directory.systemTemp.createTemp('plasma');
    addTearDown(() => d.delete(recursive: true));
    final img = File('${d.path}/mi fondo.jpg')..writeAsStringSync('x');
    final cfg = File('${d.path}/cfg')
      ..writeAsStringSync('''
[Containments][27]
lastScreen=1
wallpaperplugin=org.kde.image

[Containments][27][Wallpaper][org.kde.image][General]
Image=file:///no/existe.jpg

[Containments][1]
lastScreen=0
wallpaperplugin=org.kde.image

[Containments][1][Wallpaper][org.kde.image][General]
Image=${img.uri}
''');
    expect(plasmaWallpaper(config: cfg.path), img.path);
    expect(plasmaWallpaper(config: '${d.path}/nada'), isNull);
  });

  testWidgets('la miniatura del escritorio se pinta', (t) async {
    final path = File(paintings.first.asset).absolute.path;
    await t.runAsync(() async {
      await t.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: FileThumb(path)));
      for (var i = 0; i < 20 && (find.byType(RawImage).evaluate().isEmpty || t.widget<RawImage>(find.byType(RawImage)).image == null); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await t.pump();
      }
    });
    expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
  });
}
