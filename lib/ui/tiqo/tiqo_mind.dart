import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/sidebar.dart' show destIcons;
import '../../mobile/m_kit.dart' show destShort;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/flashcards.dart';
import '../../logic/nlp.dart';
import '../focus/focus_view.dart';
import '../mascot.dart' show TiqoMood;

/// Lo que Tiqo contesta con lo que hay en el dispositivo, sin IA.
class TiqoAnswer {
  const TiqoAnswer(this.text, {this.tasks = const [], this.done = const [], this.go, this.addInstead = false, this.mood = TiqoMood.idle, this.noteId, this.picks = const [], this.start = false, this.focus = false, this.connect = false});
  final String text;
  final List<Task> tasks;
  final List<String> done;
  final Dest? go;

  /// La frase también podría ser una tarea: se ofrece apuntarla.
  final bool addInstead;
  final TiqoMood mood;
  final String? noteId;

  /// Montones de tarjetas entre los que elegir. Con [start] se empieza el primero sin preguntar.
  final List<TiqoPile> picks;
  final bool start;

  /// Ofrece un rato de foco.
  final bool focus;

  /// Para esto hace falta una IA y no la hay.
  final bool connect;
}

/// Un montón de tarjetas listo para repasar. Sin [keep] es solo práctica: no toca lo que se recuerda de ellas.
class TiqoPile {
  const TiqoPile(this.title, this.cards, {this.subject, this.keep = true});
  final String title;
  final List<DeckCard> cards;
  final Subject? subject;
  final bool keep;
}

/// Algo que merece la pena decir ahora, con un botón que lo resuelve.
class TiqoTip {
  const TiqoTip(this.id, this.text, this.action, this.run);
  final String id;
  final String text;
  final String action;
  final VoidCallback run;
}

String _fold(String s) {
  const a = 'áàäéèëíìïóòöúùüñ', b = 'aaaeeeiiiooouuun';
  final o = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = a.indexOf(c);
    o.write(i < 0 ? c : b[i]);
  }
  return o.toString().replaceAll(RegExp(r'[¿?¡!.]+'), ' ').replaceAll('’', "'").replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _n(int n, String en, String ens, String es, String ess) => '$n ${Lang.es ? (n == 1 ? es : ess) : (n == 1 ? en : ens)}';
String _hm(DateTime d) => DateFormat.Hm(Lang.code).format(d);

Iterable<Task> _open(AppState s) => s.tasks.values.where((t) => t.isOpen && !t.inTrash && !t.isNote && !t.template);

List<Task> lateTasks(DateTime now) {
  final s = AppState.instance;
  return [for (final t in _open(s)) if (t.isLate(now)) t]..sort(s.compareFor(SortBy.date));
}

List<Task> openOn(DateTime day) {
  final s = AppState.instance;
  return [for (final t in _open(s)) if (t.due != null && dateOnly(t.due!) == dateOnly(day)) t]..sort(s.compareFor(SortBy.date));
}

void moveTo(List<Task> list, DateTime day, String label) => AppState.instance.batch(label, list, (t) {
      final d = t.due!;
      t.due = DateTime(day.year, day.month, day.day, d.hour, d.minute);
    });

/// Huecos de al menos media hora entre lo que tiene hora, desde ahora hasta las 22.
List<(DateTime, DateTime)> freeSlots(DateTime now) {
  final day = dateOnly(now);
  final end = DateTime(day.year, day.month, day.day, 22);
  var at = DateTime(now.year, now.month, now.day, now.hour, now.minute);
  final out = <(DateTime, DateTime)>[];
  for (final t in openOn(day).where((t) => t.hasTime)) {
    if (t.due!.isAfter(end)) break;
    if (t.due!.difference(at).inMinutes >= 30) out.add((at, t.due!));
    final to = t.due!.add(Duration(minutes: t.duration ?? 60));
    if (to.isAfter(at)) at = to;
  }
  if (end.difference(at).inMinutes >= 30) out.add((at, end));
  return out;
}

(Subject, Exam)? nextExam(DateTime now) {
  final all = [
    for (final s in Vault.instance.subjects.values)
      for (final e in s.exams)
        if (e.grade == null && !dateOnly(e.date).isBefore(dateOnly(now))) (s, e),
  ]..sort((a, b) => a.$2.date.compareTo(b.$2.date));
  return all.firstOrNull;
}

String inDays(int d) => d == 0 ? tr('today', 'hoy') : (d == 1 ? tr('tomorrow', 'mañana') : tr('in $d days', 'en $d días'));

int cardsToday(DateTime now) => Deck.all(Vault.instance).where((c) => c.due(now)).length;

/// «Hay que…», «Tengo que…» o «Cuando llegue…» no preguntan nada: son cosas que apuntar.
bool _asks(String raw, String q) =>
    raw.contains('?') ||
    RegExp(r"^(que (tengo|hay|toca|me|queda\w*|hago|he|hice|estudio|repaso|deberia|examen\w*|vence|esta)|cuando (es|son|tengo|estoy|toca|empieza|hay|me)|cuant\w+|cual\w*|hay (algo|algun\w*|tarea\w*|examen\w*|hueco\w*)|tengo (algo|algun\w*|hueco\w*|tarea\w*|libre)|what|what's|when('s| is| are| am i| do i)|how (long|many|much|am|is|did)|which|do i|am i|is there|show me|muestrame|ensename|dime|tell me)\b").hasMatch(q);

const _stop = {'el', 'la', 'los', 'las', 'de', 'del', 'mi', 'mis', 'un', 'una', 'the', 'my', 'a', 'of', 'in', 'on', 'en', 'para', 'for', 'examen', 'exam', 'y', 'and', 'asignatura', 'subject'};
List<String> _words(String s) => [for (final w in _fold(s).split(RegExp(r'[^a-z0-9]+'))) if (w.isNotEmpty && !_stop.contains(w)) w];

Subject? subjectNamed(String raw) {
  final want = _words(raw);
  if (want.isEmpty) return null;
  final all = Vault.instance.subjects.values;
  for (final s in all) {
    if (_fold(s.name) == _fold(raw)) return s;
  }
  final hits = [
    for (final s in all)
      if (_words(s.name) case final have when have.isNotEmpty && (want.every(have.contains) || have.every(want.contains) && want.length <= have.length + 1)) s,
  ];
  return hits.length == 1 ? hits.first : null;
}

/// Lo que toca repasar, asignatura por asignatura: primero la del examen más cercano.
List<TiqoPile> tiqoPiles(DateTime now) {
  final all = Deck.all(Vault.instance);
  final out = <TiqoPile>[
    for (final s in Vault.instance.subjects.values)
      if (Deck.today(all, now, subjectId: s.id) case final c when c.isNotEmpty) TiqoPile(s.name, c, subject: s),
  ];
  int near(TiqoPile p) => p.cards.first.examDay(now) == null ? 999 : calDays(now, p.cards.first.examDay(now)!);
  out.sort((a, b) => near(a) != near(b) ? near(a).compareTo(near(b)) : b.cards.length.compareTo(a.cards.length));
  final loose = Deck.today([for (final c in all) if (c.subject == null) c], now);
  if (loose.isNotEmpty) out.add(TiqoPile(tr('Other notes', 'Otras notas'), loose));
  return out;
}

TiqoPile? studyOf(Subject s, DateTime now) {
  final all = Deck.all(Vault.instance);
  final due = Deck.today(all, now, subjectId: s.id);
  if (due.isNotEmpty) return TiqoPile(s.name, due, subject: s);
  final mine = [for (final c in all) if (c.subject?.id == s.id) c];
  return mine.isEmpty ? null : TiqoPile(s.name, mine, subject: s, keep: false);
}

TiqoAnswer _studyAnswer(Subject? s, DateTime now, {bool ask = false}) {
  if (s != null) {
    final p = studyOf(s, now);
    if (p == null) {
      return TiqoAnswer(
          tr('${s.name} has no cards yet. Open one of its notes and ask me for cards, or write them as "question :: answer".', '${s.name} aún no tiene tarjetas. Abre una de sus notas y pídeme tarjetas, o escríbelas como «pregunta :: respuesta».'),
          go: Dest.study,
          addInstead: ask,
          mood: TiqoMood.look);
    }
    final n = p.cards.length;
    final text = p.keep
        ? tr('${_n(n, 'card', 'cards', '', '')} of ${s.name}. Shall we?', '${_n(n, '', '', 'tarjeta', 'tarjetas')} de ${s.name}. ¿Vamos?')
        : tr('${s.name} is up to date. A practice round anyway?', '${s.name} está al día. ¿Una vuelta de práctica?');
    return TiqoAnswer(text, picks: [p], start: !ask && p.keep, addInstead: ask, mood: TiqoMood.point);
  }
  final picks = tiqoPiles(now);
  if (picks.isEmpty) {
    final any = Deck.all(Vault.instance);
    if (any.isNotEmpty) return TiqoAnswer(tr('Nothing is due today. A practice round anyway?', 'Hoy no toca repasar nada. ¿Una vuelta de práctica?'), picks: [TiqoPile(tr('Practice', 'Práctica'), ([...any]..shuffle()).take(12).toList(), keep: false)], mood: TiqoMood.proud);
    return TiqoAnswer(
        tr('There are no cards yet. Write "question :: answer" in a note, or drop me your notes and I will pull them out.', 'Aún no hay tarjetas. Escribe «pregunta :: respuesta» en una nota, o dame tus apuntes y las saco yo.'),
        focus: true,
        mood: TiqoMood.look);
  }
  return TiqoAnswer(picks.length == 1 ? tr('Here we go.', 'Vamos allá.') : tr('What shall we review?', '¿Qué repasamos?'), picks: picks, start: picks.length == 1, mood: TiqoMood.point);
}

/// El día del que se habla en «a mañana», «el lunes» o «al 3 de enero».
DateTime? _dayIn(String words, DateTime now) {
  final p = parseQuick('x $words', now);
  return p.title.trim() == 'x' && p.due != null ? dateOnly(p.due!) : null;
}

String _longDay(DateTime d) => Lang.es ? DateFormat("EEEE d 'de' MMMM", Lang.code).format(d) : DateFormat('EEEE, MMM d', 'en').format(d);

TiqoAnswer? _until(String what, DateTime now) {
  final today = dateOnly(now);
  final want = _words(what);
  TiqoAnswer say(String name, DateTime day) {
    final d = calDays(today, day);
    final text = d == 0
        ? tr('$name is today.', '$name es hoy.')
        : d == 1
            ? tr('$name is tomorrow.', '$name es mañana.')
            : tr('$d days until $name: ${_longDay(day)}.', 'Quedan $d días para $name: ${_longDay(day)}.');
    return TiqoAnswer(text, mood: d <= 3 ? TiqoMood.scared : TiqoMood.think, focus: d <= 7);
  }

  if (want.isEmpty) return nextExam(now) == null ? null : say('${nextExam(now)!.$2.title} (${nextExam(now)!.$1.name})', nextExam(now)!.$2.date);
  final exams = [
    for (final s in Vault.instance.subjects.values)
      for (final e in s.exams)
        if (!dateOnly(e.date).isBefore(today) && want.every(_words('${e.title} ${s.name}').contains)) (s, e),
  ]..sort((a, b) => a.$2.date.compareTo(b.$2.date));
  if (exams.isNotEmpty) return say('${exams.first.$2.title} (${exams.first.$1.name})', exams.first.$2.date);
  final tasks = [for (final t in _open(AppState.instance)) if (t.due != null && !dateOnly(t.due!).isBefore(today) && want.every(_words(t.title).contains)) t]..sort((a, b) => a.due!.compareTo(b.due!));
  if (tasks.isNotEmpty) return say('«${tasks.first.title}»', tasks.first.due!);
  if (want.length == 1 && const {'navidad', 'christmas'}.contains(want.first)) {
    final x = DateTime(now.year, 12, 25);
    return say(tr('Christmas', 'Navidad'), x.isBefore(today) ? DateTime(now.year + 1, 12, 25) : x);
  }
  final day = _dayIn(what, now);
  if (day != null) return say(what, day);
  return TiqoAnswer(tr('I have no date for that. Tell me when it is and I will jot it down.', 'No tengo ninguna fecha para eso. Dime cuándo es y te lo apunto.'), mood: TiqoMood.look);
}

const _quips = [
  (r'^(hola|buenas|buenos dias|buenas tardes|buenas noches|hey|hi|hello|good morning)( tiqo)?$', TiqoMood.wave),
  (r'^(gracias|muchas gracias|thanks|thank you|thx)( tiqo)?$', TiqoMood.love),
  (r'^(te quiero|eres el mejor|i love you|you are the best|good boy)( tiqo)?$', TiqoMood.love),
  (r'^(baila|dance)( tiqo)?$', TiqoMood.dance),
  (r'^(buu+|boo+|bu)$', TiqoMood.scared),
  (r'^(duerme|a dormir|sleep|go to sleep)$', TiqoMood.sleep),
  (r'^(cuentame un chiste|un chiste|tell me a joke|a joke)$', TiqoMood.laugh),
];

String _quip(int i) => switch (i) {
      0 => tr('Hi! What shall we do?', '¡Hola! ¿Qué hacemos?'),
      1 => tr('Any time.', 'A mandar.'),
      2 => tr('Stop, I am turning purple.', 'Para, que me pongo morado.'),
      3 => tr('This one goes out to you.', 'Esta va por ti.'),
      4 => tr('Don\'t do that!', '¡No hagas eso!'),
      5 => tr('Five more minutes…', 'Cinco minutitos más…'),
      _ => tr('Why do I never lose? Because I am always checked.', '¿Por qué nunca suspendo? Porque siempre me ponen un tic.'),
    };

/// Nulo cuando la frase no es una pregunta ni una orden que conozca: entonces es una tarea.
TiqoAnswer? tiqoAnswer(String raw, {DateTime? at}) {
  final now = at ?? DateTime.now();
  final today = dateOnly(now), tomorrow = addDays(today, 1);
  final s = AppState.instance;
  final q = _fold(raw);
  final ask = _asks(raw, q);
  bool has(String re) => RegExp(re).hasMatch(q);

  for (final (i, (re, mood)) in _quips.indexed) {
    if (has(re)) return TiqoAnswer(_quip(i), mood: mood);
  }

  if (has(r'^(ayuda|help|que (puedes|sabes) hacer|what can you do)$')) {
    return TiqoAnswer(
      tr('Ask me about today, tomorrow, what is overdue, your free time or how long until an exam. I can quiz you on your cards, create a note, postpone a task, start a focus round, open a section or find something. Drop me a file and I will pull cards out of it. Anything else, I jot it down.',
          'Pregúntame por hoy, mañana, lo vencido, tus huecos o cuánto falta para un examen. Te pregunto tus tarjetas, creo una nota, aplazo una tarea, empiezo un rato de foco, abro una sección o busco algo. Dame un archivo y le saco tarjetas. Lo demás te lo apunto.'),
      mood: TiqoMood.wave,
    );
  }

  // Estudiar: «ayúdame con física» empieza ya; «repasar física» también podría ser una tarea, así que pregunta.
  final study = tiqoStudy(raw, at: now);
  if (study != null) return study;

  if (has(r'\b(que (estudio|repaso|deberia (estudiar|repasar)|tengo que (estudiar|repasar)|me toca (estudiar|repasar)|toca (estudiar|repasar))|what (should|do) i (study|review))\b')) {
    final e = nextExam(now);
    final picks = tiqoPiles(now);
    final d = e == null ? 99 : calDays(today, e.$2.date);
    final near = e != null && d <= 14;
    final p = near ? studyOf(e.$1, now) : picks.firstOrNull;
    final why = near
        ? tr('${e.$1.name}: ${e.$2.title} is ${inDays(d)}.', '${e.$1.name}: ${e.$2.title} es ${inDays(d)}.')
        : (picks.isEmpty ? tr('No exam is close and no cards are due. Pick the subject you like least and give it 25 minutes.', 'No hay exámenes cerca ni tarjetas pendientes. Coge la asignatura que menos te guste y dale 25 minutos.') : tr('No exam is close, so start with what you are about to forget.', 'No hay exámenes cerca, así que empieza por lo que estás a punto de olvidar.'));
    return TiqoAnswer(why, picks: [?p], focus: true, mood: near && d <= 3 ? TiqoMood.focus : TiqoMood.point);
  }

  final until = RegExp(r"^(?:cuanto|cuantos dias|cuantas semanas|how long|how many days|how many weeks) (?:falta\w*|queda\w*|until|till|left until|is it until|to|are left until|do i have until)(?: (?:para|hasta|until|till))?(?: (.+))?$").firstMatch(q);
  if (until != null) {
    final a = _until(until[1] ?? '', now);
    if (a != null) return a;
  }

  final note = RegExp(r'^\s*(?:(?:crea|cr[eé]ame|hazme|create|make|start)(?: me)? (?:una nota(?: nueva)?|una nueva nota|nota nueva|a note|a new note|new note)|nueva nota|new note)(?:\s*:\s*|\s+(?:sobre|llamada|titulada|que se llame|about|called|named|titled)\s+|\s*$)(.*)$', caseSensitive: false, dotAll: true).firstMatch(raw.trim());
  if (note != null) {
    final body = note[1]!.trim().replaceAll(RegExp(r'^[«"]|[»"]$'), '');
    final lines = body.split('\n');
    final title = lines.first.length > 80 ? '${lines.first.substring(0, 78)}…' : lines.first;
    final n = Vault.instance.newNote(title: title.isEmpty ? '' : title[0].toUpperCase() + title.substring(1), body: lines.first.length > 80 ? body : lines.skip(1).join('\n').trim());
    return TiqoAnswer('', done: [n.title.isEmpty ? tr('New note', 'Nota nueva') : tr('Note created: ${n.title}', 'Nota creada: ${n.title}')], noteId: n.id, mood: TiqoMood.write);
  }

  // Aplazar solo si la tarea existe tal cual y lo que sigue es un día.
  final put = RegExp(r'^(?:pospon|aplaza|retrasa|mueve|pasa|cambia|postpone|delay|snooze|move|push|reschedule) (?:la tarea |lo de |the task )?(.+?) (?:a|al|para|hasta|to|until|for) (.+)$').firstMatch(q);
  if (put != null) {
    final day = _dayIn(put[2]!, now);
    final name = put[1]!.replaceFirst(RegExp(r'^(el|la|los|las|the|my|mi) '), '');
    final exact = [for (final t in _open(s)) if (_fold(t.title) == name || _fold(t.title) == put[1]) t];
    final part = exact.isEmpty && has(r'^(pospon|aplaza|retrasa|postpone|delay|snooze|reschedule)') ? [for (final t in _open(s)) if (_fold(t.title).contains(name)) t] : exact;
    if (day != null && part.length == 1) {
      final t = part.first;
      s.batch(tr('Move', 'Mover'), [t], (t) {
        final d = t.due;
        t.due = DateTime(day.year, day.month, day.day, d?.hour ?? 0, d?.minute ?? 0);
      });
      return TiqoAnswer('', done: ['${t.title} → ${calDays(today, day) <= 1 && !day.isBefore(today) ? inDays(calDays(today, day)) : _longDay(day)}'], mood: TiqoMood.happy);
    }
    if (day != null && part.length > 1) return TiqoAnswer(tr('Which one?', '¿Cuál de estas?'), tasks: part, mood: TiqoMood.look);
  }

  if (has(r'^(pasa|mueve|trae|move|bring|push)\b.*\b(vencid\w+|atrasad\w+|overdue)\b')) {
    final late = lateTasks(now);
    if (late.isEmpty) return TiqoAnswer(tr('Nothing is overdue.', 'No hay nada vencido.'), mood: TiqoMood.happy);
    final day = has(r'\b(manana|tomorrow)$') ? tomorrow : today;
    final where = day == today ? tr('today', 'hoy') : tr('tomorrow', 'mañana');
    moveTo(late, day, tr('Move to $where', 'Pasar a $where'));
    return TiqoAnswer('', done: [tr('${_n(late.length, 'task', 'tasks', '', '')} moved to $where', '${_n(late.length, '', '', 'tarea pasada', 'tareas pasadas')} a $where')], mood: TiqoMood.happy);
  }

  if (has(r"^(pasa|mueve|deja|move|leave|push) (todo|lo que queda|lo de hoy|las de hoy|everything|all|the rest|what's left)( de hoy| today)?( (a|para|to|for|until))? (manana|tomorrow)$")) {
    final left = openOn(today);
    if (left.isEmpty) return TiqoAnswer(tr('Nothing left for today.', 'No queda nada para hoy.'), mood: TiqoMood.happy);
    moveTo(left, tomorrow, tr('Move to tomorrow', 'Pasar a mañana'));
    return TiqoAnswer('', done: [tr('${_n(left.length, 'task', 'tasks', '', '')} moved to tomorrow', '${_n(left.length, '', '', 'tarea pasada', 'tareas pasadas')} a mañana')], mood: TiqoMood.happy);
  }

  if (has(r'^(concentrate|a concentrarse|foco|focus|pomodoro|(empieza|empezar|start) (el |un |a |the )?(foco|focus|pomodoro))$')) {
    FocusController.instance.start();
    return TiqoAnswer(tr('The clock is running. I will keep watch.', 'El reloj ya corre. Yo vigilo.'), go: Dest.focus, mood: TiqoMood.focus);
  }

  final mark = RegExp(r'^(?:completa|complete|(?:marca|mark)(?= .+ (?:como hech[ao]|as done|done)$)|tacha|check off) (.+?)(?: como hech[ao]| as done| done)?$').firstMatch(q);
  if (mark != null) {
    final hits = [for (final t in _open(s)) if (_fold(t.title).contains(mark[1]!)) t];
    final exact = [for (final t in hits) if (_fold(t.title) == mark[1]) t];
    final one = exact.length == 1 ? exact.first : (hits.length == 1 ? hits.first : null);
    if (one != null) {
      s.complete(one);
      return TiqoAnswer('', done: [tr('Completed: ${one.title}', 'Hecha: ${one.title}')], mood: TiqoMood.happy);
    }
    if (hits.length > 1) return TiqoAnswer(tr('Which one?', '¿Cuál de estas?'), tasks: hits, mood: TiqoMood.look);
  }

  final open = RegExp(r'^(?:abre|ve a|llevame a|open|go to|take me to) (?:la |el |las |los |the |my |mis? )?(.+)$').firstMatch(q);
  if (open != null) {
    for (final e in destIcons.entries) {
      if (destOn(e.key) && (_fold(e.value.$2) == open[1] || _fold(destShort(e.key)) == open[1])) return TiqoAnswer('', go: e.key);
    }
  }

  final find = RegExp(r'^(?:busca|encuentra|find|search(?: for)?) (.+)$').firstMatch(q);
  if (find != null) {
    final hits = [for (final t in _open(s)) if (_fold(t.title).contains(find[1]!)) t];
    if (hits.isNotEmpty) return TiqoAnswer(tr('This is what I found.', 'Esto es lo que he encontrado.'), tasks: hits, addInstead: true, mood: TiqoMood.look);
  }

  if (!ask) return null;

  if (has(r'\b(vencid\w+|atrasad\w+|overdue)\b')) {
    final late = lateTasks(now);
    return late.isEmpty
        ? TiqoAnswer(tr('Nothing is overdue. Well done.', 'No hay nada vencido. Bien hecho.'), mood: TiqoMood.happy)
        : TiqoAnswer(tr('${_n(late.length, 'task is', 'tasks are', '', '')} overdue.', 'Tienes ${_n(late.length, '', '', 'tarea vencida', 'tareas vencidas')}.'), tasks: late);
  }

  if (has(r'\b(examen|examenes|parcial|exams?|midterm)\b')) {
    final e = nextExam(now);
    if (e == null) return TiqoAnswer(tr('No exams ahead.', 'No tienes exámenes a la vista.'));
    final (sub, x) = e;
    final d = calDays(today, x.date);
    return TiqoAnswer(tr('${x.title}, ${sub.name}: ${inDays(d)}, ${DateFormat('EEEE, MMM d', 'en').format(x.date)}.', '${x.title}, de ${sub.name}: ${inDays(d)}, ${DateFormat("EEEE d 'de' MMMM", Lang.code).format(x.date)}.'),
        go: destOn(Dest.study) ? Dest.study : null, mood: d <= 3 ? TiqoMood.focus : TiqoMood.think);
  }

  if (has(r'\b(libre|hueco|huecos|free)\b')) {
    final f = freeSlots(now);
    if (f.isEmpty) return TiqoAnswer(tr('No free time left today.', 'Hoy ya no te quedan huecos.'), mood: TiqoMood.look);
    final list = [for (final (a, b) in f) tr('${_hm(a)} to ${_hm(b)}', 'de ${_hm(a)} a ${_hm(b)}')];
    final said = list.length == 1 ? list.first : '${list.sublist(0, list.length - 1).join(', ')} ${tr('and', 'y')} ${list.last}';
    return TiqoAnswer(tr('Today you are free $said.', 'Hoy tienes libre $said.'), mood: TiqoMood.think);
  }

  if (has(r'\b(he hecho|llevo hech\w*|hice|have i done|did i do|did i finish)\b')) {
    final week = has(r'\b(semana|week)\b');
    final from = week ? addDays(today, -6) : today;
    final n = s.tasks.values.where((t) => !t.inTrash && t.completedAt != null && !dateOnly(t.completedAt!).isBefore(from)).length;
    final m = s.focusMinutesBetween(from, addDays(today, 1));
    final when = week ? tr('In the last 7 days', 'En los últimos 7 días') : tr('Today', 'Hoy');
    return TiqoAnswer(tr('$when: ${_n(n, 'task', 'tasks', '', '')} done${m > 0 ? ' and $m min of focus' : ''}.', '$when: ${_n(n, '', '', 'tarea hecha', 'tareas hechas')}${m > 0 ? ' y $m min de foco' : ''}.'), mood: n > 0 ? TiqoMood.happy : TiqoMood.idle);
  }

  final about = RegExp(r"^(?:que (?:tengo|hay|me queda|queda)|what do i have|what's left|what is left)(?: pendiente)? (?:de|en|para|in|for|of) (.+)$").firstMatch(q);
  final sub = about == null ? null : subjectNamed(about[1]!);
  if (sub != null) return subjectAnswer(sub, now);

  final day = has(r'\b(manana|tomorrow)\b') ? tomorrow : (has(r'\b(hoy|today|ahora|now)\b') ? today : null);
  if (day != null && has(r"\b(tengo|hay|toca|queda\w*|pendiente\w*|have|do|is there|what's|left|on|due)\b")) {
    final list = openOn(day);
    final late = day == today ? lateTasks(now).length : 0;
    final extra = late > 0 ? tr(' Plus ${_n(late, 'overdue', 'overdue', '', '')}.', ' Y ${_n(late, '', '', 'vencida', 'vencidas')}.') : '';
    final name = day == today ? tr('today', 'hoy') : tr('tomorrow', 'mañana');
    if (list.isEmpty) return TiqoAnswer(tr('Nothing for $name.', 'Nada para $name.') + extra, mood: late > 0 ? TiqoMood.look : TiqoMood.happy);
    return TiqoAnswer(tr('You have ${_n(list.length, 'task', 'tasks', '', '')} for $name.', 'Tienes ${_n(list.length, '', '', 'tarea', 'tareas')} para $name.') + extra, tasks: list);
  }
  // Una pregunta de verdad que no sé contestar no se apunta a escondidas como tarea.
  if (raw.trim().endsWith('?')) {
    return TiqoAnswer(tr('I can\'t answer that on my own. With an AI connected, I can.', 'Eso no lo sé responder por mi cuenta. Con una IA conectada, sí.'), connect: true, addInstead: true, mood: TiqoMood.look);
  }
  return null;
}

/// Las órdenes de estudiar, que funcionan igual con IA o sin ella.
TiqoAnswer? tiqoStudy(String raw, {DateTime? at}) {
  final now = at ?? DateTime.now();
  final q = _fold(raw);
  final go = RegExp(r"^(?:ayudame (?:a (?:estudiar|repasar)|con)|(?:quiero|vamos a) (?:estudiar|repasar)|estudiemos|repasemos|preguntame|hazme preguntas|tomame la leccion|examiname|estudia conmigo|quiz me|help me (?:to )?(?:study|review|revise)|help me with|study with me|let's (?:study|review)|ask me questions|test me)(?: (?:de|del|sobre|about|on|for|in|with|para))?(?: (?:el |la |mi |the |my )?(.+))?$").firstMatch(q);
  if (go != null) {
    if (go[1] == null) return _studyAnswer(null, now);
    final s = subjectNamed(go[1]!);
    return s == null ? null : _studyAnswer(s, now);
  }
  final maybe = RegExp(r'^(?:repasa|repasar|estudia|estudiar|review|revise|study) (?:el |la |the )?(.+)$').firstMatch(q);
  if (maybe == null) return null;
  for (final s in Vault.instance.subjects.values) {
    if (_fold(s.name) == maybe[1] || _words(s.name).join(' ') == maybe[1]) return _studyAnswer(s, now, ask: true);
  }
  return null;
}

/// Todo lo que se sabe de una asignatura: tareas suyas, examen y tarjetas.
TiqoAnswer subjectAnswer(Subject s, DateTime now) {
  final slug = subjectSlug(s), words = _words(s.name);
  final tasks = [
    for (final t in _open(AppState.instance))
      if (t.tags.any((g) => g.toLowerCase() == slug) || (words.isNotEmpty && words.every(_words(t.title).contains))) t,
  ]..sort(AppState.instance.compareFor(SortBy.date));
  final e = [for (final e in s.exams) if (e.grade == null && !dateOnly(e.date).isBefore(dateOnly(now))) e]..sort((a, b) => a.date.compareTo(b.date));
  final p = studyOf(s, now);
  final bits = [
    if (e.isNotEmpty) tr('${e.first.title} is ${inDays(calDays(now, e.first.date))}.', '${e.first.title} es ${inDays(calDays(now, e.first.date))}.'),
    if (tasks.isNotEmpty) tr('${_n(tasks.length, 'open task', 'open tasks', '', '')}.', '${_n(tasks.length, '', '', 'tarea pendiente', 'tareas pendientes')}.'),
    if (p != null && p.keep) tr('${_n(p.cards.length, 'card is', 'cards are', '', '')} due.', 'Toca${p.cards.length == 1 ? '' : 'n'} ${_n(p.cards.length, '', '', 'tarjeta', 'tarjetas')}.'),
  ];
  return TiqoAnswer(bits.isEmpty ? tr('Nothing pending in ${s.name}.', 'No hay nada pendiente de ${s.name}.') : bits.join(' '), tasks: tasks, picks: [?p], mood: bits.isEmpty ? TiqoMood.happy : TiqoMood.think);
}

/// Frases que ahora mismo tienen sentido. Las que acaban en puntos suspensivos se escriben, no se envían.
List<String> tiqoStarters(DateTime now) {
  final late = lateTasks(now).length;
  return [
    if (late > 0) late == 1 ? tr('Move the overdue one to today', 'Pasa la vencida a hoy') : tr('Move the $late overdue to today', 'Pasa las $late vencidas a hoy'),
    tr('What do I have today?', '¿Qué tengo hoy?'),
    tr('When am I free?', '¿Cuándo estoy libre?'),
    if (destOn(Dest.study) && nextExam(now) != null) tr('When is my next exam?', '¿Cuándo es mi próximo examen?') else tr('What do I have tomorrow?', '¿Qué tengo mañana?'),
  ];
}

Set<String> _seen(DateTime now) {
  final v = AppState.instance.setting<List>('tiqoSeen', const []);
  return v.isNotEmpty && v.first == dayKey(now) ? {for (final x in v.skip(1)) '$x'} : {};
}

void tipSeen(String id) {
  final now = DateTime.now();
  AppState.instance.setSetting('tiqoSeen', [dayKey(now), ..._seen(now), id]);
}

/// Como mucho un aviso de cada tipo al día, y solo si hay algo que hacer con él.
TiqoTip? tiqoTip({DateTime? at, Set<String> skip = const {}}) {
  final s = AppState.instance;
  if (!s.setting('mascot', true) || !s.setting('mascotTips', true)) return null;
  final now = at ?? DateTime.now();
  final today = dateOnly(now);
  final seen = {..._seen(now), ...skip};

  if (!seen.contains('late')) {
    final late = lateTasks(now);
    if (late.isNotEmpty) {
      return TiqoTip('late', late.length == 1 ? tr('"${late.first.title}" is overdue. Shall we do it today?', '«${late.first.title}» está vencida. ¿La hacemos hoy?') : tr('${late.length} tasks are overdue. Shall I bring them to today?', 'Hay ${late.length} tareas vencidas. ¿Las traigo a hoy?'),
          tr('To today', 'A hoy'), () => moveTo(lateTasks(DateTime.now()), dateOnly(DateTime.now()), tr('Move to today', 'Pasar a hoy')));
    }
  }
  if (now.hour >= 21 && !seen.contains('night')) {
    final left = openOn(today);
    if (left.isNotEmpty) {
      return TiqoTip('night', left.length == 1 ? tr('One left today. Leave it for tomorrow?', 'Queda una de hoy. ¿La dejamos para mañana?') : tr('${left.length} left today. Leave them for tomorrow?', 'Quedan ${left.length} de hoy. ¿Las dejamos para mañana?'),
          tr('Tomorrow', 'Mañana'), () => moveTo(openOn(today), addDays(today, 1), tr('Move to tomorrow', 'Pasar a mañana')));
    }
  }
  if (destOn(Dest.study)) {
    if (!seen.contains('exam')) {
      final e = nextExam(now);
      final d = e == null ? 99 : calDays(today, e.$2.date);
      if (e != null && d <= 5) {
        return TiqoTip('exam', tr('${e.$2.title} (${e.$1.name}) is ${inDays(d)}. A round of focus?', '${e.$2.title} (${e.$1.name}) es ${inDays(d)}. ¿Un rato de foco?'), tr('Start', 'Empezar'), () {
          FocusController.instance.start();
          Nav.instance.go(Dest.focus);
        });
      }
    }
    if (!seen.contains('cards')) {
      final n = cardsToday(now);
      if (n > 0) return TiqoTip('cards', tr('${_n(n, 'card is', 'cards are', '', '')} due for review.', 'Hoy ${n == 1 ? 'toca repasar 1 tarjeta' : 'tocan $n tarjetas de repaso'}.'), tr('Review', 'Repasar'), () => Nav.instance.go(Dest.study));
    }
  }
  return null;
}
