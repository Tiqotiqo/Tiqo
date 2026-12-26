import 'dart:math';

import '../app/lang.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/vault.dart';
import 'epub.dart' show foldText;
import 'flashcards.dart';
import 'study_time.dart';

enum StudyKind { cards, topic, focus }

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
    out.add(StudyPick(kind: StudyKind.focus, subject: s, score: 12 - min(10, week / 30), why: studiedThisWeek(s, now) == 0 ? tr('You haven\'t touched it this week.', 'Esta semana no la has tocado.') : tr('A good moment to keep going with it.', 'Buen momento para seguir con ella.')));
  }
  return out..sort((a, b) => b.score.compareTo(a.score));
}


class StartPick {
  const StartPick({required this.title, required this.why, required this.step, required this.score, required this.minutes, this.task, this.study, this.sub});
  final String title, why, step;
  final double score;

  final int minutes;
  final Task? task;
  final StudyPick? study;

  final Task? sub;

  String get key => task == null ? 's:${study!.key}' : 't:${task!.id}';
}

const _verbs = <(String, String, String, int)>[
  (r'^(llamar|llama|telefonear|call|phone)\b', 'Find the number and press call.', 'Busca el número y dale a llamar.', 5),
  (r'^(email|mail|correo|escribir a|contestar|responder|mandar|enviar|send|reply|answer|write to)\b', 'Open the message and write only the first line.', 'Abre el mensaje y escribe solo la primera línea.', 10),
  (r'\b(ejercicios?|problemas?|exercises?|problems?|worksheet)\b', 'Copy out the first one. You don\'t have to solve it yet.', 'Copia el enunciado del primero. Aún no hace falta resolverlo.', 40),
  (r'^(leer|lee|read)\b|\b(lectura|reading)\b', 'Read one page. Just one.', 'Lee una página. Solo una.', 30),
  (r'^(estudiar|repasar|estudia|repasa|study|review|revise)\b|\b(examen|exam)\b', 'Open your notes and say out loud what you remember.', 'Abre los apuntes y di en voz alta lo que recuerdes.', 45),
  (r'^(escribir|redactar|write|draft)\b|\b(ensayo|trabajo|redaccion|memoria|informe|tfg|essay|report|thesis|paper)\b', 'Write one sentence, even a bad one. You\'ll fix it later.', 'Escribe una frase, aunque sea mala. Ya la arreglarás.', 60),
  (r'^(preparar|hacer|prepare|make)\b.*\b(presentacion|diapositivas|slides|presentation)\b', 'Write only the titles of three slides.', 'Escribe solo el título de tres diapositivas.', 45),
  (r'^(limpiar|ordenar|recoger|clean|tidy)\b', 'Put away the first thing you see.', 'Recoge lo primero que veas.', 20),
  (r'^(comprar|buy|order)\b', 'Write down what you need.', 'Apunta qué te hace falta.', 15),
  (r'^(entregar|subir|imprimir|submit|hand in|upload|print)\b', 'Open the file and check it is all there.', 'Abre el archivo y mira que esté todo.', 10),
];
final _verbRes = [for (final v in _verbs) RegExp(v.$1)];

(String, Task?, int) firstStep(AppState s, Task t) {
  final i = _verbRes.indexWhere((r) => r.hasMatch(foldText(t.title)));
  final mins = t.duration ?? (t.estimate > 0 ? t.estimate * 25 : (i < 0 ? 25 : _verbs[i].$4));
  final sub = s.subtasksOf(t.id).where((x) => x.isOpen).firstOrNull;
  if (sub != null) return (sub.title, sub, mins);
  final item = t.checklist.where((c) => !c.done).firstOrNull;
  if (item != null) return (item.title, null, mins);
  if (i >= 0) return (tr(_verbs[i].$2, _verbs[i].$3), null, mins);
  return (tr('Open what you need and do the easiest bit.', 'Abre lo que necesites y haz el trozo más fácil.'), null, mins);
}

StartPick? _taskPick(AppState s, Task t, DateTime now) {
  if (!t.isOpen || t.isNote || t.template || s.isBlocked(t)) return null;
  if (t.parentId != null && s.tasks.containsKey(t.parentId)) return null;
  final today = dateOnly(now), d = t.due == null ? null : calDays(today, t.due!);
  final (step, sub, mins) = firstStep(s, t);
  final weight = switch (t.priority) { Priority.high => 14.0, Priority.medium => 6.0, _ => 0.0 };
  double score;
  String why;
  if (d == 0 && t.hasTime) {
    final away = t.due!.difference(now).inMinutes;
    if (away > 45) {
      score = 25;
      why = tr('It has its own time later today. You could get ahead.', 'Tiene su hora más tarde. Podrías adelantarla.');
    } else {
      score = away > -90 ? 130 : 84;
      why = away > 5 ? tr('It starts in $away min.', 'Empieza en $away min.') : (away > -90 ? tr('It is the time you gave it.', 'Es la hora que le pusiste.') : tr('It is still for today.', 'Sigue siendo para hoy.'));
    }
  } else if (d == null) {
    score = 18 + weight * 2;
    why = weight > 10 ? tr('It matters and it has no date, so it is easy to put off.', 'Es importante y no tiene fecha: es fácil que se quede para luego.') : tr('No rush: a good one to warm up with.', 'Sin prisa: buena para entrar en calor.');
  } else if (d < 0) {
    score = 88 - min(20, max(0, -d - 3) * 1.5) + weight;
    why = tr('It has been waiting. A little push and it moves.', 'Lleva un tiempo esperando. Con un empujón pequeño ya se mueve.');
  } else if (d == 0) {
    score = 86 + weight;
    why = weight > 10 ? tr('It is what matters most today.', 'Es lo que más importa hoy.') : tr('It is for today.', 'Es para hoy.');
  } else {
    score = (d == 1 ? 56 : max(8, 46.0 - d * 4)) + weight;
    why = d == 1 ? tr('It is for tomorrow: a head start today.', 'Es para mañana: hoy le sacas ventaja.') : tr('It is for ${inDaysText(d)}. Starting early makes it small.', 'Es ${inDaysText(d)}. Empezar pronto la hace pequeña.');
  }
  if (t.touched && score < 125) {
    score = max(score + 10, 70);
    why = tr('You already started it. The hardest part is done.', 'Ya la empezaste. Lo más difícil está hecho.');
  }
  return StartPick(title: t.title, why: why, step: step, sub: sub, score: score, minutes: mins, task: t);
}

StartPick _studyPick(StudyPick p) => switch (p.kind) {
      StudyKind.cards => StartPick(title: p.cards == 1 ? tr('1 card', '1 tarjeta') : tr('${p.cards} cards', '${p.cards} tarjetas'), why: p.why, step: tr('Do five. Stop there if you want.', 'Haz cinco. Si quieres, ahí lo dejas.'), score: p.score, minutes: cardMinutes(p.cards), study: p),
      _ => StartPick(
          title: p.topic?.name ?? p.subject!.name,
          why: p.why,
          step: (p.topic?.status ?? 0) == 0 ? tr('Read only the headings, to see what it is about.', 'Lee solo los títulos, para ver de qué va.') : tr('Write down what you remember, without looking.', 'Escribe lo que recuerdes, sin mirar.'),
          score: p.score,
          minutes: 30,
          study: p),
    };

List<StartPick> startPicks(AppState s, Iterable<Subject> subjects, List<DeckCard> cards, DateTime now) => [
      for (final t in s.tasks.values) ?_taskPick(s, t, now),
      for (final p in studyPicks(subjects, cards, now)) if (p.kind != StudyKind.focus) _studyPick(p),
    ]..sort((a, b) => b.score.compareTo(a.score));

StartPick? smallerPick(List<StartPick> all, StartPick than, Set<String> seen) =>
    ([for (final p in all) if (p.minutes < than.minutes && p.key != than.key && !seen.contains(p.key) && p.score >= 15) p]..sort((a, b) => b.score != a.score && (a.minutes - b.minutes).abs() <= 5 ? b.score.compareTo(a.score) : a.minutes.compareTo(b.minutes))).firstOrNull;

Map<Task, DateTime> spreadPlan(AppState s, List<Task> late, DateTime now, {int perDay = 3}) {
  final today = dateOnly(now), load = List.filled(7, 0);
  for (final t in s.tasks.values) {
    if (!t.isOpen || t.isNote || t.template || t.due == null) continue;
    final d = calDays(today, t.due!);
    if (d >= 0 && d < 7) load[d]++;
  }
  final out = <Task, DateTime>{};
  for (final t in [...late]..sort((a, b) => a.priority != b.priority ? b.priority.index - a.priority.index : a.due!.compareTo(b.due!))) {
    var day = load.indexWhere((n) => n < perDay);
    if (day < 0) day = load.indexOf(load.reduce(min));
    load[day]++;
    out[t] = addDays(today, day);
  }
  return out;
}

void moveKeepingTime(Task t, DateTime day, DateTime now) {
  final o = t.due;
  final at = o != null && t.hasTime ? DateTime(day.year, day.month, day.day, o.hour, o.minute) : dateOnly(day);
  if (t.hasTime && at.isBefore(now)) t.hasTime = false;
  t.due = t.hasTime ? at : dateOnly(day);
}

bool onlyTidying(AppState s, DateTime now, {bool focusing = false}) {
  if (focusing) return false;
  final from = now.subtract(const Duration(minutes: 30));
  if (s.sessions.values.any((x) => x.start.add(Duration(minutes: x.minutes)).isAfter(from))) return false;
  final at = <DateTime>[];
  for (final t in s.tasks.values) {
    if (t.completedAt != null && t.completedAt!.isAfter(from)) return false;
    if (t.updatedAt.isBefore(from)) continue;
    for (final e in t.history) {
      if (e.at.isAfter(from) && !e.at.isAfter(now)) at.add(e.at);
    }
  }
  if (at.length < 10) return false;
  at.sort();
  return at.last.difference(at.first).inMinutes >= 10 && now.difference(at.last).inMinutes < 5;
}
