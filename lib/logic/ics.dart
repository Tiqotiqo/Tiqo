import '../data/models.dart';
import 'recurrence.dart' show nthWeekday;
import '../app/lang.dart';

class IcsEvent {
  IcsEvent(this.uid, this.title, this.start, this.end, this.allDay, this.location, this.notes, this.rrule, this.exdates);
  final String uid;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String location;
  final String notes;
  final Map<String, String> rrule;
  final Set<DateTime> exdates;
}

String _unescape(String v) => v.replaceAll(r'\n', '\n').replaceAll(r'\N', '\n').replaceAll(r'\,', ',').replaceAll(r'\;', ';').replaceAll(r'\\', r'\');

DateTime? parseIcsDate(String v) {
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$').firstMatch(v.trim());
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  if (m[4] == null) return DateTime(y, mo, d);
  final h = int.parse(m[4]!), mi = int.parse(m[5]!), s = int.parse(m[6] ?? '0');
  return m[7] == 'Z' ? DateTime.utc(y, mo, d, h, mi, s).toLocal() : DateTime(y, mo, d, h, mi, s);
}

List<IcsEvent> parseIcs(String raw) {
  final lines = <String>[];
  for (final l in raw.replaceAll('\r\n', '\n').split('\n')) {
    if ((l.startsWith(' ') || l.startsWith('\t')) && lines.isNotEmpty) {
      lines[lines.length - 1] += l.substring(1);
    } else {
      lines.add(l);
    }
  }
  final out = <IcsEvent>[];
  final moved = <String, Set<DateTime>>{};
  Map<String, String>? cur;
  Set<DateTime> ex = {};
  var allDay = false;
  var sub = 0;
  for (final raw in lines) {
    final line = raw.trimRight();
    final upper = line.toUpperCase();
    if (upper == 'BEGIN:VEVENT') {
      cur = {};
      ex = {};
      allDay = false;
      sub = 0;
      continue;
    }
    if (cur != null && upper.startsWith('BEGIN:')) {
      sub++;
      continue;
    }
    if (cur != null && sub > 0) {
      if (upper.startsWith('END:')) sub--;
      continue;
    }
    if (upper == 'END:VEVENT' && cur != null) {
      final start = parseIcsDate(cur['DTSTART'] ?? '');
      if (start != null) {
        var end = parseIcsDate(cur['DTEND'] ?? '');
        if (end == null) {
          final dur = RegExp(r'^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$').firstMatch((cur['DURATION'] ?? '').trim());
          int g(int i) => int.tryParse(dur?[i] ?? '') ?? 0;
          end = dur == null
              ? (allDay ? addDays(start, 1) : start.add(const Duration(hours: 1)))
              : addDays(start, 7 * g(1) + g(2)).add(Duration(hours: g(3), minutes: g(4), seconds: g(5)));
        }
        final rule = <String, String>{};
        for (final part in (cur['RRULE'] ?? '').split(';')) {
          final kv = part.split('=');
          if (kv.length == 2) rule[kv[0].toUpperCase()] = kv[1].toUpperCase();
        }
        final uid = cur['UID'] ?? '';
        final rid = parseIcsDate(cur['RECURRENCE-ID'] ?? '');
        if (rid != null && uid.isNotEmpty) (moved[uid] ??= {}).add(rid);
        if ((cur['STATUS'] ?? '').toUpperCase() == 'CANCELLED') {
          cur = null;
          continue;
        }
        out.add(IcsEvent(cur['UID'] ?? '${start.millisecondsSinceEpoch}-${cur['SUMMARY']}', _unescape(cur['SUMMARY'] ?? tr('Untitled', 'Sin título')), start, end, allDay,
            _unescape(cur['LOCATION'] ?? ''), _unescape(cur['DESCRIPTION'] ?? ''), rule, ex));
      }
      cur = null;
      continue;
    }
    if (cur == null) continue;
    final i = line.indexOf(':');
    if (i < 0) continue;
    final head = line.substring(0, i);
    final value = line.substring(i + 1);
    final name = head.split(';').first.toUpperCase();
    if (name == 'DTSTART' && (head.contains('VALUE=DATE') && !head.contains('DATE-TIME') || RegExp(r'^\d{8}$').hasMatch(value.trim()))) allDay = true;
    if (name == 'EXDATE') {
      for (final v in value.split(',')) {
        final d = parseIcsDate(v);
        if (d != null) ex.add(d);
      }
      continue;
    }
    cur[name] = value;
  }
  for (final e in out) {
    final m = moved[e.uid];
    if (m != null && e.rrule.isNotEmpty) e.exdates.addAll(m);
  }
  return out;
}

List<CalEvent> expandIcs(List<IcsEvent> items, String calendar, int color, DateTime from, DateTime to) {
  final out = <CalEvent>[];
  const days = {'MO': 1, 'TU': 2, 'WE': 3, 'TH': 4, 'FR': 5, 'SA': 6, 'SU': 7};
  for (final e in items) {
    final len = e.end.difference(e.start);
    final dayLen = calDays(e.start, e.end);
    DateTime endOf(DateTime s) => e.allDay ? addDays(s, dayLen) : s.add(len);
    void emit(DateTime s) {
      if (e.exdates.contains(s)) return;
      if (s.isAfter(to) || endOf(s).isBefore(from)) return;
      out.add(CalEvent(
        id: '$calendar|${e.uid}|${s.toIso8601String()}',
        title: e.title,
        start: s,
        end: endOf(s),
        allDay: e.allDay,
        calendar: calendar,
        location: e.location,
        notes: e.notes,
        color: color,
      ));
    }

    final freq = e.rrule['FREQ'];
    if (freq == null) {
      emit(e.start);
      continue;
    }
    final interval = int.tryParse(e.rrule['INTERVAL'] ?? '') ?? 1;
    final step = interval < 1 ? 1 : interval;
    final count = int.tryParse(e.rrule['COUNT'] ?? '');
    final untilRaw = (e.rrule['UNTIL'] ?? '').trim();
    var until = parseIcsDate(untilRaw);
    if (until != null && RegExp(r'^\d{8}$').hasMatch(untilRaw)) until = DateTime(until.year, until.month, until.day, 23, 59, 59);
    final byDayRaw = [for (final d in (e.rrule['BYDAY'] ?? '').split(',')) if (d.trim().isNotEmpty) d.trim()];
    final byDay = [for (final d in byDayRaw) if (days[d.replaceAll(RegExp(r'[-\d+]'), '')] != null) days[d.replaceAll(RegExp(r'[-\d+]'), '')]!];
    final posM = freq == 'MONTHLY' && byDayRaw.length == 1 ? RegExp(r'^([+-]?\d)(MO|TU|WE|TH|FR|SA|SU)$').firstMatch(byDayRaw.first) : null;
    final monthDay = freq == 'MONTHLY' ? int.tryParse(e.rrule['BYMONTHDAY'] ?? '') : null;
    final h = e.start.hour, mi = e.start.minute, sec = e.start.second;
    var n = 0;
    var guard = 0;
    for (var k = 0; guard++ < 200000; k++) {
      if (count != null && n >= count) break;
      if (freq == 'WEEKLY' && byDay.isNotEmpty) {
        final monday = DateTime(e.start.year, e.start.month, e.start.day - (e.start.weekday - 1) + 7 * step * k, h, mi, sec);
        if (monday.isAfter(to) || (until != null && monday.isAfter(until))) break;
        for (final wd in byDay..sort()) {
          final s = DateTime(monday.year, monday.month, monday.day + wd - 1, h, mi, sec);
          if (s.isBefore(e.start)) continue;
          if (until != null && s.isAfter(until)) break;
          if (count != null && n >= count) break;
          n++;
          emit(s);
        }
        continue;
      }
      final DateTime s;
      var valid = true;
      switch (freq) {
        case 'DAILY':
          s = DateTime(e.start.year, e.start.month, e.start.day + step * k, h, mi, sec);
        case 'WEEKLY':
          s = DateTime(e.start.year, e.start.month, e.start.day + 7 * step * k, h, mi, sec);
        case 'MONTHLY':
          final m = DateTime(e.start.year, e.start.month + step * k, 1);
          final last = DateTime(m.year, m.month + 1, 0).day;
          if (posM != null) {
            s = nthWeekday(m.year, m.month, int.parse(posM[1]!), days[posM[2]]!, e.start);
          } else if (monthDay != null && monthDay < 0) {
            s = DateTime(m.year, m.month, last + 1 + monthDay, h, mi, sec);
          } else {
            final d = monthDay ?? e.start.day;
            valid = d <= last;
            s = DateTime(m.year, m.month, valid ? d : last, h, mi, sec);
          }
        case 'YEARLY':
          s = DateTime(e.start.year + step * k, e.start.month, e.start.day, h, mi, sec);
          valid = s.day == e.start.day;
        default:
          emit(e.start);
          s = addDays(to, 1);
      }
      if (s.isAfter(to) || (until != null && s.isAfter(until))) break;
      if (!valid || s.isBefore(e.start)) continue;
      n++;
      emit(s);
    }
  }
  return out;
}

String _esc(String v) => v.replaceAll(r'\', r'\\').replaceAll('\n', r'\n').replaceAll(',', r'\,').replaceAll(';', r'\;');

String _stamp(DateTime d) {
  final u = d.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${u.year}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}

String _day(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

String exportIcs(Iterable<Task> tasks) {
  final b = StringBuffer('BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Tiqo//ES\r\nCALSCALE:GREGORIAN\r\n');
  final now = _stamp(DateTime.now());
  for (final t in tasks) {
    if (t.due == null) continue;
    b.write('BEGIN:VEVENT\r\nUID:${t.id}@tiqo\r\nDTSTAMP:$now\r\nSUMMARY:${_esc(t.title)}\r\n');
    if (t.hasTime) {
      final start = t.start ?? t.due!;
      b.write('DTSTART:${_stamp(start)}\r\nDTEND:${_stamp(t.due!.add(Duration(minutes: t.start == null ? (t.duration ?? 30) : 0)))}\r\n');
    } else {
      final start = t.start ?? t.due!;
      b.write('DTSTART;VALUE=DATE:${_day(start)}\r\nDTEND;VALUE=DATE:${_day(addDays(t.due!, 1))}\r\n');
    }
    if (t.notes.isNotEmpty) b.write('DESCRIPTION:${_esc(t.notes)}\r\n');
    if (!t.isOpen) b.write('STATUS:COMPLETED\r\n');
    b.write('END:VEVENT\r\n');
  }
  b.write('END:VCALENDAR\r\n');
  return b.toString();
}
