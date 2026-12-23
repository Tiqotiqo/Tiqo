import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/habits/habits_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/settings/settings_view.dart';
import 'package:tiqo/ui/tasks/quick_add.dart';

Future<AppState> _boot(WidgetTester tester, Size size) async {
  late AppState s;
  await tester.runAsync(() async {
    AsciiMotion.enabled = false;
    Lang.es = false;
    await initializeDateFormatting('en');
    Intl.defaultLocale = 'en';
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
    final dir = await Directory.systemTemp.createTemp('tiqo_en_test');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Nav.instance.dest = Dest.today;
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: s),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ],
    child: const TiqoApp(),
  ));
  await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
  seedDemo(s);
  seedDemoNotes(Vault.instance);
  seedDemoStudy(Vault.instance);
  return s;
}

void main() {
  tearDown(() => Lang.es = true);

  testWidgets('quick add: clicking the priority chip rewrites the text', (tester) async {
    await _boot(tester, const Size(1440, 900));
    final field = find.descendant(of: find.byType(QuickAdd), matching: find.byType(TextField));
    expect(field, findsOneWidget);
    final examples = RegExp(r'^(Call Ana tomorrow 5pm #family|Hand in the essay friday #history|Water the plants every sunday #home)$');
    expect(find.descendant(of: find.byType(QuickAdd), matching: find.textContaining(examples, findRichText: true)), findsOneWidget);
    await tester.enterText(field, 'Call Ana tomorrow !high');
    await tester.pumpAndSettle();
    await tester.tap(find.text('High').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Low').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'Call Ana tomorrow !low');
  });

  Future<List<String>> sweep(WidgetTester tester, AppState s, List<Size> sizes) async {
    final bad = <String>[];
    Future<void> check(String why) async {
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
      final ex = tester.takeException();
      if (ex != null) {
        bad.add('$why: ${ex is FlutterError ? ex.toStringDeep().split('\n').where((l) => l.contains('overflowed') || l.contains('lib/')).take(3).join(' | ') : ex}');
      }
    }

    for (final size in sizes) {
      tester.view.physicalSize = size;
      for (final d in Dest.values) {
        Nav.instance.go(d);
        await check('$d at $size');
      }
      for (final sec in ['apariencia', 'general', 'fondo', 'barra', 'secciones', 'tareas', 'avisos', 'asistente', 'organizar', 'datos', 'widgets', 'atajos', 'acerca']) {
        SettingsView.debugSec = sec;
        Nav.instance.go(Dest.today);
        await check('leave settings');
        Nav.instance.go(Dest.settings);
        await check('settings $sec at $size');
      }
      SettingsView.debugSec = null;
      for (final h in s.habits.values) {
        HabitNav.open.value = h.id;
        Nav.instance.go(Dest.habits);
        await check('habit ${h.name} at $size');
        Nav.instance.go(Dest.today);
        await check('leave habit');
      }
      HabitNav.open.value = null;
      final note = Vault.instance.notes.values.first;
      NoteNav.instance.open = note.id;
      Nav.instance.go(Dest.notes);
      await check('note at $size');
      Nav.instance.go(Dest.today);
      await check('leave note');
    }
    return bad;
  }

  testWidgets('english: phone screens fit', (tester) async {
    final s = await _boot(tester, const Size(360, 780));
    final bad = await sweep(tester, s, const [Size(360, 780), Size(430, 930)]);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  testWidgets('english: desktop screens fit', (tester) async {
    final s = await _boot(tester, const Size(1280, 900));
    final bad = await sweep(tester, s, const [Size(900, 800), Size(1280, 900), Size(1920, 1080)]);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
