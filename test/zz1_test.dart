import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/ui/tasks/quick_add.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/mobile/m_menu.dart';
import 'package:tiqo/mobile/m_kit.dart' show MenuDots;
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/canvas/draw_board.dart';
import 'package:tiqo/ui/board/board_view.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/timeline/timeline_view.dart';
import 'package:tiqo/ui/habits/habits_view.dart';
import 'package:tiqo/ui/settings/settings_view.dart';
import 'package:tiqo/ui/tasks/task_detail.dart';

AppState? _state;

Future<AppState> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return _state!;
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  final geist = FontLoader('Geist');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    geist.addFont(File('fonts/Geist-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await geist.load();
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(File('fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await inter.load();
  final heavy = FontLoader('NunitoHeavy');
  for (final w in ['600', '700', '800', '900']) {
    heavy.addFont(File('fonts/Nunito-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await heavy.load();
  final dir = await Directory.systemTemp.createTemp('tiqo_test');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  return _state!;
}

Future<AppState> _boot(WidgetTester tester, Size size) async {
  late AppState s;
  await tester.runAsync(() async {
    s = await _load();
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  Nav.instance.dest = Dest.today;
  Nav.instance.sel = const Sel.smart(SmartList.today);
  Nav.instance.openTask = null;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: Nav.instance),
        ChangeNotifierProvider.value(value: FocusController.instance),
        ChangeNotifierProvider.value(value: Wallpaper.instance),
        ChangeNotifierProvider.value(value: Vault.instance),
        ChangeNotifierProvider.value(value: NoteNav.instance),
      ],
      child: const TiqoApp(),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
  return s;
}

void main() {
  setUpAll(_load);

  testWidgets('t', (tester) async {
    final s = await _boot(tester, const Size(1280, 900));
    seedDemo(s); seedDemoNotes(Vault.instance); seedDemoStudy(Vault.instance);
    for (final d in Dest.values) {
      Nav.instance.go(d);
      var n = 0;
      do { await tester.pump(const Duration(milliseconds: 100)); n++; } while (tester.binding.hasScheduledFrame && n < 130);
      tester.takeException();
      if (n > 12) print('TARDA $d 1280 ${n * 100} ms');
    }
  });

}
