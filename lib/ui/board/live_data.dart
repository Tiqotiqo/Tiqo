import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';


/// Tarjeta viva de un tablero. Se guarda como tarjeta de texto con un bloque de código, igual que los libros:
/// el archivo .canvas sigue siendo JSON Canvas y cualquier otro programa lo abre.
class LiveRef {
  const LiveRef(this.kind, [this.ref = '', this.view]);
  final LiveKind kind;
  final String ref;
  final String? view;

  static final _fence = RegExp(r'^```(tiqo|db|database)[ \t]*\n([\s\S]*?)\n?```$');

  static LiveRef? parse(Object? text) {
    if (text is! String || !text.trimLeft().startsWith('```')) return null;
    final m = _fence.firstMatch(text.trim().replaceAll('\r\n', '\n'));
    if (m == null) return null;
    final lines = [for (final l in m.group(2)!.split('\n')) if (l.trim().isNotEmpty) l.trim()];
    if (lines.isEmpty) return null;
    if (m.group(1) != 'tiqo') return LiveRef(LiveKind.db, lines.first, lines.length > 1 ? lines[1] : null);
    final kind = LiveKind.values.asNameMap()[lines.first];
    return kind == null ? null : LiveRef(kind, lines.length > 1 ? lines[1] : '', lines.length > 2 ? lines[2] : null);
  }

  static LiveRef? of(Map n) => n['type'] == 'text' ? parse(n['text']) : null;

  String get fence => kind == LiveKind.db
      ? ['```db', ref, ?view, '```'].join('\n')
      : ['```tiqo', kind.name, if (ref.isNotEmpty || view != null) ref, ?view, '```'].join('\n');

  LiveRef withView(String? v) => LiveRef(kind, ref, v);

  (double, double) get size => switch (kind) {
        LiveKind.tasks => (340, 320),
        LiveKind.week => (620, 320),
        LiveKind.db => (560, 340),
        LiveKind.count => (300, 180),
        LiveKind.stat => (300, 180),
        LiveKind.topics => (300, 320),
      };

  (double, double) get least => switch (kind) {
        LiveKind.tasks => (240, 180),
        LiveKind.week => (380, 220),
        LiveKind.db => (320, 220),
        LiveKind.count || LiveKind.stat => (200, 150),
        LiveKind.topics => (220, 160),
      };

  Map<String, dynamic> node({num x = 0, num y = 0, num? w, num? h, String? id}) => {
        'id': ?id,
        'type': 'text',
        'text': fence,
        'x': x,
        'y': y,
        'width': w ?? size.$1,
        'height': h ?? size.$2,
      };

  Sel? get sel {
    if (kind != LiveKind.tasks) return null;
    final i = ref.indexOf(':');
    if (i < 0) return null;
    final what = ref.substring(0, i), id = ref.substring(i + 1);
    return switch (what) {
      'smart' => switch (SmartList.values.asNameMap()[id]) { final s? => Sel.smart(s), _ => null },
      'list' => Sel.list(id),
      'tag' => Sel.tag(id),
      'filter' => Sel.filter(id),
      _ => null,
    };
  }

  static LiveRef tasks(Sel s) => LiveRef(
      LiveKind.tasks,
      s.smart != null
          ? 'smart:${s.smart!.name}'
          : s.listId != null
              ? 'list:${s.listId}'
              : s.tag != null
                  ? 'tag:${s.tag}'
                  : 'filter:${s.filter}');

  String get title {
    final v = Vault.instance, s = AppState.instance;
    String named(String n) => n.isEmpty ? tr('Untitled', 'Sin título') : n;
    return switch (kind) {
      LiveKind.tasks => sel == null ? tr('Tasks', 'Tareas') : s.titleOf(sel!),
      LiveKind.week => tr('Next 7 days', 'Próximos 7 días'),
      LiveKind.db => named(v.dbs[ref]?.name ?? ''),
      LiveKind.count => countOf(this)?.title ?? tr('Countdown', 'Cuenta atrás'),
      LiveKind.stat => statOf(this).title,
      LiveKind.topics => v.subjects[ref]?.name ?? tr('Topics', 'Temas'),
    };
  }
}

enum LiveKind { tasks, week, db, count, stat, topics }

String subjectTag(Subject s) => s.name.toLowerCase().trim().replaceAll(RegExp(r'\s+'), '-');

List<Task> liveTasks(LiveRef r) {
  final s = AppState.instance, sel = r.sel;
  if (sel == null) return const [];
  final today = dateOnly(DateTime.now());
  final all = s.tasksFor(sel).where((t) => t.isOpen || t.isDone && t.completedAt != null && dateOnly(t.completedAt!) == today).toList();
  return [...all.where((t) => t.isOpen), ...all.where((t) => !t.isOpen)];
}

List<(DateTime, List<Task>)> liveWeek() {
  final s = AppState.instance;
  final today = dateOnly(DateTime.now());
  final days = [for (var i = 0; i < 7; i++) addDays(today, i)];
  final by = {for (final d in days) d: <Task>[]};
  for (final t in s.tasks.values) {
    if (t.deletedAt != null || t.template || t.isNote || t.due == null) continue;
    final open = t.isOpen, d = dateOnly(t.due!);
    if (!open && !(t.isDone && t.completedAt != null && !dateOnly(t.completedAt!).isBefore(today))) continue;
    by[d]?.add(t);
  }
  final cmp = s.compareFor(SortBy.smart);
  return [for (final d in days) (d, by[d]!..sort((a, b) => a.isOpen != b.isOpen ? (a.isOpen ? -1 : 1) : cmp(a, b)))];
}

class LiveCount {
  const LiveCount(this.title, this.sub, this.date, this.color, {this.subject, this.countdown});
  final String title;
  final String sub;
  final DateTime date;
  final int color;
  final String? subject;
  final String? countdown;
  int get days => calDays(dateOnly(DateTime.now()), dateOnly(date));
}

/// `countdown:<id>`, `exam:<asignatura>` (el próximo de esa asignatura) o `exam:` (el próximo de todos).
LiveCount? countOf(LiveRef r) {
  final v = Vault.instance;
  if (r.ref.startsWith('countdown:')) {
    final c = AppState.instance.countdowns[r.ref.substring(10)];
    return c == null ? null : LiveCount(c.title, '', c.nextDate(DateTime.now()), c.color, countdown: c.id);
  }
  final id = r.ref.startsWith('exam:') ? r.ref.substring(5) : '';
  final subs = id.isEmpty ? v.subjects.values : [?v.subjects[id]];
  final next = [for (final s in subs) if (s.nextExam case final e?) (s, e)]..sort((a, b) => a.$2.date.compareTo(b.$2.date));
  if (next.isEmpty) return null;
  final (s, e) = next.first;
  return LiveCount(e.title, s.name, e.date, s.color, subject: s.id);
}

class LiveStat {
  const LiveStat(this.title, this.value, this.unit, this.week, {this.sub = '', this.goal, this.subject});
  final String title;
  final String value;
  final String unit;

  /// Últimos siete días, hoy al final; vacío si no va por días.
  final List<int> week;
  final String sub;

  /// De 0 a 1, para lo que se mide contra una meta.
  final double? goal;
  final String? subject;
}

(String, String) _time(int min) => min < 60 ? ('$min', 'min') : (min % 60 == 0 ? '${min ~/ 60}' : (min / 60).toStringAsFixed(1), 'h');

LiveStat statOf(LiveRef r) {
  final s = AppState.instance, v = Vault.instance;
  final today = dateOnly(DateTime.now());
  final days = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
  final i = r.ref.indexOf(':');
  final what = i < 0 ? r.ref : r.ref.substring(0, i);
  final subject = i < 0 ? null : v.subjects[r.ref.substring(i + 1)];
  switch (what) {
    case 'focus':
      final w = [for (final d in days) s.focusMinutesOn(d)];
      final (n, u) = _time(w.fold(0, (a, b) => a + b));
      return LiveStat(tr('Focus', 'Foco'), n, u, w, sub: tr('last 7 days', 'últimos 7 días'));
    case 'study':
      final w = [for (final d in days) subject?.log[d.toIso8601String().substring(0, 10)] ?? 0];
      final (n, u) = _time(w.fold(0, (a, b) => a + b));
      return LiveStat(tr('Study time', 'Tiempo de estudio'), n, u, w, sub: tr('last 7 days', 'últimos 7 días'), subject: subject?.id);
    case 'grade':
      final a = subject?.average, g = subject?.goal;
      return LiveStat(tr('Average grade', 'Nota media'), a == null ? '–' : a.toStringAsFixed(a == a.roundToDouble() ? 0 : 1), '', const [],
          sub: g == null ? tr('no goal set', 'sin meta puesta') : tr('goal ${g.toStringAsFixed(1)}', 'meta ${g.toStringAsFixed(1)}'), goal: (a ?? 0) / 10, subject: subject?.id);
    default:
      final w = List.filled(7, 0);
      for (final t in s.tasks.values) {
        if (t.deletedAt != null || t.template || !t.isDone || t.completedAt == null) continue;
        final k = days.indexOf(dateOnly(t.completedAt!));
        if (k >= 0) w[k]++;
      }
      return LiveStat(tr('Tasks done', 'Tareas hechas'), '${w.fold(0, (a, b) => a + b)}', '', w, sub: tr('last 7 days', 'últimos 7 días'));
  }
}

/// Tableros ya montados.
abstract final class LiveBoards {
  static Map<String, dynamic> myWeek() {
    var k = 0;
    String id() => 'w${k++}';
    const smart = LiveRef(LiveKind.tasks, 'smart:today');
    return {
      'nodes': <dynamic>[
        const LiveRef(LiveKind.week).node(id: id(), w: 620, h: 340),
        smart.node(id: id(), x: 640, w: 340, h: 340),
        const LiveRef(LiveKind.count, 'exam:').node(id: id(), y: 360, w: 300, h: 180),
        const LiveRef(LiveKind.stat, 'done').node(id: id(), x: 320, y: 360, w: 300, h: 180),
        const LiveRef(LiveKind.stat, 'focus').node(id: id(), x: 640, y: 360, w: 340, h: 180),
        {'id': id(), 'type': 'text', 'text': tr('## This week\n\n- [ ] The one thing that matters\n- [ ] Something for me', '## Esta semana\n\n- [ ] Lo único que de verdad importa\n- [ ] Algo para mí'), 'x': 0, 'y': 560, 'width': 980, 'height': 150},
      ],
      'edges': <dynamic>[],
    };
  }

  static Map<String, dynamic> subject(Subject s) {
    var k = 0;
    String id() => 's${k++}';
    final notes = Vault.instance.notes.values.where((n) => n.title.isNotEmpty && (n.folder.endsWith('/${s.name}') || n.tags.contains(subjectTag(s)))).toList()..sort((a, b) => b.updated.compareTo(a.updated));
    return {
      'nodes': <dynamic>[
        LiveRef(LiveKind.topics, s.id).node(id: id(), w: 300, h: 380),
        LiveRef(LiveKind.count, 'exam:${s.id}').node(id: id(), x: 320, w: 320, h: 180),
        LiveRef.tasks(Sel.tag(subjectTag(s))).node(id: id(), x: 320, y: 200, w: 320, h: 360),
        LiveRef(LiveKind.stat, 'study:${s.id}').node(id: id(), x: 660, w: 300, h: 180),
        LiveRef(LiveKind.stat, 'grade:${s.id}').node(id: id(), x: 660, y: 200, w: 300, h: 180),
        {'id': id(), 'type': 'text', 'text': tr('### Doubts for class\n\n- [ ] ', '### Dudas para clase\n\n- [ ] '), 'x': 0, 'y': 400, 'width': 300, 'height': 160},
        if (notes.isEmpty)
          {'id': id(), 'type': 'text', 'text': tr('### Summary\n\nWhat I would tell a friend the night before.', '### Resumen\n\nLo que le contaría a un amigo la noche de antes.'), 'x': 660, 'y': 400, 'width': 300, 'height': 160}
        else
          {'id': id(), 'type': 'file', 'file': '${notes.first.title}.md', 'x': 660, 'y': 400, 'width': 300, 'height': 160},
      ],
      'edges': <dynamic>[],
    };
  }

  static Map<String, dynamic> mindMap() {
    Map<String, dynamic> t(String id, String text, num x, num y, {num w = 220, num h = 72, String? c}) => {'id': id, 'type': 'text', 'text': text, 'x': x, 'y': y, 'width': w, 'height': h, 'color': ?c};
    Map<String, dynamic> e(String to, bool right) => {'id': 'e$to', 'fromNode': 'm', 'fromSide': right ? 'right' : 'left', 'toNode': to, 'toSide': right ? 'left' : 'right', 'toEnd': 'none'};
    return {
      'nodes': <dynamic>[
        t('m', tr('# The big idea', '# La idea'), 320, 130, w: 260, h: 96),
        t('a', tr('What I know', 'Lo que ya sé'), 0, 0),
        t('b', tr('What I am missing', 'Lo que me falta'), 0, 142),
        t('c', tr('Who can help', 'Quién me ayuda'), 0, 284),
        t('d', tr('First step', 'Primer paso'), 680, 0),
        t('e', tr('Examples', 'Ejemplos'), 680, 142),
        t('f', tr('Loose questions', 'Preguntas sueltas'), 680, 284),
      ],
      'edges': <dynamic>[e('a', false), e('b', false), e('c', false), e('d', true), e('e', true), e('f', true)],
    };
  }

  static Map<String, dynamic> plan() {
    final stages = [
      (tr('Now', 'Ahora'), tr('- [ ] The next small step', '- [ ] El siguiente paso pequeño')),
      (tr('Next', 'Después'), tr('- [ ] What comes after', '- [ ] Lo que viene luego')),
      (tr('Later', 'Más adelante'), tr('- [ ] Not yet, but do not lose it', '- [ ] Todavía no, pero que no se pierda')),
    ];
    return {
      'nodes': <dynamic>[
        for (final (i, (l, _)) in stages.indexed) {'id': 'g$i', 'type': 'group', 'label': l, 'x': i * 340, 'y': 0, 'width': 300, 'height': 330},
        for (final (i, (_, t)) in stages.indexed) {'id': 'c$i', 'type': 'text', 'text': t, 'x': i * 340 + 24, 'y': 24, 'width': 252, 'height': 110},
        {'id': 'done', 'type': 'text', 'text': tr('### Done means\n\nWrite here how you will know it is finished.', '### Terminado es\n\nEscribe aquí cómo sabrás que está acabado.'), 'x': 0, 'y': 370, 'width': 980, 'height': 110},
      ],
      'edges': <dynamic>[
        for (var i = 0; i < 2; i++) {'id': 'e$i', 'fromNode': 'g$i', 'fromSide': 'right', 'toNode': 'g${i + 1}', 'toSide': 'left'},
      ],
    };
  }
}
