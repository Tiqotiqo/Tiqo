import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/ui/today/day_strip.dart';

void main() {
  late AppState s;
  final today = DateTime(2026, 7, 15);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es');
    final dir = await Directory.systemTemp.createTemp('tiqo_tira');
    s = await AppState.load(path: dir.path);
  });

  Future<ValueNotifier<DateTime>> boot(WidgetTester t, {double width = 220, int weeks = 1, DateTime? day}) async {
    final v = ValueNotifier(day ?? today);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark, s.accent, s.style),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: ValueListenableBuilder(valueListenable: v, builder: (_, d, _) => DayStrip(day: d, today: today, load: DayLoad.all(s), weeks: weeks, onPick: (x) => v.value = x)),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    return v;
  }

  Task task(DateTime d, {String? list, bool done = false}) => Task(id: newId(), title: 'x', due: d, listId: list, completedAt: done ? d : null, status: done ? TaskStatus.done : TaskStatus.open, createdAt: d, updatedAt: d);

  testWidgets('tocar un día lo elige y la columna viaja, no aparece de golpe', (t) async {
    final v = await boot(t);
    await t.tap(find.text('17'));
    await t.pump();
    expect(v.value, DateTime(2026, 7, 17));
    await t.pump(const Duration(milliseconds: 60));
    expect(t.hasRunningAnimations, isTrue);
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.text('17')).style!.color, isSameColorAs(C.text, threshold: .01));
    expect(t.widget<Text>(find.text('16')).style!.color, isSameColorAs(C.muted, threshold: .01));
    final dot = find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).color == nowColor);
    expect(dot, findsOneWidget);
    expect(find.descendant(of: find.ancestor(of: find.text('15'), matching: find.byType(DayNumber)), matching: dot), findsOneWidget);
    expect(t.widget<Text>(find.text('15')).style!.fontWeight, FontWeight.w700);
  });

  testWidgets('deslizar pasa de semana y conserva el día de la semana', (t) async {
    final v = await boot(t);
    await t.fling(find.byType(DayStrip), const Offset(-160, 0), 800);
    await t.pumpAndSettle();
    expect(v.value, DateTime(2026, 7, 22));
    await t.fling(find.byType(DayStrip), const Offset(160, 0), 800);
    await t.pumpAndSettle();
    expect(v.value, today);
  });

  testWidgets('volver a hoy desde lejos no elige días por el camino', (t) async {
    final v = await boot(t, day: DateTime(2026, 7, 29));
    final seen = <DateTime>[];
    v.addListener(() => seen.add(v.value));
    v.value = today;
    await t.pumpAndSettle();
    expect(seen, [today]);
    expect(find.text('15'), findsOneWidget);
    v.value = DateTime(2027, 3, 3);
    await t.pumpAndSettle();
    v.value = today;
    await t.pumpAndSettle();
    expect(seen, [today, DateTime(2027, 3, 3), today]);
  });

  testWidgets('la semana empieza el día que dicen los ajustes', (t) async {
    s.setSetting('weekStart', 7);
    addTearDown(() => s.setSetting('weekStart', null));
    await boot(t);
    expect(t.getCenter(find.text('12')).dx, lessThan(t.getCenter(find.text('13')).dx));
    expect(find.text('19'), findsNothing);
  });

  testWidgets('dos semanas a la vez en ancho, con las celdas iguales', (t) async {
    await boot(t, width: 760, weeks: 2);
    final a = t.getCenter(find.text('13')).dx, b = t.getCenter(find.text('14')).dx, z = t.getCenter(find.text('26')).dx;
    expect(b - a, closeTo(760 / 14, .6));
    expect(z - a, closeTo(13 * 760 / 14, .6));
  });

  test('los puntos enseñan colores distintos primero y el día hecho se cierra', () {
    final l1 = TaskList(id: 'l1', name: 'A', color: 0xFF4F90EC, order: 0), l2 = TaskList(id: 'l2', name: 'B', color: 0xFF4DBD72, order: 1);
    s.lists['l1'] = l1;
    s.lists['l2'] = l2;
    final d = DateTime(2026, 7, 16), e = DateTime(2026, 7, 14);
    for (final t in [task(d, list: 'l1'), task(d, list: 'l1'), task(d, list: 'l2'), task(e, done: true)]) {
      s.tasks[t.id] = t;
    }
    final all = DayLoad.all(s);
    expect(all[d]!.open.take(2).toSet(), {l1.colorValue, l2.colorValue});
    expect(all[d]!.open.length, 3);
    expect(all[d]!.closed, isFalse);
    expect(all[e]!.closed, isTrue);
    s.tasks.clear();
    s.lists.clear();
  });
}
