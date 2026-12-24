import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/native/plasma_io.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/ui/settings/wallpaper_section.dart';

void main() {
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
