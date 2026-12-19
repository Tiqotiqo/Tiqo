import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/vault.dart';
import '../app/lang.dart';

class Alert {
  Alert({required this.key, required this.title, required this.body, required this.at, this.taskId, this.habitId, this.noteId, this.countdownId, this.subjectId, this.bookId});
  final String key;
  final String title;
  final String body;
  final DateTime at;
  final String? taskId;
  final String? habitId;

  final String? noteId;

  final String? countdownId;

  final String? subjectId;

  final String? bookId;
}

DateTime? reminderTime(Task t, int minutesBefore, {int allDayAt = 9 * 60}) {
  final due = t.due;
  if (due == null) return null;
  final base = t.hasTime ? due : DateTime(due.year, due.month, due.day, 0, allDayAt);
  if (minutesBefore % 1440 == 0) return addDays(base, -minutesBefore ~/ 1440);
  return base.subtract(Duration(minutes: minutesBefore));
}

String describeReminder(int m, {bool allDay = false}) {
  if (m == 0) return allDay ? tr('Same day', 'El mismo día') : tr('At the time', 'A la hora');
  if (m % 1440 == 0) return m == 1440 ? tr('1 day before', '1 día antes') : tr('${m ~/ 1440} days before', '${m ~/ 1440} días antes');
  if (m % 60 == 0) return m == 60 ? tr('1 hour before', '1 hora antes') : tr('${m ~/ 60} hours before', '${m ~/ 60} horas antes');
  return tr('$m min before', '$m min antes');
}

class Reminders extends ChangeNotifier {
  Reminders._();
  static final instance = Reminders._();

  final List<Alert> pending = [];
  Timer? _timer;
  final Set<String> _fired = {};
  DateTime? _started;

  static const _bookAt = 20 * 60;

  static String _away(Book b, DateTime at) {
    final n = calDays(b.lastRead!, at);
    final gone = n == 1 ? tr('1 day without reading it', 'Llevas 1 día sin leerlo') : tr('$n days without reading it', 'Llevas $n días sin leerlo');
    return b.page > 0 ? '$gone · ${tr('you\'re on page ${b.page}', 'vas por la página ${b.page}')}' : gone;
  }

  void start() {
    if (_timer != null) return;
    final binding = WidgetsBinding.instance.runtimeType.toString();
    if (binding.contains('Test')) return;
    _started = DateTime.now();
    final s = AppState.instance;
    _fired.addAll([for (final v in s.setting<List>('firedReminders', const [])) v as String]);
    check();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => check());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  @visibleForTesting
  List<Alert> due(DateTime now) {
    final s = AppState.instance;
    final out = <Alert>[];
    final window = now.subtract(const Duration(hours: 12));
    final allDayAt = s.setting('allDayReminder', 9 * 60);
    for (final t in s.tasks.values) {
      if (!t.isOpen || t.template || t.isNote) continue;
      for (final m in t.reminders) {
        final at = reminderTime(t, m, allDayAt: allDayAt);
        if (at == null || at.isAfter(now) || at.isBefore(window)) continue;
        out.add(Alert(
          key: 't|${t.id}|${at.toIso8601String()}',
          title: t.title,
          body: m == 0 ? (t.hasTime ? tr('Now', 'Ahora') : tr('For today', 'Para hoy')) : describeReminder(m),
          at: at,
          taskId: t.id,
        ));
      }
      final snooze = s.setting<String?>('snooze:${t.id}', null);
      final sAt = snooze == null ? null : DateTime.tryParse(snooze);
      if (sAt != null && !sAt.isAfter(now)) {
        out.add(Alert(key: 's|${t.id}|$snooze', title: t.title, body: tr('Snoozed', 'Pospuesta'), at: sAt, taskId: t.id));
      }
    }
    for (final h in s.habits.values) {
      if (h.archived || !h.scheduledOn(now) || (!h.quit && h.doneOn(now))) continue;
      final snooze = s.setting<String?>('snooze:h:${h.id}', null);
      final sAt = snooze == null ? null : DateTime.tryParse(snooze);
      if (sAt != null && !sAt.isAfter(now)) {
        out.add(Alert(key: 'sh|${h.id}|$snooze', title: h.name, body: tr('Snoozed', 'Pospuesto'), at: sAt, habitId: h.id));
      }
      for (final m in h.allReminders) {
        final at = DateTime(now.year, now.month, now.day, 0, m);
        if (at.isAfter(now) || at.isBefore(window)) continue;
        out.add(Alert(key: 'h|${h.id}|${dayKey(now)}|$m', title: h.name, body: h.why.isNotEmpty ? h.why : (h.quit ? tr('Keep it up today', 'Sigue así hoy') : tr('Today\'s habit', 'Hábito de hoy')), at: at, habitId: h.id));
      }
    }
    final digest = s.setting('dailyDigest', -1);
    final dayAt = DateTime(now.year, now.month, now.day, 0, digest >= 0 ? digest : 9 * 60);
    final dayDue = !dayAt.isAfter(now);
    final today = dateOnly(now);
    if (dayDue) {
      for (final c in s.countdowns.values) {
        if (c.nextDate(today) != today) continue;
        out.add(Alert(key: 'c|${c.id}|${dayKey(today)}', title: c.title, body: tr('It\'s today', 'Es hoy'), at: dayAt, countdownId: c.id));
      }
    }
    final v = Vault.instance;
    if (v.ready) {
      for (final n in v.notes.values) {
        final at = n.remindAt;
        if (at != null && !at.isAfter(now) && !at.isBefore(window)) {
          out.add(Alert(key: 'n|${n.id}|${at.toIso8601String()}', title: n.title.isEmpty ? tr('Note', 'Nota') : n.title, body: tr('Note', 'Nota'), at: at, noteId: n.id));
        }
        final snooze = s.setting<String?>('snooze:n:${n.id}', null);
        final sAt = snooze == null ? null : DateTime.tryParse(snooze);
        if (sAt != null && !sAt.isAfter(now)) {
          out.add(Alert(key: 'sn|${n.id}|$snooze', title: n.title.isEmpty ? tr('Note', 'Nota') : n.title, body: tr('Snoozed', 'Pospuesta'), at: sAt, noteId: n.id));
        }
      }
      for (final b in v.books.values) {
        final at = b.nudgeAfter(window, _bookAt);
        if (at != null && !at.isAfter(now)) out.add(Alert(key: 'b|${b.id}|${at.toIso8601String()}', title: b.title, body: _away(b, at), at: at, bookId: b.id));
        final snooze = s.setting<String?>('snooze:b:${b.id}', null);
        final sAt = snooze == null ? null : DateTime.tryParse(snooze);
        if (sAt != null && !sAt.isAfter(now)) out.add(Alert(key: 'sb|${b.id}|$snooze', title: b.title, body: tr('Snoozed', 'Pospuesto'), at: sAt, bookId: b.id));
      }
      if (dayDue) {
        for (final sub in v.subjects.values) {
          for (final x in sub.exams) {
            final left = calDays(today, x.date);
            if (left != 7 && left != 1) continue;
            out.add(Alert(
              key: 'e|${sub.id}|${x.id}|$left|${dayKey(x.date)}',
              title: '${Exam.label(x.kind)} · ${sub.name}${x.title.isNotEmpty && x.title != x.kind ? ': ${x.title}' : ''}',
              body: left == 1 ? tr('Tomorrow', 'Mañana') : tr('In 7 days', 'Dentro de 7 días'),
              at: dayAt,
              subjectId: sub.id,
            ));
          }
        }
      }
    }
    if (digest >= 0) {
      final at = DateTime(now.year, now.month, now.day, 0, digest);
      if (!at.isAfter(now) && at.isAfter(window)) {
        final n = s.countFor(const Sel.smart(SmartList.today));
        out.add(Alert(key: 'd|${dayKey(now)}', title: tr('Your day', 'Tu día'), body: n == 0 ? tr('Nothing pending today', 'Nada pendiente para hoy') : tr('$n ${n == 1 ? 'task' : 'tasks'} for today', '$n ${n == 1 ? 'tarea' : 'tareas'} para hoy'), at: at));
      }
    }
    return out.where((a) => !_fired.contains(a.key)).toList()..sort((a, b) => a.at.compareTo(b.at));
  }

  List<Alert> upcoming(DateTime now, {int days = 7}) {
    final s = AppState.instance;
    final out = <Alert>[];
    final until = now.add(Duration(days: days));
    bool inRange(DateTime at) => at.isAfter(now) && at.isBefore(until);
    final allDayAt = s.setting('allDayReminder', 9 * 60);
    for (final t in s.tasks.values) {
      if (!t.isOpen || t.template || t.isNote) continue;
      for (final m in t.reminders) {
        final at = reminderTime(t, m, allDayAt: allDayAt);
        if (at == null || !inRange(at)) continue;
        out.add(Alert(key: 't|${t.id}|${at.toIso8601String()}', title: t.title, body: m == 0 ? (t.hasTime ? tr('Now', 'Ahora') : tr('For today', 'Para hoy')) : describeReminder(m), at: at, taskId: t.id));
      }
      final sAt = DateTime.tryParse(s.setting<String?>('snooze:${t.id}', null) ?? '');
      if (sAt != null && inRange(sAt)) out.add(Alert(key: 's|${t.id}|${sAt.toIso8601String()}', title: t.title, body: tr('Snoozed', 'Pospuesta'), at: sAt, taskId: t.id));
    }
    final today = dateOnly(now);
    for (var i = 0; i <= days; i++) {
      final day = addDays(today, i);
      for (final h in s.habits.values) {
        if (h.archived || !h.scheduledOn(day) || (!h.quit && h.doneOn(day))) continue;
        for (final m in h.allReminders) {
          final at = DateTime(day.year, day.month, day.day, 0, m);
          if (!inRange(at)) continue;
          out.add(Alert(key: 'h|${h.id}|${dayKey(day)}|$m', title: h.name, body: h.why.isNotEmpty ? h.why : (h.quit ? tr('Keep it up today', 'Sigue así hoy') : tr('Today\'s habit', 'Hábito de hoy')), at: at, habitId: h.id));
        }
      }
      final digest = s.setting('dailyDigest', -1);
      final dayAt = DateTime(day.year, day.month, day.day, 0, digest >= 0 ? digest : 9 * 60);
      if (inRange(dayAt)) {
        for (final c in s.countdowns.values) {
          if (c.nextDate(day) == day) out.add(Alert(key: 'c|${c.id}|${dayKey(day)}', title: c.title, body: tr('It\'s today', 'Es hoy'), at: dayAt, countdownId: c.id));
        }
        final v = Vault.instance;
        if (v.ready) {
          for (final sub in v.subjects.values) {
            for (final x in sub.exams) {
              final left = calDays(day, x.date);
              if (left != 7 && left != 1) continue;
              out.add(Alert(
                key: 'e|${sub.id}|${x.id}|$left|${dayKey(x.date)}',
                title: '${Exam.label(x.kind)} · ${sub.name}${x.title.isNotEmpty && x.title != x.kind ? ': ${x.title}' : ''}',
                body: left == 1 ? tr('Tomorrow', 'Mañana') : tr('In 7 days', 'Dentro de 7 días'),
                at: dayAt,
                subjectId: sub.id,
              ));
            }
          }
        }
        if (digest >= 0) {
          final n = i == 0 ? s.countFor(const Sel.smart(SmartList.today)) : -1;
          out.add(Alert(key: 'd|${dayKey(day)}', title: tr('Your day', 'Tu día'), body: n < 0 ? tr('See what you have today', 'Mira lo que tienes para hoy') : (n == 0 ? tr('Nothing pending today', 'Nada pendiente para hoy') : tr('$n ${n == 1 ? 'task' : 'tasks'} for today', '$n ${n == 1 ? 'tarea' : 'tareas'} para hoy')), at: dayAt));
        }
      }
    }
    final v = Vault.instance;
    if (v.ready) {
      for (final b in v.books.values) {
        final at = b.nudgeAfter(now, _bookAt);
        if (at != null && inRange(at)) out.add(Alert(key: 'b|${b.id}|${at.toIso8601String()}', title: b.title, body: _away(b, at), at: at, bookId: b.id));
        final snooze = s.setting<String?>('snooze:b:${b.id}', null);
        final sAt = snooze == null ? null : DateTime.tryParse(snooze);
        if (sAt != null && inRange(sAt)) out.add(Alert(key: 'sb|${b.id}|$snooze', title: b.title, body: tr('Snoozed', 'Pospuesto'), at: sAt, bookId: b.id));
      }
      for (final n in v.notes.values) {
        final at = n.remindAt;
        if (at != null && inRange(at)) out.add(Alert(key: 'n|${n.id}|${at.toIso8601String()}', title: n.title.isEmpty ? tr('Note', 'Nota') : n.title, body: tr('Note', 'Nota'), at: at, noteId: n.id));
      }
    }
    return out.where((a) => !_fired.contains(a.key)).toList()..sort((a, b) => a.at.compareTo(b.at));
  }

  void check() {
    final now = DateTime.now();
    final fresh = due(now);
    if (fresh.isEmpty) return;
    for (final a in fresh) {
      _fired.add(a.key);
      if (a.key.startsWith('s|')) AppState.instance.setSetting('snooze:${a.taskId}', null);
      if (a.key.startsWith('sh|')) AppState.instance.setSetting('snooze:h:${a.habitId}', null);
      if (a.key.startsWith('sb|')) AppState.instance.setSetting('snooze:b:${a.bookId}', null);
      if (a.key.startsWith('sn|')) AppState.instance.setSetting('snooze:n:${a.noteId}', null);
      if (!pending.any((p) => p.key == a.key)) pending.add(a);
    }
    final keep = _fired.toList();
    AppState.instance.setSetting('firedReminders', keep.length > 400 ? keep.sublist(keep.length - 400) : keep);
    if (_started != null) notifyListeners();
  }

  void dismiss(Alert a) {
    pending.removeWhere((x) => x.key == a.key);
    notifyListeners();
  }

  void snooze(Alert a, Duration d) {
    final at = snoozeUntil(DateTime.now(), d).toIso8601String();
    if (a.taskId != null) AppState.instance.setSetting('snooze:${a.taskId}', at);
    if (a.habitId != null) AppState.instance.setSetting('snooze:h:${a.habitId}', at);
    if (a.noteId != null) AppState.instance.setSetting('snooze:n:${a.noteId}', at);
    if (a.bookId != null) AppState.instance.setSetting('snooze:b:${a.bookId}', at);
    dismiss(a);
  }

  static DateTime snoozeUntil(DateTime now, Duration d) {
    final days = d.inDays;
    final rest = d - Duration(days: days);
    return days == 0 ? now.add(d) : addDays(now, days).add(rest);
  }

  void done(Alert a) {
    final s = AppState.instance;
    final t = a.taskId == null ? null : s.tasks[a.taskId];
    if (t != null && t.isOpen) s.complete(t);
    final h = a.habitId == null ? null : s.habits[a.habitId];
    if (h != null && !h.quit && !h.doneOn(DateTime.now())) s.habitTap(h, DateTime.now(), set: h.goalOn(DateTime.now()));
    if (a.bookId != null) Vault.instance.readToday(a.bookId!);
    final n = a.noteId == null ? null : Vault.instance.notes[a.noteId];
    if (n != null && n.remindAt != null && !n.remindAt!.isAfter(DateTime.now())) Vault.instance.setNoteReminder(n, null);
    dismiss(a);
  }
}
