import 'dart:math';

import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:flutter/services.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/sidebar.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/find.dart';
import '../../logic/nlp.dart';
import '../../logic/plain.dart';
import '../ai/ask_tiqo.dart';
import '../files/files_view.dart' show FilesNav;
import '../common.dart';
import '../settings/settings_view.dart' show SettingsView;
import '../shortcuts_help.dart';
import '../kit.dart';
import '../postits/postits.dart';
import '../lists/list_dialogs.dart';
import '../notes/notes_view.dart';
import '../notes/ref_things.dart';
import '../tasks/task_detail.dart';
import '../calendar/calendars_dialog.dart';
import '../focus/focus_view.dart' show FocusController;
import '../lists/filter_dialog.dart';
import '../lock.dart';
import '../review/day_review.dart';
import '../review/week_review.dart';
import '../tasks/task_extras.dart' show resolveTaskLink;
import '../../app/lang.dart';
import '../library/library_view.dart' show bookLine;
import '../../app/split_view.dart' show toggleSplit;
import '../../app/look.dart';

class _Cmd {
  _Cmd(this.group, this.icon, this.label, this.run, {this.hint, this.color, this.also = '', this.key, this.score = 0, this.only});
  final String group;
  final IconData icon;
  final String label;
  final String? hint;
  final Color? color;
  final String also;

  final String? key;
  final int score;

  final String? only;
  final void Function(BuildContext) run;
}

String _lookName(LookMode m) => switch (m) {
      LookMode.light => tr('Light mode', 'Modo claro'),
      LookMode.dark => tr('Dark mode', 'Modo oscuro'),
      LookMode.system => tr('Follow the system', 'Seguir al sistema'),
    };

bool _paletteOpen = false;

Future<void> showCommandPalette(BuildContext context) async {
  if (_paletteOpen) return;
  _paletteOpen = true;
  try {
    await _openPalette(context);
  } finally {
    _paletteOpen = false;
  }
}

Future<void> _openPalette(BuildContext context) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Close', 'Cerrar'),
    barrierColor: Colors.black.withValues(alpha: C.light ? .16 : .4),
    transitionDuration: Mo.slow,
    transitionBuilder: (ctx, a, _, child) {
      final v = CurvedAnimation(parent: a, curve: Mo.settle, reverseCurve: Mo.exit);
      return FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(v), alignment: Nav.instance.wide ? Alignment.topCenter : Alignment.bottomCenter, child: child),
      );
    },
    pageBuilder: (ctx, _, __) => const _Palette(),
  );
}

class _Palette extends StatefulWidget {
  const _Palette();

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _q = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  int _index = 0;
  List<double> _tops = const [];
  static const _rowH = 40.0, _headH = 32.0;
  static final _none = Query('');

  @override
  void dispose() {
    _q.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  String? _only;
  List<(String, String, int)> _kinds = const [];

  static const _recentKey = 'searchRecent';
  static List<String> get _recent => AppState.instance.setting<String>(_recentKey, '').split('\n').where((x) => x.isNotEmpty).toList();

  static RefThing? _thing(String key) {
    final i = key.indexOf(':');
    if (i < 0) return null;
    final kind = refKindOf(key.substring(0, i));
    return kind == null || !destOn(kind.dest) ? null : refThing(kind.kind, key.substring(i + 1));
  }

  static String? _about(RefThing t) {
    final bits = [if (t.folder.isNotEmpty) t.folder, if (const {'task', 'event', 'count', 'exam', 'subject', 'book', 'project'}.contains(t.kind) && t.fact.isNotEmpty) t.fact];
    return bits.isEmpty ? null : bits.join(', ');
  }

  _Cmd _open(String group, RefThing t, {int score = 0, String? hint}) {
    final task = t.value is Task ? t.value! as Task : null;
    final book = t.value is Book ? t.value! as Book : null;
    return _Cmd(
      group,
      task == null ? refKindOf(t.kind)!.icon : (task.isOpen ? Ic.mRadioButtonUnchecked : IcF.circleCheck),
      book == null ? t.name : bookLine(book),
      (c) => t.kind == 'file' ? _openFile(t.id) : t.open(c),
      hint: hint ?? (book == null ? _about(t) : t.fact),
      color: task != null ? AppState.instance.colorOf(task) : (const {'subject', 'event', 'count', 'habit', 'project', 'exam', 'file'}.contains(t.kind) ? t.color : null),
      key: '${t.kind}:${t.id}',
      score: score,
    );
  }

  static void _openFile(String path) {
    final nav = Nav.instance;
    if (nav.dest == Dest.files) nav.go(Dest.home);
    FilesNav.open = path;
    nav.go(Dest.files);
  }

  Map<String, (String, Iterable<(String, String, String Function())>)> _places() {
    final s = AppState.instance, v = Vault.instance;
    String body(String id, String raw) {
      final old = _bodies[id];
      if (old != null && identical(old.$1, raw)) return old.$2;
      final p = plain(raw);
      _bodies[id] = (raw, p);
      return p;
    }

    return {
      'subject': (tr('Subjects', 'Asignaturas'), [for (final x in v.subjects.values) (x.id, x.name, () => plain('${x.teacher} ${x.topics.map((t) => t.name).join(' ')}'))]),
      'task': (tr('Tasks', 'Tareas'), [
        for (final t in s.tasks.values)
          if (!t.inTrash && !t.template) (t.id, t.title, () => plain([t.notes, ...t.tags, for (final c in t.checklist) c.title, for (final c in t.comments) c.text, for (final a in t.attachments) a.name].join(' '))),
      ]),
      'note': (tr('Notes', 'Notas'), [for (final n in v.notes.values) (n.id, n.title, () => body(n.id, n.body))]),
      'exam': (tr('Exams', 'Exámenes'), [for (final x in v.subjects.values) for (final e in x.exams) (e.id, '${e.title} ${x.name}', () => '')]),
      'event': (tr('Events', 'Eventos'), [for (final e in s.events.values) (e.id, e.title, () => plain('${e.location} ${e.notes}'))]),
      'book': (tr('Library', 'Biblioteca'), [for (final b in v.books.values) (b.id, '${b.title} ${b.author}', () => '')]),
      'file': (tr('Files', 'Archivos'), [for (final f in v.recentFiles) if (f['path'] is String) (f['path'] as String, '${f['name']}', () => '')]),
      'sketch': (tr('Sketches', 'Lienzos'), [for (final k in v.sketches.values) (k.id, k.title, () => '')]),
      'board': (tr('Canvases', 'Tableros'), [for (final b in v.boards.values) (b.id, b.title, () => '')]),
      'db': (tr('Databases', 'Bases de datos'), [for (final d in v.dbs.values) (d.id, d.name, () => '')]),
      'count': (tr('Countdowns', 'Cuentas atrás'), [for (final c in s.countdowns.values) (c.id, c.title, () => '')]),
      'project': (tr('Projects', 'Proyectos'), [for (final p in v.projects.values) if (!p.archived) (p.id, p.name, () => plain(p.about))]),
      'chat': (tr('Chats with Tiqo', 'Chats con Tiqo'), [for (final t in v.threadList) (t.id, t.title, () => '')]),
      'habit': (tr('Habits', 'Hábitos'), [for (final h in s.activeHabits) (h.id, h.name, () => '')]),
    };
  }

  final _bodies = <String, (String, String)>{};

  List<(String, String, List<(String, int, bool)>)> _found(String q, Query query) {
    final s = AppState.instance, out = <(String, String, List<(String, int, bool)>)>[];
    final marks = RegExp(r'(^|\s)[#~!]\S').hasMatch(q);
    var close = false;
    _places().forEach((kind, place) {
      if (!destOn(refKindOf(kind)!.dest)) return;
      final hits = <(String, int, bool)>[];
      if (kind == 'task' && marks) {
        hits.addAll([for (final t in s.search(q)) (t.id, 60, false)]);
      } else {
        for (final (id, name, more) in place.$2) {
          final named = query.score(name);
          final n = named != null && named >= Query.exact ? named : query.score(name, more());
          if (n != null) hits.add((id, n, named == null));
        }
      }
      if (hits.isEmpty) return;
      if (hits.any((h) => h.$2 >= Query.exact)) close = true;
      out.add((kind, place.$1, hits));
    });
    if (close) {
      for (final g in out) {
        g.$3.removeWhere((h) => h.$2 < Query.exact);
      }
      out.removeWhere((g) => g.$3.isEmpty);
    }
    for (final g in out) {
      int open(String id) => g.$1 != 'task' || (s.tasks[id]?.isOpen ?? false) ? 0 : 1;
      final order = {for (final (i, h) in g.$3.indexed) h.$1: i};
      g.$3.sort((a, b) {
        final o = open(a.$1) - open(b.$1);
        if (o != 0) return o;
        if (a.$2 != b.$2) return b.$2 - a.$2;
        final at = _when(g.$1, a.$1), bt = _when(g.$1, b.$1);
        return at != null && bt != null && at != bt ? bt.compareTo(at) : order[a.$1]! - order[b.$1]!;
      });
    }
    return out;
  }

  static DateTime? _when(String kind, String id) => switch (kind) {
        'task' => AppState.instance.tasks[id]?.updatedAt,
        'note' => Vault.instance.notes[id]?.updated,
        'event' => AppState.instance.events[id]?.start,
        _ => null,
      };

  List<_Cmd> _commands(BuildContext context) {
    final s = AppState.instance;
    final v = Vault.instance;
    final nav = Nav.instance;
    final q = _q.text.trim();
    final query = Query(q);
    if (q.isEmpty) _only = null;
    final goTo = tr('Go to', 'Ir a'), acts = tr('Actions', 'Acciones');

    final create = <_Cmd>[];
    var planned = false;
    final linked = q.isEmpty ? null : resolveTaskLink(q);
    if (q.isNotEmpty) {
      final p = parseQuick(q, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
      planned = p.title.trim() != q;
      final group = tr('Create', 'Crear');
      create.addAll([
        _Cmd(group, Ic.plus, tr('Task: ${p.title}', 'Tarea: ${p.title}'), (c) {
          s.addParsed(p, context: nav.sel);
          toast(c, tr('Task created', 'Tarea creada'), undo: true);
        }),
        if (destOn(Dest.notes))
          _Cmd(group, Ic.notebook, tr('Note: $q', 'Nota: $q'), (_) {
            final n = v.byTitle(q) ?? v.newNote(title: q);
            NoteNav.instance.openNote(n.id);
            nav.go(Dest.notes);
          }),
        _Cmd(group, Ic.chatAi, tr('Ask Tiqo: $q', 'Pregúntale a Tiqo: $q'), (c) => askTiqo(c, prompt: q)),
      ]);
    }

    final base = <_Cmd>[
      for (final e in destIcons.entries)
        if (destOn(e.key) && !(e.key == Dest.home && !nav.wide)) _Cmd(goTo, e.value.$1, e.value.$2, (_) => nav.go(e.key)),
      for (final sm in SmartList.values)
        if (sm != SmartList.today) _Cmd(goTo, smartIcons[sm]!, smartNames[sm]!, (_) => nav.select(Sel.smart(sm))),
      for (final l in s.activeLists) _Cmd(goTo, Ic.list, tr('List: ${l.name}', 'Lista: ${l.name}'), (_) => nav.select(Sel.list(l.id)), color: l.colorValue, also: l.name),
      for (final f in s.filterList) _Cmd(goTo, Ic.funnel, tr('Filter: ${f.name}', 'Filtro: ${f.name}'), (_) => nav.select(Sel.filter(f.id)), also: f.name),
      for (final t in s.allTags) _Cmd(goTo, Ic.hash, tr('Tag: $t', 'Etiqueta: $t'), (_) => nav.select(Sel.tag(t)), color: tagColor(t), also: t),
      _Cmd(acts, Ic.listPlus, tr('New list', 'Nueva lista'), (c) => newListDialog(c)),
      _Cmd(acts, Ic.stickyNote, tr('New sticky note', 'Post-it nuevo'), (c) => newPostIt(Nav.instance.navigatorKey.currentContext ?? c), hint: nav.wide ? 'P' : null, also: 'post-it postit sticky'),
      _Cmd(acts, Ic.funnel, tr('New filter', 'Nuevo filtro'), (c) => filterDialog(c)),
      _Cmd(acts, Ic.bookmark, tr('Add from template', 'Añadir desde plantilla'), (c) => insertTemplate(c, nav.sel)),
      _Cmd(acts, Ic.timer, tr('Start Focus', 'Empezar Focus'), (_) {
        nav.go(Dest.focus);
        FocusController.instance.start();
      }, also: 'pomodoro concentrarme estudiar timer'),
      _Cmd(acts, Ic.magic, tr('Plan today in free slots', 'Planificar hoy en los huecos libres'), (c) {
        final n = s.autoSchedule(DateTime.now());
        toast(c, n == 0 ? tr('Nothing to fit today', 'Nada que colocar hoy') : tr('$n tasks placed', '$n tareas colocadas'), undo: n > 0);
      }),
      for (final m in LookMode.values)
        if (m != Look.mode) _Cmd(acts, switch (m) { LookMode.light => Ic.sun, LookMode.dark => Ic.moon, _ => Ic.monitor }, _lookName(m), (_) => Look.set(m), hint: nav.wide && m == (C.light ? LookMode.dark : LookMode.light) ? tr('Ctrl Shift L', 'Ctrl Mayús L') : null, also: 'modo tema theme look color'),
      if (nav.wide)
        _Cmd(acts, Ic.split, nav.split == null ? tr('Split view: open a section on the side', 'Vista dividida: abrir una sección al lado') : tr('Close the side view', 'Cerrar la vista de al lado'),
            (c) => toggleSplit(c), hint: tr('Ctrl Shift \\', 'Ctrl Mayús \\')),
      if (nav.wide && nav.split != null) _Cmd(acts, Ic.arrowDownUp, tr('Swap sides', 'Cambiar de lado'), (_) => nav.swapSplit()),
      if (destOn(Dest.notes)) _Cmd(acts, Ic.sunrise, tr('Today\'s note', 'Nota de hoy'), (_) => openDailyNote(), also: 'diario daily journal'),
      _Cmd(acts, Ic.sun, tr('Daily review', 'Repaso del día'), (c) => showDayReview(c)),
      _Cmd(acts, Ic.calendarDays, tr('Weekly review', 'Repaso de la semana'), (c) => showWeekReview(c)),
      if (nav.wide) _Cmd(acts, SolarIconsOutline.keyboard, tr('Keyboard shortcuts', 'Atajos de teclado'), (c) => showShortcuts(c), hint: 'Ctrl /'),
      _Cmd(acts, Ic.calendarStar, tr('External calendars', 'Calendarios externos'), (c) => showCalendars(c)),
      if (AppLock.instance.enabled) _Cmd(acts, Ic.lockKey, tr('Lock', 'Bloquear'), (_) => AppLock.instance.lock(), hint: nav.wide ? 'Ctrl L' : null),
      if (s.undoLabel != null) _Cmd(acts, Ic.undo2, tr('Undo: ${s.undoLabel}', 'Deshacer: ${s.undoLabel}'), (_) => s.undo(), hint: nav.wide ? 'Ctrl Z' : null),
      if (destOn(Dest.notes)) _Cmd(acts, Ic.graph, tr('See the notes graph', 'Ver el grafo de notas'), (_) {
        NoteNav.instance.setMode('graph');
        nav.go(Dest.notes);
      }),
      if (nav.wide) _Cmd(acts, Ic.panelLeft, tr('Show or hide the side panel', 'Mostrar u ocultar el panel lateral'), (_) => nav.toggleSidebar()),
    ];

    if (q.isEmpty) {
      _kinds = const [];
      final back = tr('Recent', 'Reciente');
      final sections = base.where((c) => c.group == goTo).take(destIcons.length).toList();
      return [
        for (final k in _recent.map(_thing).nonNulls.take(5)) _open(back, k),
        ...sections,
        ...base.where((c) => c.group == acts),
      ];
    }

    final found = _found(q, query);
    _kinds = [for (final (kind, name, hits) in found) (kind, name, hits.length)];
    if (_only != null) {
      final g = found.where((g) => g.$1 == _only).firstOrNull;
      return [if (g != null) ..._rows(g, query, 60)];
    }

    int? of(_Cmd c) => [query.score(c.label), if (c.also.isNotEmpty) query.score(c.also)].nonNulls.fold<int?>(null, (a, b) => a == null || b > a ? b : a);
    final scored = [for (final c in base) if (of(c) case final n?) (c, n)];
    final near = found.any((g) => g.$3.any((h) => h.$2 >= Query.exact)) || scored.any((x) => x.$2 >= Query.exact);
    if (near) scored.removeWhere((x) => x.$2 < Query.exact);
    final groups = <(int, List<_Cmd>)>[];
    for (final g in [goTo, acts]) {
      final mine = scored.where((x) => x.$1.group == g).toList();
      if (mine.isEmpty) continue;
      final best = mine.map((x) => x.$2).reduce((a, b) => a > b ? a : b);
      final order = {for (final (i, x) in mine.indexed) x.$1: i};
      mine.sort((a, b) => a.$2 != b.$2 ? b.$2 - a.$2 : order[a.$1]! - order[b.$1]!);
      groups.add((best, [for (final x in mine.take(6)) x.$1]));
    }
    for (final g in found) {
      groups.add((g.$3.map((h) => h.$2).reduce((a, b) => a > b ? a : b), _rows(g, query, 5)));
    }
    final order = {for (final (i, g) in groups.indexed) g: i};
    groups.sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : order[a]! - order[b]!);
    final sure = !planned && groups.isNotEmpty && groups.first.$1 >= Query.sure;
    return [
      if (linked != null) _Cmd(tr('Open', 'Abrir'), Ic.link, linked.title, (c) => openTask(Nav.instance.navigatorKey.currentContext ?? c, linked), key: 'task:${linked.id}'),
      if (!sure) ...create,
      for (final g in groups) ...g.$2,
      if (SettingsView.knows(q))
        _Cmd(tr('Settings', 'Ajustes'), Ic.settings, tr('"$q" in Settings', '«$q» en Ajustes'), (_) {
          SettingsView.ask.value = q;
          nav.go(Dest.settings);
        }),
      if (sure) ...create,
    ];
  }

  List<_Cmd> _rows((String, String, List<(String, int, bool)>) g, Query q, int most) {
    final (kind, name, hits) = g;
    final rest = hits.length - most;
    return [
      for (final (id, score, inside) in hits.take(most))
        if (refThing(kind, id) case final t?)
          _open(name, t, score: score, hint: inside && kind == 'note' ? q.glimpse(Vault.instance.notes[id]!.body) : null),
      if (rest > 0 && _only == null) _Cmd(name, Ic.chevronDown, tr('See all ${hits.length}', 'Ver las ${hits.length}'), (_) {}, only: kind),
    ];
  }

  void _pick(String? kind) {
    setState(() {
      _only = kind;
      _index = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _turn(int d) {
    if (_kinds.length < 2 && _only == null) return;
    final all = [null, for (final k in _kinds) k.$1];
    _pick(all[(all.indexOf(_only) + d) % all.length]);
  }

  void _run(BuildContext context, _Cmd c) {
    if (c.only != null) return _pick(c.only);
    if (c.key case final k?) AppState.instance.setSettingQuiet(_recentKey, [k, ..._recent.where((x) => x != k)].take(12).join('\n'));
    Navigator.of(context).pop();
    c.run(Nav.instance.navigatorKey.currentContext ?? context);
  }

  void _move(int d, int n) {
    if (n == 0) return;
    setState(() => _index = (_index + d) % n);
    if (!_scroll.hasClients || _index >= _tops.length) return;
    final p = _scroll.position, y = _tops[_index];
    final to = y - _headH < p.pixels ? y - _headH : (y + _rowH + Sp.sm > p.pixels + p.viewportDimension ? y + _rowH + Sp.sm - p.viewportDimension : p.pixels);
    if (to != p.pixels) _scroll.animateTo(to.clamp(0, p.maxScrollExtent), duration: Mo.fast, curve: Mo.ease);
  }

  Widget _label(String text, Query q, bool on) {
    final base = TextStyle(color: on ? C.text : C.text2, fontWeight: FontWeight.w500, fontSize: Fs.md);
    final marks = q.marks(text);
    if (marks.isEmpty) return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: base);
    var at = 0;
    return Text.rich(
      TextSpan(style: base.copyWith(color: on ? C.text2 : C.faint), children: [
        for (final (from, to) in marks) ...[
          TextSpan(text: text.substring(at, from)),
          TextSpan(text: text.substring(from, at = to), style: TextStyle(color: C.text, fontWeight: FontWeight.w700)),
        ],
        TextSpan(text: text.substring(at)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cmds = _commands(context);
    final q = _q.text.trim(), query = Query(q);
    if (_index >= cmds.length) _index = cmds.isEmpty ? 0 : cmds.length - 1;
    final rows = <Widget>[];
    String? group;
    final tops = <double>[];
    var y = 0.0;
    for (var i = 0; i < cmds.length; i++) {
      final c = cmds[i];
      if (c.group != group) {
        group = c.group;
        y += _headH;
        rows.add(Container(
          height: _headH,
          alignment: Alignment.bottomLeft,
          padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, 6),
          child: Text(group, maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
        ));
      }
      tops.add(y);
      y += _rowH;
      final on = i == _index;
      rows.add(MouseRegion(
        onHover: (_) {
          if (_index != i) setState(() => _index = i);
        },
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => _run(context, c),
          child: AnimatedContainer(
            duration: Mo.fast,
            height: _rowH,
            padding: const EdgeInsets.symmetric(horizontal: Sp.md),
            decoration: sqBox(color: on ? C.active : Colors.transparent, r: R.sm),
            child: Row(children: [
              Icon(c.icon, size: 16, color: c.color == null ? (on ? C.text : C.faint) : C.tone(c.color!)),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Row(children: [
              Flexible(flex: 3, child: _label(c.label, c.only == null ? query : _none, on)),
              if (c.hint != null) ...[
                Text('  ·  ', style: TextStyle(color: C.dim, fontSize: Fs.xs)),
                Flexible(
                  flex: 2,
                  child: Text(c.hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
                ),
              ],
                ]),
              ),
              if (Nav.instance.wide) AnimatedOpacity(
                opacity: on ? 1 : 0,
                duration: Mo.fast,
                child: Padding(padding: EdgeInsets.only(left: Sp.sm), child: Text(c.only != null ? '↵' : c.group == tr('Create', 'Crear') ? tr('Create  ↵', 'Crear  ↵') : tr('Open  ↵', 'Abrir  ↵'), style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500))),
              ),
            ]),
          ),
        ),
      ));
    }
    _tops = tops;
    final phone = !Nav.instance.wide;
    return SnapAlign(
      alignment: phone ? Alignment.bottomCenter : Alignment.topCenter,
      child: Padding(
        padding: phone ? EdgeInsets.fromLTRB(10, MediaQuery.paddingOf(context).top + 10, 10, MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom * (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : 1) + 10) : EdgeInsets.fromLTRB(Sp.lg, max(Sp.lg, (MediaQuery.sizeOf(context).height - 540) * .22), Sp.lg, Sp.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 540),
          child: Material(
            color: Colors.transparent,
            child: Container(
              decoration: sqBox(
                color: C.s5,
                r: R.xl,
                border: C.line,
                shadow: Sh.modal,
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (!phone) _field(cmds),
                if (Nav.instance.wide) Divider(height: 1, thickness: 1, color: C.lineSoft),
                if (_only != null || _kinds.length > 1) _chips(),
                Flexible(
                  child: cmds.isEmpty
                      ? _nothing()
                      : EdgeFade(child: ListView(controller: _scroll, shrinkWrap: true, padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), children: rows)),
                ),
                if (Nav.instance.wide) Divider(height: 1, thickness: 1, color: C.lineSoft),
                if (Nav.instance.wide) Padding(
                  padding: EdgeInsets.fromLTRB(Sp.xl - 4, Sp.md, Sp.xl - 4, Sp.md),
                  child: Row(children: [
                    Kbd('esc'),
                    Text(tr('  to exit', '  para salir'), style: TextStyle(color: C.faint, fontSize: Fs.xs)),
                    SizedBox(width: Sp.lg),
                    Expanded(
                      child: Text(_kinds.length > 1 ? tr('Tab: by type', 'Tab: por tipo') : cmds.every((c) => c.group == tr('Create', 'Crear')) ? tr('Nothing saved with that name', 'No hay nada guardado con ese nombre') : tr('Try "tomorrow 6pm #home"', 'Prueba "mañana 18:00 #casa"'),
                          maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: C.dim, fontSize: Fs.xs)),
                    ),
                    SizedBox(width: Sp.lg),
                    Kbd('↑'),
                    SizedBox(width: 4),
                    Kbd('↓'),
                    Text(tr('  to move', '  para moverte'), style: TextStyle(color: C.faint, fontSize: Fs.xs)),
                  ]),
                ),
                if (!Nav.instance.wide) Divider(height: 1, thickness: 1, color: C.lineSoft),
                if (phone) _field(cmds),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(List<_Cmd> cmds) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1, cmds.length),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1, cmds.length),
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _move(cmds.isEmpty ? 0 : 6.clamp(0, cmds.length - 1 - _index), cmds.length),
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _move(-6.clamp(0, _index), cmds.length),
          const SingleActivator(LogicalKeyboardKey.tab): () => _turn(1),
          const SingleActivator(LogicalKeyboardKey.tab, shift: true): () => _turn(-1),
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl - 4, Sp.xs, Sp.xl - 4, Sp.xs),
          child: Row(children: [
            Icon(Ic.search, color: C.muted, size: 16),
            const SizedBox(width: Sp.md),
            Expanded(
              child: TextField(
                controller: _q,
                focusNode: _focus,
                autofocus: true,
                cursorColor: C.text,
                style: TextStyle(fontSize: Fs.lg, color: C.text, fontWeight: FontWeight.w500),
                onChanged: (_) {
                  setState(() => _index = 0);
                  if (_scroll.hasClients) _scroll.jumpTo(0);
                },
                onEditingComplete: () {},
                onSubmitted: (_) {
                  if (cmds.isNotEmpty) _run(context, cmds[_index]);
                },
                decoration: InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: Nav.instance.wide ? tr('Search, create a task or jump anywhere…', 'Busca, crea una tarea o salta a cualquier sitio…') : tr('Search or create…', 'Buscar o crear…'),
                  hintStyle: TextStyle(color: C.faint, fontWeight: FontWeight.w500),
                  contentPadding: const EdgeInsets.symmetric(vertical: Sp.lg),
                ),
              ),
            ),
          ]),
        ),
      );

  Widget _chips() => SizedBox(
        height: 44,
        child: EdgeFade(
          horizontal: true,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, 0),
            children: [
              for (final (kind, name, n) in [(null, tr('All', 'Todo'), 0), ..._kinds])
                Padding(
                  padding: const EdgeInsets.only(right: Sp.xs),
                  child: Hover(
                    onTap: () {
                      _pick(kind);
                      _focus.requestFocus();
                    },
                    r: R.pill,
                    on: _only == kind,
                    padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                    builder: (h) => Center(
                      child: Text.rich(
                        TextSpan(text: name, children: [if (n > 0) TextSpan(text: '  $n', style: TextStyle(color: C.faint))]),
                        maxLines: 1,
                        style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: _only == kind || h ? C.text : C.muted),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _nothing() => Padding(
        padding: const EdgeInsets.all(Sp.x2),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('Nothing here with that name.', 'Aquí no hay nada con ese nombre.'), textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: Fs.sm)),
          const SizedBox(height: Sp.md),
          Btn(tr('Search everywhere', 'Buscar en todo'), dense: true, onTap: () => _pick(null)),
        ]),
      );
}
