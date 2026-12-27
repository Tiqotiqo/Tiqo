import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/dock.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/logic/note_refs.dart';

void main() {
  late AppState s;
  late Directory dir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = Directory.systemTemp.createTempSync('tiqo_old');
    s = await AppState.load(path: dir.path);
  });

  test('una copia antigua entra entera menos los hábitos', () {
    final now = DateTime(2026, 12, 1).toIso8601String();
    final n = s.importJson(jsonEncode({
      'app': 'tiqo',
      'version': 2,
      'tasks': [
        {'id': 't-old', 'title': 'Leer', 'createdAt': now, 'updatedAt': now, 'habitId': 'h1'},
      ],
      'habits': [
        {'id': 'h1', 'name': 'Leer', 'createdAt': now, 'log': {'2026-12-01': 1}},
      ],
      'focus': [
        {'id': 'f-old', 'start': now, 'minutes': 25, 'habitId': 'h1', 'counted': 25},
      ],
    }));
    expect(n, 2);
    expect(s.tasks['t-old']!.title, 'Leer');
    expect(s.sessions['f-old']!.minutes, 25);
  });

  test('una barra guardada con Hábitos se rellena con otra sección', () {
    s.setSetting('mobileTabs4', 'today,habits,notes,calendar');
    expect(dockTabs(s), [Dest.today, Dest.notes, Dest.calendar, Dest.focus]);
    s.setSetting('mobileTabs4', null);
  });

  test('un enlace a un hábito en una nota se lee como su título', () {
    expect(plainRefs('Voy con [Leer](tiqo-habit:h1#big) cada día'), 'Voy con Leer cada día');
  });
}
