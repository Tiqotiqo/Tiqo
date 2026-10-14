import '../data/models.dart';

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
  Map<String, String>? cur;
  Set<DateTime> ex = {};
  var allDay = false;
  for (final line in lines) {
    if (line == 'BEGIN:VEVENT') {
      cur = {};
      ex = {};
      allDay = false;
      continue;
    }
    if (line == 'END:VEVENT' && cur != null) {
      final start = parseIcsDate(cur['DTSTART'] ?? '');
      if (start != null) {
        var end = parseIcsDate(cur['DTEND'] ?? '');
        if (end == null) {
          final dur = RegExp(r'PT?(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?').firstMatch(cur['DURATION'] ?? '');
          end = dur == null
              ? start.add(Duration(days: allDay ? 1 : 0, hours: allDay ? 0 : 1))
              : start.add(Duration(days: int.tryParse(dur[1] ?? '') ?? 0, hours: int.tryParse(dur[2] ?? '') ?? 0, minutes: int.tryParse(dur[3] ?? '') ?? 0));
        }
        final rule = <String, String>{};
        for (final part in (cur['RRULE'] ?? '').split(';')) {
          final kv = part.split('=');
          if (kv.length == 2) rule[kv[0]] = kv[1];
        }
        out.add(IcsEvent(cur['UID'] ?? '${start.millisecondsSinceEpoch}-${cur['SUMMARY']}', _unescape(cur['SUMMARY'] ?? 'Sin título'), start, end, allDay,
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
  return out;
}

List<CalEvent> expandIcs(List<IcsEvent> items, String calendar, int color, DateTime from, DateTime to) {
  final out = <CalEvent>[];
  const days = {'MO': 1, 'TU': 2, 'WE': 3, 'TH': 4, 'FR': 5, 'SA': 6, 'SU': 7};
  for (final e in items) {
    final len = e.end.difference(e.start);
    void emit(DateTime s) {
      if (e.exdates.contains(s)) return;
      if (s.isAfter(to) || s.add(len).isBefore(from)) return;
      out.add(CalEvent(
        id: '$calendar|${e.uid}|${s.toIso8601String()}',
        title: e.title,
        start: s,
        end: s.add(len),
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
    final count = int.tryParse(e.rrule['COUNT'] ?? '');
    final until = parseIcsDate(e.rrule['UNTIL'] ?? '');
    final byDay = [for (final d in (e.rrule['BYDAY'] ?? '').split(',')) if (days[d.replaceAll(RegExp(r'[-\d+]'), '')] != null) days[d.replaceAll(RegExp(r'[-\d+]'), '')]!];
    var n = 0;
    var cursor = e.start;
    var guard = 0;
    while (guard++ < 5000) {
      if (until != null && cursor.isAfter(until)) break;
      if (count != null && n >= count) break;
      if (cursor.isAfter(to)) break;
      if (freq == 'WEEKLY' && byDay.isNotEmpty) {
        final monday = DateTime(cursor.year, cursor.month, cursor.day - (cursor.weekday - 1), e.start.hour, e.start.minute);
        for (final wd in byDay..sort()) {
          final s = DateTime(monday.year, monday.month, monday.day + wd - 1, e.start.hour, e.start.minute);
          if (s.isBefore(e.start)) continue;
          if (until != null && s.isAfter(until)) break;
          if (count != null && n >= count) break;
          n++;
          emit(s);
        }
        cursor = DateTime(monday.year, monday.month, monday.day + 7 * interval, e.start.hour, e.start.minute);
        continue;
      }
      n++;
      emit(cursor);
      cursor = switch (freq) {
        'DAILY' => DateTime(cursor.year, cursor.month, cursor.day + interval, cursor.hour, cursor.minute),
        'WEEKLY' => DateTime(cursor.year, cursor.month, cursor.day + 7 * interval, cursor.hour, cursor.minute),
        'MONTHLY' => DateTime(cursor.year, cursor.month + interval, cursor.day, cursor.hour, cursor.minute),
        'YEARLY' => DateTime(cursor.year + interval, cursor.month, cursor.day, cursor.hour, cursor.minute),
        _ => to.add(const Duration(days: 1)),
      };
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
      b.write('DTSTART;VALUE=DATE:${_day(start)}\r\nDTEND;VALUE=DATE:${_day(t.due!.add(const Duration(days: 1)))}\r\n');
    }
    if (t.notes.isNotEmpty) b.write('DESCRIPTION:${_esc(t.notes)}\r\n');
    if (!t.isOpen) b.write('STATUS:COMPLETED\r\n');
    b.write('END:VEVENT\r\n');
  }
  b.write('END:VCALENDAR\r\n');
  return b.toString();
}
