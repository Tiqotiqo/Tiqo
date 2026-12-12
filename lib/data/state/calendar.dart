part of '../app_state.dart';

extension CalendarOps on AppState {
  CalSource saveSource(CalSource c) {
    _action(tr('Save calendar', 'Guardar calendario'), () {
      sources[c.id] = c;
      _store('calsources', c.id, c.toJson());
      for (final e in events.values.where((e) => e.calendar == c.id).toList()) {
        e.color = c.color;
        _store('calevents', e.id, e.toJson());
      }
    });
    return c;
  }

  void deleteSource(CalSource c) => _action(tr('Remove calendar', 'Quitar calendario'), () {
        sources.remove(c.id);
        _drop('calsources', c.id);
        for (final e in events.values.where((e) => e.calendar == c.id).toList()) {
          events.remove(e.id);
          _drop('calevents', e.id);
        }
      });

  void replaceEvents(CalSource c, List<CalEvent> items) {
    for (final e in events.values.where((e) => e.calendar == c.id).toList()) {
      events.remove(e.id);
      _eventsBox.delete(e.id);
    }
    for (final e in items) {
      events[e.id] = e;
      _put(_eventsBox, e.id, e.toJson());
    }
    c.synced = DateTime.now();
    sources[c.id] = c;
    _put(_sourcesBox, c.id, c.toJson());
    _changed();
  }

  CalEvent saveEvent(CalEvent e) {
    _action(tr('Save event', 'Guardar evento'), () {
      events[e.id] = e;
      _store('calevents', e.id, e.toJson());
    });
    return e;
  }

  void deleteEvent(CalEvent e) => _action(tr('Delete event', 'Borrar evento'), () {
        events.remove(e.id);
        _drop('calevents', e.id);
      });

  List<CalEvent> examsOn(DateTime d0) {
    final v = Vault.instance;
    if (!setting('examsInCalendar', true) || !v.ready) return const [];
    return [
      for (final sub in v.subjects.values)
        for (final x in sub.exams)
          if (dateOnly(x.date) == d0)
            CalEvent(
              id: 'exam:${sub.id}:${x.id}',
              title: '${Exam.label(x.kind)} · ${sub.name}${x.title.isNotEmpty && x.title != x.kind ? ': ${x.title}' : ''}',
              start: d0,
              end: addDays(d0, 1),
              allDay: true,
              calendar: 'exams',
              color: sub.color,
            ),
    ];
  }

  List<CalEvent> eventsOn(DateTime day) {
    final d0 = dateOnly(day);
    final d1 = addDays(d0, 1);
    return [
      ...events.values.where((e) => (sources[e.calendar]?.visible ?? true) && e.start.isBefore(d1) && (e.end.isAfter(d0) || e.start == d0)),
      ...examsOn(d0),
    ]
      ..sort((a, b) {
        if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
        return a.start.compareTo(b.start);
      });
  }

  List<(DateTime, DateTime)> freeSlots(DateTime day, {int from = 9, int to = 21}) {
    final d = dateOnly(day);
    final busy = <(DateTime, DateTime)>[
      for (final t in tasks.values)
        if (t.isOpen && t.hasTime && t.due != null && dateOnly(t.due!) == d) (t.due!, t.due!.add(Duration(minutes: t.duration ?? 30))),
      for (final e in eventsOn(d))
        if (!e.allDay) (e.start, e.end),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final out = <(DateTime, DateTime)>[];
    var cur = DateTime(d.year, d.month, d.day, from);
    final now = DateTime.now();
    if (d == dateOnly(now) && now.isAfter(cur)) {
      cur = DateTime(now.year, now.month, now.day, now.hour, (now.minute ~/ 15 + 1) * 15);
    }
    final end = DateTime(d.year, d.month, d.day, to);
    for (final (s, e) in busy) {
      if (e.isBefore(cur)) continue;
      if (s.isAfter(cur)) out.add((cur, s.isBefore(end) ? s : end));
      if (e.isAfter(cur)) cur = e;
      if (!cur.isBefore(end)) break;
    }
    if (cur.isBefore(end)) out.add((cur, end));
    return out.where((x) => x.$2.difference(x.$1).inMinutes >= 15).toList();
  }

  int autoSchedule(DateTime day, {int from = 9, int to = 21}) {
    final d = dateOnly(day);
    final pending = tasks.values
        .where((t) => t.isOpen && !t.isNote && !t.template && !t.hasTime && t.due != null && !dateOnly(t.due!).isAfter(d))
        .toList()
      ..sort((a, b) {
        final p = b.priority.index.compareTo(a.priority.index);
        return p != 0 ? p : a.order.compareTo(b.order);
      });
    if (pending.isEmpty) return 0;
    final slots = freeSlots(d, from: from, to: to).map((s) => [s.$1, s.$2]).toList();
    var placed = 0;
    _action(tr('Plan the day', 'Planificar el día'), () {
      for (final t in pending) {
        final need = Duration(minutes: t.duration ?? (t.estimate > 0 ? t.estimate * 25 : 30));
        for (final s in slots) {
          if (s[1].difference(s[0]) >= need) {
            t.due = s[0];
            t.hasTime = true;
            t.duration = need.inMinutes;
            _log(t, tr('Planned', 'Planificada'));
            _saveTask(t);
            s[0] = s[0].add(need);
            placed++;
            break;
          }
        }
      }
    });
    return placed;
  }
}
