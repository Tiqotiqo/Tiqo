import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/logic/backups.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/assistant.dart';
import 'package:tiqo/logic/csv.dart';
import 'package:tiqo/logic/ics.dart';
import 'package:tiqo/logic/nlp.dart';
import 'package:tiqo/logic/stats.dart';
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

  group('auditoría v1', () {
    test('dejar: una recaída hoy pone la racha a cero', () {
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Sin tabaco', quit: true, createdAt: addDays(today, -10));
      expect(h.currentStreak(today), 11);
      h.log[dayKey(today)] = 1;
      expect(h.currentStreak(today), 0);
    });

    test('dejar: una recaída en un día no programado también corta la mejor racha', () {
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Sin redes', quit: true, createdAt: addDays(today, -9), weekdays: [today.weekday]);
      h.log[dayKey(addDays(today, -4))] = 1;
      expect(h.bestStreak(), 5);
    });

    test('veces por semana: una semana en pausa no rompe la racha', () {
      final mon = DateTime(2026, 11, 2);
      final h = Habit(id: newId(), name: 'Nadar', createdAt: DateTime(2026, 10, 1), timesPerWeek: 2);
      h.log[dayKey(DateTime(2026, 10, 27))] = 1;
      h.log[dayKey(DateTime(2026, 10, 29))] = 1;
      h.pauses.add([dayKey(mon), dayKey(addDays(mon, 6))]);
      h.log[dayKey(DateTime(2026, 11, 10))] = 1;
      expect(h.currentStreak(DateTime(2026, 11, 11)), 3);
    });

    test('porcentaje: hoy sin hacer todavía no baja la media', () {
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Agua', createdAt: addDays(today, -3));
      for (var i = 1; i <= 3; i++) {
        h.log[dayKey(addDays(today, -i))] = 1;
      }
      expect(h.rate(today), 1.0);
      h.log[dayKey(today)] = 1;
      expect(h.rate(today), 1.0);
    });

    test('porcentaje: cuenta desde el inicio aunque sea anterior a la creación', () {
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Meditar', createdAt: today, start: addDays(today, -4));
      h.log[dayKey(addDays(today, -4))] = 1;
      h.log[dayKey(addDays(today, -3))] = 1;
      expect(h.rate(today), 0.5);
    });

    test('estadísticas: hoy pendiente no baja «Hábitos cumplidos» y las recaídas no dan puntos', () {
      for (final h in s.habits.values.toList()) {
        s.deleteHabit(h);
      }
      final today = dateOnly(DateTime.now());
      final h = Habit(id: newId(), name: 'Andar', createdAt: addDays(today, -2));
      h.log[dayKey(addDays(today, -1))] = 1;
      h.log[dayKey(addDays(today, -2))] = 1;
      s.saveHabit(h);
      expect(Stats(s, 7).habitRate, 1.0);
      final before = Stats(s, 7).score;
      final q = Habit(id: newId(), name: 'Sin azúcar', quit: true, createdAt: addDays(today, -2), log: {dayKey(today): 3});
      s.saveHabit(q);
      expect(Stats(s, 7).score, before);
      s.deleteHabit(h);
      s.deleteHabit(q);
    });

    test('editar una sesión de Focus mueve lo que sumó al hábito', () {
      final h = Habit(id: newId(), name: 'Estudiar', goal: 60, unit: 'min', createdAt: DateTime(2026, 1, 1));
      s.saveHabit(h);
      final day = DateTime(2026, 11, 20, 10);
      final f = FocusSession(id: newId(), start: day, minutes: 25, habitId: h.id);
      s.addSession(f);
      expect(h.countOn(day), 25);
      s.updateSession(f, minutes: 40);
      expect(h.countOn(day), 40);
      s.updateSession(f, start: DateTime(2026, 11, 21, 10));
      expect(h.countOn(day), 0);
      expect(h.countOn(DateTime(2026, 11, 21)), 40);
      s.deleteSession(f);
      expect(h.countOn(DateTime(2026, 11, 21)), 0);
    });

    test('Focus y tareas no apuntan recaídas en un hábito de dejar', () {
      final h = Habit(id: newId(), name: 'Sin móvil', quit: true, createdAt: DateTime(2026, 1, 1));
      s.saveHabit(h);
      s.addSession(FocusSession(id: newId(), start: DateTime.now(), minutes: 25, habitId: h.id));
      final t = s.addTask(_task('Desconectar')..habitId = h.id);
      s.complete(t);
      expect(h.countOn(DateTime.now()), 0);
    });

    test('saltar una repetición mueve también el inicio', () {
      final t = _task('Viaje', due: DateTime(2027, 6, 10), r: const Recurrence(freq: RepeatFreq.weekly))..start = DateTime(2027, 6, 8);
      s.addTask(t);
      s.skipOccurrence(t);
      expect(dateOnly(t.due!), DateTime(2027, 6, 17));
      expect(t.start, DateTime(2027, 6, 15));
    });

    test('completar una repetición la saca de «En curso»', () {
      final t = s.addTask(_task('Informe semanal', due: DateTime(2027, 6, 10), r: const Recurrence(freq: RepeatFreq.weekly))..started = true);
      s.complete(t);
      expect(t.isOpen, isTrue);
      expect(t.started, isFalse);
    });

    test('aviso de tarea sin hora el día del cambio de hora', () {
      final t = _task('Sin hora', due: DateTime(2026, 3, 29));
      expect(reminderTime(t, 0), DateTime(2026, 3, 29, 9));
      final t2 = _task('Con hora', due: DateTime(2026, 3, 30, 10), hasTime: true);
      expect(reminderTime(t2, 1440), DateTime(2026, 3, 29, 10));
    });

    test('cuenta atrás anual del 29 de febrero', () {
      final c = Countdown(id: newId(), title: 'Cumple', date: DateTime(2024, 2, 29), yearly: true);
      expect(c.nextDate(DateTime(2027, 1, 10)), DateTime(2027, 2, 28));
      expect(c.nextDate(DateTime(2027, 3, 1)), DateTime(2028, 2, 29));
    });

    test('lenguaje natural: meses cortos y fechas imposibles', () {
      expect(parseQuick('pagar en 1 mes', DateTime(2027, 1, 31)).due, DateTime(2027, 2, 28));
      expect(parseQuick('fiesta en 1 año', DateTime(2028, 2, 29)).due, DateTime(2029, 2, 28));
      expect(parseQuick('cita el 31 de febrero', DateTime(2027, 1, 10)).due, isNull);
      expect(parseQuick('cobrar el día 31', DateTime(2026, 11, 26)).due, DateTime(2026, 12, 31));
    });

    test('ICS: mensual del 31 y anual del 29 de febrero no se desplazan', () {
      const raw = 'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:m\r\nSUMMARY:Cierre\r\nDTSTART:20270131T100000\r\nDTEND:20270131T110000\r\n'
          'RRULE:FREQ=MONTHLY;COUNT=3\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nUID:y\r\nSUMMARY:Bisiesto\r\nDTSTART;VALUE=DATE:20240229\r\n'
          'DTEND;VALUE=DATE:20240301\r\nRRULE:FREQ=YEARLY\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
      final ev = expandIcs(parseIcs(raw), 'c', 0, DateTime(2024, 1, 1), DateTime(2028, 12, 31));
      final m = ev.where((e) => e.title == 'Cierre').map((e) => e.start).toList();
      expect(m, [DateTime(2027, 1, 31, 10), DateTime(2027, 3, 31, 10), DateTime(2027, 5, 31, 10)]);
      final y = ev.where((e) => e.title == 'Bisiesto').map((e) => e.start).toList();
      expect(y, [DateTime(2024, 2, 29), DateTime(2028, 2, 29)]);
    });

    test('ICS: evento diario antiguo, UNTIL de solo fecha, todo el día con cambio de hora y excepciones', () {
      const raw = 'BEGIN:VCALENDAR\r\n'
          'BEGIN:VEVENT\r\nUID:old\r\nSUMMARY:Pastilla\r\nDTSTART:19950101T080000\r\nDTEND:19950101T081000\r\nRRULE:FREQ=DAILY\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:u\r\nSUMMARY:Curso\r\nDTSTART:20261102T180000\r\nDTEND:20261102T190000\r\nRRULE:FREQ=DAILY;UNTIL=20261104\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:w\r\nSUMMARY:Libre\r\nDTSTART;VALUE=DATE:20260322\r\nDTEND;VALUE=DATE:20260323\r\nRRULE:FREQ=WEEKLY;COUNT=2\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:r\r\nSUMMARY:Reunión\r\nDTSTART:20261102T090000\r\nDTEND:20261102T100000\r\nRRULE:FREQ=DAILY;COUNT=3\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:r\r\nSUMMARY:Reunión movida\r\nRECURRENCE-ID:20261103T090000\r\nDTSTART:20261103T120000\r\nDTEND:20261103T130000\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:x\r\nSUMMARY:Semana\r\nDTSTART:20261102T090000\r\nDURATION:P1W\r\nEND:VEVENT\r\n'
          'BEGIN:VEVENT\r\nUID:p\r\nSUMMARY:Pleno\r\nDTSTART:20261110T170000\r\nDTEND:20261110T180000\r\nRRULE:FREQ=MONTHLY;BYDAY=2TU;COUNT=2\r\nEND:VEVENT\r\n'
          'END:VCALENDAR\r\n';
      final ev = expandIcs(parseIcs(raw), 'c', 0, DateTime(2026, 3, 1), DateTime(2026, 12, 31));
      expect(ev.where((e) => e.title == 'Pastilla').length, greaterThan(250));
      expect(ev.where((e) => e.title == 'Curso').length, 3);
      final libre = ev.where((e) => e.title == 'Libre').toList();
      expect(libre[1].end, DateTime(2026, 3, 30));
      final r = ev.where((e) => e.title.startsWith('Reunión')).map((e) => e.start).toList()..sort();
      expect(r, [DateTime(2026, 11, 2, 9), DateTime(2026, 11, 3, 12), DateTime(2026, 11, 4, 9)]);
      expect(ev.firstWhere((e) => e.title == 'Semana').end, DateTime(2026, 11, 9, 9));
      expect(ev.where((e) => e.title == 'Pleno').map((e) => e.start).toList(), [DateTime(2026, 11, 10, 17), DateTime(2026, 12, 8, 17)]);
    });

    test('Estudios: horario y repasos por días de calendario', () {
      final sub = Subject(id: 'x', name: 'Mates', slots: [StudySlot(7, 9 * 60, 10 * 60)]);
      final next = sub.nextClass(DateTime(2026, 3, 28, 12));
      expect(next!.$1, DateTime(2026, 3, 29, 9));
      final t = Topic(id: 't', name: 'Límites', status: 1, last: DateTime(2026, 11, 24, 22));
      expect(t.dueForReview(DateTime(2026, 11, 26, 8)), isTrue);
    });
  });

  group('extras v1', () {
    test('rehacer vuelve a aplicar lo deshecho y se vacía con una acción nueva', () {
      final t = s.addTask(_task('Rehacer'));
      s.update(t, (t) => t.title = 'Rehecha');
      expect(s.undo(), isTrue);
      expect(s.tasks[t.id]!.title, 'Rehacer');
      expect(s.canRedo, isTrue);
      expect(s.redo(), isTrue);
      expect(s.tasks[t.id]!.title, 'Rehecha');
      expect(s.undo(), isTrue);
      s.addTask(_task('Otra'));
      expect(s.canRedo, isFalse);
      expect(s.redo(), isFalse);
    });

    test('borrar una tarea no borra los bytes del adjunto hasta la limpieza', () {
      final t = s.addTask(_task('Con adjunto'));
      s.attach(t, 'a.txt', Uint8List.fromList([1, 2, 3]));
      final id = t.attachments.single.id;
      s.purge(t);
      expect(s.fileBytes(id), isNotNull);
      s.undo();
      expect(s.tasks[t.id]!.attachments.single.id, id);
      expect(s.fileBytes(id), isNotNull);
      s.purge(s.tasks[t.id]!);
      expect(s.cleanOrphanFiles(), greaterThanOrEqualTo(1));
      expect(s.fileBytes(id), isNull);
    });

    test('avisos de notas, cuentas atrás y exámenes', () {
      final v = Vault.instance;
      final now = DateTime.now();
      final n = v.newNote(title: 'Llamar al banco');
      v.setNoteReminder(n, now.subtract(const Duration(minutes: 1)));
      expect(Note.fromJson(n.toJson()).remindAt, n.remindAt);
      final today = dateOnly(now);
      final c = Countdown(id: newId(), title: 'Viaje', date: today);
      s.saveCountdown(c);
      final sub = v.newSubject('Física');
      sub.exams.add(Exam(id: 'ex1', title: 'Parcial', kind: 'Parcial', date: addDays(today, 7)));
      v.saveSubject(sub);
      final night = DateTime(now.year, now.month, now.day, 23, 59);
      final due = Reminders.instance.due(night);
      expect(due.any((a) => a.countdownId == c.id), isTrue);
      expect(due.any((a) => a.subjectId == sub.id && a.body == 'Dentro de 7 días'), isTrue);
      expect(Reminders.instance.due(now).any((a) => a.noteId == n.id), isTrue);
      v.setNoteReminder(n, null);
      expect(Reminders.instance.due(now).any((a) => a.noteId == n.id), isFalse);
      v.deleteNote(n);
      v.deleteSubject(sub);
      s.deleteCountdown(c);
    });

    test('asistente: cambiar, borrar tareas y añadir a una nota', () {
      final l = s.addList('Casa');
      s.addTask(_task('Regar plantas'));
      expect(runTool('update_task', {'task': 'Regar plantas', 'title': 'Regar las plantas', 'priority': 'alta', 'list': 'casa', 'due': 'mañana a las 10'}),
          startsWith('Cambiada'));
      final t = s.tasks.values.firstWhere((t) => t.title == 'Regar las plantas');
      expect(t.priority, Priority.high);
      expect(t.listId, l.id);
      expect(t.hasTime, isTrue);
      expect(t.due!.hour, 10);
      expect(runTool('update_task', {'task': t.id.substring(0, 8), 'due': 'ninguna'}), startsWith('Cambiada'));
      expect(t.due, isNull);
      expect(runTool('delete_task', {'task': 'Regar las plantas'}), startsWith('A la papelera'));
      expect(t.inTrash, isTrue);
      s.undo();
      expect(s.tasks[t.id]!.inTrash, isFalse);
      final n = Vault.instance.newNote(title: 'Diario', body: 'Hoy');
      expect(runTool('append_note', {'title': 'diario', 'text': 'Más cosas'}), startsWith('Añadido'));
      expect(n.body, 'Hoy\n\nMás cosas');
      Vault.instance.deleteNote(n);
    });
  });

  group('tanda 27-11', () {
    test('copia automática: crea el archivo, no repite el mismo día y guarda solo las últimas', () async {
      s.setSetting('lastBackup', null);
      final path = await AutoBackup.runNow();
      expect(path, isNotNull);
      expect(File(path!).existsSync(), isTrue);
      expect(File(path).readAsStringSync(), contains('"app": "tiqo"'));
      expect(s.setting<String>('lastBackup', ''), isNotEmpty);
      for (var i = 0; i < 10; i++) {
        final f = File('${AutoBackup.folder}/tiqo-2000-01-${(i + 1).toString().padLeft(2, '0')}.json')..writeAsStringSync('{}');
        f.setLastModifiedSync(DateTime(2000, 1, i + 1));
      }
      await AutoBackup.runNow();
      expect((await AutoBackup.list()).length, AutoBackup.keep);
      expect((await AutoBackup.list()).first.$1, path);
    });

    test('sesión: pestañas y sección se guardan y se recuperan', () {
      final nav = Nav.instance;
      nav.go(Dest.habits);
      nav.newTab(Dest.calendar);
      final snap = nav.snapshot();
      nav.go(Dest.stats);
      nav.restore(snap);
      expect(nav.dest, Dest.calendar);
      expect(nav.tabs.length, greaterThanOrEqualTo(2));
    });
  });

  test('avisos futuros (para programarlos en el sistema): tareas y su fecha, nada pasado ni hecho', () {
    final now = DateTime.now();
    final tomorrow = addDays(dateOnly(now), 1);
    final t = Task(id: newId(), title: 'Aviso de prueba', due: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10), hasTime: true, reminders: [0, 30], createdAt: now, updatedAt: now);
    s.addTask(t);
    final up = Reminders.instance.upcoming(now);
    final mine = up.where((a) => a.taskId == t.id).toList();
    expect(mine.length, 2);
    expect(mine.first.at, DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9, 30));
    expect(up.every((a) => a.at.isAfter(now)), isTrue);
    s.complete(s.tasks[t.id]!);
    expect(Reminders.instance.upcoming(now).where((a) => a.taskId == t.id), isEmpty);
  });
}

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
