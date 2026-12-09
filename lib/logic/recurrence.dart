import '../data/models.dart';
import '../app/lang.dart';

DateTime _addMonths(DateTime d, int months) {
  final total = d.month - 1 + months;
  final year = d.year + (total >= 0 ? total ~/ 12 : (total - 11) ~/ 12);
  final month = total % 12 + 1;
  final last = DateTime(year, month + 1, 0).day;
  final day = d.day > last ? last : d.day;
  return DateTime(year, month, day, d.hour, d.minute);
}

DateTime _addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days, d.hour, d.minute);

int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

DateTime _onMonthDay(int year, int month, int day, DateTime time) {
  final last = _daysIn(year, month);
  final d = day == -1 || day > last ? last : day;
  return DateTime(year, month, d, time.hour, time.minute);
}

DateTime nthWeekday(int year, int month, int pos, int weekday, DateTime time) {
  if (pos == -1) {
    var d = DateTime(year, month, _daysIn(year, month));
    while (d.weekday != weekday) {
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return DateTime(d.year, d.month, d.day, time.hour, time.minute);
  }
  var d = DateTime(year, month, 1);
  while (d.weekday != weekday) {
    d = DateTime(d.year, d.month, d.day + 1);
  }
  final day = d.day + 7 * (pos - 1);
  final safe = day > _daysIn(year, month) ? day - 7 : day;
  return DateTime(year, month, safe, time.hour, time.minute);
}

DateTime nextOccurrence(Recurrence r, DateTime from) {
  final step = r.interval < 1 ? 1 : r.interval;
  switch (r.freq) {
    case RepeatFreq.daily:
      return _addDays(from, step);
    case RepeatFreq.weekdays:
      var d = _addDays(from, 1);
      while (d.weekday > 5) {
        d = _addDays(d, 1);
      }
      return d;
    case RepeatFreq.weekly:
      if (r.weekdays.isEmpty) return _addDays(from, 7 * step);
      final days = [...r.weekdays]..sort();
      for (final w in days) {
        if (w > from.weekday) return _addDays(from, w - from.weekday);
      }
      final weekStart = _addDays(from, 1 - from.weekday);
      return _addDays(weekStart, 7 * step + days.first - 1);
    case RepeatFreq.monthly:
      if (r.setPos != null && r.posWeekday != null) {
        final here = nthWeekday(from.year, from.month, r.setPos!, r.posWeekday!, from);
        if (here.isAfter(from) && step == 1 && dateOnly(here) != dateOnly(from)) return here;
        final m = _addMonths(DateTime(from.year, from.month, 1), step);
        return nthWeekday(m.year, m.month, r.setPos!, r.posWeekday!, from);
      }
      if (r.monthDay != null) {
        final here = _onMonthDay(from.year, from.month, r.monthDay!, from);
        if (step == 1 && dateOnly(here).isAfter(dateOnly(from))) return here;
        final m = _addMonths(DateTime(from.year, from.month, 1), step);
        return _onMonthDay(m.year, m.month, r.monthDay!, from);
      }
      return _addMonths(from, step);
    case RepeatFreq.yearly:
      if (r.monthDay != null && r.monthDay! > 0) return _onMonthDay(from.year + step, from.month, r.monthDay!, from);
      return _addMonths(from, 12 * step);
  }
}

DateTime firstOccurrence(Recurrence r, DateTime today) {
  final t = dateOnly(today);
  if (r.freq == RepeatFreq.weekdays && t.weekday > 5) return nextOccurrence(r, t);
  if (r.freq == RepeatFreq.weekly && r.weekdays.isNotEmpty && !r.weekdays.contains(t.weekday)) {
    return nextOccurrence(r, t);
  }
  if (r.freq == RepeatFreq.monthly && r.setPos != null && r.posWeekday != null) {
    final here = nthWeekday(t.year, t.month, r.setPos!, r.posWeekday!, t);
    return here.isBefore(t) ? nextOccurrence(r, t) : here;
  }
  if (r.freq == RepeatFreq.monthly && r.monthDay != null) {
    final here = _onMonthDay(t.year, t.month, r.monthDay!, t);
    return here.isBefore(t) ? nextOccurrence(r, t) : here;
  }
  return t;
}

DateTime? advance(Task task, DateTime completedAt, {int done = 0}) {
  final r = task.recurrence;
  final due = task.due;
  if (r == null || due == null) return null;
  var base = r.fromCompletion
      ? DateTime(completedAt.year, completedAt.month, completedAt.day, due.hour, due.minute)
      : due;
  var next = nextOccurrence(r, base);
  if (!r.fromCompletion) {
    final today = dateOnly(completedAt);
    while (dateOnly(next).isBefore(today)) {
      next = nextOccurrence(r, next);
    }
  }
  if (r.until != null && dateOnly(next).isAfter(dateOnly(r.until!))) return null;
  if (r.count != null && done + 1 >= r.count!) return null;
  return next;
}

List<String> get _weekdayNames => Lang.es ? const ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'] : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
List<String> get weekdayLong => Lang.es
    ? const ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo']
    : const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
Map<int, String> get _pos => Lang.es
    ? const {1: 'primer', 2: 'segundo', 3: 'tercer', 4: 'cuarto', -1: 'último'}
    : const {1: 'first', 2: 'second', 3: 'third', 4: 'fourth', -1: 'last'};

String describeRecurrence(Recurrence r) {
  final n = r.interval;
  String base;
  switch (r.freq) {
    case RepeatFreq.daily:
      base = n == 1 ? tr('Every day', 'Cada día') : tr('Every $n days', 'Cada $n días');
    case RepeatFreq.weekdays:
      base = tr('Weekdays', 'Días laborables');
    case RepeatFreq.weekly:
      final w = r.weekdays.isEmpty ? '' : ' (${([...r.weekdays]..sort()).map((d) => _weekdayNames[d - 1]).join(', ')})';
      base = (n == 1 ? tr('Every week', 'Cada semana') : tr('Every $n weeks', 'Cada $n semanas')) + w;
    case RepeatFreq.monthly:
      base = n == 1 ? tr('Every month', 'Cada mes') : tr('Every $n months', 'Cada $n meses');
      if (r.setPos != null && r.posWeekday != null) {
        base += tr(', on the ${_pos[r.setPos]} ${weekdayLong[r.posWeekday! - 1]}', ', el ${_pos[r.setPos]} ${weekdayLong[r.posWeekday! - 1]}');
      } else if (r.monthDay == -1) {
        base += tr(', on the last day', ', el último día');
      } else if (r.monthDay != null) {
        base += tr(', on day ${r.monthDay}', ', el día ${r.monthDay}');
      }
    case RepeatFreq.yearly:
      base = n == 1 ? tr('Every year', 'Cada año') : tr('Every $n years', 'Cada $n años');
  }
  if (r.fromCompletion) base += tr(', from completion', ', desde que se completa');
  if (r.count != null) base += tr(', ${r.count} times', ', ${r.count} veces');
  if (r.until != null) base += tr(', until ${r.until!.month}/${r.until!.day}/${r.until!.year}', ', hasta el ${r.until!.day}/${r.until!.month}/${r.until!.year}');
  return base;
}
