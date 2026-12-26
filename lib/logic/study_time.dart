import '../data/models.dart';
import '../data/vault.dart' show Subject;

({int hour, int weekday})? studyHabit(Iterable<FocusSession> sessions) {
  final hours = List.filled(24, 0.0), days = List.filled(8, 0.0);
  final seen = <DateTime>{};
  var n = 0;
  for (final x in sessions) {
    if (x.minutes <= 0) continue;
    n++;
    seen.add(dateOnly(x.start));
    final h = (x.start.hour + x.start.minute / 60).round() % 24;
    hours[h] += x.minutes;
    hours[(h + 1) % 24] += x.minutes * .5;
    hours[(h + 23) % 24] += x.minutes * .5;
    days[x.start.weekday] += x.minutes;
  }
  if (n < 5 || seen.length < 4) return null;
  int top(List<double> l) => l.indexOf(l.reduce((a, b) => a > b ? a : b));
  return (hour: top(hours), weekday: top(days));
}

DateTime weekStartOf(DateTime now) => addDays(dateOnly(now), -((now.weekday - Habit.weekStart) % 7));

int studiedThisWeek(Subject s, DateTime now) {
  final from = weekStartOf(now);
  return [for (var i = 0; i < 7; i++) s.log[dayKey(addDays(from, i))] ?? 0].fold(0, (a, b) => a + b);
}

typedef StudySpan = ({double from, double to, FocusSession session});

({List<StudySpan> spans, int loose}) studyDay(DateTime day, int logged, Iterable<FocusSession> sessions) {
  final spans = <StudySpan>[];
  var timed = 0;
  for (final x in sessions) {
    if (dateOnly(x.start) != dateOnly(day) || x.minutes <= 0) continue;
    final from = x.start.hour + x.start.minute / 60;
    final to = from + x.minutes / 60;
    spans.add((from: from, to: to > 24 ? 24 : to, session: x));
    timed += x.minutes;
  }
  spans.sort((a, b) => a.from.compareTo(b.from));
  return (spans: spans, loose: logged > timed ? logged - timed : 0);
}

({int from, int to}) studyHours(Iterable<StudySpan> spans) {
  if (spans.isEmpty) return (from: 14, to: 22);
  var a = 24.0, b = 0.0;
  for (final x in spans) {
    if (x.from < a) a = x.from;
    if (x.to > b) b = x.to;
  }
  var from = a.floor(), to = b.ceil();
  while (to - from < 8) {
    if (from > 0) from--;
    if (to - from < 8 && to < 24) to++;
  }
  return (from: from, to: to);
}
