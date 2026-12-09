import 'dart:math';

import '../data/app_state.dart';
import '../data/models.dart';
import '../app/lang.dart';

class Stats {
  Stats(this.s, this.days, {DateTime? now}) : today = dateOnly(now ?? DateTime.now()) {
    from = addDays(today, -(days - 1));
    _compute();
  }

  final AppState s;
  final int days;
  final DateTime today;
  late final DateTime from;

  late List<Task> done;
  late int created;
  late int onTime;

  late int dated;
  late int overdue;
  late List<int> perDay;
  late List<int> focusPerDay;
  late Map<String, int> byList;
  late List<int> byPriority;
  late Map<String, int> byTag;
  late List<int> byWeekday;
  late List<int> byHour;
  late int streak;
  late int bestStreak;
  late Map<DateTime, int> year;
  late double habitRate;
  late int estimateMin;
  late int realMin;
  late int score;
  late int level;

  int get focusTotal => focusPerDay.fold(0, (a, b) => a + b);
  double get avgPerDay => done.length / days;
  int get bestWeekday => _argmax(byWeekday);
  int get bestHour => _argmax(byHour);

  static int _argmax(List<int> v) {
    var best = 0;
    for (var i = 1; i < v.length; i++) {
      if (v[i] > v[best]) best = i;
    }
    return best;
  }

  void _compute() {
    final end = addDays(today, 1);
    bool inRange(DateTime d) => !d.isBefore(from) && d.isBefore(end);
    final all = s.tasks.values.where((t) => t.deletedAt == null && !t.template && !t.isNote);
    done = all.where((t) => t.status == TaskStatus.done && t.completedAt != null && inRange(t.completedAt!)).toList()
      ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
    created = all.where((t) => inRange(t.createdAt)).length;
    dated = done.where((t) => t.due != null).length;
    onTime = done.where((t) => t.due != null && !dateOnly(t.completedAt!).isAfter(dateOnly(t.due!))).length;
    overdue = all.where((t) => t.isLate(DateTime.now())).length;
    perDay = List.filled(days, 0);
    byWeekday = List.filled(7, 0);
    byHour = List.filled(24, 0);
    byPriority = List.filled(4, 0);
    byList = {};
    byTag = {};
    for (final t in done) {
      final i = calDays(from, t.completedAt!);
      if (i >= 0 && i < days) perDay[i]++;
      byWeekday[t.completedAt!.weekday - 1]++;
      byHour[t.completedAt!.hour]++;
      byPriority[t.priority.index]++;
      final name = s.listOf(t)?.name ?? tr('Inbox', 'Bandeja de entrada');
      byList[name] = (byList[name] ?? 0) + 1;
      for (final tag in t.tags) {
        final root = tag.split('/').first;
        byTag[root] = (byTag[root] ?? 0) + 1;
      }
    }
    focusPerDay = List.filled(days, 0);
    for (final x in s.sessions.values) {
      final i = calDays(from, x.start);
      if (i >= 0 && i < days) focusPerDay[i] += x.minutes;
    }
    final doneAll = [for (final t in all) if (t.status == TaskStatus.done && t.completedAt != null) t];
    final completedDays = <DateTime>{for (final t in doneAll) dateOnly(t.completedAt!)};
    streak = 0;
    var d = completedDays.contains(today) ? today : addDays(today, -1);
    while (completedDays.contains(d)) {
      streak++;
      d = addDays(d, -1);
    }
    bestStreak = 0;
    var run = 0;
    DateTime? prev;
    for (final x in completedDays.toList()..sort()) {
      run = prev != null && calDays(prev, x) == 1 ? run + 1 : 1;
      bestStreak = max(bestStreak, run);
      prev = x;
    }
    year = {};
    final yFrom = addDays(today, -364);
    for (final t in doneAll) {
      final k = dateOnly(t.completedAt!);
      if (k.isBefore(yFrom)) continue;
      year[k] = (year[k] ?? 0) + 1;
    }
    var scheduled = 0;
    var hit = 0;
    for (final h in s.habits.values.where((h) => !h.archived)) {
      for (var i = 0; i < days; i++) {
        final x = addDays(from, i);
        if (x.isBefore(h.firstDay) || !h.scheduledOn(x)) continue;
        if (x == today && !h.doneOn(x) && !h.relapseOn(x)) continue;
        scheduled++;
        if (h.doneOn(x)) hit++;
      }
    }
    habitRate = scheduled == 0 ? 0 : hit / scheduled;
    final estimated = done.where((t) => t.estimate > 0 || (t.duration ?? 0) > 0).toList();
    estimateMin = estimated.fold(0, (a, t) => a + (t.estimate > 0 ? t.estimate * 25 : t.duration!));
    realMin = estimated.fold(0, (a, t) => a + t.focusMinutes);
    final allDone = all.where((t) => t.status == TaskStatus.done).length;
    score = allDone * 10 + s.sessions.values.fold<int>(0, (a, b) => a + b.minutes) ~/ 5 + s.habits.values.fold<int>(0, (a, h) => a + (h.quit ? 0 : h.log.length * 3));
    level = sqrt(score / 50).floor() + 1;
  }
}
