import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/ui/calendar/blocks.dart';
import 'package:tiqo/ui/tasks/tasks_view.dart';

Task _t(String title, {DateTime? due, Priority? p}) {
  final n = DateTime.now();
  final t = Task(id: newId(), title: title, due: due, createdAt: n, updatedAt: n);
  if (p != null) t.priority = p;
  return t;
}

void main() {
  final today = dateOnly(DateTime.now());
  final tasks = [
    _t('ayer', due: addDays(today, -1)),
    _t('hoy', due: today, p: Priority.high),
    _t('en una semana', due: addDays(today, 7)),
    _t('lejos', due: addDays(today, 8)),
    _t('suelta'),
  ];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = await Directory.systemTemp.createTemp('tiqo_talk');
    await AppState.load(path: dir.path);
  });

  test('cada dato de la frase se queda con lo suyo', () {
    final now = DateTime.now();
    List<String> of(TaskFact f) => [for (final t in tasks) if (f.has(t, now)) t.title];
    expect(of(TaskFact.overdue), ['ayer']);
    expect(of(TaskFact.week), ['hoy', 'en una semana']);
    expect(of(TaskFact.high), ['hoy']);
    expect(of(TaskFact.loose), ['suelta']);
  });

  testWidgets('tocar un dato lo pide', (t) async {
    TaskFact? asked;
    await t.pumpWidget(MaterialApp(home: Material(child: TasksTalk(tasks: tasks, fact: null, onFact: (f) => asked = f))));
    await t.pump(const Duration(seconds: 2));
    await t.tap(find.byKey(const ValueKey<TaskFact?>(TaskFact.overdue)));
    expect(asked, TaskFact.overdue);
    await t.pump(const Duration(seconds: 2));
  });

  for (final (w, h) in [(24.0, 14.0), (40.0, 60.0), (80.0, 44.0), (300.0, 200.0)]) {
    testWidgets('un bloque de $w x $h no se desborda', (t) async {
      await t.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: w, height: h, child: const BlockFace(title: 'Clase de Programación', time: '11:00 – 12:30', color: Colors.blue)))));
      expect(t.takeException(), isNull);
    });
  }
}
