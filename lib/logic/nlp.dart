import '../data/models.dart';
import 'recurrence.dart';

enum TokenKind { date, time, repeat, priority, tag, list, duration, reminder }

class Token {
  const Token(this.start, this.end, this.kind);
  final int start;
  final int end;
  final TokenKind kind;
}

class ParsedTask {
  String title = '';
  DateTime? due;
  bool hasTime = false;
  Priority? priority;
  String? listName;
  List<String> tags = [];
  Recurrence? recurrence;
  int? duration;
  List<int> reminders = [];
  List<Token> tokens = [];
}

const _b = r'(?<![\p{L}\p{N}_])';
const _e = r'(?![\p{L}\p{N}_])';

const _weekdaysEs = {
  'lunes': 1,
  'martes': 2,
  'miercoles': 3,
  'miércoles': 3,
  'jueves': 4,
  'viernes': 5,
  'sabado': 6,
  'sábado': 6,
  'domingo': 7,
};
const _weekdaysEn = {
  'monday': 1,
  'tuesday': 2,
  'wednesday': 3,
  'thursday': 4,
  'friday': 5,
  'saturday': 6,
  'sunday': 7,
};
const _monthsEs = {
  'enero': 1,
  'febrero': 2,
  'marzo': 3,
  'abril': 4,
  'mayo': 5,
  'junio': 6,
  'julio': 7,
  'agosto': 8,
  'septiembre': 9,
  'setiembre': 9,
  'octubre': 10,
  'noviembre': 11,
  'diciembre': 12,
};
const _monthsEn = {
  'january': 1,
  'jan': 1,
  'february': 2,
  'feb': 2,
  'march': 3,
  'april': 4,
  'apr': 4,
  'may': 5,
  'june': 6,
  'jun': 6,
  'july': 7,
  'jul': 7,
  'august': 8,
  'aug': 8,
  'september': 9,
  'sept': 9,
  'sep': 9,
  'october': 10,
  'oct': 10,
  'november': 11,
  'nov': 11,
  'december': 12,
  'dec': 12,
};

int? _weekday(String s) => _weekdaysEs[s.toLowerCase()] ?? _weekdaysEn[s.toLowerCase()];

String _alt(Iterable<String> words) => (words.toList()..sort((a, b) => b.length.compareTo(a.length))).join('|');

final _wd = _alt([..._weekdaysEs.keys, ..._weekdaysEn.keys]);
final _mEs = _alt(_monthsEs.keys);
final _mEn = _alt(_monthsEn.keys);

RegExp _re(String p) => RegExp('$_b(?:$p)$_e', caseSensitive: false, unicode: true);

const _numWords = {
  'un': 1, 'una': 1, 'uno': 1, 'a': 1, 'an': 1,
  'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10,
  'once': 11, 'doce': 12, 'quince': 15, 'veinte': 20, 'treinta': 30,
  'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10,
};

final _nw = _alt(_numWords.keys.where((k) => k.length > 2));

int _num(String s) => int.tryParse(s) ?? _numWords[s.toLowerCase()] ?? 1;

ParsedTask parseQuick(String input, DateTime now, {List<String> listNames = const []}) {
  final out = ParsedTask();
  final taken = List<bool>.filled(input.length, false);

  bool free(Match m) {
    for (var i = m.start; i < m.end; i++) {
      if (taken[i]) return false;
    }
    return true;
  }

  void take(Match m, TokenKind kind) {
    for (var i = m.start; i < m.end; i++) {
      taken[i] = true;
    }
    out.tokens.add(Token(m.start, m.end, kind));
  }

  Match? first(RegExp re) {
    for (final m in re.allMatches(input)) {
      if (m.end > m.start && free(m)) return m;
    }
    return null;
  }

  int? hour;
  int minute = 0;
  DateTime? date;

  final repeatRules = <(RegExp, Recurrence Function(Match))>[
    (
      _re('(?:cada|todos los|todas las|every)\\s+((?:$_wd)(?:\\s*(?:,|y|e|and)\\s*(?:$_wd))*)'),
      (m) {
        final days = RegExp(_wd, caseSensitive: false, unicode: true)
            .allMatches(m.group(1)!)
            .map((x) => _weekday(x.group(0)!)!)
            .toSet()
            .toList()
          ..sort();
        return Recurrence(freq: RepeatFreq.weekly, weekdays: days);
      }
    ),
    (_re('d[ií]as laborables|entre semana|every weekday|weekdays'), (_) => const Recurrence(freq: RepeatFreq.weekdays)),
    (
      _re('(?:cada|every)\\s+(\\d+|$_nw)\\s+(d[ií]as|days|semanas|weeks|meses|months|a[ñn]os|years)'),
      (m) {
        final n = _num(m.group(1)!);
        final u = m.group(2)!.toLowerCase();
        final f = u.startsWith('d')
            ? RepeatFreq.daily
            : (u.startsWith('s') || u.startsWith('w'))
                ? RepeatFreq.weekly
                : (u.startsWith('me') || u.startsWith('mo'))
                    ? RepeatFreq.monthly
                    : RepeatFreq.yearly;
        return Recurrence(freq: f, interval: n);
      }
    ),
    (
      _re('cada d[ií]a|todos los d[ií]as|a diario|diariamente|diario|every day|everyday|daily'),
      (_) => const Recurrence(freq: RepeatFreq.daily)
    ),
    (_re('cada semana|semanalmente|semanal|every week|weekly'), (_) => const Recurrence(freq: RepeatFreq.weekly)),
    (_re('cada mes|mensualmente|mensual|every month|monthly'), (_) => const Recurrence(freq: RepeatFreq.monthly)),
    (
      _re('cada a[ñn]o|anualmente|anual|every year|yearly|annually'),
      (_) => const Recurrence(freq: RepeatFreq.yearly)
    ),
  ];
  for (final (re, make) in repeatRules) {
    final m = first(re);
    if (m != null) {
      out.recurrence = make(m);
      take(m, TokenKind.repeat);
      break;
    }
  }

  final durM = first(_re('(?:durante|for)\\s+(\\d+)\\s*(min|minutos|minutes|mins|h|horas?|hours?)'));
  if (durM != null) {
    final n = int.parse(durM.group(1)!);
    out.duration = durM.group(2)!.toLowerCase().startsWith('h') ? n * 60 : n;
    take(durM, TokenKind.duration);
  }

  final partRules = <(RegExp, int)>[
    (_re('por la ma[ñn]ana|in the morning|this morning'), 9),
    (_re('al mediod[ií]a|mediod[ií]a|at noon|noon'), 12),
    (_re('por la tarde|in the afternoon|this afternoon'), 16),
    (_re('por la noche|esta noche|tonight|in the evening|this evening'), 20),
  ];
  for (final (re, h) in partRules) {
    final m = first(re);
    if (m != null) {
      hour = h;
      take(m, TokenKind.time);
      break;
    }
  }

  if (hour == null) {
    const part = '(?:\\s+de\\s+la\\s+(ma[ñn]ana|tarde|noche|madrugada))?';
    const frac = '(?:\\s+(y\\s+media|y\\s+cuarto|menos\\s+cuarto))?';
    final timeRules = [
      _re('(?:a las|a la|at|@)\\s*(\\d{1,2})(?:[:.h](\\d{2}))?$frac\\s*(am|pm|h)?$part'),
      _re('(\\d{1,2}):(\\d{2})$frac\\s*(am|pm)?$part'),
      _re('(\\d{1,2})()$frac\\s*(am|pm)()'),
      _re('(\\d{1,2})()$frac()\\s+de\\s+la\\s+(ma[ñn]ana|tarde|noche|madrugada)'),
    ];
    for (final re in timeRules) {
      final m = first(re);
      if (m == null) continue;
      String? g(int i) => (m.group(i) ?? '').isEmpty ? null : m.group(i)!.toLowerCase();
      var h = int.parse(g(1)!);
      var min = g(2) != null ? int.parse(g(2)!) : 0;
      final fr = g(3)?.replaceAll(RegExp(r'\s+'), ' ');
      final ampm = g(4);
      final dayPart = g(5);
      if (fr == 'y media') min = 30;
      if (fr == 'y cuarto') min = 15;
      if (fr == 'menos cuarto') {
        h = h == 0 ? 23 : h - 1;
        min = 45;
      }
      if (ampm == 'pm' && h < 12) h += 12;
      if (ampm == 'am' && h == 12) h = 0;
      if ((dayPart == 'tarde' || dayPart == 'noche') && h < 12) h += 12;
      if (dayPart == 'noche' && h == 12) h = 0;
      if (dayPart != null && dayPart != 'tarde' && dayPart != 'noche' && h == 12) h = 0;
      if (h > 23 || min > 59) continue;
      hour = h;
      minute = min;
      take(m, TokenKind.time);
      break;
    }
  }

  final today = dateOnly(now);

  DateTime nextWeekday(int wd, {bool strict = false}) {
    var diff = (wd - today.weekday) % 7;
    if (diff == 0 && strict) diff = 7;
    return DateTime(today.year, today.month, today.day + diff);
  }

  bool real(int y, int m, int d) => m >= 1 && m <= 12 && d >= 1 && d <= DateTime(y, m + 1, 0).day;

  DateTime plusMonths(int n) {
    final last = DateTime(today.year, today.month + n + 1, 0).day;
    return DateTime(today.year, today.month + n, today.day > last ? last : today.day);
  }

  DateTime? future(int y, int m, int d, bool explicitYear) {
    if (explicitYear) return real(y, m, d) ? DateTime(y, m, d) : null;
    for (var i = 0; i <= 4; i++) {
      if (!real(y + i, m, d)) continue;
      final r = DateTime(y + i, m, d);
      if (!r.isBefore(today)) return r;
    }
    return null;
  }

  final dateRules = <(RegExp, DateTime? Function(Match))>[
    (_re('pasado\\s+ma[ñn]ana|the day after tomorrow|day after tomorrow'), (_) => addDays(today, 2)),
    (_re('ma[ñn]ana|tomorrow|tmr'), (_) => DateTime(today.year, today.month, today.day + 1)),
    (_re('hoy|today'), (_) => today),
    (_re('ayer|yesterday'), (_) => DateTime(today.year, today.month, today.day - 1)),
    (
      _re('(?:en|dentro de|in)\\s+(\\d+|un|una|a|an|$_nw)\\s+(d[ií]as?|days?|semanas?|weeks?|meses|mes|months?|a[ñn]os?|years?|horas?|hours?|minutos?|minutes?|mins?)'),
      (m) {
        final n = _num(m.group(1)!);
        final u = m.group(2)!.toLowerCase();
        if (u.startsWith('h')) {
          final t = now.add(Duration(hours: n));
          hour = t.hour;
          minute = t.minute;
          return dateOnly(t);
        }
        if (u.startsWith('mi')) {
          final t = now.add(Duration(minutes: n));
          hour = t.hour;
          minute = t.minute;
          return dateOnly(t);
        }
        if (u.startsWith('d')) return DateTime(today.year, today.month, today.day + n);
        if (u.startsWith('s') || u.startsWith('w')) return DateTime(today.year, today.month, today.day + 7 * n);
        if (u.startsWith('me') || u.startsWith('mo')) return plusMonths(n);
        return plusMonths(12 * n);
      }
    ),
    (
      _re('la semana que viene|la pr[oó]xima semana|next week'),
      (_) => nextWeekday(1, strict: true),
    ),
    (
      _re('el mes que viene|el pr[oó]ximo mes|next month'),
      (_) => DateTime(today.year, today.month + 1, 1),
    ),
    (
      _re('este fin de semana|el fin de semana|fin de semana|this weekend|weekend'),
      (_) => nextWeekday(6),
    ),
    (
      _re('(?:el\\s+)?(\\d{1,2})\\s+de\\s+($_mEs)(?:\\s+(?:de\\s+)?(\\d{4}))?'),
      (m) {
        final y = m.group(3);
        return future(y != null ? int.parse(y) : today.year, _monthsEs[m.group(2)!.toLowerCase()]!,
            int.parse(m.group(1)!), y != null);
      }
    ),
    (
      _re('($_mEn)\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(\\d{4}))?'),
      (m) {
        final y = m.group(3);
        return future(y != null ? int.parse(y) : today.year, _monthsEn[m.group(1)!.toLowerCase()]!,
            int.parse(m.group(2)!), y != null);
      }
    ),
    (
      _re('(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?($_mEn)'),
      (m) => future(today.year, _monthsEn[m.group(2)!.toLowerCase()]!, int.parse(m.group(1)!), false),
    ),
    (
      _re('(?:el\\s+)?(\\d{1,2})/(\\d{1,2})(?:/(\\d{2,4}))?'),
      (m) {
        final d = int.parse(m.group(1)!);
        final mo = int.parse(m.group(2)!);
        if (d < 1 || d > 31 || mo < 1 || mo > 12) return null;
        final ys = m.group(3);
        var y = ys != null ? int.parse(ys) : today.year;
        if (ys != null && ys.length == 2) y += 2000;
        return future(y, mo, d, ys != null);
      }
    ),
    (
      _re('(?:el\\s+)?(?:pr[oó]ximo|pr[oó]xima|next)\\s+($_wd)'),
      (m) => nextWeekday(_weekday(m.group(1)!)!, strict: true),
    ),
    (
      _re('(?:el\\s+|este\\s+|this\\s+|on\\s+)?($_wd)'),
      (m) => nextWeekday(_weekday(m.group(1)!)!),
    ),
    (
      _re('(?:el\\s+)?d[ií]a\\s+(\\d{1,2})'),
      (m) {
        final d = int.parse(m.group(1)!);
        if (d < 1 || d > 31) return null;
        for (var i = 0; i < 12; i++) {
          final first = DateTime(today.year, today.month + i, 1);
          if (!real(first.year, first.month, d)) continue;
          final r = DateTime(first.year, first.month, d);
          if (!r.isBefore(today)) return r;
        }
        return null;
      }
    ),
  ];
  for (final (re, make) in dateRules) {
    final m = first(re);
    if (m == null) continue;
    final d = make(m);
    if (d == null) continue;
    date = d;
    take(m, TokenKind.date);
    break;
  }

  final prioM = first(RegExp(r'(?<!\S)!(alta|high|hi|3|media|medium|med|2|baja|low|lo|1|!!|!)?(?![\p{L}\p{N}_])',
      caseSensitive: false, unicode: true));
  if (prioM != null) {
    final v = (prioM.group(1) ?? '').toLowerCase();
    out.priority = switch (v) {
      'alta' || 'high' || 'hi' || '3' || '!!' => Priority.high,
      'media' || 'medium' || 'med' || '2' || '!' => Priority.medium,
      'baja' || 'low' || 'lo' || '1' => Priority.low,
      _ => Priority.high,
    };
    take(prioM, TokenKind.priority);
  }

  final remindRe = RegExp(
    '$_b(?:aviso|av[ií]same|recu[eé]rdame|remind(?:\\s+me)?)\\s+(\\d+)\\s*(m|min|minutos?|h|horas?|hours?|d|d[ií]as?|days?)(?:\\s+antes|\\s+before)?$_e',
    caseSensitive: false,
    unicode: true,
  );
  for (final m in remindRe.allMatches(input)) {
    if (!free(m)) continue;
    final n = int.parse(m.group(1)!);
    final u = m.group(2)!.toLowerCase();
    final mins = u.startsWith('h') ? n * 60 : (u.startsWith('d') ? n * 1440 : n);
    if (!out.reminders.contains(mins)) out.reminders.add(mins);
    take(m, TokenKind.reminder);
  }

  for (final m in RegExp(r'(?<!\S)#([\p{L}\p{N}_/\-]+)', unicode: true).allMatches(input)) {
    if (!free(m)) continue;
    final t = m.group(1)!;
    if (!out.tags.contains(t)) out.tags.add(t);
    take(m, TokenKind.tag);
  }

  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
  for (final m in RegExp(r'(?<!\S)~([\p{L}\p{N}_\-]+)', unicode: true).allMatches(input)) {
    if (!free(m)) continue;
    final q = norm(m.group(1)!);
    String? hit;
    for (final n in listNames) {
      if (norm(n) == q) {
        hit = n;
        break;
      }
    }
    if (hit == null) {
      for (final n in listNames) {
        if (norm(n).startsWith(q)) {
          hit = n;
          break;
        }
      }
    }
    if (hit != null) {
      out.listName = hit;
      take(m, TokenKind.list);
      break;
    }
  }

  if (date == null && out.recurrence != null) date = firstOccurrence(out.recurrence!, now);
  if (date == null && hour != null) {
    date = today;
    final candidate = DateTime(today.year, today.month, today.day, hour!, minute);
    if (candidate.isBefore(now)) date = DateTime(today.year, today.month, today.day + 1);
  }
  if (date != null) {
    if (hour != null) {
      out.due = DateTime(date.year, date.month, date.day, hour!, minute);
      out.hasTime = true;
    } else {
      out.due = date;
    }
  }

  final buf = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    buf.write(taken[i] ? ' ' : input[i]);
  }
  out.title = buf
      .toString()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r'\s+([,.;:])'), (m) => m.group(1)!)
      .trim()
      .replaceAll(RegExp(r'^[,.;:\-]+|[,;:\-]+$'), '')
      .trim();
  out.tokens.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

enum TokenKind { date, time, repeat, priority, tag, list, duration, reminder }

class Token {
  const Token(this.start, this.end, this.kind);
  final int start;
  final int end;
  final TokenKind kind;
}

class ParsedTask {
  String title = '';
  DateTime? due;
  bool hasTime = false;
  Priority? priority;
  String? listName;
  List<String> tags = [];
  Recurrence? recurrence;
  int? duration;
  List<int> reminders = [];
  List<Token> tokens = [];
}

const _b = r'(?<![\p{L}\p{N}_])';
const _e = r'(?![\p{L}\p{N}_])';

const _weekdaysEs = {
  'lunes': 1,
  'martes': 2,
  'miercoles': 3,
  'miércoles': 3,
  'jueves': 4,
  'viernes': 5,
  'sabado': 6,
  'sábado': 6,
  'domingo': 7,
};
const _weekdaysEn = {
  'monday': 1,
  'tuesday': 2,
  'wednesday': 3,
  'thursday': 4,
  'friday': 5,
  'saturday': 6,
  'sunday': 7,
};
const _monthsEs = {
  'enero': 1,
  'febrero': 2,
  'marzo': 3,
  'abril': 4,
  'mayo': 5,
  'junio': 6,
  'julio': 7,
  'agosto': 8,
  'septiembre': 9,
  'setiembre': 9,
  'octubre': 10,
  'noviembre': 11,
  'diciembre': 12,
};
const _monthsEn = {
  'january': 1,
  'jan': 1,
  'february': 2,
  'feb': 2,
  'march': 3,
  'april': 4,
  'apr': 4,
  'may': 5,
  'june': 6,
  'jun': 6,
  'july': 7,
  'jul': 7,
  'august': 8,
  'aug': 8,
  'september': 9,
  'sept': 9,
  'sep': 9,
  'october': 10,
  'oct': 10,
  'november': 11,
  'nov': 11,
  'december': 12,
  'dec': 12,
};

int? _weekday(String s) => _weekdaysEs[s.toLowerCase()] ?? _weekdaysEn[s.toLowerCase()];

String _alt(Iterable<String> words) => (words.toList()..sort((a, b) => b.length.compareTo(a.length))).join('|');

final _wd = _alt([..._weekdaysEs.keys, ..._weekdaysEn.keys]);
final _mEs = _alt(_monthsEs.keys);
final _mEn = _alt(_monthsEn.keys);

RegExp _re(String p) => RegExp('$_b(?:$p)$_e', caseSensitive: false, unicode: true);

const _numWords = {
  'un': 1, 'una': 1, 'uno': 1, 'a': 1, 'an': 1,
  'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10,
  'once': 11, 'doce': 12, 'quince': 15, 'veinte': 20, 'treinta': 30,
  'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10,
};

final _nw = _alt(_numWords.keys.where((k) => k.length > 2));

int _num(String s) => int.tryParse(s) ?? _numWords[s.toLowerCase()] ?? 1;

ParsedTask parseQuick(String input, DateTime now, {List<String> listNames = const []}) {
  final out = ParsedTask();
  final taken = List<bool>.filled(input.length, false);

  bool free(Match m) {
    for (var i = m.start; i < m.end; i++) {
      if (taken[i]) return false;
    }
    return true;
  }

  void take(Match m, TokenKind kind) {
    for (var i = m.start; i < m.end; i++) {
      taken[i] = true;
    }
    out.tokens.add(Token(m.start, m.end, kind));
  }

  Match? first(RegExp re) {
    for (final m in re.allMatches(input)) {
      if (m.end > m.start && free(m)) return m;
    }
    return null;
  }

  int? hour;
  int minute = 0;
  DateTime? date;

  final repeatRules = <(RegExp, Recurrence Function(Match))>[
    (
      _re('(?:cada|todos los|todas las|every)\\s+((?:$_wd)(?:\\s*(?:,|y|e|and)\\s*(?:$_wd))*)'),
      (m) {
        final days = RegExp(_wd, caseSensitive: false, unicode: true)
            .allMatches(m.group(1)!)
            .map((x) => _weekday(x.group(0)!)!)
            .toSet()
            .toList()
          ..sort();
        return Recurrence(freq: RepeatFreq.weekly, weekdays: days);
      }
    ),
    (_re('d[ií]as laborables|entre semana|every weekday|weekdays'), (_) => const Recurrence(freq: RepeatFreq.weekdays)),
    (
      _re('(?:cada|every)\\s+(\\d+|$_nw)\\s+(d[ií]as|days|semanas|weeks|meses|months|a[ñn]os|years)'),
      (m) {
        final n = _num(m.group(1)!);
        final u = m.group(2)!.toLowerCase();
        final f = u.startsWith('d')
            ? RepeatFreq.daily
            : (u.startsWith('s') || u.startsWith('w'))
                ? RepeatFreq.weekly
                : (u.startsWith('me') || u.startsWith('mo'))
                    ? RepeatFreq.monthly
                    : RepeatFreq.yearly;
        return Recurrence(freq: f, interval: n);
      }
    ),
    (
      _re('cada d[ií]a|todos los d[ií]as|a diario|diariamente|diario|every day|everyday|daily'),
      (_) => const Recurrence(freq: RepeatFreq.daily)
    ),
    (_re('cada semana|semanalmente|semanal|every week|weekly'), (_) => const Recurrence(freq: RepeatFreq.weekly)),
    (_re('cada mes|mensualmente|mensual|every month|monthly'), (_) => const Recurrence(freq: RepeatFreq.monthly)),
    (
      _re('cada a[ñn]o|anualmente|anual|every year|yearly|annually'),
      (_) => const Recurrence(freq: RepeatFreq.yearly)
    ),
  ];
  for (final (re, make) in repeatRules) {
    final m = first(re);
    if (m != null) {
      out.recurrence = make(m);
      take(m, TokenKind.repeat);
      break;
    }
  }

  final durM = first(_re('(?:durante|for)\\s+(\\d+)\\s*(min|minutos|minutes|mins|h|horas?|hours?)'));
  if (durM != null) {
    final n = int.parse(durM.group(1)!);
    out.duration = durM.group(2)!.toLowerCase().startsWith('h') ? n * 60 : n;
    take(durM, TokenKind.duration);
  }

  final partRules = <(RegExp, int)>[
    (_re('por la ma[ñn]ana|in the morning|this morning'), 9),
    (_re('al mediod[ií]a|mediod[ií]a|at noon|noon'), 12),
    (_re('por la tarde|in the afternoon|this afternoon'), 16),
    (_re('por la noche|esta noche|tonight|in the evening|this evening'), 20),
  ];
  for (final (re, h) in partRules) {
    final m = first(re);
    if (m != null) {
      hour = h;
      take(m, TokenKind.time);
      break;
    }
  }

  if (hour == null) {
    const part = '(?:\\s+de\\s+la\\s+(ma[ñn]ana|tarde|noche|madrugada))?';
    const frac = '(?:\\s+(y\\s+media|y\\s+cuarto|menos\\s+cuarto))?';
    final timeRules = [
      _re('(?:a las|a la|at|@)\\s*(\\d{1,2})(?:[:.h](\\d{2}))?$frac\\s*(am|pm|h)?$part'),
      _re('(\\d{1,2}):(\\d{2})$frac\\s*(am|pm)?$part'),
      _re('(\\d{1,2})()$frac\\s*(am|pm)()'),
      _re('(\\d{1,2})()$frac()\\s+de\\s+la\\s+(ma[ñn]ana|tarde|noche|madrugada)'),
    ];
    for (final re in timeRules) {
      final m = first(re);
      if (m == null) continue;
      String? g(int i) => (m.group(i) ?? '').isEmpty ? null : m.group(i)!.toLowerCase();
      var h = int.parse(g(1)!);
      var min = g(2) != null ? int.parse(g(2)!) : 0;
      final fr = g(3)?.replaceAll(RegExp(r'\s+'), ' ');
      final ampm = g(4);
      final dayPart = g(5);
      if (fr == 'y media') min = 30;
      if (fr == 'y cuarto') min = 15;
      if (fr == 'menos cuarto') {
        h = h == 0 ? 23 : h - 1;
        min = 45;
      }
      if (ampm == 'pm' && h < 12) h += 12;
      if (ampm == 'am' && h == 12) h = 0;
      if ((dayPart == 'tarde' || dayPart == 'noche') && h < 12) h += 12;
      if (dayPart == 'noche' && h == 12) h = 0;
      if (dayPart != null && dayPart != 'tarde' && dayPart != 'noche' && h == 12) h = 0;
      if (h > 23 || min > 59) continue;
      hour = h;
      minute = min;
      take(m, TokenKind.time);
      break;
    }
  }

  final today = dateOnly(now);

  DateTime nextWeekday(int wd, {bool strict = false}) {
    var diff = (wd - today.weekday) % 7;
    if (diff == 0 && strict) diff = 7;
    return DateTime(today.year, today.month, today.day + diff);
  }

  bool real(int y, int m, int d) => m >= 1 && m <= 12 && d >= 1 && d <= DateTime(y, m + 1, 0).day;

  DateTime plusMonths(int n) {
    final last = DateTime(today.year, today.month + n + 1, 0).day;
    return DateTime(today.year, today.month + n, today.day > last ? last : today.day);
  }

  DateTime? future(int y, int m, int d, bool explicitYear) {
    if (explicitYear) return real(y, m, d) ? DateTime(y, m, d) : null;
    for (var i = 0; i <= 4; i++) {
      if (!real(y + i, m, d)) continue;
      final r = DateTime(y + i, m, d);
      if (!r.isBefore(today)) return r;
    }
    return null;
  }

  final dateRules = <(RegExp, DateTime? Function(Match))>[
    (_re('pasado\\s+ma[ñn]ana|the day after tomorrow|day after tomorrow'), (_) => addDays(today, 2)),
    (_re('ma[ñn]ana|tomorrow|tmr'), (_) => DateTime(today.year, today.month, today.day + 1)),
    (_re('hoy|today'), (_) => today),
    (_re('ayer|yesterday'), (_) => DateTime(today.year, today.month, today.day - 1)),
    (
      _re('(?:en|dentro de|in)\\s+(\\d+|un|una|a|an|$_nw)\\s+(d[ií]as?|days?|semanas?|weeks?|meses|mes|months?|a[ñn]os?|years?|horas?|hours?|minutos?|minutes?|mins?)'),
      (m) {
        final n = _num(m.group(1)!);
        final u = m.group(2)!.toLowerCase();
        if (u.startsWith('h')) {
          final t = now.add(Duration(hours: n));
          hour = t.hour;
          minute = t.minute;
          return dateOnly(t);
        }
        if (u.startsWith('mi')) {
          final t = now.add(Duration(minutes: n));
          hour = t.hour;
          minute = t.minute;
          return dateOnly(t);
        }
        if (u.startsWith('d')) return DateTime(today.year, today.month, today.day + n);
        if (u.startsWith('s') || u.startsWith('w')) return DateTime(today.year, today.month, today.day + 7 * n);
        if (u.startsWith('me') || u.startsWith('mo')) return plusMonths(n);
        return plusMonths(12 * n);
      }
    ),
    (
      _re('la semana que viene|la pr[oó]xima semana|next week'),
      (_) => nextWeekday(1, strict: true),
    ),
    (
      _re('el mes que viene|el pr[oó]ximo mes|next month'),
      (_) => DateTime(today.year, today.month + 1, 1),
    ),
    (
      _re('este fin de semana|el fin de semana|fin de semana|this weekend|weekend'),
      (_) => nextWeekday(6),
    ),
    (
      _re('(?:el\\s+)?(\\d{1,2})\\s+de\\s+($_mEs)(?:\\s+(?:de\\s+)?(\\d{4}))?'),
      (m) {
        final y = m.group(3);
        return future(y != null ? int.parse(y) : today.year, _monthsEs[m.group(2)!.toLowerCase()]!,
            int.parse(m.group(1)!), y != null);
      }
    ),
    (
      _re('($_mEn)\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(\\d{4}))?'),
      (m) {
        final y = m.group(3);
        return future(y != null ? int.parse(y) : today.year, _monthsEn[m.group(1)!.toLowerCase()]!,
            int.parse(m.group(2)!), y != null);
      }
    ),
    (
      _re('(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?($_mEn)'),
      (m) => future(today.year, _monthsEn[m.group(2)!.toLowerCase()]!, int.parse(m.group(1)!), false),
    ),
    (
      _re('(?:el\\s+)?(\\d{1,2})/(\\d{1,2})(?:/(\\d{2,4}))?'),
      (m) {
        final d = int.parse(m.group(1)!);
        final mo = int.parse(m.group(2)!);
        if (d < 1 || d > 31 || mo < 1 || mo > 12) return null;
        final ys = m.group(3);
        var y = ys != null ? int.parse(ys) : today.year;
        if (ys != null && ys.length == 2) y += 2000;
        return future(y, mo, d, ys != null);
      }
    ),
    (
      _re('(?:el\\s+)?(?:pr[oó]ximo|pr[oó]xima|next)\\s+($_wd)'),
      (m) => nextWeekday(_weekday(m.group(1)!)!, strict: true),
    ),
    (
      _re('(?:el\\s+|este\\s+|this\\s+|on\\s+)?($_wd)'),
      (m) => nextWeekday(_weekday(m.group(1)!)!),
    ),
    (
      _re('(?:el\\s+)?d[ií]a\\s+(\\d{1,2})'),
      (m) {
        final d = int.parse(m.group(1)!);
        if (d < 1 || d > 31) return null;
        for (var i = 0; i < 12; i++) {
          final first = DateTime(today.year, today.month + i, 1);
          if (!real(first.year, first.month, d)) continue;
          final r = DateTime(first.year, first.month, d);
          if (!r.isBefore(today)) return r;
        }
        return null;
      }
    ),
  ];
  for (final (re, make) in dateRules) {
    final m = first(re);
    if (m == null) continue;
    final d = make(m);
    if (d == null) continue;
    date = d;
    take(m, TokenKind.date);
    break;
  }

  final prioM = first(RegExp(r'(?<!\S)!(alta|high|hi|3|media|medium|med|2|baja|low|lo|1|!!|!)?(?![\p{L}\p{N}_])',
      caseSensitive: false, unicode: true));
  if (prioM != null) {
    final v = (prioM.group(1) ?? '').toLowerCase();
    out.priority = switch (v) {
      'alta' || 'high' || 'hi' || '3' || '!!' => Priority.high,
      'media' || 'medium' || 'med' || '2' || '!' => Priority.medium,
      'baja' || 'low' || 'lo' || '1' => Priority.low,
      _ => Priority.high,
    };
    take(prioM, TokenKind.priority);
  }

  final remindRe = RegExp(
    '$_b(?:aviso|av[ií]same|recu[eé]rdame|remind(?:\\s+me)?)\\s+(\\d+)\\s*(m|min|minutos?|h|horas?|hours?|d|d[ií]as?|days?)(?:\\s+antes|\\s+before)?$_e',
    caseSensitive: false,
    unicode: true,
  );
  for (final m in remindRe.allMatches(input)) {
    if (!free(m)) continue;
    final n = int.parse(m.group(1)!);
    final u = m.group(2)!.toLowerCase();
    final mins = u.startsWith('h') ? n * 60 : (u.startsWith('d') ? n * 1440 : n);
    if (!out.reminders.contains(mins)) out.reminders.add(mins);
    take(m, TokenKind.reminder);
  }

  for (final m in RegExp(r'(?<!\S)#([\p{L}\p{N}_/\-]+)', unicode: true).allMatches(input)) {
    if (!free(m)) continue;
    final t = m.group(1)!;
    if (!out.tags.contains(t)) out.tags.add(t);
    take(m, TokenKind.tag);
  }

  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
  for (final m in RegExp(r'(?<!\S)~([\p{L}\p{N}_\-]+)', unicode: true).allMatches(input)) {
    if (!free(m)) continue;
    final q = norm(m.group(1)!);
    String? hit;
    for (final n in listNames) {
      if (norm(n) == q) {
        hit = n;
        break;
      }
    }
    if (hit == null) {
      for (final n in listNames) {
        if (norm(n).startsWith(q)) {
          hit = n;
          break;
        }
      }
    }
    if (hit != null) {
      out.listName = hit;
      take(m, TokenKind.list);
      break;
    }
  }

  if (date == null && out.recurrence != null) date = firstOccurrence(out.recurrence!, now);
  if (date == null && hour != null) {
    date = today;
    final candidate = DateTime(today.year, today.month, today.day, hour!, minute);
    if (candidate.isBefore(now)) date = DateTime(today.year, today.month, today.day + 1);
  }
  if (date != null) {
    if (hour != null) {
      out.due = DateTime(date.year, date.month, date.day, hour!, minute);
      out.hasTime = true;
    } else {
      out.due = date;
    }
  }

  final buf = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    buf.write(taken[i] ? ' ' : input[i]);
  }
  out.title = buf
      .toString()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r'\s+([,.;:])'), (m) => m.group(1)!)
      .trim()
      .replaceAll(RegExp(r'^[,.;:\-]+|[,;:\-]+$'), '')
      .trim();
  out.tokens.sort((a, b) => a.start.compareTo(b.start));
  return out;
}
