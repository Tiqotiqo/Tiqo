import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/icons.dart' show Ic;
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/split_view.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/calendar/calendar_view.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/menu.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

AppState? _state;

Future<void> _pump(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 80));
  }
}

Future<void> _boot(WidgetTester t, Size z) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  AsciiMotion.enabled = false;
  await t.runAsync(() async {
    if (_state != null) return;
    await initializeDateFormatting();
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(File('fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
    }
    await inter.load();
    _state = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_split')).path);
    await Vault.instance.load();
    seedDemo(_state!);
    seedDemoNotes(Vault.instance);
  });
  t.view
    ..physicalSize = z
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  Nav.instance
    ..dest = Dest.tasks
    ..split = null
    ..openTask = null;
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: _state!),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ],
    child: const TiqoApp(),
  ));
  await _pump(t);
}

Future<void> _end(WidgetTester t) async {
  Nav.instance.closeSplit();
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 8));
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  for (final z in const [Size(1440, 900), Size(1100, 800), Size(900, 700)]) {
    final tag = z.width.toInt();
    testWidgets('«Dividir con» abre su lista al pasar y divide $tag', (t) async {
      await _boot(t, z);
      final ctx = Nav.instance.navigatorKey.currentContext!;
      menuAt<SplitAct>(ctx, Offset(z.width / 2, 60), splitOptsFor(Dest.tasks)).then((f) => f?.call(ctx));
      await _pump(t);
      final row = find.text('Dividir con');
      expect(row, findsOneWidget);
      final g = await t.createGesture(kind: PointerDeviceKind.mouse);
      await g.addPointer(location: Offset.zero);
      addTearDown(g.removePointer);
      await g.moveTo(t.getCenter(row));
      await _pump(t);
      final pick = find.text('Calendario').last;
      final r = t.getRect(pick);
      expect((Offset.zero & z).contains(r.topLeft) && (Offset.zero & z).contains(r.bottomRight), isTrue);
      expect(r.left > t.getRect(row).right || r.right < t.getRect(row).left, isTrue);
      await t.tap(pick);
      await _pump(t);
      expect(Nav.instance.split, Dest.calendar);
      if (z.width >= 1100) {
        expect(find.byType(CalendarView), findsOneWidget);
        expect(t.getTopLeft(find.byType(CalendarView)).dx, greaterThan(t.getRect(find.byType(SplitView)).left + SplitView.minPane));
      }
      expect(t.takeException(), isNull);
      await _end(t);
    });

    testWidgets('el botón de la barra de pestañas abre la lista y divide $tag', (t) async {
      await _boot(t, z);
      final b = find.byWidgetPredicate((w) => w is Icon && w.icon == Ic.split);
      expect(b, findsOneWidget);
      await t.tap(b);
      await _pump(t);
      await t.tap(find.text('Bóveda').last);
      await _pump(t);
      expect(Nav.instance.split, Dest.notes);
      await t.tap(b);
      await _pump(t);
      expect(find.text('Cambiar de lado'), findsOneWidget);
      await t.tap(find.text('Cerrar la vista de al lado'));
      await _pump(t);
      expect(Nav.instance.split, isNull);
      expect(t.takeException(), isNull);
      await _end(t);
    });

    testWidgets('el menú de la pestaña abierta ofrece «Dividir con…» $tag', (t) async {
      await _boot(t, z);
      await t.tapAt(const Offset(230, 20), buttons: kSecondaryButton);
      await _pump(t);
      await t.tap(find.text('Dividir con…'));
      await _pump(t);
      await t.tap(find.text('Bóveda').last);
      await _pump(t);
      expect(Nav.instance.split, Dest.notes);
      await t.tapAt(const Offset(230, 20), buttons: kSecondaryButton);
      await _pump(t);
      expect(find.text('Duplicar'), findsOneWidget);
      expect(find.text('Dividir con…'), findsNothing);
      expect(t.takeException(), isNull);
      await _end(t);
    });
  }
}
