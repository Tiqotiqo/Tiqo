import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/app/native/glass.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/rail.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/focus/focus_scene.dart' show focusPaintings;
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/settings/settings_view.dart';

import 'wallpaper_probe.dart';

void main() {
  late AppState s;
  late Directory tmp;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tmp = Directory.systemTemp.createTempSync('aspecto');
    s = await AppState.load(path: '${tmp.path}/datos');
    await Vault.instance.load();
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  Future<void> boot(WidgetTester t, {Dest dest = Dest.settings, String? sec, Size size = const Size(1440, 900)}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SettingsView.debugSec = sec;
    Nav.instance.dest = dest;
    Nav.instance.openTask = null;
    await t.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: s),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ], child: const TiqoApp()));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
    SettingsView.debugSec = null;
    debugDefaultTargetPlatformOverride = null;
  }

  Finder cardOf(String name) => find.ancestor(of: find.text(name).last, matching: find.byType(Hover)).first;

  testWidgets('quien tenía el diseño invisible y una textura abre igual, con su imagen y sin la trama', (t) async {
    const old = {'layout': 'glass', 'bdTexture:custom': 0, 'bdCell:custom': 9.0, 'bdDot': .5, 'bdMix': .4, 'bdRootTexture': true, 'bdBackDim': .3, 'bdPanelDim': .6, 'bdBlur': 12.0, 'essCols': 4, 'essentials': ['today', 'focus']};
    for (final e in old.entries) {
      s.setSetting(e.key, e.value);
    }
    final w = Wallpaper.instance;
    await t.runAsync(() async => w.setCustom(await hardWall('mitades', w: 640, h: 400)));
    expect((w.kind, w.hasImage, w.picture), ('custom', true, true));
    await boot(t, dest: Dest.tasks);
    expect(t.takeException(), isNull);
    expect(find.byType(Rail), findsOneWidget);
    expect(find.byType(ListsPanel), findsOneWidget);
    Nav.instance.go(Dest.settings);
    SettingsView.debugSec = 'fondo';
    await t.pump(const Duration(seconds: 1));
    for (final gone in ['Invisible', 'Textura', 'Diseño', 'ASCII', 'Malla']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    await t.runAsync(() => w.setKind('solid'));
    for (final k in old.keys) {
      s.setSetting(k, null);
    }
    await close(t);
  });

  testWidgets('si la imagen ya no se puede abrir se queda liso', (t) async {
    final w = Wallpaper.instance;
    await t.runAsync(() async {
      await w.setKind('art:pond');
      expect(w.kind, 'art:pond');
      w.desktopPath = '${tmp.path}/no-existe.jpg';
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await w.setKind('desktop');
      debugDefaultTargetPlatformOverride = null;
    });
    expect((w.kind, w.active), ('solid', false));
    expect(s.setting('backdrop', ''), 'desktop');
    w.desktopPath = null;
    await t.runAsync(() => w.setKind('solid'));
  });

  testWidgets('elegir una imagen con la ventana transparente hace que se vea', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tiqo/window'), (c) async => true);
    WindowGlass.supported.value = true;
    await WindowGlass.set(GlassMode.soft);
    expect(Wallpaper.instance.hasImage, isFalse);
    await t.runAsync(() => Wallpaper.instance.setKind('art:pond'));
    expect((WindowGlass.on, Wallpaper.instance.hasImage), (false, true));
    await t.runAsync(() => Wallpaper.instance.setKind('solid'));
    WindowGlass.supported.value = false;
    await t.pump();
  });

  testWidgets('en Secciones el gris llena la tarjeta entera y llega enseguida', (t) async {
    await boot(t, sec: 'secciones');
    final a = t.getRect(cardOf('Calendario')), b = t.getRect(cardOf('Focus'));
    expect((a.top, a.height), (b.top, b.height));
    expect(b.left - a.right, Sp.sm);

    Color fill() => ((t.widget<AnimatedContainer>(find.descendant(of: cardOf('Focus'), matching: find.byType(AnimatedContainer)).first).decoration! as ShapeDecoration).color)!;
    Color shown() => (t.widget<DecoratedBox>(find.descendant(of: cardOf('Focus'), matching: find.byType(DecoratedBox)).first).decoration as ShapeDecoration).color!;
    final rest = shown();
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: Offset.zero);
    addTearDown(g.removePointer);
    await g.moveTo(b.centerLeft + const Offset(40, 0));
    await t.pump();
    final hot = fill();
    expect(hot, isNot(rest));
    var last = shown().a;
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(shown().a, greaterThanOrEqualTo(last - .001));
      expect(shown().r, inInclusiveRange([rest.r, hot.r].reduce((x, y) => x < y ? x : y) - .01, [rest.r, hot.r].reduce((x, y) => x > y ? x : y) + .01));
      last = shown().a;
    }
    expect(shown(), hot);
    expect(t.getRect(cardOf('Focus')), b);
    await close(t);
  });

  testWidgets('los atajos llenan el ancho, se compactan con un panel abierto y se encuentran', (t) async {
    double column(String group) => t.getTopLeft(find.text(group).last).dx;
    await boot(t, sec: 'atajos', size: const Size(1900, 1000));
    expect({column('General'), column('Crear'), column('Ir a')}.length, 3);

    await close(t);
    await boot(t, sec: 'atajos');
    final roomy = {column('General'), column('Crear'), column('Ir a')}.length;
    Nav.instance.setRight('inbox');
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    final tight = {column('General'), column('Crear'), column('Ir a')}.length;
    expect(roomy, greaterThanOrEqualTo(2));
    expect(tight, lessThan(roomy));
    expect(t.takeException(), isNull);
    Nav.instance.setRight('inbox');
    await t.enterText(find.byType(TextField).first, 'negrita');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Notas', findRichText: true), findsWidgets);
    await t.testTextInput.receiveAction(TextInputAction.done);
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(t.getRect(find.text('Negrita')).bottom, lessThan(900));
    await t.enterText(find.byType(TextField).first, 'ctrl+k');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Buscar y comandos', findRichText: true), findsOneWidget);
    expect(SettingsView.knows('negrita'), isTrue);
    await close(t);
  });

  testWidgets('Acerca de no pide fotogramas en reposo y cada enlace lleva su icono', (t) async {
    await boot(t, sec: 'acerca');
    for (final (name, icon) in [('Página web', Ic.globe), ('Código en GitHub', Ic.code), ('Escríbeme', Ic.mail)]) {
      expect(find.descendant(of: cardOf(name), matching: find.byIcon(icon)), findsOneWidget, reason: name);
    }
    await t.ensureVisible(find.text('Cuadros usados'));
    await t.pump();
    expect(find.text(focusPaintings.first.title), findsNothing);
    await t.tap(find.text('Cuadros usados'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    for (final p in focusPaintings) {
      expect(find.text(p.title), findsOneWidget);
      expect(find.text('${p.author}, ${p.year}'), findsOneWidget);
    }
    expect(find.textContaining('National Gallery of Art'), findsNWidgets(7));
    expect(t.takeException(), isNull);
    await close(t);
  });
}
