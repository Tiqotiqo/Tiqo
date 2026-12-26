import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/agent_tools.dart' show ToolUndo, runToolChecked;
import '../../logic/book_stats.dart';
import '../../logic/flashcards.dart';
import '../../logic/nlp.dart';
import '../focus/focus_view.dart' show FocusController;
import '../home/start_card.dart' show StartRun, replan, startPicksNow;
import '../library/library_view.dart' show readingOrder;
import '../mascot.dart' show TiqoMood;
import '../notes/ref_things.dart' show refThing;
import '../shortcuts_help.dart' show showShortcuts;
import 'tiqo_mind.dart';
import 'tiqo_talk.dart';

class TiqoIdea {
  const TiqoIdea(this.id, this.icon, this.text, this.weight, this.run, {this.ai = false});
  final String id, text;
  final IconData icon;

  final int weight;
  final VoidCallback run;
  final bool ai;
}

const _key = 'tiqoIdeasSeen';

Map<String, int> _shown(DateTime now) {
  final v = AppState.instance.setting<List>(_key, const []);
  final out = <String, int>{};
  if (v.isEmpty || v.first != dayKey(now)) return out;
  for (final x in v.skip(1)) {
    out['$x'] = (out['$x'] ?? 0) + 1;
  }
  return out;
}

void ideasShown(Iterable<TiqoIdea> list, {DateTime? at}) {
  final now = at ?? DateTime.now(), v = AppState.instance.setting<List>(_key, const []);
  final old = v.isNotEmpty && v.first == dayKey(now) ? v.skip(1).toList() : const [];
  final all = [...old, for (final i in list) i.id];
  AppState.instance.setSettingQuiet(_key, [dayKey(now), ...all.skip(max(0, all.length - 60))]);
}

String _short(String s, [int n = 34]) => s.length > n ? '${s.substring(0, n - 1).trimRight()}…' : s;
String _q(String s) => Lang.es ? '«${_short(s)}»' : '"${_short(s)}"';
String _hm(DateTime d) => DateFormat.Hm(Lang.code).format(d);
String _span(int min) => min < 60 ? '$min min' : (min % 60 == 0 ? '${min ~/ 60} h' : '${min ~/ 60} h ${min % 60} min');

List<String> looseTodos(String body) => [for (final m in RegExp(r'^\s*[-*] \[ \] +(.+)$', multiLine: true).allMatches(body)) m[1]!.trim()];

List<TiqoIdea> ideasHere(TiqoTalk talk, {Dest? dest, DateTime? at, int most = 4}) {
  final now = at ?? DateTime.now(), shown = _shown(now), all = <String, TiqoIdea>{};
  for (final i in [..._front(talk, now), if (talk.task == null && talk.files.isEmpty) ..._section(talk, dest ?? Nav.instance.dest, now), ..._always(talk, now)]) {
    final was = all[i.id];
    if (was == null || was.weight < i.weight) all[i.id] = i;
  }
  int rank(TiqoIdea i) => i.weight > 80 ? i.weight : i.weight - 14 * min<int>(shown[i.id] ?? 0, 3) - (i.ai && !talk.ai ? 25 : 0);
  final list = all.values.toList();
  final at0 = {for (final (n, i) in list.indexed) i.id: n};
  list.sort((a, b) => switch (rank(b).compareTo(rank(a))) { 0 => at0[a.id]!.compareTo(at0[b.id]!), final c => c });
  var brains = 0;
  return [for (final i in list) if (!i.ai || talk.ai || brains++ == 0) i].take(most).toList();
}

IconData doIcon(TiqoDo d) => switch (d) {
      TiqoDo.pending => Ic.circleCheck,
      TiqoDo.summarize => Ic.alignLeft,
      TiqoDo.explain => Ic.info,
      TiqoDo.quiz => Ic.student,
      TiqoDo.cards => Ic.copy,
      TiqoDo.save => Ic.notebook,
      TiqoDo.finish => Ic.circleCheck,
      TiqoDo.tomorrow => Ic.sunrise,
      TiqoDo.focus => Ic.target,
    };

TiqoIdea _say(TiqoTalk t, String id, IconData icon, String text, int w) => TiqoIdea(id, icon, text, w, () => t.send(text));
TiqoIdea _act(TiqoTalk t, String id, IconData icon, String text, int w, TiqoAnswer Function(ToolUndo) f) => TiqoIdea(id, icon, text, w, () => t.act(text, f));
TiqoIdea _ai(TiqoTalk t, String id, IconData icon, String text, int w, [String? prompt]) => TiqoIdea(id, icon, text, w, () => t.askAi(text, prompt ?? text), ai: true);

TiqoIdea _go(TiqoTalk t, String id, IconData icon, String text, int w, VoidCallback open) =>
    _act(t, id, icon, text, w, (_) => TiqoAnswer(tr('On my way.', 'Voy.'), open: open, mood: TiqoMood.point));

VoidCallback _opens(String kind, String id) => () {
      final c = Nav.instance.navigatorKey.currentContext;
      if (c != null) refThing(kind, id)?.open(c);
    };

Iterable<TiqoIdea> _front(TiqoTalk t, DateTime now) sync* {
  final note = t.files.isEmpty ? t.note : null, body = note?.body ?? '';
  final words = note?.words ?? 0, empty = note != null && words < 5;
  for (final (i, d) in t.canDo.indexed) {
    if (empty && d != TiqoDo.save) continue;
    final w = 79 - i * 3 + (d == TiqoDo.summarize && words > 500 ? 6 : 0) - (d == TiqoDo.summarize && note != null && words < 80 ? 14 : 0);
    yield TiqoIdea('do-${d.name}', doIcon(d), doName(d), t.files.isNotEmpty || t.task != null ? w + 10 : w, () => t.run(d), ai: d == TiqoDo.explain);
  }
  if (note != null) {
    final todo = looseTodos(body);
    if (todo.isNotEmpty) {
      yield _act(t, 'todos', Ic.squareCheck, todo.length == 1 ? tr('Turn its pending item into a task', 'Pasa a tareas lo que falta en la nota') : tr('Turn its ${todo.length} pending items into tasks', 'Pasa a tareas las ${todo.length} cosas sin marcar'), 78, (undo) {
        final have = {for (final x in AppState.instance.tasks.values) if (x.isOpen && !x.inTrash) foldSaid(x.title)};
        final add = [for (final x in todo) if (!have.contains(foldSaid(x))) x];
        if (add.isEmpty) return TiqoAnswer(tr('They were already among your tasks.', 'Ya estaban entre tus tareas.'), mood: TiqoMood.happy);
        final (text, bad) = runToolChecked('add_tasks', {'items': add}, undo: undo);
        return bad ? TiqoAnswer(text, mood: TiqoMood.scared) : TiqoAnswer('', done: [for (final x in add) tr('Added: $x', 'Apuntado: $x')], mood: TiqoMood.write);
      });
    }
    if (empty) {
      yield _ai(t, 'note-start', Ic.pencil, tr('Give me an outline to start from', 'Dame un guion para empezarla'), 76, tr('Suggest a short outline for a note called "${note.title}".', 'Propón un guion corto para una nota titulada «${note.title}».'));
    } else {
      yield _ai(t, 'note-fix', Ic.pencil, tr('Check the spelling', 'Revisa la ortografía'), 58, tr('Check the spelling and grammar of the open note. List what you would change, without changing it.', 'Revisa la ortografía y la gramática de la nota abierta. Dime qué cambiarías, sin cambiarlo.'));
    }
  }
}

(Subject, Exam)? _examSoon(DateTime now, int days) {
  final e = destOn(Dest.study) ? nextExam(now) : null;
  return e != null && calDays(dateOnly(now), dateOnly(e.$2.date)) <= days ? e : null;
}

TiqoIdea? _plan(TiqoTalk t, Subject s, Exam e, DateTime now, int w) {
  final days = calDays(dateOnly(now), dateOnly(e.date)), left = s.topics.where((x) => x.status < 2).length;
  if (days < 2 || left == 0) return null;
  final head = '${s.name}: ';
  if (AppState.instance.tasks.values.any((x) => x.isOpen && !x.inTrash && x.title.startsWith(head) && x.due != null && !x.due!.isBefore(dateOnly(now)))) return null;
  return _act(t, 'plan-${s.id}', Ic.calendar, tr('Spread the $left topics of ${_short(s.name, 18)} until the exam', left == 1 ? 'Ponle día al tema que falta de ${_short(s.name, 18)}' : 'Reparte los $left temas de ${_short(s.name, 18)} hasta el examen'), w, (undo) {
    final (text, bad) = runToolChecked('make_study_plan', {'subject': s.name, 'until': dayKey(e.date)}, undo: undo);
    if (bad) return TiqoAnswer(text, mood: TiqoMood.scared);
    final made = [for (final x in AppState.instance.tasks.values) if (x.isOpen && !x.inTrash && x.title.startsWith(head)) x]..sort(AppState.instance.compareFor(SortBy.date));
    return TiqoAnswer(tr('Done: a bit every day and a general review the day before.', 'Hecho: un poco cada día y repaso general la víspera.'), tasks: made, done: [tr('Study plan for ${s.name}', 'Plan de estudio de ${s.name}')], mood: TiqoMood.proud);
  });
}

Iterable<Task> _todo() => AppState.instance.tasks.values.where((t) => t.isOpen && !t.inTrash && !t.isNote && !t.template);

TiqoIdea? _first(TiqoTalk t, int w) {
  final p = startPicksNow().firstOrNull;
  if (p == null) return null;
  return _go(t, 'start', Ic.target, tr('Five minutes of ${_q(p.title)}', 'Cinco minutos con ${_q(p.title)}'), w, () => StartRun.go(p));
}

Iterable<TiqoIdea> _section(TiqoTalk t, Dest d, DateTime now) sync* {
  final s = AppState.instance, v = Vault.instance, today = dateOnly(now);
  switch (d) {
    case Dest.home || Dest.today:
      if (_first(t, 66) case final i?) yield i;
      final loose = openOn(today).where((x) => !x.hasTime).length;
      if (now.hour < 19 && loose >= 2) yield _hours(t, today, loose, 68);
      if (now.hour >= 20) {
        final left = openOn(today);
        if (left.isNotEmpty) {
          yield _act(t, 'night', Ic.sunrise, left.length == 1 ? tr('Leave the one left for tomorrow', 'Deja para mañana la que queda') : tr('Leave the ${left.length} left for tomorrow', 'Deja para mañana las ${left.length} que quedan'), 74, (_) {
            final list = openOn(today);
            moveTo(list, addDays(today, 1), tr('Move to tomorrow', 'Pasar a mañana'));
            return TiqoAnswer(tr('Done for today.', 'Por hoy está.'), done: [for (final x in list) '${x.title} → ${tr('tomorrow', 'mañana')}'], mood: TiqoMood.sleep);
          });
        }
      }
    case Dest.upcoming:
      final week = [for (var i = 1; i <= 7; i++) addDays(today, i)];
      final full = week.reduce((a, b) => openOn(b).length > openOn(a).length ? b : a), light = week.reduce((a, b) => openOn(b).length < openOn(a).length ? b : a);
      final n = openOn(full).length;
      if (n - openOn(light).length >= 3) {
        final many = (n - openOn(light).length) ~/ 2, a = _dayName(full), b = _dayName(light);
        yield _act(t, 'level', Ic.calendarRange, tr('Ease $a: move $many to $b', 'Aligera el $a: pasa $many al $b'), 76, (_) {
          final list = (openOn(full).where((x) => !x.hasTime).toList()..sort((x, y) => x.priority.index.compareTo(y.priority.index))).take(many).toList();
          if (list.isEmpty) return TiqoAnswer(tr('Everything on $a has a time. I\'d rather not touch it.', 'Todo lo del $a tiene hora. Prefiero no tocarlo.'), tasks: openOn(full), mood: TiqoMood.look);
          moveTo(list, light, tr('Ease the day', 'Aligerar el día'));
          return TiqoAnswer(tr('The least important ones, moved.', 'He pasado las menos importantes.'), done: [for (final x in list) '${x.title} → $b'], mood: TiqoMood.proud);
        });
      }
      yield _say(t, 'tomorrow', Ic.calendar, tr('What do I have tomorrow?', '¿Qué tengo mañana?'), 62);
      yield* _undated(t, now, 64);
    case Dest.calendar:
      final loose = openOn(today).where((x) => !x.hasTime).length;
      if (now.hour < 19 && loose >= 1) yield _hours(t, today, loose, 72);
      final busy = [for (final (a, b) in s.eventsOn(today).where((e) => !e.allDay).map((e) => (e.start, e.end))) b.difference(a).inMinutes].fold(0, (a, b) => a + b);
      yield TiqoIdea('free', Ic.clock, tr('When am I free?', '¿Cuándo estoy libre?'), busy > 180 ? 78 : 65, () => t.send(tr('When am I free?', '¿Cuándo estoy libre?')));
      if (_gap(now) case final at?) {
        final e = _examSoon(now, 21), name = e?.$1.name;
        final what = name == null ? tr('Quiet time', 'Rato tranquilo') : tr('Study $name', 'Estudiar $name');
        yield _act(t, 'book', Ic.student, tr('Set aside an hour ${_when(at, today)}: ${_short(what, 24)}', 'Reserva una hora ${_when(at, today)}: ${_short(what, 24)}'), e == null ? 56 : 74, (_) {
          s.addParsed(ParsedTask()
            ..title = what
            ..due = at
            ..hasTime = true
            ..duration = 60);
          return TiqoAnswer('', done: ['$what · ${_when(at, today)}'], mood: TiqoMood.write);
        });
      }
    case Dest.tasks:
      yield* _undated(t, now, 70);
      final old = [for (final x in _todo()) if (x.parentId == null && x.due == null && now.difference(x.createdAt).inDays > 30) x]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (old.isNotEmpty) {
        yield _act(t, 'old', Ic.hourglass, tr('What has been waiting over a month?', '¿Qué lleva más de un mes esperando?'), 66, (_) => TiqoAnswer(tr('Do it, give it a date or let it go.', 'Hazla, ponle fecha o déjala ir.'), tasks: old, mood: TiqoMood.look));
      }
      if (_first(t, 63) case final i?) yield i;
      final big = _todo().where((x) => x.parentId == null && s.subtasksOf(x.id).isEmpty && (x.priority.index >= 2 || (x.duration ?? 0) >= 90)).firstOrNull;
      if (big != null) yield _ai(t, 'split', Ic.listChecks, tr('Break ${_q(big.title)} into steps', 'Divide ${_q(big.title)} en pasos'), 61, tr('Break the task "${big.title}" into 3 to 6 short subtasks and add them to it.', 'Divide la tarea «${big.title}» en 3 a 6 subtareas cortas y añádeselas.'));
    case Dest.matrix:
      final hot = [for (final x in _todo()) if (x.priority.index >= 2 && x.due != null && !dateOnly(x.due!).isAfter(addDays(today, 1))) x]..sort(s.compareFor(SortBy.smart));
      if (hot.isNotEmpty) yield _go(t, 'hot', Ic.target, tr('Start with the most pressing: ${_q(hot.first.title)}', 'Empieza por lo que más aprieta: ${_q(hot.first.title)}'), 78, () => StartRun.task(hot.first));
      final plain = [for (final x in _todo()) if (x.priority == Priority.none && x.parentId == null) x]..sort(s.compareFor(SortBy.smart));
      if (plain.isNotEmpty) {
        yield _act(t, 'plain', Ic.flag, tr('Which have no priority yet?', '¿Cuáles no tienen prioridad?'), 68, (_) => TiqoAnswer(tr('${plain.length} without priority. Open one and tell it how much it matters.', plain.length == 1 ? 'Una sin prioridad. Ábrela y dile cuánto importa.' : 'Hay ${plain.length} sin prioridad. Abre una y dile cuánto importa.'), tasks: plain, mood: TiqoMood.look));
        yield _ai(t, 'rank', Ic.layoutGrid, tr('Sort them by importance', 'Ordénamelas por importancia'), 60, tr('Look at my open tasks without priority and suggest a priority for each one, with a reason. Ask before changing them.', 'Mira mis tareas sin prioridad y propón una para cada una, con el motivo. Pregunta antes de cambiarlas.'));
      }
    case Dest.focus:
      final f = FocusController.instance;
      final p = startPicksNow().firstOrNull;
      if (!f.running && p?.task != null) {
        yield _act(t, 'focus-on', Ic.target, tr('Focus on ${_q(p!.title)}', 'Concéntrate conmigo en ${_q(p.title)}'), 76, (_) {
          f
            ..setTask(p.task!.id)
            ..start();
          return TiqoAnswer(tr('The clock is running. I will keep watch.', 'El reloj ya corre. Yo vigilo.'), mood: TiqoMood.focus);
        });
      }
      if (s.sessions.isNotEmpty) yield _focusWeek(t, now, 72);
      yield _say(t, 'free', Ic.clock, tr('When am I free?', '¿Cuándo estoy libre?'), 58);
    case Dest.countdowns:
      final next = s.countdowns.values.where((c) => c.daysFrom(today) >= 0).toList()..sort((a, b) => a.daysFrom(today).compareTo(b.daysFrom(today)));
      final e = destOn(Dest.study) ? nextExam(now) : null;
      if (e != null && !s.countdowns.values.any((c) => foldSaid(c.title).contains(foldSaid(e.$1.name)) || dateOnly(c.date) == dateOnly(e.$2.date))) {
        final title = '${e.$2.title} · ${e.$1.name}';
        yield _act(t, 'count-exam', Ic.hourglass, tr('Count down to ${_q(title)}', 'Cuenta atrás para ${_q(title)}'), 76, (undo) {
          final (text, bad) = runToolChecked('add_countdown', {'title': title, 'date': dayKey(e.$2.date)}, undo: undo);
          return bad ? TiqoAnswer(text, mood: TiqoMood.scared) : TiqoAnswer('', done: [text], mood: TiqoMood.happy);
        });
      }
      if (next.isNotEmpty) {
        yield _act(t, 'count-next', Ic.calendar, tr('What comes first?', '¿Qué llega antes?'), 68, (_) => TiqoAnswer([for (final c in next.take(4)) '${c.title}: ${inDays(c.daysFrom(today))}'].join('\n\n'), mood: TiqoMood.happy));
        final c = next.where((c) => c.daysFrom(today) >= 7).firstOrNull;
        if (c != null) yield _ai(t, 'count-prep', Ic.listChecks, tr('What should I get ready for ${_q(c.title)}?', '¿Qué preparo para ${_q(c.title)}?'), 62);
      }
    case Dest.stats:
      yield _act(t, 'best-day', Ic.chartColumn, tr('Which day do I get most done?', '¿Qué día rindo más?'), 70, (_) => _bestDay(now));
      if (s.sessions.isNotEmpty) yield _focusWeek(t, now, 68);
      yield _ai(t, 'stats-read', Ic.info, tr('What do you see in my numbers?', '¿Qué ves en mis números?'), 60, tr('Look at my statistics and tell me two or three things worth knowing, plainly.', 'Mira mis estadísticas y dime dos o tres cosas que valga la pena saber, sin rodeos.'));
    case Dest.settings || Dest.personalize:
      if (Nav.instance.wide) {
        yield _go(t, 'keys', Ic.keyboard, tr('Show me the shortcuts', 'Enséñame los atajos'), 72, () {
          final c = Nav.instance.navigatorKey.currentContext;
          if (c != null) showShortcuts(c);
        });
      }
      yield _act(t, 'can', Ic.info, tr('What can you do?', '¿Qué sabes hacer?'), 70, (_) => TiqoAnswer(
          tr('I note things down with their date, move what is overdue, find and open anything, write in your notes, quiz you and start the clock. Try one:', 'Apunto cosas con su fecha, muevo lo vencido, busco y abro lo que sea, escribo en tus notas, te pregunto la lección y pongo el reloj. Prueba:'),
          tries: tiqoStarters(now).take(3).toList(), mood: TiqoMood.happy));
    case Dest.notes:
      if (t.note != null) return;
      final list = [for (final n in v.notes.values) if (n.title.trim().isNotEmpty) n]..sort((a, b) => b.updated.compareTo(a.updated));
      if (list.isNotEmpty) {
        final n = list.first;
        yield _go(t, 'note-last', Ic.notebook, tr('Carry on with ${_q(n.title)}', 'Sigue con ${_q(n.title)}'), 72, _opens('note', n.id));
        final old = [for (final x in list) if (now.difference(x.updated).inDays > 14 && x.words > 20) x];
        if (old.isNotEmpty) {
          final x = old[now.day % old.length];
          yield _go(t, 'note-old', Ic.hourglass, tr('Go back to ${_q(x.title)}, long untouched', 'Vuelve a ${_q(x.title)}, que hace tiempo'), 66, _opens('note', x.id));
        }
        final dry = [for (final x in list) if (x.words > 120 && Deck.of(x).isEmpty) x].firstOrNull;
        if (dry != null) yield _ai(t, 'note-cards', Ic.copy, tr('Cards from ${_q(dry.title)}', 'Tarjetas de ${_q(dry.title)}'), 60, tr('Read the note "${dry.title}" and make 8 flashcards from it, in the form question :: answer.', 'Lee la nota «${dry.title}» y saca 8 tarjetas, con la forma pregunta :: respuesta.'));
      }
      yield _act(t, 'note-day', Ic.pencil, tr('Open a note for today', 'Abre una nota para hoy'), 64, (_) {
        final title = DateFormat(Lang.es ? "d 'de' MMMM" : 'MMMM d', Lang.code).format(now);
        final old = v.byTitle(title), n = old ?? v.newNote(title: title, body: [for (final x in openOn(today)) '- [ ] ${x.title}'].join('\n'));
        return TiqoAnswer(old == null ? tr('Made, with what you have today.', 'Hecha, con lo que tienes hoy.') : tr('You already had it.', 'Ya la tenías.'), open: _opens('note', n.id), mood: TiqoMood.write);
      });
    case Dest.canvas:
      final last = (v.sketches.values.toList()..sort((a, b) => b.updated.compareTo(a.updated))).firstOrNull;
      if (last != null) yield _go(t, 'sketch-last', Ic.sketch, tr('Carry on with ${_q(last.title)}', 'Sigue con ${_q(last.title)}'), 70, _opens('sketch', last.id));
      yield _act(t, 'sketch-what', Ic.pencil, tr('Give me something to draw', 'Dame algo que dibujar'), 67, (_) => TiqoAnswer(_draw[(now.day * 24 + now.hour + (_turn++)) % _draw.length](), mood: TiqoMood.happy));
    case Dest.board:
      final last = (v.boards.values.toList()..sort((a, b) => b.updated.compareTo(a.updated))).firstOrNull;
      if (t.view == null && last != null) yield _go(t, 'board-last', Ic.board, tr('Carry on with ${_q(last.title)}', 'Sigue con ${_q(last.title)}'), 70, _opens('board', last.id));
      yield _ai(t, 'board-gap', Ic.magic, t.view == null ? tr('Make a board about a topic', 'Monta un tablero sobre un tema') : tr('What is missing on this board?', '¿Qué falta en este tablero?'), 64, t.view == null ? tr('I want a board that lays out a topic. Ask me which one.', 'Quiero un tablero que ordene un tema. Pregúntame cuál.') : null);
    case Dest.study:
      final open = t.subject, e = nextExam(now);
      final sub = open ?? e?.$1;
      final exam = open == null ? e?.$2 : ([for (final x in open.exams) if (x.grade == null && !dateOnly(x.date).isBefore(today)) x]..sort((a, b) => a.date.compareTo(b.date))).firstOrNull;
      if (sub != null && exam != null) {
        if (_plan(t, sub, exam, now, calDays(today, dateOnly(exam.date)) <= 10 ? 82 : 74) case final i?) yield i;
      }
      final cards = cardsToday(now);
      if (open == null && cards > 0) yield TiqoIdea('study', Ic.student, tr('Quiz me: $cards for today', cards == 1 ? 'Pregúntame la que toca hoy' : 'Pregúntame las $cards que tocan hoy'), 76, () => t.send(tr('Help me study', 'Ayúdame a estudiar')));
      if (sub != null) {
        final weak = sub.topics.where((x) => x.status == 0).firstOrNull ?? sub.topics.where((x) => x.status == 1).firstOrNull;
        if (weak != null) {
          yield _ai(t, 'topic', Ic.info, tr('Explain ${_q(weak.name)}', 'Explícame ${_q(weak.name)}'), 66, tr('Explain the topic "${weak.name}" from ${sub.name} simply, with an example, and ask me a question at the end.', 'Explícame el tema «${weak.name}» de ${sub.name} de forma sencilla, con un ejemplo, y hazme una pregunta al final.'));
        }
        if (open == null) yield _say(t, 'sub-${sub.id}', Ic.circleCheck, tr('What do I have for ${sub.name}?', '¿Qué tengo de ${sub.name}?'), 64);
      }
    case Dest.files:
      final last = v.recentFiles.firstOrNull;
      if (last != null && t.view == null) yield _go(t, 'file-last', Ic.file, tr('Open ${_q('${last['name']}')} again', 'Vuelve a abrir ${_q('${last['name']}')}'), 70, _opens('file', '${last['path']}'));
      yield _act(t, 'file-how', Ic.paperclip, tr('What can you do with a file?', '¿Qué haces con un archivo?'), 63, (_) => TiqoAnswer(tr('Drop it on me or use the +. On my own I pull out its outline, make cards and quiz you; with an AI, I also explain it.', 'Suéltamelo encima o usa el +. Yo solo saco su índice, hago tarjetas y te pregunto; con una IA, además te lo explico.'), mood: TiqoMood.eat));
    case Dest.library:
      final reading = readingOrder(v.books.values);
      if (reading.isNotEmpty) {
        final b = reading.first;
        yield _go(t, 'book-last', Ic.book2, tr('Carry on with ${_q(b.title)}', 'Sigue con ${_q(b.title)}'), 74, _opens('book', b.id));
        yield _act(t, 'book-end', Ic.calendar, tr('When will I finish ${_q(b.title)}?', '¿Cuándo acabo ${_q(b.title)}?'), 70, (_) => _bookEnd(b, now));
      }
      final wait = [for (final b in v.books.values) if (b.status == BookStatus.toRead) b];
      if (wait.length > 1) {
        yield _act(t, 'book-pick', Ic.star, tr('Pick my next read', 'Elígeme la próxima lectura'), 68, (_) {
          final b = wait[Random().nextInt(wait.length)];
          return TiqoAnswer(tr('This one: ${_q(b.title)}${b.author.isEmpty ? '' : ', by ${b.author}'}.', 'Esta: ${_q(b.title)}${b.author.isEmpty ? '' : ', de ${b.author}'}.'), things: [?refThing('book', b.id)], mood: TiqoMood.point);
        });
      }
      final liked = ([for (final b in v.books.values) if (b.rating >= 4) b]..sort((a, b) => b.rating.compareTo(a.rating))).firstOrNull ?? reading.firstOrNull;
      if (liked != null) yield _ai(t, 'book-like', Ic.magic, tr('Something like ${_q(liked.title)}', 'Algo parecido a ${_q(liked.title)}'), 60, tr('Recommend three books for someone who liked "${liked.title}" by ${liked.author}, with one line on why.', 'Recomiéndame tres libros parecidos a «${liked.title}» de ${liked.author}, con una línea del porqué.'));
    case Dest.data:
      final db = t.view == null ? null : v.dbs.values.where((x) => x.name == t.view!.title || t.view!.title.startsWith(x.name) && x.name.isNotEmpty).firstOrNull;
      if (db == null) {
        final last = (v.dbs.values.toList()..sort((a, b) => b.updated.compareTo(a.updated))).firstOrNull;
        if (last != null) yield _go(t, 'db-last', Ic.database, tr('Open ${_q(last.name)}', 'Abre ${_q(last.name)}'), 70, _opens('db', last.id));
        yield _ai(t, 'db-new', Ic.magic, tr('Set up a database for me', 'Móntame una base de datos'), 60, tr('I want a new database. Ask me what for and suggest its columns.', 'Quiero una base de datos nueva. Pregúntame para qué y propón sus columnas.'));
        return;
      }
      final named = [for (final r in db.rows) if (db.rowTitle(r).isNotEmpty) r];
      if (named.length > 1) {
        yield _act(t, 'db-any', Ic.star, tr('Pick one for me', 'Elígeme una al azar'), 84, (_) {
          final r = named[Random().nextInt(named.length)];
          final facts = [for (final p in db.props.skip(1)) if (p.type != PropType.image && p.type != PropType.file && cellText(p, r.cells[p.id]).isNotEmpty) '${p.name}: ${_short(cellText(p, r.cells[p.id]), 60)}'];
          return TiqoAnswer(['${db.rowTitle(r)}.', ...facts.take(3)].join('\n\n'), mood: TiqoMood.point);
        });
      }
      final holes = {for (final p in db.props.skip(1)) if (p.type != PropType.check) p: named.where((r) => cellText(p, r.cells[p.id]).isEmpty).length}..removeWhere((_, n) => n == 0);
      if (holes.isNotEmpty) {
        yield _act(t, 'db-holes', Ic.info, tr('What is left to fill in?', '¿Qué falta por rellenar?'), 83, (_) => TiqoAnswer([for (final e in (holes.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5)) tr('${e.key.name}: ${e.value} of ${named.length} empty', '${e.key.name}: ${e.value} de ${named.length} sin rellenar')].join('\n\n'), mood: TiqoMood.look));
      }
      if (named.isNotEmpty) yield _ai(t, 'db-more', Ic.magic, tr('Suggest rows that would fit', 'Propón filas que encajen'), 62, tr('Look at the open database and suggest five new rows that fit with the rest. Ask before adding them.', 'Mira la base de datos abierta y propón cinco filas nuevas que encajen con el resto. Pregunta antes de añadirlas.'));
    case Dest.habits || Dest.ai:
      break;
  }
}

Iterable<TiqoIdea> _always(TiqoTalk t, DateTime now) sync* {
  if (t.files.isNotEmpty || t.task != null) return;
  final here = Nav.instance.dest, late = lateTasks(now).length;
  final own = const {Dest.home, Dest.today, Dest.upcoming, Dest.tasks, Dest.calendar, Dest.matrix}.contains(here);
  if (late > 3) {
    yield _act(t, 'late', Ic.clockAlert, tr('Spread the $late overdue over the week', 'Reparte las $late vencidas por la semana'), own ? 88 : 60, (_) {
      final list = lateTasks(now), text = replan(list, spread: true);
      return TiqoAnswer('', done: [text], mood: TiqoMood.proud);
    });
  } else if (late > 0) {
    yield _say(t, 'late', Ic.clockAlert, tiqoStarters(now).first, own ? 86 : 58);
  }
  if (_examSoon(now, 7) case final e?) {
    if (here != Dest.study) {
      if (_plan(t, e.$1, e.$2, now, own ? 71 : 55) case final i?) yield i;
    }
  }
  if (here != Dest.study && destOn(Dest.study) && (cardsToday(now) > 0 || Deck.all(Vault.instance).isNotEmpty || nextExam(now) != null)) yield _say(t, 'study', Ic.student, tr('Help me study', 'Ayúdame a estudiar'), cardsToday(now) > 0 ? 54 : 50);
  yield _say(t, 'today', Ic.sun, tr('What do I have today?', '¿Qué tengo hoy?'), own ? 60 : 48);
  yield _say(t, 'free', Ic.clock, tr('When am I free?', '¿Cuándo estoy libre?'), 47);
  yield _say(t, 'tomorrow', Ic.calendar, tr('What do I have tomorrow?', '¿Qué tengo mañana?'), 46);
  yield _ai(t, 'day', Ic.magic, tr('Plan my day', 'Organízame el día'), own && now.hour < 18 ? 67 : 45);
}

TiqoIdea _hours(TiqoTalk t, DateTime today, int n, int w) => _act(t, 'hours', Ic.clock, n == 1 ? tr('Find a time for today\'s loose task', 'Búscale hora a la suelta de hoy') : tr('Give today\'s $n loose tasks a time', 'Pon hora a las $n sueltas de hoy'), w, (_) {
      final now = DateTime.now(), n = AppState.instance.autoSchedule(today, from: min(20, max(9, now.hour + 1)));
      if (n == 0) return TiqoAnswer(tr('There is no gap left today that fits them.', 'Hoy ya no queda hueco donde quepan.'), mood: TiqoMood.look);
      return TiqoAnswer(tr('Around what you already had.', 'Alrededor de lo que ya tenías.'), done: [for (final x in openOn(today).where((x) => x.hasTime && x.due!.isAfter(now)).take(6)) '${_hm(x.due!)} · ${x.title}'], mood: TiqoMood.proud);
    });

Iterable<TiqoIdea> _undated(TiqoTalk t, DateTime now, int w) sync* {
  final list = [for (final x in _todo()) if (x.due == null && x.parentId == null) x]..sort(AppState.instance.compareFor(SortBy.smart));
  if (list.length < 2) return;
  yield _act(t, 'undated', Ic.calendar, tr('Give the ${list.length} undated ones a day', 'Pon día a las ${list.length} sin fecha'), w, (_) {
    final today = dateOnly(now), some = list.take(7).toList();
    final load = {for (var i = 1; i <= 7; i++) addDays(today, i): openOn(addDays(today, i)).length};
    final plan = <Task, DateTime>{};
    for (final x in some) {
      final d = load.keys.reduce((a, b) => load[b]! < load[a]! ? b : a);
      plan[x] = d;
      load[d] = load[d]! + 1;
    }
    AppState.instance.batch(tr('Give a date', 'Poner fecha'), some, (x) => x.due = plan[x]);
    return TiqoAnswer(list.length > 7 ? tr('The seven most important first, each on your lightest days.', 'Las siete más importantes primero, en tus días más ligeros.') : tr('On your lightest days.', 'En tus días más ligeros.'), done: [for (final x in some) '${x.title} → ${_dayName(plan[x]!)}'], mood: TiqoMood.proud);
  });
}

String _dayName(DateTime d) => DateFormat('EEEE', Lang.code).format(d);

String _when(DateTime at, DateTime today) {
  final n = calDays(today, dateOnly(at));
  final day = n == 0 ? tr('today', 'hoy') : (n == 1 ? tr('tomorrow', 'mañana') : (Lang.es ? 'el ${_dayName(at)}' : 'on ${_dayName(at)}'));
  return tr('$day at ${_hm(at)}', '$day a las ${_hm(at)}');
}

DateTime? _gap(DateTime now) {
  for (var i = 0; i < 4; i++) {
    final d = addDays(dateOnly(now), i), from = i == 0 ? max(10, now.hour + 1) : 16;
    if (from >= 21) continue;
    for (final (a, b) in AppState.instance.freeSlots(d, from: from, to: 21)) {
      if (b.difference(a).inMinutes >= 60) return a;
    }
  }
  return null;
}

TiqoIdea _focusWeek(TiqoTalk t, DateTime now, int w) => _act(t, 'focus-week', Ic.timer, tr('How focused was I this week?', '¿Cuánto me he concentrado esta semana?'), w, (_) {
      final today = dateOnly(now);
      int sum(int from, int to) => AppState.instance.sessions.values.where((x) => switch (calDays(dateOnly(x.start), today)) { final d => d >= from && d <= to }).fold(0, (a, x) => a + x.minutes);
      final a = sum(0, 6), b = sum(7, 13);
      if (a == 0) return TiqoAnswer(tr('Nothing in the last seven days. Five minutes is a start.', 'Nada en los últimos siete días. Cinco minutos ya son un comienzo.'), focus: true, mood: TiqoMood.look);
      final than = b == 0 ? '' : (a >= b ? tr(' That is ${_span(a - b)} more than the week before.', ' Son ${_span(a - b)} más que la anterior.') : tr(' The week before it was ${_span(b)}.', ' La anterior fueron ${_span(b)}.'));
      return TiqoAnswer(tr('${_span(a)} in seven days.', '${_span(a)} en siete días.') + than, mood: a >= b ? TiqoMood.proud : TiqoMood.think);
    });

TiqoAnswer _bestDay(DateTime now) {
  final by = List.filled(8, 0);
  var all = 0;
  for (final x in AppState.instance.tasks.values) {
    final c = x.completedAt;
    if (c == null || now.difference(c).inDays > 60) continue;
    by[c.weekday]++;
    all++;
  }
  if (all < 8) return TiqoAnswer(tr('Too soon to tell: tick off a few more and I will know.', 'Aún es pronto: marca unas cuantas más y te lo digo.'), mood: TiqoMood.look);
  final top = by.indexOf(by.reduce(max)), name = _dayName(DateTime(2024, 1, top));
  return TiqoAnswer(tr('${name[0].toUpperCase()}${name.substring(1)}s: ${by[top]} of the last $all.', 'El $name: ${by[top]} de las últimas $all.'), mood: TiqoMood.proud);
}

TiqoAnswer _bookEnd(Book b, DateTime now) {
  final st = BookStats.of(b, now), n = st.daysToFinish;
  if (n != null) return TiqoAnswer(tr('At your pace, ${inDays(n)}. ${b.left} pages to go.', 'A tu ritmo, ${inDays(n)}. Te quedan ${b.left} páginas.'), mood: TiqoMood.happy);
  if (b.pages <= 0) return TiqoAnswer(tr('I don\'t know how many pages it has. Add them on its card.', 'No sé cuántas páginas tiene. Ponlas en su ficha.'), things: [?refThing('book', b.id)], mood: TiqoMood.look);
  return TiqoAnswer(tr('${b.left} pages to go. Read three days or so and I will work it out.', 'Te quedan ${b.left} páginas. Lee unos tres días y te hago la cuenta.'), mood: TiqoMood.look);
}

int _turn = 0;
final _draw = <String Function()>[
  () => tr('The view from your window, with only ten lines.', 'Lo que ves por la ventana, con solo diez líneas.'),
  () => tr('Your desk as if it were a small city.', 'Tu mesa como si fuera una ciudad pequeña.'),
  () => tr('The topic you find hardest, without a single word.', 'El tema que más te cuesta, sin una sola palabra.'),
  () => tr('A cup, looking only at its shadow.', 'Una taza, mirando solo su sombra.'),
  () => tr('The path you took today, seen from above.', 'El camino que has hecho hoy, visto desde arriba.'),
  () => tr('Your hand, without lifting the pen.', 'Tu mano, sin levantar el lápiz.'),
];
