import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/dock.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/mobile/m_menu.dart';
import 'package:tiqo/mobile/m_kit.dart' show MPress, destShort;
import 'package:tiqo/ui/notes/notes_view.dart' show NoteNav;

void main() {
  late AppState s;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es');
    final dir = await Directory.systemTemp.createTemp('tiqo_dock');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  Future<void> boot(WidgetTester t, {Widget? child}) async {
    t.view.physicalSize = const Size(400, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Nav.instance.dest = Dest.today;
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: Nav.instance),
        ChangeNotifierProvider.value(value: Vault.instance),
        ChangeNotifierProvider.value(value: NoteNav.instance),
      ],
      child: MaterialApp(theme: buildTheme(Brightness.dark, s.accent, s.style), home: Scaffold(body: child ?? const Dock(child: SizedBox.expand()))),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('la barra trae lo esencial: Hoy, Calendario, Hábitos y Notas', (t) async {
    s.setSetting('mobileTabs4', null);
    await boot(t);
    expect(dockTabs(s), [Dest.today, Dest.calendar, Dest.habits, Dest.notes]);
    for (final d in [Dest.today, Dest.calendar, Dest.habits, Dest.notes]) {
      expect(find.byIcon(destLine(d)), findsOneWidget, reason: d.name);
    }
    expect(find.text('Más'), findsNothing);
  });

  testWidgets('tocar una sección de la barra', (t) async {
    await boot(t);
    await t.tap(find.byIcon(destLine(Dest.calendar)));
    await t.pumpAndSettle();
    expect(Nav.instance.dest, Dest.calendar);
  });

  testWidgets('mantener y arrastrar por la barra entra en la sección de debajo', (t) async {
    await boot(t);
    final g = await t.startGesture(t.getCenter(find.byIcon(destLine(Dest.today))));
    await t.pump(const Duration(milliseconds: 300));
    await g.moveTo(t.getCenter(find.byIcon(destLine(Dest.calendar))));
    await t.pump(const Duration(milliseconds: 50));
    await g.moveTo(t.getCenter(find.byIcon(destLine(Dest.habits))));
    await t.pump(const Duration(milliseconds: 50));
    await g.up();
    await t.pumpAndSettle();
    expect(Nav.instance.dest, Dest.habits);
  });

  testWidgets('cada icono de la barra lleva su nombre debajo, entero, también en un móvil estrecho', (t) async {
    await t.runAsync(() => (FontLoader('Inter')..addFont(File('fonts/Inter-Bold.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)))).load());
    await boot(t);
    t.view.physicalSize = const Size(340, 740);
    await t.pumpAndSettle();
    for (final l in ['Hoy', 'Calendario', 'Hábitos', 'Notas']) {
      final p = t.renderObject<RenderParagraph>(find.text(l));
      expect(p.didExceedMaxLines, isFalse, reason: l);
      expect(p.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + .5), reason: l);
    }
  });

  testWidgets('el menú «⋯» enseña accesos en cuadrados, listas y el resto de secciones', (t) async {
    await boot(t, child: MobileMenu(onClose: () {}));
    for (final c in ['Hoy', 'Bandeja', 'Calendario', 'Listas', 'Más', 'Matriz']) {
      await t.scrollUntilVisible(find.text(c), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text(c), findsOneWidget, reason: c);
    }
    await t.scrollUntilVisible(find.text('Estudios'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Estudios'));
    await t.pumpAndSettle();
    expect(Nav.instance.dest, Dest.study);
  });

  testWidgets('mantener pulsada una sección del menú la pone en la barra', (t) async {
    s.setSetting('mobileTabs4', null);
    await boot(t, child: MobileMenu(onClose: () {}));
    await t.scrollUntilVisible(find.text('Focus'), 200, scrollable: find.byType(Scrollable).first);
    await t.longPress(find.text('Focus'));
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 6));
    expect(find.text('Toca la sección que quieres cambiar.'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(MPress), matching: find.text(destShort(dockTabs(s)[3]))).last);
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 6));
    expect(dockTabs(s).contains(Dest.focus), isTrue);
    expect(dockTabs(s).length, 4);
    s.setSetting('mobileTabs4', null);
  });

  testWidgets('tirar de la barra hacia arriba abre el menú; un tirón corto no', (t) async {
    await boot(t);
    final at = t.getCenter(find.byType(DockGlass).first);
    await t.dragFrom(at, const Offset(0, -34));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(MobileMenu), findsNothing);
    await t.dragFrom(at, const Offset(0, -140));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(MobileMenu), findsOneWidget);
    expect(t.takeException(), null);
  });
}
