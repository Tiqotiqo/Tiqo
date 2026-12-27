import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

void main() {
  setUpAll(() async {
    AsciiMotion.enabled = false;
    await initializeDateFormatting('es');
    await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_keys')).path);
    await Vault.instance.load();
  });
  testWidgets('los atajos siguen vivos después de crear, cancelar o perder el foco', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1400, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: AppState.instance),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ], child: const TiqoApp()));
    Future<void> rest() async {
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    await rest();
    Future<void> ctrl(LogicalKeyboardKey k) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(k);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await rest();
    }

    final nav = Nav.instance;
    for (var i = 0; i < 3; i++) {
      await ctrl(LogicalKeyboardKey.keyN);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await rest();
      await ctrl(LogicalKeyboardKey.digit8);
      expect(nav.dest, Dest.notes);
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump();
      await ctrl(LogicalKeyboardKey.digit4);
      expect(nav.dest, Dest.calendar);
    }

    final open = nav.tabs.length;
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    await ctrl(LogicalKeyboardKey.keyT);
    expect(nav.tabs.length, open + 1, reason: 'una pulsación, una pestaña');

    showDialog<void>(context: nav.navigatorKey.currentContext!, builder: (_) => const SizedBox());
    await rest();
    final at = nav.dest;
    await ctrl(LogicalKeyboardKey.digit8);
    expect(nav.dest, at, reason: 'con una ventana encima no se mueve lo de detrás');
  });
}
