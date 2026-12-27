part of '../app_state.dart';

extension FocusOps on AppState {
  void addSession(FocusSession s) => _action(tr('Focus session', 'Sesión de Focus'), () {
        sessions[s.id] = s;
        _store('focus', s.id, s.toJson());
        final t = s.taskId == null ? null : tasks[s.taskId];
        if (t != null) {
          t.focusMinutes += s.minutes;
          t.held = false;
          _saveTask(t);
        }
      });


  void updateSession(FocusSession s, {int? minutes, String? note, DateTime? start, String? taskId, bool clearTask = false}) =>
      _action(tr('Edit session', 'Editar sesión'), () {
        final oldTask = s.taskId == null ? null : tasks[s.taskId];
        final oldMin = s.minutes;
        if (minutes != null) s.minutes = minutes.clamp(1, 24 * 60);
        if (note != null) s.note = note;
        if (start != null) s.start = start;
        if (clearTask) s.taskId = null;
        if (taskId != null) s.taskId = taskId;
        if (oldTask != null) {
          oldTask.focusMinutes = (oldTask.focusMinutes - oldMin).clamp(0, 1 << 30);
          _saveTask(oldTask);
        }
        final t = s.taskId == null ? null : tasks[s.taskId];
        if (t != null) {
          t.focusMinutes += s.minutes;
          _saveTask(t);
        }
        _store('focus', s.id, s.toJson());
      });

  void deleteSession(FocusSession s) => _action(tr('Delete session', 'Borrar sesión'), () {
        final t = s.taskId == null ? null : tasks[s.taskId];
        if (t != null) {
          t.focusMinutes = (t.focusMinutes - s.minutes).clamp(0, 1 << 30);
          _saveTask(t);
        }
        sessions.remove(s.id);
        _drop('focus', s.id);
      });

  int focusMinutesOn(DateTime day) {
    final d = dateOnly(day);
    return sessions.values.where((s) => dateOnly(s.start) == d).fold(0, (a, s) => a + s.minutes);
  }

  int focusMinutesBetween(DateTime from, DateTime to) =>
      sessions.values.where((s) => !s.start.isBefore(from) && s.start.isBefore(to)).fold(0, (a, s) => a + s.minutes);

  void saveCountdown(Countdown c) => _action(tr('Save countdown', 'Guardar cuenta atrás'), () {
        countdowns[c.id] = c;
        _store('countdowns', c.id, c.toJson());
      });

  void deleteCountdown(Countdown c) => _action(tr('Delete countdown', 'Borrar cuenta atrás'), () {
        countdowns.remove(c.id);
        _drop('countdowns', c.id);
      });
}
