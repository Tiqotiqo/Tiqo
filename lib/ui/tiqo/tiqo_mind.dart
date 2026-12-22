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
import '../focus/focus_view.dart';
import '../mascot.dart' show TiqoMood;

/// Lo que Tiqo contesta con lo que hay en el dispositivo, sin IA.
class TiqoAnswer {
  const TiqoAnswer(this.text, {this.tasks = const [], this.done = const [], this.go, this.addInstead = false, this.mood = TiqoMood.idle});
  final String text;
  final List<Task> tasks;
  final List<String> done;
  final Dest? go;

  /// La frase también podría ser una tarea: se ofrece apuntarla.
  final bool addInstead;
  final TiqoMood mood;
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

bool _asks(String raw, String q) => raw.contains('?') || RegExp(r"^(que|cuando|cuant\w*|cual|hay|tengo|what|what's|when|when's|how|which|do i|am i|is there|show|muestra\w*|ensena\w*|dime|tell)\b").hasMatch(q);

/// Nulo cuando la frase no es una pregunta ni una orden que conozca: entonces es una tarea.
TiqoAnswer? tiqoAnswer(String raw, {DateTime? at}) {
  final now = at ?? DateTime.now();
  final today = dateOnly(now), tomorrow = addDays(today, 1);
  final s = AppState.instance;
  final q = _fold(raw);
  final ask = _asks(raw, q);
  bool has(String re) => RegExp(re).hasMatch(q);

  if (has(r'^(ayuda|help|que (puedes|sabes) hacer|what can you do)$')) {
    return TiqoAnswer(
      tr('Ask me about today, tomorrow, what is overdue, your free time or your next exam. I can also move what is late, start a focus round, open a section or find something. Anything else, I jot it down.',
          'Pregúntame por hoy, mañana, lo vencido, tus huecos o tu próximo examen. También paso lo vencido a hoy, empiezo un rato de foco, abro una sección o busco algo. Lo demás te lo apunto.'),
      mood: TiqoMood.wave,
    );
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

  final day = has(r'\b(manana|tomorrow)\b') ? tomorrow : (has(r'\b(hoy|today|ahora|now)\b') ? today : null);
  if (day != null && has(r"\b(tengo|hay|toca|queda\w*|pendiente\w*|have|do|is there|what's|left|on|due)\b")) {
    final list = openOn(day);
    final late = day == today ? lateTasks(now).length : 0;
    final extra = late > 0 ? tr(' Plus ${_n(late, 'overdue', 'overdue', '', '')}.', ' Y ${_n(late, '', '', 'vencida', 'vencidas')}.') : '';
    final name = day == today ? tr('today', 'hoy') : tr('tomorrow', 'mañana');
    if (list.isEmpty) return TiqoAnswer(tr('Nothing for $name.', 'Nada para $name.') + extra, mood: late > 0 ? TiqoMood.look : TiqoMood.happy);
    return TiqoAnswer(tr('You have ${_n(list.length, 'task', 'tasks', '', '')} for $name.', 'Tienes ${_n(list.length, '', '', 'tarea', 'tareas')} para $name.') + extra, tasks: list);
  }
  return null;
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
