import 'package:flutter/widgets.dart';

import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/reminders.dart';
import '../../ui/focus/focus_view.dart';
import '../../ui/study/study_view.dart' show subjectIcon;
import '../icons.dart';
import '../lang.dart';

enum LiveKind { alert, focus, now, next }

class Live {
  const Live(this.kind, {required this.id, required this.title, this.sub = '', this.color, required this.icon, this.start, this.end, this.task, this.subject, this.alert});
  final LiveKind kind;
  final String id;
  final String title;
  final String sub;
  final Color? color;
  final IconData icon;
  final DateTime? start;
  final DateTime? end;
  final Task? task;
  final Subject? subject;
  final Alert? alert;

  int minutesTo(DateTime at, DateTime now) => (at.difference(now).inSeconds / 60).ceil();

  double progress(DateTime now) {
    final a = start, b = end;
    if (a == null || b == null || !b.isAfter(a)) return 0;
    return (now.difference(a).inSeconds / b.difference(a).inSeconds).clamp(0.0, 1.0);
  }
}

class DayItem {
  const DayItem({required this.id, required this.start, this.end, required this.title, this.sub = '', required this.color, required this.icon, this.task, this.subject});
  final String id;
  final DateTime start;
  final DateTime? end;
  final String title;
  final String sub;
  final Color color;
  final IconData icon;
  final Task? task;
  final Subject? subject;

  bool over(DateTime now) => (end ?? start.add(const Duration(minutes: 1))).isBefore(now);
  bool on(DateTime now) => end != null && !start.isAfter(now) && end!.isAfter(now);
}

List<Task> todayTasks(AppState s, [DateTime? at]) {
  final today = dateOnly(at ?? DateTime.now());
  return s.tasks.values
      .where((t) =>
          t.isOpen &&
          t.deletedAt == null &&
          !t.template &&
          !t.isNote &&
          t.due != null &&
          !dateOnly(t.due!).isAfter(today) &&
          (t.parentId == null || !s.tasks.containsKey(t.parentId)))
      .toList()
    ..sort((a, b) {
      final la = dateOnly(a.due!).isBefore(today), lb = dateOnly(b.due!).isBefore(today);
      if (la != lb) return la ? 1 : -1;
      if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
      return a.due!.compareTo(b.due!);
    });
}

List<Habit> habitsToday(AppState s) {
  final today = dateOnly(DateTime.now());
  return s.habits.values.where((h) => !h.archived && h.scheduledOn(today)).toList()..sort((a, b) => a.order.compareTo(b.order));
}

int doneToday(AppState s) {
  final today = dateOnly(DateTime.now());
  return s.tasks.values.where((t) => t.isDone && t.deletedAt == null && t.completedAt != null && dateOnly(t.completedAt!) == today).length +
      habitsToday(s).where((h) => h.doneOn(today)).length;
}

List<DayItem> dayItems(AppState s, DateTime now) {
  final today = dateOnly(now);
  final v = Vault.instance;
  return [
    if (v.ready)
      for (final sub in v.subjects.values)
        for (final sl in sub.slots)
          if (sl.day == today.weekday)
            DayItem(
              id: 'class:${sub.id}:${sl.start}',
              start: DateTime(today.year, today.month, today.day, 0, sl.start),
              end: DateTime(today.year, today.month, today.day, 0, sl.end),
              title: sub.name,
              sub: sub.room,
              color: Color(sub.color),
              icon: subjectIcon(sub),
              subject: sub,
            ),
    for (final e in s.eventsOn(today))
      if (!e.allDay) DayItem(id: 'event:${e.id}', start: e.start, end: e.end.isAfter(e.start) ? e.end : null, title: e.title, sub: e.location, color: Color(e.color), icon: IcF.calendarDays),
    for (final t in todayTasks(s, now))
      if (t.hasTime && dateOnly(t.due!) == today) DayItem(id: 'task:${t.id}', start: t.due!, title: t.title, color: s.colorOf(t), icon: IcF.squareCheck, task: t),
  ]..sort((a, b) => a.start.compareTo(b.start));
}

List<Live> liveNow(AppState s, FocusController f, DateTime now, {List<Alert>? alerts, int within = 60}) {
  final pending = alerts ?? Reminders.instance.pending;
  final items = dayItems(s, now);
  final on = items.where((x) => x.on(now)).lastOrNull;
  final next = items.where((x) => x.start.isAfter(now) && x.start.difference(now).inMinutes < within).firstOrNull;
  Live of(DayItem x, LiveKind k) => Live(k, id: x.id, title: x.title, sub: x.sub, color: x.color, icon: x.icon, start: x.start, end: x.end, task: x.task, subject: x.subject);
  final soon = next != null && next.start.difference(now).inMinutes < 10;
  final sub = f.subjectId == null ? null : Vault.instance.subjects[f.subjectId];
  return [
    if (pending.isNotEmpty)
      Live(LiveKind.alert,
          id: 'alert:${pending.first.key}',
          title: pending.length == 1 ? pending.first.title : tr('${pending.length} reminders', '${pending.length} avisos'),
          sub: pending.first.body,
          icon: alertIcon(pending.first),
          alert: pending.first),
    if (f.running || f.elapsed > 0)
      Live(LiveKind.focus,
          id: 'focus',
          title: f.phase != FocusPhase.work && !f.stopwatch ? tr('Break', 'Descanso') : (s.tasks[f.taskId]?.title ?? sub?.name ?? (f.stopwatch ? tr('Stopwatch', 'Cronómetro') : tr('Focus', 'Concentración'))),
          icon: IcF.timer,
          color: sub == null ? null : Color(sub.color),
          task: s.tasks[f.taskId],
          subject: sub),
    if (next != null && soon) of(next, LiveKind.next),
    if (on != null) of(on, LiveKind.now),
    if (next != null && !soon) of(next, LiveKind.next),
  ];
}

IconData alertIcon(Alert a) => a.habitId != null
    ? IcF.flame
    : a.noteId != null
        ? IcF.fileText
        : a.bookId != null
            ? IcF.book
            : a.subjectId != null
                ? IcF.notebook
                : IcF.bell;

String shortSpan(int minutes) {
  if (minutes < 60) return '${minutes < 0 ? 0 : minutes} min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
}

String clockOf(int secs) {
  final h = secs ~/ 3600, m = (secs % 3600) ~/ 60, s = secs % 60;
  final ms = '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  return h > 0 ? '$h:$ms' : ms;
}
