import 'dart:convert';
import 'dart:math';

import '../data/models.dart' show addDays, calDays, dateOnly, dayKey;
import '../data/vault.dart';

enum Grade { again, hard, good, easy }

class Flashcard {
  const Flashcard({required this.id, required this.noteId, required this.front, required this.back, required this.line, required this.lines, this.reversed = false, this.twoWay = false, this.prefix = '', this.source, this.filled});
  final String id;
  final String noteId;
  final String front;
  final String back;
  final int line;
  final int lines;
  final bool reversed;
  final bool twoWay;
  final String prefix;

  final String? source;
  final (String, String, String)? filled;
  bool get gap => source != null;

  String get question => reversed ? back : front;
  String get answer => reversed ? front : back;
}

String _norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String textKey(String s) {
  var a = 7, b = 11;
  for (final c in s.codeUnits) {
    a = (a * 131 + c) % 4294967291;
    b = (b * 65599 + c) % 4294967279;
  }
  return '${a.toRadixString(36)}${b.toRadixString(36)}';
}

final _fence = RegExp(r'^\s*(```|~~~)');
final _heading = RegExp(r'^\s*#{1,6}\s');
final _lead = RegExp(r'^\s*(?:>\s?)*(?:[-*+]\s+(?:\[[ xX]\]\s+)?|\d+[.)]\s+)?');
final _sep = RegExp(r'\s(:::?)\s');
final gapMark = RegExp(r'\{\{([^{}\n]*[^{}\s][^{}\n]*)\}\}');
const gapBlank = '[…]';

String plainGaps(String s) => s.replaceAllMapped(gapMark, (m) => m[1]!.trim());

final _q = RegExp(r'^\s*(?:[-*]\s+)?\**(?:Q|P)\**\s*:\**\s+(\S.*)$');
final _a = RegExp(r'^\s*(?:[-*]\s+)?\**(?:A|R)\**\s*:\**(?:\s+(.*))?$');

List<Flashcard> parseCards(String noteId, String body) {
  final out = <String, Flashcard>{};
  void add(String front, String back, int line, int lines, {bool twoWay = false, String prefix = ''}) {
    if (front.isEmpty || back.isEmpty) return;
    final id = textKey('$noteId\n${_norm(front)}');
    out.putIfAbsent(id, () => Flashcard(id: id, noteId: noteId, front: front, back: back, line: line, lines: lines, twoWay: twoWay, prefix: prefix));
    if (!twoWay) return;
    final rid = textKey('$noteId\n<${_norm(back)}');
    out.putIfAbsent(rid, () => Flashcard(id: rid, noteId: noteId, front: back, back: front, line: line, lines: lines, reversed: true, twoWay: true, prefix: prefix));
  }

  void gaps(String line, int at) {
    final prefix = _lead.firstMatch(line)!.group(0)!;
    final raw = line.substring(prefix.length).trim();
    final holes = [
      for (final m in gapMark.allMatches(raw))
        if ('`'.allMatches(raw.substring(0, m.start)).length.isEven && r'$'.allMatches(raw.substring(0, m.start)).length.isEven) m,
    ];
    for (final h in holes) {
      final before = plainGaps(raw.substring(0, h.start)), after = plainGaps(raw.substring(h.end)), back = h[1]!.trim();
      if (before.trim().isEmpty && after.trim().isEmpty) continue;
      final front = '$before$gapBlank$after';
      final id = textKey('$noteId\n${_norm(front)}');
      out.putIfAbsent(id, () => Flashcard(id: id, noteId: noteId, front: front, back: back, line: at, lines: 1, prefix: prefix, source: raw, filled: (before, back, after)));
    }
  }

  if (!body.contains('::') && !body.contains('{{') && !_mayAsk.hasMatch(body)) return const [];
  final l = const LineSplitter().convert(body);
  var fenced = false;
  for (var i = 0; i < l.length; i++) {
    if (_fence.hasMatch(l[i])) {
      fenced = !fenced;
      continue;
    }
    if (fenced || _heading.hasMatch(l[i])) continue;
    final q = _q.firstMatch(l[i]);
    if (q != null) {
      final front = [q.group(1)!.trim()];
      var j = i + 1;
      while (j < l.length && l[j].trim().isNotEmpty && !_a.hasMatch(l[j]) && !_q.hasMatch(l[j])) {
        front.add(l[j++].trimRight());
      }
      final a = j < l.length ? _a.firstMatch(l[j]) : null;
      if (a == null) continue;
      final back = [if ((a.group(1) ?? '').trim().isNotEmpty) a.group(1)!.trim()];
      j++;
      while (j < l.length && l[j].trim().isNotEmpty && !_q.hasMatch(l[j])) {
        back.add(l[j++].trimRight());
      }
      add(front.join('\n').trim(), back.join('\n').trim(), i, j - i);
      i = j - 1;
      continue;
    }
    if (!_sep.hasMatch(l[i]) && l[i].contains('{{')) {
      gaps(l[i], i);
      continue;
    }
    for (final m in _sep.allMatches(l[i])) {
      if ('`'.allMatches(l[i].substring(0, m.start)).length.isOdd) continue;
      final prefix = _lead.firstMatch(l[i])!.group(0)!;
      if (m.start < prefix.length) break;
      add(l[i].substring(prefix.length, m.start).trim(), l[i].substring(m.end).trim(), i, 1, twoWay: m.group(1) == ':::', prefix: prefix);
      break;
    }
  }
  return out.values.toList();
}

final _mayAsk = RegExp(r'^\s*(?:[-*]\s+)?\**(?:Q|P)\**\s*:', multiLine: true);

String cardText(String question, String answer, {bool twoWay = false, String prefix = ''}) {
  final q = question.trim(), a = answer.trim();
  if (q.contains('\n') || a.contains('\n') || _sep.hasMatch(' $q ')) {
    String flat(String s) => s.split('\n').where((x) => x.trim().isNotEmpty).join('\n');
    return '\nQ: ${flat(q)}\nA: ${flat(a)}\n';
  }
  return '$prefix$q ${twoWay ? ':::' : '::'} $a';
}

String appendCard(String body, String question, String answer, {bool twoWay = false}) => _append(body, cardText(question, answer, twoWay: twoWay));

String appendGap(String body, String sentence) => _append(body, sentence.trim().replaceAll(RegExp(r'\s*\n\s*'), ' '));

String _append(String body, String line) {
  final b = body.trimRight();
  if (b.isEmpty) return '${line.trimLeft()}\n';
  final last = b.split('\n').last;
  final near = _sep.hasMatch(last) || gapMark.hasMatch(last);
  return '$b${near ? '\n' : '\n\n'}${line.trimLeft()}\n';
}

String replaceCard(String body, Flashcard c, String? question, String answer) {
  final l = body.split('\n');
  if (c.line + c.lines > l.length) return body;
  if (c.gap) {
    final (before, back, _) = c.filled!;
    var out = question?.trim().replaceAll('\n', ' ') ?? c.source!;
    if (question == null) {
      for (final m in gapMark.allMatches(c.source!)) {
        if (m[1]!.trim() != back || plainGaps(c.source!.substring(0, m.start)) != before) continue;
        out = c.source!.replaceRange(m.start, m.end, back);
        break;
      }
    }
    l[c.line] = '${c.prefix}$out';
    return l.join('\n');
  }
  l.replaceRange(c.line, c.line + c.lines, [if (question != null) cardText(question, answer, twoWay: c.twoWay, prefix: c.prefix)]);
  return l.join('\n');
}

class CardMemory {
  const CardMemory({required this.stability, required this.difficulty, required this.last, required this.due, required this.first, this.reps = 0, this.lapses = 0, this.noteId = '', this.answerKey = ''});
  final double stability;
  final double difficulty;
  final DateTime last;
  final DateTime due;
  final String first;
  final int reps;
  final int lapses;
  final String noteId;
  final String answerKey;

  int get level => stability < 3 ? 1 : (stability < 10 ? 2 : (stability < 30 ? 3 : 4));

  String encode() => jsonEncode({'s': stability, 'd': difficulty, 'at': last.toIso8601String(), 'due': dayKey(due), 'f': first, 'n': reps, 'l': lapses, 'note': noteId, 'a': answerKey});

  static CardMemory? decode(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map;
      final last = DateTime.parse(m['at']);
      return CardMemory(
        stability: (m['s'] as num).toDouble(),
        difficulty: (m['d'] as num).toDouble(),
        last: last,
        due: DateTime.parse(m['due']),
        first: m['f'] ?? dayKey(last),
        reps: (m['n'] as num?)?.toInt() ?? 1,
        lapses: (m['l'] as num?)?.toInt() ?? 0,
        noteId: m['note'] ?? '',
        answerKey: m['a'] ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

abstract final class Srs {
  static const w = [0.4872, 1.4003, 3.7145, 13.8206, 5.1618, 1.2298, 0.8975, 0.031, 1.6474, 0.1367, 1.0461, 2.1072, 0.0793, 0.3246, 1.587, 0.2272, 2.8755];
  static const longest = 365;

  static double recall(double days, double stability) => pow(1 + 19 / 81 * max(0, days) / stability, -.5).toDouble();

  static double _d0(int g) => (w[4] - (g - 3) * w[5]).clamp(1.0, 10.0);

  static double _stability(CardMemory? m, Grade g, DateTime now) {
    final k = g.index + 1;
    if (m == null) return w[k - 1];
    final s = m.stability, d = m.difficulty;
    final r = recall(max(0, calDays(m.last, now)).toDouble(), s);
    if (g == Grade.again) {
      return min(s, w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp(w[14] * (1 - r))).clamp(.1, 36500.0).toDouble();
    }
    final mod = g == Grade.hard ? w[15] : (g == Grade.easy ? w[16] : 1.0);
    return (s * (1 + exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp(w[10] * (1 - r)) - 1) * mod)).clamp(.1, 36500.0).toDouble();
  }

  static double _difficulty(CardMemory? m, Grade g) {
    final k = g.index + 1;
    if (m == null) return _d0(k);
    return (w[7] * _d0(3) + (1 - w[7]) * (m.difficulty - w[6] * (k - 3))).clamp(1.0, 10.0);
  }

  static List<int> intervals(CardMemory? m, DateTime now) {
    int days(Grade g) => _stability(m, g, now).round().clamp(1, longest);
    final hard = days(Grade.hard);
    var good = max(hard, days(Grade.good));
    if (good == hard && hard > 1) good = min(longest, good + 1);
    final easy = min(longest, max(good + 1, days(Grade.easy)));
    return [0, hard, good, easy];
  }

  static CardMemory rate(CardMemory? m, Grade g, DateTime now, {DateTime? before, String noteId = '', String answer = ''}) {
    final today = dateOnly(now);
    return CardMemory(
      stability: _stability(m, g, now),
      difficulty: _difficulty(m, g),
      last: now,
      due: addDays(today, capDays(intervals(m, now)[g.index], now, before)),
      first: m?.first ?? dayKey(now),
      reps: (m?.reps ?? 0) + 1,
      lapses: (m?.lapses ?? 0) + (g == Grade.again && m != null ? 1 : 0),
      noteId: noteId,
      answerKey: textKey(_norm(answer)),
    );
  }

  static int capDays(int days, DateTime now, DateTime? before) {
    if (before == null) return days;
    final room = calDays(now, before) - 1;
    return room >= 1 ? min(days, room) : days;
  }
}

class DeckCard {
  DeckCard({required this.card, required this.note, this.subject, this.topicId, this.memory, this.memoryId});
  final Flashcard card;
  final Note note;
  final Subject? subject;
  final String? topicId;
  final CardMemory? memory;
  final String? memoryId;

  bool get isNew => memory == null;
  bool due(DateTime now) => memory != null && !dateOnly(memory!.due).isAfter(dateOnly(now));
  Topic? get topic => topicId == null ? null : subject?.topics.where((t) => t.id == topicId).firstOrNull;

  DateTime? examDay(DateTime now) {
    final up = [
      for (final e in subject?.exams ?? const <Exam>[])
        if (e.grade == null && calDays(now, e.date) >= 0 && (e.topicIds.isEmpty || topicId == null || e.topicIds.contains(topicId))) e.date,
    ]..sort();
    return up.firstOrNull;
  }
}

String subjectSlug(Subject s) => s.name.toLowerCase().trim().replaceAll(RegExp(r'\s+'), '-');

abstract final class Deck {
  static final _parsed = <String, (String, List<Flashcard>)>{};
  static final _memo = <String, (String, CardMemory?)>{};

  static List<Flashcard> of(Note n) {
    final hit = _parsed[n.id];
    if (hit != null && identical(hit.$1, n.body)) return hit.$2;
    final cards = parseCards(n.id, n.body);
    _parsed[n.id] = (n.body, cards);
    return cards;
  }

  static List<DeckCard> all(Vault v) {
    final linked = <String, (Subject, String?)>{};
    for (final s in v.subjects.values) {
      for (final i in s.items) {
        if (i.kind == 'note') linked.putIfAbsent(i.ref, () => (s, i.topicId));
      }
    }
    final loose = <String, List<(String, CardMemory)>>{};
    final known = <String, CardMemory>{};
    for (final (id, raw) in v.memories) {
      final hit = _memo[id];
      final m = hit != null && identical(hit.$1, raw) ? hit.$2 : CardMemory.decode(raw);
      _memo[id] = (raw, m);
      if (m == null) continue;
      known[id] = m;
      (loose[m.noteId] ??= []).add((id, m));
    }
    final out = <DeckCard>[];
    for (final n in v.notes.values) {
      final cards = of(n);
      if (cards.isEmpty) continue;
      var home = linked[n.id];
      if (home == null) {
        for (final s in v.subjects.values) {
          final f = 'Estudios/${s.name}';
          if (n.folder == f || n.folder.startsWith('$f/') || n.tags.any((t) => t.toLowerCase() == subjectSlug(s))) {
            home = (s, null);
            break;
          }
        }
      }
      final ids = {for (final c in cards) c.id};
      final orphans = [for (final x in loose[n.id] ?? const <(String, CardMemory)>[]) if (!ids.contains(x.$1)) x];
      for (final c in cards) {
        var m = known[c.id];
        var mid = m == null ? null : c.id;
        if (m == null && orphans.isNotEmpty) {
          final key = textKey(_norm(c.back));
          final i = orphans.indexWhere((x) => x.$2.answerKey == key);
          if (i >= 0) (mid, m) = orphans.removeAt(i);
        }
        out.add(DeckCard(card: c, note: n, subject: home?.$1, topicId: home?.$2, memory: m, memoryId: mid));
      }
    }
    return out;
  }

  static List<DeckCard> today(List<DeckCard> all, DateTime now, {String? subjectId, int newPerDay = 20}) {
    final started = all.where((c) => c.memory?.first == dayKey(now)).length;
    final mine = subjectId == null ? all : [for (final c in all) if (c.subject?.id == subjectId) c];
    final due = [for (final c in mine) if (c.due(now)) c]..sort((a, b) => a.memory!.due.compareTo(b.memory!.due));
    final fresh = [for (final c in mine) if (c.isNew) c].take(max(0, newPerDay - started));
    return [...due, ...fresh];
  }

  static List<DeckCard> tough(List<DeckCard> all) => [
        for (final c in all)
          if ((c.memory?.lapses ?? 0) > 0 && c.memory!.level < 3) c,
      ]..sort((a, b) => a.memory!.lapses != b.memory!.lapses ? b.memory!.lapses - a.memory!.lapses : a.memory!.stability.compareTo(b.memory!.stability));

  static CardMemory rate(Vault v, DeckCard c, CardMemory? from, Grade g, DateTime now) {
    final m = Srs.rate(from, g, now, before: c.examDay(now), noteId: c.note.id, answer: c.card.back);
    if (c.memoryId != null && c.memoryId != c.card.id) v.setMemory(c.memoryId!, null);
    v.setMemory(c.card.id, m.encode());
    return m;
  }
}
