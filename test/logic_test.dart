import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/assistant.dart';
import 'package:tiqo/logic/csv.dart';
import 'package:tiqo/logic/ics.dart';
import 'package:tiqo/logic/recurrence.dart';
import 'package:tiqo/logic/reminders.dart';
import 'package:tiqo/ui/calendar/calendar_view.dart' show layoutLanes;
import 'package:tiqo/ui/lock.dart';

Task _task(String title, {DateTime? due, bool hasTime = false, Recurrence? r}) {
  final now = DateTime.now();
  return Task(id: newId(), title: title, due: due, hasTime: hasTime, recurrence: r, createdAt: now, updatedAt: now);
}

void main() {
  late AppState s;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es');
    final dir = await Directory.systemTemp.createTemp('tiqo_logic');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  group('tanda 26-11', () {
    test('addDays cruza el cambio de hora sin saltar días', () {
      expect(dayKey(addDays(DateTime(2026, 10, 24), 1)), '2026-10-25');
      expect(dayKey(addDays(DateTime(2026, 10, 25), 1)), '2026-10-26');
      expect(dayKey(addDays(DateTime(2026, 3, 30), -1)), '2026-03-29');
      expect(addDays(DateTime(2026, 10, 24, 17, 30), 2), DateTime(2026, 10, 26, 17, 30));
    });

    test('«cada mes» desde el 31 vuelve al 31 tras febrero', () {
      final now = DateTime.now();
      final t = _task('Alquiler', due: DateTime(2027, 1, 31), r: const Recurrence(freq: RepeatFreq.monthly));
      s.addTask(t);
      s.complete(t);
      expect(t.due, DateTime(2027, 2, 28));
      s.complete(t);
      expect(t.due, DateTime(2027, 3, 31));
      expect(t.isOpen, true);
      expect(now.isBefore(DateTime(2100)), true);
    });

    test('«No la haré» en una repetida salta solo esa vez', () {
      final t = _task('Gimnasio', due: DateTime(2027, 5, 3), r: const Recurrence(freq: RepeatFreq.daily));
      s.addTask(t);
      s.wontDo(t);
      expect(t.isOpen, true);
      expect(dateOnly(t.due!), DateTime(2027, 5, 4));
    });

    test('hábito de dejar: días limpios, recaídas y racha', () {
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Sin azúcar', quit: true, createdAt: addDays(today, -10));
      expect(h.doneOn(today), true);
      h.log[dayKey(addDays(today, -3))] = 1;
      expect(h.doneOn(addDays(today, -3)), false);
      expect(h.currentStreak(today), 3);
      expect(h.doneOn(addDays(today, 1)), false);
    });

    test('saltar y pausar no rompen la racha', () {
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Leer', createdAt: addDays(today, -20));
      for (var i = 0; i < 6; i++) {
        if (i != 2 && i != 4) h.log[dayKey(addDays(today, -i))] = 1;
      }
      expect(h.currentStreak(today), 2);
      h.skips.add(dayKey(addDays(today, -2)));
      h.pauses.add([dayKey(addDays(today, -4)), dayKey(addDays(today, -4))]);
      expect(h.currentStreak(today), 4);
      expect(Habit.fromJson(h.toJson()).pauses.length, 1);
    });

    test('cambiar el objetivo no reescribe el pasado', () {
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Agua', goal: 4, createdAt: addDays(today, -5));
      h.log[dayKey(addDays(today, -1))] = 4;
      h.setGoal(8, today);
      expect(h.doneOn(addDays(today, -1)), true);
      h.log[dayKey(today)] = 4;
      expect(h.doneOn(today), false);
      expect(Habit.fromJson(h.toJson()).goalOn(addDays(today, -1)), 4);
    });

    test('«veces por semana» no rompe la racha a mitad de semana', () {
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Correr', timesPerWeek: 2, createdAt: addDays(today, -30));
      h.log[dayKey(today)] = 1;
      expect(h.currentStreak(today), greaterThanOrEqualTo(1));
    });
  });

  group('repeticiones mensuales', () {
    test('último día del mes', () {
      const r = Recurrence(freq: RepeatFreq.monthly, monthDay: -1);
      expect(nextOccurrence(r, DateTime(2026, 1, 31)), DateTime(2026, 2, 28));
      expect(nextOccurrence(r, DateTime(2026, 2, 28)), DateTime(2026, 3, 31));
      expect(firstOccurrence(r, DateTime(2026, 4, 10)), DateTime(2026, 4, 30));
    });

    test('día fijo no se desplaza tras un mes corto', () {
      const r = Recurrence(freq: RepeatFreq.monthly, monthDay: 31);
      expect(nextOccurrence(r, DateTime(2026, 1, 31)), DateTime(2026, 2, 28));
      expect(nextOccurrence(r, DateTime(2026, 2, 28)), DateTime(2026, 3, 31));
    });

    test('segundo martes y último viernes', () {
      const second = Recurrence(freq: RepeatFreq.monthly, setPos: 2, posWeekday: 2);
      expect(nextOccurrence(second, DateTime(2026, 11, 10)), DateTime(2026, 12, 8));
      expect(firstOccurrence(second, DateTime(2026, 11, 1)), DateTime(2026, 11, 10));
      const lastFri = Recurrence(freq: RepeatFreq.monthly, setPos: -1, posWeekday: 5);
      expect(nextOccurrence(lastFri, DateTime(2026, 11, 27)), DateTime(2026, 12, 25));
    });

    test('se describe en castellano', () {
      expect(describeRecurrence(const Recurrence(freq: RepeatFreq.monthly, setPos: 2, posWeekday: 2)), contains('segundo martes'));
      expect(describeRecurrence(const Recurrence(freq: RepeatFreq.monthly, monthDay: -1)), contains('último día'));
    });
  });

  group('ICS', () {
    test('lee eventos, todo el día y repeticiones semanales', () {
      const raw = 'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:a\r\nSUMMARY:Clase\\, aula 3\r\nDTSTART:20261102T090000\r\nDTEND:20261102T103000\r\n'
          'RRULE:FREQ=WEEKLY;BYDAY=MO,WE;COUNT=4\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nUID:b\r\nSUMMARY:Fiesta\r\nDTSTART;VALUE=DATE:20261108\r\n'
          'DTEND;VALUE=DATE:20261109\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
      final items = parseIcs(raw);
      expect(items.length, 2);
      expect(items.first.title, 'Clase, aula 3');
      expect(items[1].allDay, isTrue);
      final ev = expandIcs(items, 'c', 0xFF000000, DateTime(2026, 10, 1), DateTime(2026, 12, 31));
      final classes = ev.where((e) => e.title.startsWith('Clase')).toList();
      expect(classes.length, 4);
      expect(classes.map((e) => e.start.weekday).toSet(), {1, 3});
      expect(classes.first.end.difference(classes.first.start).inMinutes, 90);
    });

    test('exporta tareas con fecha', () {
      final out = exportIcs([_task('Hito', due: DateTime(2026, 12, 1))]);
      expect(out, contains('SUMMARY:Hito'));
      expect(out, contains('DTSTART;VALUE=DATE:20261201'));
    });
  });

  group('CSV', () {
    test('comillas, comas y saltos dentro de campos', () {
      final rows = parseCsv('a,b\n"x, y","línea 1\nlínea 2"\n');
      expect(rows[1], ['x, y', 'línea 1\nlínea 2']);
      expect(parseCsv(toCsv([
        ['a "b"', 'c']
      ]))
          .first, ['a "b"', 'c']);
    });

    test('importa una copia de TickTick con subtareas y crea la lista', () {
      const raw = '"Date: 2026-11-23"\n"Version: 7.1"\n'
          '"Folder Name","List Name","Title","Kind","Tags","Content","Is Check list","Start Date","Due Date","Reminder","Repeat","Priority","Status","Created Time","Completed Time","Order","Timezone","Is All Day","Is Floating","Column Name","Column Order","View Mode","taskId","parentId"\n'
          '"","Compras","Leche","TEXT","casa","","N","","2026-11-24T00:00:00+0000","","","5","0","2026-11-20T10:00:00+0000","","1","Europe/Madrid","true","false","","","list","1","0"\n'
          '"","Compras","Entera","TEXT","","","N","","","","","0","2","2026-11-20T10:00:00+0000","2026-11-21T10:00:00+0000","2","Europe/Madrid","","false","","","list","2","1"\n';
      final n = s.importCsv(raw);
      expect(n, 2);
      final leche = s.tasks.values.firstWhere((t) => t.title == 'Leche');
      expect(s.lists[leche.listId]?.name, 'Compras');
      expect(leche.priority, Priority.high);
      expect(leche.tags, ['casa']);
      final entera = s.tasks.values.firstWhere((t) => t.title == 'Entera');
      expect(entera.parentId, leche.id);
      expect(entera.isDone, isTrue);
    });

    test('exporta y vuelve a leer', () {
      final rows = csvRecords(s.exportCsv());
      expect(rows.any((r) => r['title'] == 'Leche'), isTrue);
    });
  });

  group('filtros, plantillas y orden', () {
    test('un filtro guardado selecciona por lista, prioridad y fecha', () {
      final l = s.addList('Filtro test');
      final a = s.addTask(_task('A', due: dateOnly(DateTime.now()))
        ..listId = l.id
        ..priority = Priority.high);
      s.addTask(_task('B', due: dateOnly(DateTime.now()).add(const Duration(days: 30)))..listId = l.id);
      final f = s.saveFilter(SavedFilter(id: newId(), name: 'Urgente', lists: [l.id], priorities: [Priority.high.index], when: 'today'));
      expect(s.tasksFor(Sel.filter(f.id)).map((t) => t.id), [a.id]);
      expect(s.titleOf(Sel.filter(f.id)), 'Urgente');
    });

    test('plantilla con subtareas', () {
      final p = s.addTask(_task('Viaje'));
      s.addTask(_task('Maleta')..parentId = p.id);
      final tpl = s.saveAsTemplate(p);
      expect(tpl.template, isTrue);
      expect(s.tasksFor(const Sel.smart(SmartList.all)).any((t) => t.id == tpl.id), isFalse);
      final copy = s.fromTemplate(tpl, due: DateTime(2026, 12, 1));
      expect(copy.template, isFalse);
      expect(s.subtasksOf(copy.id).single.title, 'Maleta');
    });

    test('mover antes de otra tarea reordena', () {
      final l = s.addList('Orden');
      final x = s.addTask(_task('x')
        ..listId = l.id
        ..order = 1);
      final y = s.addTask(_task('y')
        ..listId = l.id
        ..order = 2);
      final z = s.addTask(_task('z')
        ..listId = l.id
        ..order = 3);
      s.moveBefore(z, x, [x, y, z]);
      final sorted = [x, y, z]..sort((a, b) => a.order.compareTo(b.order));
      expect(sorted.map((t) => t.title).join(), 'zxy');
    });

    test('subtarea sin ciclos', () {
      final a = s.addTask(_task('padre'));
      final b = s.addTask(_task('hija'));
      s.setParent(b, a);
      s.setParent(a, b);
      expect(b.parentId, a.id);
      expect(a.parentId, isNull);
    });

    test('renombrar etiqueta cambia también las hijas', () {
      final t = s.addTask(_task('etq')..tags = ['viejo', 'viejo/sub']);
      s.renameTag('viejo', 'nuevo');
      expect(t.tags, ['nuevo', 'nuevo/sub']);
    });
  });

  group('hábitos y focus', () {
    test('veces por semana: deja de pedirse al cumplir', () {
      final h = Habit(id: newId(), name: 'Correr', createdAt: DateTime(2026, 1, 1), timesPerWeek: 2);
      s.saveHabit(h);
      final mon = DateTime(2026, 11, 16);
      s.habitTap(h, mon);
      s.habitTap(h, mon.add(const Duration(days: 1)));
      expect(h.scheduledOn(mon.add(const Duration(days: 3))), isFalse);
      expect(h.scheduledOn(mon.add(const Duration(days: 7))), isTrue);
    });

    test('cada X días', () {
      final h = Habit(id: newId(), name: 'Regar', createdAt: DateTime(2026, 11, 1), everyDays: 3);
      expect(h.scheduledOn(DateTime(2026, 11, 4)), isTrue);
      expect(h.scheduledOn(DateTime(2026, 11, 5)), isFalse);
    });

    test('completar una tarea enlazada suma al hábito', () {
      final h = Habit(id: newId(), name: 'Leer', createdAt: DateTime(2026, 1, 1));
      s.saveHabit(h);
      final t = s.addTask(_task('Leer 20 páginas')..habitId = h.id);
      s.complete(t);
      expect(h.doneOn(DateTime.now()), isTrue);
      s.toggle(t);
      expect(h.doneOn(DateTime.now()), isFalse);
    });

    test('borrar sesión descuenta los minutos de la tarea', () {
      final t = s.addTask(_task('Estudiar'));
      final f = FocusSession(id: newId(), start: DateTime.now(), minutes: 25, taskId: t.id);
      s.addSession(f);
      expect(t.focusMinutes, 25);
      s.updateSession(f, minutes: 40);
      expect(t.focusMinutes, 40);
      s.deleteSession(f);
      expect(t.focusMinutes, 0);
    });
  });

  group('planificación y recordatorios', () {
    test('carriles para bloques solapados', () {
      final d = DateTime(2026, 1, 1, 9);
      final lanes = layoutLanes([
        (d, d.add(const Duration(hours: 2))),
        (d.add(const Duration(minutes: 30)), d.add(const Duration(hours: 1))),
        (d.add(const Duration(hours: 3)), d.add(const Duration(hours: 4))),
      ]);
      expect(lanes, [(0, 2), (1, 2), (0, 1)]);
    });

    test('planificar coloca tareas sin hora en huecos libres', () {
      final day = dateOnly(DateTime.now()).add(const Duration(days: 40));
      final busy = s.addTask(_task('Reunión', due: DateTime(day.year, day.month, day.day, 9), hasTime: true)..duration = 60);
      final t = s.addTask(_task('Informe', due: day)..duration = 90);
      expect(s.autoSchedule(day, from: 9, to: 18), greaterThanOrEqualTo(1));
      expect(t.hasTime, isTrue);
      expect(t.due!.isBefore(busy.due!.add(const Duration(minutes: 60))) && t.due!.add(const Duration(minutes: 90)).isAfter(busy.due!), isFalse);
    });

    test('recordatorio suena a su hora y una sola vez', () {
      final now = DateTime.now();
      final t = s.addTask(_task('Avisar', due: now.subtract(const Duration(minutes: 2)), hasTime: true)..reminders = [0]);
      final due = Reminders.instance.due(now);
      expect(due.any((a) => a.taskId == t.id), isTrue);
      expect(reminderTime(t, 10), t.due!.subtract(const Duration(minutes: 10)));
    });
  });

  test('copia completa ida y vuelta', () {
    final json = s.exportJson();
    final before = s.tasks.length;
    s.importJson(json);
    expect(s.tasks.length, before);
  });

  test('herramientas del asistente', () {
    s.addTask(_task('Comprar pilas'));
    expect(runTool('search_tasks', {'query': 'pilas'}), contains('Comprar pilas'));
    expect(runTool('comment_task', {'task': 'Comprar pilas', 'text': 'AA'}), contains('Comentado'));
    expect(s.tasks.values.firstWhere((t) => t.title == 'Comprar pilas').comments.single.text, 'AA');
    expect(runTool('list_filter', {}), isNotEmpty);
    expect(runTool('week_summary', {}), contains('# Resumen'));
    expect(runTool('plan_day', {}), startsWith('Colocadas'));
  });

  test('PIN', () {
    expect(pinHash('1234', 'sal'), pinHash('1234', 'sal'));
    expect(pinHash('1234', 'sal'), isNot(pinHash('1235', 'sal')));
  });
}
