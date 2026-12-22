import 'dart:math';

import '../app/lang.dart';
import '../data/models.dart' show addDays, calDays, dayKey;
import '../data/vault.dart';
import 'flashcards.dart';

enum StudyKind { cards, topic, focus }

/// Algo concreto que estudiar ahora y por qué.
class StudyPick {
  const StudyPick({required this.kind, required this.score, required this.why, this.subject, this.topic, this.exam, this.cards = 0});
  final StudyKind kind;
  final double score;
  final String why;
  final Subject? subject;
  final Topic? topic;
  final Exam? exam;
  final int cards;

  String get key => '${kind.name}:${subject?.id}:${topic?.id}';
}

int cardMinutes(int n) => max(1, (n * 12 / 60).round());

String inDaysText(int d) => d == 0 ? tr('today', 'hoy') : (d == 1 ? tr('tomorrow', 'mañana') : (d < 0 ? tr('${-d} d ago', 'hace ${-d} d') : tr('in $d days', 'en $d días')));

String _agoText(int d) => d <= 0 ? tr('today', 'hoy') : (d == 1 ? tr('yesterday', 'ayer') : tr('$d days ago', 'hace $d días'));

/// Lo que más conviene estudiar, de más a menos: el tema flojo del examen que se acerca, las tarjetas de hoy,
/// lo que toca repasar y, si no hay nada de eso, la asignatura que lleva más tiempo sin tocarse.
List<StudyPick> studyPicks(Iterable<Subject> subjects, List<DeckCard> today, DateTime now) {
  final out = <StudyPick>[];
  if (today.isNotEmpty) {
    final owners = {for (final c in today) c.subject?.id};
    final fresh = today.where((c) => c.isNew).length, old = today.length - fresh;
    final min = cardMinutes(today.length);
    out.add(StudyPick(
      kind: StudyKind.cards,
      score: 70 + 15.0 * min / (min + 5),
      cards: today.length,
      subject: owners.length == 1 ? today.first.subject : null,
      why: old == 0
          ? tr('They are new and it takes about $min min.', 'Son nuevas y se hacen en unos $min min.')
          : tr('Today is the day to see ${old == 1 ? 'it' : 'them'} again, just before you forget. About $min min.', 'Hoy toca ${old == 1 ? 'verla' : 'verlas'} otra vez, justo antes de olvidar${old == 1 ? 'la' : 'las'}. Unos $min min.'),
    ));
  }
  for (final s in subjects) {
    final used = <String>{};
    final exams = [for (final e in s.exams) if (e.grade == null && calDays(now, e.date) >= 0 && calDays(now, e.date) <= 30) e]..sort((a, b) => a.date.compareTo(b.date));
    for (final e in exams.take(1)) {
      final days = calDays(now, e.date);
      final weak = [for (final t in s.topics) if (t.status < 3 && (e.topicIds.isEmpty || e.topicIds.contains(t.id))) t]
        ..sort((a, b) => a.status != b.status ? a.status - b.status : (a.last ?? DateTime(1970)).compareTo(b.last ?? DateTime(1970)));
      for (final t in weak.take(2)) {
        used.add(t.id);
        final how = switch (t.status) { 0 => tr('you haven\'t seen this topic yet', 'este tema está sin ver'), 1 => tr('you have only seen this topic once', 'este tema solo lo has visto'), _ => tr('this topic needs one last push', 'a este tema le falta el último repaso') };
        out.add(StudyPick(
          kind: StudyKind.topic,
          subject: s,
          topic: t,
          exam: e,
          score: 100 - days * 4.0 + (3 - t.status) * 6 - (t == weak.first ? 0 : 5),
          why: tr('The ${s.name} exam is ${inDaysText(days)} and $how.', 'El examen de ${s.name} es ${inDaysText(days)} y $how.'),
        ));
      }
    }
    final due = [for (final t in s.dueForReview(now)) if (!used.contains(t.id)) t]..sort((a, b) => a.last!.compareTo(b.last!));
    for (final t in due.take(2)) {
      used.add(t.id);
      final late = calDays(t.last!, now) - Topic.reviewDays[t.status.clamp(0, 3)];
      out.add(StudyPick(
        kind: StudyKind.topic,
        subject: s,
        topic: t,
        score: 50.0 + late.clamp(0, 14) - t.status * 3,
        why: tr('You last went over it ${_agoText(calDays(t.last!, now))}: a quick review makes it stick.', 'Lo miraste ${_agoText(calDays(t.last!, now))}: un repaso corto y se queda.'),
      ));
    }
    final open = [for (final t in s.topics) if (t.status < 3 && !used.contains(t.id)) t]..sort((a, b) => a.status - b.status);
    if (open.isNotEmpty) {
      out.add(StudyPick(kind: StudyKind.topic, subject: s, topic: open.first, score: 30 - open.first.status * 4.0, why: open.first.status == 0 ? tr('It is the next topic you haven\'t seen.', 'Es el siguiente tema que tienes sin ver.') : tr('It is the least solid topic of ${s.name}.', 'Es el tema más flojo de ${s.name}.')));
    }
    final week = [for (var i = 0; i < 7; i++) s.log[dayKey(addDays(now, -i))] ?? 0].fold<int>(0, (a, b) => a + b);
    out.add(StudyPick(kind: StudyKind.focus, subject: s, score: 12 - min(10, week / 30), why: week == 0 ? tr('You haven\'t touched it this week.', 'Esta semana no la has tocado.') : tr('A good moment to keep going with it.', 'Buen momento para seguir con ella.')));
  }
  return out..sort((a, b) => b.score.compareTo(a.score));
}
