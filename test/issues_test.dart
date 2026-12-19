import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/assistant.dart';
import 'package:tiqo/logic/ics.dart';
import 'package:tiqo/logic/nlp.dart';
import 'package:tiqo/mobile/m_quick.dart';
import 'package:tiqo/ui/common.dart';
import 'package:tiqo/ui/notes/caret_taps.dart';

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('tiqo_issues');
    await Lang.apply('en');
    await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  testWidgets('al volver de segundo plano el campo se conecta otra vez al teclado', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark, const Color(0xFF8B7CF6), AppStyle.values.first),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showMQuickAdd(context, const Sel.smart(SmartList.inbox)),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);

    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    tester.testTextInput.log.clear();
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();

    final calls = [for (final MethodCall c in tester.testTextInput.log) c.method];
    expect(calls, containsAllInOrder(['TextInput.clearClient', 'TextInput.setClient', 'TextInput.show']));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  group('toques en el editor de notas', () {
    late TextEditingController c;
    Future<Offset> open(WidgetTester tester) async {
      c = TextEditingController(text: 'alpha bravo charlie delta echo foxtrot golf hotel');
      addTearDown(c.dispose);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CaretTaps(child: TextField(controller: c, maxLines: null)))));
      return tester.getTopLeft(find.byType(EditableText)) + const Offset(40, 8);
    }

    Future<void> twoTaps(WidgetTester tester, Offset a, Offset b) async {
      await tester.tapAt(a);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.tapAt(b);
      await tester.pumpAndSettle();
    }

    final android = TargetPlatformVariant.only(TargetPlatform.android);

    testWidgets('dos toques seguidos en sitios distintos mueven el cursor', (tester) async {
      final at = await open(tester);
      await twoTaps(tester, at, at + const Offset(60, 0));
      expect(c.selection.isCollapsed, isTrue);
      expect(c.selection.baseOffset, greaterThan(3));
    }, variant: android);

    testWidgets('el doble toque en una palabra la sigue seleccionando', (tester) async {
      final at = await open(tester);
      await twoTaps(tester, at, at + const Offset(6, 2));
      expect(c.selection.textInside(c.text).trim(), 'alpha');
    }, variant: android);

    testWidgets('la pulsación larga sigue seleccionando', (tester) async {
      final at = await open(tester);
      await tester.longPressAt(at);
      await tester.pumpAndSettle();
      expect(c.selection.isCollapsed, isFalse);
    }, variant: android);
  });

  test('las horas siguen el ajuste de 12/24 horas', () {
    final s = AppState.instance;
    final at = DateTime(2026, 12, 19, 15, 5);
    s.setSetting('use24h', true);
    expect([fmtTime(at), fmtMinutes(545), fmtHour(15)], ['15:05', '09:05', '15:00']);
    s.setSetting('use24h', false);
    expect([fmtTime(at), fmtMinutes(545), fmtHour(15), fmtHour(0)], ['3:05 PM', '9:05 AM', '3 PM', '12 AM']);
    s.setSetting('use24h', true);
  });

  test('un número enorme en la entrada rápida no revienta', () {
    final now = DateTime(2026, 12, 19);
    expect(parseQuick('leer for 99999999999999999999 min', now).duration, isNull);
    expect(parseQuick('leer avísame 99999999999999999999 d antes', now).reminders, isEmpty);
    expect(parseQuick('leer for 90 min', now).duration, 90);
  });

  test('un texto con barra invertida sobrevive a exportar e importar el calendario', () {
    final now = DateTime(2026, 12, 19);
    final t = Task(id: 't', title: r'Abrir C:\notas, ya; hoy', due: now, notes: 'uno\ndos', createdAt: now, updatedAt: now);
    final e = parseIcs(exportIcs([t])).single;
    expect(e.title, t.title);
    expect(e.notes, t.notes);
  });

  test('una nota exportada a CSV vuelve como nota', () {
    final s = AppState.instance;
    final now = DateTime.now();
    s.importCsv('title,status\nSoy nota,note\nSoy tarea,open\n');
    bool note(String title) => s.tasks.values.firstWhere((t) => t.title == title && !t.createdAt.isBefore(now)).isNote;
    expect(note('Soy nota'), isTrue);
    expect(note('Soy tarea'), isFalse);
  });

  test('lo que hace el asistente se cuenta en inglés con la app en inglés', () async {
    final before = Lang.es;
    await Lang.apply('en');
    addTearDown(() => Lang.apply(before ? 'es' : 'en'));
    final iso = '${DateTime.now().year}-12-13';
    final h = humanAction('Creada: [765bc25c] Dentist · fecha ${iso}T10:00 · prioridad high · lista Health');
    expect(h, startsWith('Created: Dentist · '));
    expect(h, endsWith('10:00 · high priority · list Health'));
  });
}
