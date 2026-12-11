part of '../app_state.dart';

extension HabitFocusOps on AppState {
  void saveHabit(Habit h, {String label = 'Guardar hábito'}) => _action(label, () {
        if (h.quit && h.goal != 1) {
          h.goal = 1;
          h.pastGoals.clear();
        }
        _saveHabit(h);
      });

  void deleteHabit(Habit h) => _action('Borrar hábito', () {
        habits.remove(h.id);
        _drop('habits', h.id);
        for (final t in tasks.values.where((t) => t.habitId == h.id).toList()) {
          t.habitId = null;
          _saveTask(t);
        }
      });

  void habitTap(Habit h, DateTime day, {int? set}) => _action(h.quit ? 'Recaída' : 'Marcar hábito', () {
        final k = dayKey(day);
        final c = h.log[k] ?? 0;
        final g = h.quit ? 1 : h.goalOn(day);
        final int v;
        if (h.quit) {
          v = set != null ? (set >= g ? 0 : set) : (c > h.limit ? 0 : h.limit + 1);
        } else {
          v = set ?? (g <= 1 ? (c >= 1 ? 0 : 1) : (c >= g ? 0 : (c + habitStep(g)).clamp(0, g)));
        }
        v <= 0 ? h.log.remove(k) : h.log[k] = v;
        _saveHabit(h);
      });

  void habitNote(Habit h, DateTime day, String note) => _action('Nota de hábito', () {
        final k = dayKey(day);
        note.trim().isEmpty ? h.notes.remove(k) : h.notes[k] = note.trim();
        _saveHabit(h);
      });

  void habitMood(Habit h, DateTime day, int? mood) => _action('Ánimo', () {
        final k = dayKey(day);
        mood == null ? h.mood.remove(k) : h.mood[k] = mood.clamp(1, 5);
        _saveHabit(h);
      });

  void reorderHabits(List<Habit> ordered) => _action('Ordenar hábitos', () {
        for (var i = 0; i < ordered.length; i++) {
          ordered[i].order = i.toDouble();
          _saveHabit(ordered[i]);
        }
      });

  List<Habit> get activeHabits => habits.values.where((h) => !h.archived).toList()..sort((a, b) => a.order.compareTo(b.order));

  void addSession(FocusSession s) => _action('Sesión de Focus', () {
        sessions[s.id] = s;
        _store('focus', s.id, s.toJson());
        final t = s.taskId == null ? null : tasks[s.taskId];
        if (t != null) {
          t.focusMinutes += s.minutes;
          _saveTask(t);
        }
        final h = s.habitId == null ? null : habits[s.habitId];
        if (h != null && !h.quit && !h.doneOn(s.start)) {
          final k = dayKey(s.start);
          s.counted = _focusAmount(h, s);
          h.log[k] = (h.log[k] ?? 0) + s.counted;
          _saveHabit(h);
          _store('focus', s.id, s.toJson());
        }
      });

  int _focusAmount(Habit h, FocusSession s) => h.timed ? s.minutes : 1;

  void updateSession(FocusSession s, {int? minutes, String? note, DateTime? start, String? taskId, bool clearTask = false}) =>
      _action('Editar sesión', () {
        final oldTask = s.taskId == null ? null : tasks[s.taskId];
        final oldMin = s.minutes;
        final h = s.habitId == null ? null : habits[s.habitId];
        if (h != null && s.counted > 0) {
          final k = dayKey(s.start);
          final v = (h.log[k] ?? 0) - s.counted;
          v <= 0 ? h.log.remove(k) : h.log[k] = v;
        }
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
        if (h != null && s.counted > 0) {
          s.counted = h.doneOn(s.start) ? 0 : _focusAmount(h, s);
          final k = dayKey(s.start);
          if (s.counted > 0) h.log[k] = (h.log[k] ?? 0) + s.counted;
          _saveHabit(h);
        }
        _store('focus', s.id, s.toJson());
      });

  void deleteSession(FocusSession s) => _action('Borrar sesión', () {
        final h = s.habitId == null ? null : habits[s.habitId];
        if (h != null && s.counted > 0) {
          final k = dayKey(s.start);
          final v = (h.log[k] ?? 0) - s.counted;
          v <= 0 ? h.log.remove(k) : h.log[k] = v;
          _saveHabit(h);
        }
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

  void saveCountdown(Countdown c) => _action('Guardar cuenta atrás', () {
        countdowns[c.id] = c;
        _store('countdowns', c.id, c.toJson());
      });

  void deleteCountdown(Countdown c) => _action('Borrar cuenta atrás', () {
        countdowns.remove(c.id);
        _drop('countdowns', c.id);
      });
}

extension HabitExtras on AppState {
  void habitSkip(Habit h, DateTime day) => saveHabit(h..skips = (h.skips.contains(dayKey(day)) ? (h.skips..remove(dayKey(day))) : (h.skips..add(dayKey(day)))), label: 'Saltar día');

  void habitPause(Habit h, DateTime from, DateTime to) => saveHabit(h..pauses.add([dayKey(from), dayKey(to)]), label: 'Pausar hábito');

  void habitUnpause(Habit h, List<String> p) => saveHabit(h..pauses.removeWhere((x) => x.join() == p.join()), label: 'Quitar pausa');

  void habitSet(Habit h, DateTime day, int value) => _action('Cambiar día', () {
        final k = dayKey(day);
        value <= 0 ? h.log.remove(k) : h.log[k] = value;
        _saveHabit(h);
      });
}
