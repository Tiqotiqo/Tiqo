import 'dart:math';

import '../data/vault.dart';
import 'flashcards.dart';

class MockQuestion {
  MockQuestion(this.card, this.options, this.right);
  final DeckCard card;
  final List<String> options;
  final int right;
  int? picked;

  bool get ok => picked == right;
  bool get blank => picked == null;
}

class MockRun {
  MockRun({required this.subjectId, required this.questions, required this.start, this.limit, this.minus = false});
  final String subjectId;
  final List<MockQuestion> questions;
  final DateTime start;
  final Duration? limit;

  final bool minus;
  int at = 0;
  DateTime? end;

  int get ok => questions.where((q) => q.ok).length;
  int get blank => questions.where((q) => q.blank).length;
  int get wrong => questions.length - ok - blank;
  List<MockQuestion> get missed => [for (final q in questions) if (!q.ok) q];

  Duration used(DateTime now) {
    final d = (end ?? now).difference(start);
    return limit != null && d > limit! ? limit! : d;
  }

  Duration? left(DateTime now) => limit == null ? null : limit! - used(now);

  double get grade => mockGrade([for (final q in questions) (q.ok, q.blank, q.options.length)], minus: minus);

  List<MockQuestion> get toReview {
    final rank = {for (final (i, t) in byTopic.indexed) t.$1?.id: i};
    final list = [for (final (i, q) in missed.indexed) (rank[q.card.topic?.id] ?? 0, i, q)]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    return [for (final x in list) x.$3];
  }

  (Topic, int wrong, int total)? get weakest {
    for (final (t, ok, n) in byTopic) {
      if (t != null && ok < n) return (t, n - ok, n);
    }
    return null;
  }

  List<(Topic?, int, int)> get byTopic {
    final m = <String?, (Topic?, int, int)>{};
    for (final q in questions) {
      final t = q.card.topic;
      final o = m[t?.id] ?? (t, 0, 0);
      m[t?.id] = (t, o.$2 + (q.ok ? 1 : 0), o.$3 + 1);
    }
    return m.values.toList()..sort((a, b) => (a.$2 / a.$3).compareTo(b.$2 / b.$3));
  }
}

double mockGrade(List<(bool ok, bool blank, int options)> answers, {bool minus = false}) {
  if (answers.isEmpty) return 0;
  var p = 0.0;
  for (final (ok, blank, n) in answers) {
    if (ok) {
      p += 1;
    } else if (!blank && minus && n > 1) {
      p -= 1 / (n - 1);
    }
  }
  return max(0, p / answers.length * 10);
}

String _key(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

const mockLeast = 4;

List<DeckCard> mockPool(List<DeckCard> all, {Set<String> topics = const {}}) {
  final seen = <String>{};
  return [
    for (final c in all)
      if ((topics.isEmpty || topics.contains(c.topicId)) && !c.card.reversed && seen.add(_key('${c.card.question}\n${c.card.answer}'))) c,
  ];
}

bool mockReady(List<DeckCard> pool) => {for (final c in pool) _key(c.card.answer)}.length >= mockLeast;

List<MockQuestion> buildMock(List<DeckCard> pool, List<DeckCard> bank, int count, Random rnd) {
  final by = <String?, List<DeckCard>>{};
  for (final c in [...pool]..shuffle(rnd)) {
    (by[c.topicId] ??= []).add(c);
  }
  final piles = by.values.toList()..shuffle(rnd);
  final picked = <DeckCard>[];
  while (picked.length < count && piles.any((p) => p.isNotEmpty)) {
    for (final p in piles) {
      if (p.isNotEmpty && picked.length < count) picked.add(p.removeLast());
    }
  }
  picked.shuffle(rnd);
  return [for (final c in picked) _ask(c, bank, rnd)];
}

MockQuestion _ask(DeckCard c, List<DeckCard> bank, Random rnd) {
  final right = c.card.answer, front = _key(c.card.question);
  final seen = {_key(right), front};
  final digits = RegExp(r'\d');
  for (final o in bank) {
    if (_key(o.card.question) == front) seen.add(_key(o.card.answer));
  }
  double far(DeckCard o) {
    final a = o.card.answer;
    return (a.length - right.length).abs() / (right.length + 6) +
        (o.topicId == c.topicId ? 0 : .5) +
        (o.card.gap == c.card.gap ? 0 : .6) +
        (digits.hasMatch(a) == digits.hasMatch(right) ? 0 : .8) +
        rnd.nextDouble() * .5;
  }

  final near = [for (final o in bank) if (!o.card.reversed) (far(o), o.card.answer)]..sort((a, b) => a.$1.compareTo(b.$1));
  final others = [for (final (_, a) in near) if (seen.add(_key(a))) a].take(3);
  final options = [right, ...others]..shuffle(rnd);
  return MockQuestion(c, options, options.indexOf(right));
}
