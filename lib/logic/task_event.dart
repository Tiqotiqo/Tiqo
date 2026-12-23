import '../app/lang.dart';
import '../data/app_state.dart';
import '../data/models.dart';

extension TaskEventOps on AppState {
  bool canBeEvent(Task t) => t.due != null && t.isOpen && !t.inTrash && !t.isNote && !t.template && t.recurrence == null;

  CalEvent taskToEvent(Task t) {
    final due = t.due!;
    final subs = subtasksOf(t.id);
    final steps = [
      for (final c in t.checklist) '- [${c.done ? 'x' : ' '}] ${c.title}',
      for (final x in subs) '- [${x.isDone ? 'x' : ' '}] ${x.title}',
    ];
    final first = t.start != null && t.start!.isBefore(due) ? t.start! : due;
    final e = CalEvent(
      id: newId(),
      title: t.title,
      start: t.hasTime ? due : dateOnly(first),
      end: t.hasTime ? due.add(Duration(minutes: t.duration ?? 60)) : addDays(dateOnly(due), 1),
      allDay: !t.hasTime,
      notes: [if (t.notes.trim().isNotEmpty) t.notes.trim(), if (steps.isNotEmpty) steps.join('\n')].join('\n\n'),
      color: listOf(t)?.color ?? 0xFF4F90EC,
    );
    group(tr('Turn into event', 'Pasar a evento'), () {
      saveEvent(e);
      trash([t]);
    });
    return e;
  }

  bool canBeTask(CalEvent e) => e.calendar.isEmpty && events.containsKey(e.id);

  Task eventToTask(CalEvent e) {
    final now = DateTime.now();
    final last = e.allDay && e.end.isAfter(addDays(dateOnly(e.start), 1)) ? addDays(dateOnly(e.end), -1) : null;
    final t = Task(
      id: newId(),
      title: e.title,
      notes: [e.location, e.notes].where((x) => x.trim().isNotEmpty).join('\n\n'),
      due: e.allDay ? last ?? dateOnly(e.start) : e.start,
      start: last == null ? null : dateOnly(e.start),
      hasTime: !e.allDay,
      duration: e.allDay ? null : e.end.difference(e.start).inMinutes.clamp(5, 24 * 60),
      reminders: e.allDay ? null : defaultReminders,
      createdAt: now,
      updatedAt: now,
    );
    group(tr('Turn into task', 'Pasar a tarea'), () {
      addTask(t);
      deleteEvent(e);
    });
    return t;
  }

  List<Task> openSubtasks(Task t) => [for (final x in subtasksOf(t.id)) if (x.isOpen && !x.inTrash) x];

  void completeAlone(Task t) => group(tr('Complete task', 'Completar tarea'), () {
        batch(tr('Remove from parent task', 'Sacar de la tarea padre'), openSubtasks(t), (x) => x.parentId = null);
        complete(t);
      });
}
