import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/app_state.dart';
import '../data/models.dart';

class Alert {
  Alert({required this.key, required this.title, required this.body, required this.at, this.taskId, this.habitId});
  final String key;
  final String title;
  final String body;
  final DateTime at;
  final String? taskId;
  final String? habitId;
}

DateTime? reminderTime(Task t, int minutesBefore, {int allDayAt = 9 * 60}) {
  final due = t.due;
  if (due == null) return null;
  final base = t.hasTime ? due : DateTime(due.year, due.month, due.day).add(Duration(minutes: allDayAt));
  return base.subtract(Duration(minutes: minutesBefore));
}

String describeReminder(int m, {bool allDay = false}) {
  if (m == 0) return allDay ? 'El mismo día' : 'A la hora';
  if (m % 1440 == 0) return m == 1440 ? '1 día antes' : '${m ~/ 1440} días antes';
  if (m % 60 == 0) return m == 60 ? '1 hora antes' : '${m ~/ 60} horas antes';
  return '$m min antes';
}

class Reminders extends ChangeNotifier {
  Reminders._();
  static final instance = Reminders._();

  final List<Alert> pending = [];
  Timer? _timer;
  final Set<String> _fired = {};
  DateTime? _started;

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
          body: m == 0 ? (t.hasTime ? 'Ahora' : 'Para hoy') : describeReminder(m),
          at: at,
          taskId: t.id,
        ));
      }
      final snooze = s.setting<String?>('snooze:${t.id}', null);
      final sAt = snooze == null ? null : DateTime.tryParse(snooze);
      if (sAt != null && !sAt.isAfter(now)) {
        out.add(Alert(key: 's|${t.id}|$snooze', title: t.title, body: 'Pospuesta', at: sAt, taskId: t.id));
      }
    }
    for (final h in s.habits.values) {
      if (h.archived || !h.scheduledOn(now) || (!h.quit && h.doneOn(now))) continue;
      final snooze = s.setting<String?>('snooze:h:${h.id}', null);
      final sAt = snooze == null ? null : DateTime.tryParse(snooze);
      if (sAt != null && !sAt.isAfter(now)) {
        out.add(Alert(key: 'sh|${h.id}|$snooze', title: h.name, body: 'Pospuesto', at: sAt, habitId: h.id));
      }
      for (final m in h.allReminders) {
        final at = DateTime(now.year, now.month, now.day, 0, m);
        if (at.isAfter(now) || at.isBefore(window)) continue;
        out.add(Alert(key: 'h|${h.id}|${dayKey(now)}|$m', title: h.name, body: h.why.isNotEmpty ? h.why : (h.quit ? 'Sigue así hoy' : 'Hábito de hoy'), at: at, habitId: h.id));
      }
    }
    final digest = s.setting('dailyDigest', -1);
    if (digest >= 0) {
      final at = DateTime(now.year, now.month, now.day, 0, digest);
      if (!at.isAfter(now) && at.isAfter(window)) {
        final n = s.countFor(const Sel.smart(SmartList.today));
        out.add(Alert(key: 'd|${dayKey(now)}', title: 'Tu día', body: n == 0 ? 'Nada pendiente para hoy' : '$n ${n == 1 ? 'tarea' : 'tareas'} para hoy', at: at));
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
    if (a.taskId != null) AppState.instance.setSetting('snooze:${a.taskId}', DateTime.now().add(d).toIso8601String());
    if (a.habitId != null) AppState.instance.setSetting('snooze:h:${a.habitId}', DateTime.now().add(d).toIso8601String());
    dismiss(a);
  }

  void done(Alert a) {
    final s = AppState.instance;
    final t = a.taskId == null ? null : s.tasks[a.taskId];
    if (t != null && t.isOpen) s.complete(t);
    final h = a.habitId == null ? null : s.habits[a.habitId];
    if (h != null && !h.quit && !h.doneOn(DateTime.now())) s.habitTap(h, DateTime.now(), set: h.goalOn(DateTime.now()));
    dismiss(a);
  }
}
