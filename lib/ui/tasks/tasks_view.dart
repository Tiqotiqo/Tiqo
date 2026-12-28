import '../../mobile/m_kit.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../kit.dart';
import '../dust.dart';
import '../home/start_card.dart' show HoldHeight, replanLate;
import '../lists/list_dialogs.dart';
import 'priority_mark.dart';
import 'quick_add.dart';
import 'task_actions.dart';
import 'task_fx.dart';
import 'task_tile.dart';
import '../today/day_sentence.dart';
import '../today/today_view.dart';
import '../../app/icons.dart';
import 'board.dart';
import '../lists/filter_dialog.dart';
import '../timeline/timeline_phone.dart';
import '../timeline/timeline_simple.dart';
import '../timeline/timeline_view.dart';
import '../../app/lang.dart';

final groupNames = {
  GroupBy.auto: tr('automatic', 'automático'),
  GroupBy.list: tr('list', 'lista'),
  GroupBy.date: tr('date', 'fecha'),
  GroupBy.priority: tr('priority', 'prioridad'),
  GroupBy.tag: tr('tag', 'etiqueta'),
  GroupBy.none: tr('no groups', 'sin grupos'),
};

class TasksView extends StatefulWidget {
  const TasksView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<TasksView> createState() => _TasksViewState();
}

class _TasksViewState extends State<TasksView> {
  final Set<String> _collapsed = {};
  final Set<String> _seen = {};
  String? _seenFor;
  String _q = '';
  Priority? _prio;
  TaskFact? _fact;

  bool _keep(Task t) =>
      (_fact == null || _fact!.has(t, DateTime.now())) && (_prio == null || t.priority == _prio) && (_q.isEmpty || '${t.title} ${t.notes} ${t.tags.join(' ')}'.toLowerCase().contains(_q.toLowerCase()));

  Sel? _factFor;
  int _rev = 0;
  Object? _memoKey;
  List<Task> _memo = const [];
  List<Task> _order = const [];
  final _area = GlobalKey();
  Sel? _wasSel;
  String? _wasView;

  void _bump() => _rev++;

  void _wiped() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_bump);
    Wipe.instance.addListener(_wiped);
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_bump);
    Wipe.instance.removeListener(_wiped);
    super.dispose();
  }

  List<Task> _tasks(AppState s, Sel sel) {
    final key = (_rev, sel, _q, _prio, _fact, Task.kept.length);
    if (key != _memoKey) {
      _memoKey = key;
      _memo = s.tasksFor(sel).where(_keep).toList();
    }
    return _memo;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final nav = context.watch<Nav>();
    final tq = Tq.of(context);
    final sel = nav.sel;
    final list = sel.listId == null ? null : s.lists[sel.listId];
    final readOnly = sel.smart == SmartList.trash || sel.smart == SmartList.completed || sel.smart == SmartList.wontDo;
    final view = readOnly ? 'list' : s.viewOf(sel);
    if (_wasSel == sel && _wasView != null && _wasView != view) {
      _keepSeen = true;
      final trip = TaskMorph.capture(_area.currentContext?.findRenderObject(), view: _wasView!);
      _morphing = trip != null;
      trip?.play(context, view: view);
    }
    if (_wasSel != sel) _morphing = false;
    _wasSel = sel;
    _wasView = view;
    final kanban = view == 'kanban';
    final timeline = view == 'timeline';
    final filter = sel.filter == null ? null : s.filters[sel.filter];
    if (_factFor != sel) {
      _factFor = sel;
      _fact = null;
    }
    final all = _tasks(s, sel);

    final openCount = all.where((t) => t.isOpen).length;
    final wideTime = timeline && MediaQuery.sizeOf(context).width >= 600;
    return TaskKeys(
      columns: () => kanban ? Board.columns(s, sel, _keep) : [timeline ? timelineOrder(all) : _order],
      child: Stack(fit: StackFit.expand, children: [
        _page(context, s, nav, tq, sel, list, filter, all, openCount, readOnly: readOnly, view: view, kanban: kanban, timeline: timeline, wideTime: wideTime),
        if (nav.wide)
          Positioned(
            left: Sp.lg,
            right: Sp.lg,
            bottom: Sp.xl,
            child: AnimatedSwitcher(
              duration: Mo.slow,
              reverseDuration: Mo.fast,
              switchInCurve: Mo.settle,
              switchOutCurve: Mo.ease,
              transitionBuilder: (c, a) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: const Interval(0, .6)), child: SlideTransition(position: Tween(begin: const Offset(0, .6), end: Offset.zero).animate(a), child: c)),
              child: nav.selecting ? const Center(key: ValueKey('sel'), heightFactor: 1, child: SelectionBar()) : const SizedBox.shrink(),
            ),
          ),
      ]),
    );
  }

  bool _keepSeen = false, _morphing = false;

  Widget _page(BuildContext context, AppState s, Nav nav, Tq tq, Sel sel, TaskList? list, SavedFilter? filter, List<Task> all, int openCount,
      {required bool readOnly, required String view, required bool kanban, required bool timeline, required bool wideTime}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TasksHeader(
        sel: sel,
        openCount: openCount,
        total: all.length,
        query: _q,
        onQuery: (v) => setState(() => _q = v),
        prio: _prio,
        onPrio: (p) => setState(() => _prio = p),
        onMenu: widget.onMenu,
        extra: [
          if (sel.smart == SmartList.trash && all.isNotEmpty)
            SoftButton(
              label: tr('Empty', 'Vaciar'),
              onTap: () async {
                if (!await confirmSq(context, tr('Empty the trash?', '¿Vaciar la papelera?'), tr('${all.length} ${all.length == 1 ? 'task will be' : 'tasks will be'} deleted forever. You can undo it right after.', '${all.length} ${all.length == 1 ? 'tarea se borra' : 'tareas se borran'} para siempre. Puedes deshacerlo justo después.'), ok: tr('Empty', 'Vaciar'))) return;
                s.emptyTrash();
                if (context.mounted) toast(context, tr('Trash emptied', 'Papelera vaciada'), undo: true);
              },
            ),
          KMenu<String>(
            tip: tr('More', 'Más'),
            onSelected: (v) async {
              if (v == 'search') openListSearch.value++;
              if (v == 'completed') s.setSetting('showCompleted', !s.showCompleted);
              if (v == 'details') s.setSetting('showDetails', !s.showDetails);
              if (v.startsWith('group:')) s.setSetting('groupBy', int.parse(v.substring(6)));
              if (v == 'edit' && list != null) editListDialog(context, list);
              if (v == 'section' && list != null) addSectionDialog(context, list);
              if (v == 'filter' && filter != null) filterDialog(context, filter);
              if (v == 'template') insertTemplate(context, sel);
              if (v == 'listTemplate' && list != null) {
                s.saveListTemplate(list);
                toast(context, tr('List template saved', 'Plantilla de lista guardada'));
              }
              if (v == 'archive' && list != null) {
                s.updateList(list, (l) => l.archived = !l.archived);
                toast(context, list.archived ? tr('List archived', 'Lista archivada') : tr('List restored', 'Lista recuperada'), undo: true);
              }
              if (v == 'select') {
                for (final t in all) {
                  if (!nav.selected.contains(t.id)) nav.toggleSelected(t.id);
                }
              }
            },
            items: () => [
              // En el móvil la búsqueda vive en este menú: la cabecera queda para el título.
              if (!nav.wide) MenuOpt('search', tr('Search the list', 'Buscar en la lista'), icon: Ic.search),
              MenuOpt('completed', tr('Show completed', 'Mostrar completadas'), icon: Ic.mCheckCircleOutline, selected: s.showCompleted, divider: !nav.wide),
              MenuOpt('details', tr('Show details', 'Mostrar detalles'), icon: Ic.list, selected: s.showDetails),
              for (final (i, g) in GroupBy.values.indexed)
                MenuOpt('group:${g.index}', tr('Group: ${groupNames[g]}', 'Agrupar: ${groupNames[g]}'), icon: i == 0 ? Ic.columns3 : null, selected: s.groupBy == g, divider: i == 0),
              MenuOpt('select', tr('Select all', 'Seleccionar todo'), icon: Ic.squareCheck, divider: true),
              if (!readOnly) MenuOpt('template', tr('Add from template', 'Añadir desde plantilla'), icon: Ic.bookmark),
              if (filter != null) MenuOpt('filter', tr('Edit filter', 'Editar filtro'), icon: Ic.slidersHorizontal),
              if (list != null) ...[
                MenuOpt('section', tr('Add section', 'Añadir sección'), icon: Ic.plus, divider: true),
                MenuOpt('edit', tr('Edit list', 'Editar lista'), icon: Ic.pencil),
                MenuOpt('listTemplate', tr('Save as template', 'Guardar como plantilla'), icon: Ic.copy),
                MenuOpt('archive', list.archived ? tr('Unarchive', 'Desarchivar') : tr('Archive list', 'Archivar lista'), icon: Ic.archive),
              ],
            ],
            child: nav.wide ? SoftButton(icon: Ic.ellipsis, onTap: () {}) : MRound(Ic.ellipsis, tip: tr('More', 'Más')),
          ),
        ],
      ),
      if (!readOnly)
        TasksTalk(
          tasks: s.tasksFor(sel),
          fact: _fact,
          onFact: (f) => setState(() => _fact = f == _fact ? null : f),
        ),
      if (!readOnly && !kanban && !timeline && nav.wide)
        Padding(
          padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 6),
          child: QuickAdd(sel: sel, focusNode: nav.quickAddFocus),
        ),
      Expanded(
        key: _area,
        child: AnimatedSwitcher(
          duration: _morphing ? TaskMorph.time : Mo.page,
          reverseDuration: _morphing ? Mo.fast : null,
          switchInCurve: _morphing ? TaskMorph.arrive : Mo.ease,
          child: KeyedSubtree(
            key: ValueKey('${sel.hashCode}-$view'),
            child: kanban
                ? Board(sel: sel, filter: _keep)
                : timeline
                    ? (!wideTime
                        ? TimelinePhone(tasks: all.where((t) => !t.inTrash).toList(), sections: list?.sections ?? const [])
                        : s.setting('timelineStyle', 'full') == 'simple'
                        ? TimelineSimple(tasks: all.where((t) => !t.inTrash).toList())
                            : TimelineView(tasks: all.where((t) => !t.inTrash).toList(), sections: list?.sections ?? const [], listId: list?.id))
                    : LayoutBuilder(builder: (context, c) => _buildList(context, s, sel, all, tq, nav, c.maxWidth)),
          ),
        ),
      ),
    ]);
  }

  Widget _first() => Btn(tr('Add a task', 'Añadir una tarea'), icon: Ic.plus, onTap: Nav.instance.requestQuickAdd);

  Widget _buildList(BuildContext context, AppState s, Sel sel, List<Task> all, Tq tq, Nav nav, double width) {
    if (all.isEmpty) {
      _order = const [];
      if (_fact != null || _prio != null || _q.isNotEmpty) {
        return EmptyState(
          icon: Ic.search,
          title: tr('Nothing matches', 'Nada encaja'),
          subtitle: _q.isEmpty ? tr('There are tasks here, but not like that', 'Aquí hay tareas, pero ninguna así') : tr('No task says "$_q"', 'Ninguna tarea dice «$_q»'),
          action: Btn(tr('See them all', 'Verlas todas'), pill: true, onTap: () => setState(() {
                _q = '';
                _prio = null;
                _fact = null;
              })),
        );
      }
      return switch (sel.smart) {
        SmartList.trash => EmptyState(icon: Ic.trash2, title: tr('Trash is empty', 'Papelera vacía'), subtitle: tr('Deleted items stay here for 30 days', 'Lo borrado se guarda aquí 30 días')),
        SmartList.today => EmptyState(icon: Ic.sun, title: tr('Nothing for today', 'Nada para hoy'), subtitle: tr('Enjoy the quiet, or write one small thing', 'Disfruta de la calma, o apunta algo pequeño'), action: _first()),
        SmartList.completed => EmptyState(icon: Ic.circleCheck, title: tr('Nothing completed yet', 'Aún nada completado'), subtitle: tr('The first one will show up here. A small one will do.', 'La primera aparecerá aquí. Vale una pequeña.')),
        _ => EmptyState(icon: Ic.inbox, title: tr('A blank page', 'Una hoja en blanco'), subtitle: tr('Write the first thing that comes to mind. You can sort it later.', 'Apunta lo primero que te venga. Ya lo ordenarás.'), action: _first()),
      };
    }
    final groups = <(String key, String title, Color? color, List<Task> tasks)>[];
    final now = DateTime.now();
    final today = dateOnly(now);
    final open = all.where((t) => t.shownOpen || t.inTrash).toList();
    final closed = all.where((t) => !t.shownOpen && !t.inTrash).toList();
    final flat = sel.smart == SmartList.trash || sel.smart == SmartList.completed || sel.smart == SmartList.wontDo || sel.smart == SmartList.notes;
    final list = sel.listId == null ? null : s.lists[sel.listId];

    final by = s.groupBy;
    if (sel.smart == SmartList.completed) {
      final byDay = <DateTime, List<Task>>{};
      for (final t in all) {
        byDay.putIfAbsent(dateOnly(t.completedAt ?? t.updatedAt), () => []).add(t);
      }
      final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
      for (final d in days) {
        final n = calDays(d, today);
        final title = n == 0 ? tr('Today', 'Hoy') : (n == 1 ? tr('Yesterday', 'Ayer') : toBeginningOfSentenceCase(DateFormat(d.year == today.year ? 'EEE d MMM' : 'd MMM y', Lang.code).format(d).replaceAll('.', '')));
        groups.add(('c-${d.toIso8601String()}', title, null, byDay[d]!..sort((a, b) => (b.completedAt ?? b.updatedAt).compareTo(a.completedAt ?? a.updatedAt))));
      }
    } else if (flat) {
      groups.add(('all', '', null, all));
    } else if (by != GroupBy.auto && by != GroupBy.date) {
      for (final (k, title, items) in s.groupTasks(open, by)) {
        groups.add((k, title, null, items));
      }
    } else if (list != null && list.sections.isNotEmpty && by == GroupBy.auto) {
      final known = list.sections.map((x) => x.id).toSet();
      final none = open.where((t) => t.sectionId == null || !known.contains(t.sectionId)).toList();
      if (none.isNotEmpty) groups.add(('none', tr('No section', 'Sin sección'), null, none));
      for (final sec in list.sections) {
        groups.add(('sec-${sec.id}', sec.name, null, open.where((t) => t.sectionId == sec.id).toList()));
      }
    } else {
      final buckets = <String, List<Task>>{};
      String bucket(Task t) {
        if (t.due == null) return 'nodate';
        final d = dateOnly(t.due!);
        if (d.isBefore(today)) return 'overdue';
        if (d == today) return 'today';
        if (t.start != null && !dateOnly(t.start!).isAfter(today)) return 'running';
        if (d == addDays(today, 1)) return 'tomorrow';
        if (!d.isAfter(addDays(today, 7))) return 'week';
        return 'later';
      }

      for (final t in open) {
        buckets.putIfAbsent(bucket(t), () => []).add(t);
      }
      final titles = {
        'overdue': tr('Overdue', 'Vencidas'),
        'today': tr('Today', 'Hoy'),
        'running': tr('Ongoing', 'En plazo'),
        'tomorrow': tr('Tomorrow', 'Mañana'),
        'week': tr('Next 7 days', 'Próximos 7 días'),
        'later': tr('Later', 'Más adelante'),
        'nodate': tr('No date', 'Sin fecha'),
      };
      for (final k in titles.keys) {
        if (buckets[k]?.isNotEmpty ?? false) {
          groups.add((k, titles[k]!, k == 'overdue' ? C.late : null, buckets[k]!));
        }
      }
    }
    if (!flat && s.showCompleted && closed.isNotEmpty) groups.add(('done', tr('Completed', 'Completadas'), null, closed));

    final side = pageSide(context);
    final roomy = nav.wide && width >= 900 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2);
    final rows = <Widget Function()>[];
    final rowKeys = <String, int>{};
    var i = 0;
    final seenKey = '${sel.hashCode}-${s.viewOf(sel)}';
    if (_seenFor != seenKey) {
      _seenFor = seenKey;
      if (!_keepSeen) _seen.clear();
    }
    if (_keepSeen) {
      _keepSeen = false;
      _seen.addAll([for (final t in all) t.id]);
    }
    final dayGrouped = {
      for (final (k, _, _, ts) in groups)
        if (k == 'today' || k == 'tomorrow') ...ts.map((t) => t.id),
    };
    Widget tile(Task t, int n) => _Appear(
          key: ValueKey(t.id),
          id: t.id,
          seen: _seen,
          index: n,
          child: TaskTile(task: t, showList: sel.listId == null, draggable: true, showDate: !dayGrouped.contains(t.id), todayLabel: sel.smart != SmartList.today, columns: roomy),
        );

    _order = [for (final (key, _, _, ts) in groups) if (!_collapsed.contains(key)) ...ts];
    final indent = nav.wide ? 170.0 : 0.0;
    for (final (key, title, color, tasks) in groups) {
      final collapsed = _collapsed.contains(key);
      final left = flat || key == 'done' ? tasks.length : tasks.where((t) => t.isOpen).length;
      final sec = key.startsWith('sec-') ? list?.sections.where((x) => 'sec-${x.id}' == key).firstOrNull : null;
      if (title.isEmpty) {
        for (final t in tasks) {
          final n = i++;
          rowKeys[t.id] = rows.length;
          rows.add(() => tile(t, n));
        }
        continue;
      }
      Widget? trailing = sec != null
          ? KMenu<String>(
              tip: tr('Section', 'Sección'),
              child: Padding(padding: const EdgeInsets.all(6), child: Icon(Ic.ellipsis, size: 16, color: tq.muted)),
              onSelected: (v) {
                if (v == 'rename') renameSectionDialog(context, list!, sec);
                if (v == 'delete') s.deleteSection(list!, sec.id);
                if (v == 'up') s.moveSection(list!, list.sections.indexOf(sec), list.sections.indexOf(sec) - 1);
                if (v == 'down') s.moveSection(list!, list.sections.indexOf(sec), list.sections.indexOf(sec) + 1);
              },
              items: () => [
                MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
                if (list!.sections.indexOf(sec) > 0) MenuOpt('up', tr('Move up', 'Subir'), icon: Ic.arrowUp),
                if (list.sections.indexOf(sec) < list.sections.length - 1) MenuOpt('down', tr('Move down', 'Bajar'), icon: Ic.arrowDown),
                MenuOpt('delete', tr('Delete section', 'Borrar sección'), icon: Ic.trash2, danger: true, divider: true),
              ],
            )
          : key == 'overdue'
              ? Btn(tasks.length > 3 ? tr('Spread over the week', 'Repartir en la semana') : tr('Move to today', 'Pasar a hoy'), icon: tasks.length > 3 ? Ic.calendarDays : Ic.sun, dense: true, ghost: true, onTap: () => replanLate(context, tasks))
              : null;
      final label = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => collapsed ? _collapsed.remove(key) : _collapsed.add(key)),
        child: Padding(
          padding: const EdgeInsets.only(top: 8, right: Sp.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              AnimatedRotation(
                turns: collapsed ? -.25 : 0,
                duration: Mo.base,
                curve: Mo.ease,
                child: Icon(Ic.mExpandMoreRounded, size: 16, color: C.faint),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: FitText(title,
                    minScale: .85,
                    style: TextStyle(fontSize: Fs.lg, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.3, color: color ?? C.text)),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 22, top: 2),
              child: Text('$left ${left == 1 ? tr('task', 'tarea') : tr('tasks', 'tareas')}',
                  style: TextStyle(color: C.faint, fontSize: Fs.sm, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            if (trailing != null) Transform.translate(offset: Offset(sec == null ? 10 : 16, 0), child: Padding(padding: const EdgeInsets.only(top: Sp.xs), child: trailing)),
          ]),
        ),
      );
      final phoneLabel = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => collapsed ? _collapsed.remove(key) : _collapsed.add(key)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, Sp.lg, 0, Sp.sm),
          child: Row(children: [
            Expanded(
              child: Row(children: [
                Flexible(child: FitText(title, minScale: .85, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: color ?? C.muted))),
                const SizedBox(width: 6),
                Text('$left', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
                const SizedBox(width: 2),
                AnimatedRotation(
                  turns: collapsed ? -.25 : 0,
                  duration: MMo.base,
                  curve: MMo.ease,
                  child: Icon(Ic.mExpandMoreRounded, size: 16, color: C.dim),
                ),
              ]),
            ),
            if (key == 'overdue')
              MLink(tasks.length > 3 ? tr('Spread over the week', 'Repartir en la semana') : tr('Move to today', 'Pasar a hoy'), onTap: () => replanLate(context, tasks))
            else
              ?trailing,
          ]),
        ),
      );
      final shown = collapsed ? const <Task>[] : tasks;
      var beside = 0, slots = 0;
      while (nav.wide && beside < shown.length && slots < 2) {
        if (!Wipe.instance.has(shown[beside++].id)) slots++;
      }
      final head = shown.take(beside).toList();
      final going = sec == null ? [for (final t in tasks) t.id] : const <String>[];
      final rest = shown.skip(head.length).toList();
      final headN = [for (final _ in head) i++];
      final lastIsHead = rest.isEmpty;
      rowKeys['g-$key'] = rows.length;
      rows.add(() => Leave(key: ValueKey('g-$key'), ids: going, fades: true, child: DragTarget<String>(
            onWillAcceptWithDetails: (_) => sec != null || key == 'none',
            onAcceptWithDetails: (d) {
              final t = s.tasks[d.data];
              if (t != null) s.update(t, (t) => t.sectionId = sec?.id, label: tr('Move to section', 'Mover a sección'));
            },
            builder: (ctx, cand, _) => AnimatedContainer(
              duration: Mo.fast,
              curve: Mo.ease,
              padding: nav.wide ? EdgeInsets.only(top: Sp.md, bottom: lastIsHead ? Sp.md : 0) : EdgeInsets.zero,
              decoration: BoxDecoration(
                color: cand.isNotEmpty ? C.active : Colors.transparent,
                borderRadius: BorderRadius.circular(R.sm),
                border: lastIsHead && nav.wide ? Border(bottom: BorderSide(color: C.lineSoft)) : null,
              ),
              child: nav.wide
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: indent, child: label),
                      Expanded(child: Column(children: [for (var k = 0; k < head.length; k++) tile(head[k], headN[k])])),
                    ])
                  : phoneLabel,
            ),
          )));
      for (var k = 0; k < rest.length; k++) {
        final t = rest[k];
        final n = i++;
        final last = k == rest.length - 1;
        rowKeys['r-${t.id}'] = rows.length;
        final first = k == 0;
        rows.add(() => nav.wide
            ? Container(
                key: ValueKey('r-${t.id}'),
                padding: EdgeInsets.only(left: indent, bottom: last ? Sp.md : 0),
                decoration: last ? BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))) : null,
                child: tile(t, n),
              )
            : Leave(key: ValueKey('r-${t.id}'), ids: going, child: Container(
                margin: EdgeInsets.only(bottom: last ? Sp.sm : 0),
                padding: EdgeInsets.only(top: first ? 6 : 0, bottom: last ? 6 : 0),
                decoration: BoxDecoration(
                  color: M.card,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(first ? M.radius : 0), bottom: Radius.circular(last ? M.radius : 0)),
                ),
                child: tile(t, n),
              )));
      }
    }
    return LayoutBuilder(builder: (context, c) {
      return EdgeFade(
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(side, 6, side, 120),
          itemCount: rows.length,
          itemBuilder: (_, k) => rows[k](),
          findChildIndexCallback: (k) => k is ValueKey<String> ? rowKeys[k.value] : null,
        ),
      );
    });
  }
}

enum TaskFact {
  overdue,
  week,
  high,
  loose;

  bool has(Task t, DateTime now) => t.shownOpen && switch (this) {
        overdue => t.due != null && dateOnly(t.due!).isBefore(dateOnly(now)),
        week => t.due != null && !dateOnly(t.due!).isBefore(dateOnly(now)) && !dateOnly(t.due!).isAfter(addDays(dateOnly(now), 7)),
        high => t.priority == Priority.high,
        loose => t.due == null,
      };
}

class TasksTalk extends StatelessWidget {
  const TasksTalk({super.key, required this.tasks, required this.fact, required this.onFact});
  final List<Task> tasks;
  final TaskFact? fact;
  final ValueChanged<TaskFact> onFact;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    final open = tasks.where((t) => t.isOpen && !t.isNote).toList();
    final spans = <InlineSpan>[];
    void grey(String t) => spans.add(TextSpan(text: t, style: SentenceText.grey));
    var order = 0;
    void chip(IconData icon, String t, {Color? tint, TaskFact? f}) => spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SentenceFact(key: ValueKey(f), icon: icon, mark: f == TaskFact.high ? const PriorityMark(Priority.high, size: 20) : null, text: t, tint: (tint ?? C.text2), order: order++, on: f != null && f == fact, onTap: f == null ? null : () => onFact(f)),
        ));
    if (open.isEmpty) {
      grey(tr('All caught up here. Nothing is waiting for you.', 'Aquí estás al día. No te espera nada.'));
    } else {
      final n = open.length;
      grey(tr('You have ', 'Tienes '));
      chip(Ic.circleCheck, tr('$n ${n == 1 ? 'task' : 'tasks'}', '$n ${n == 1 ? 'tarea' : 'tareas'}'));
      int c(TaskFact f) => open.where((t) => f.has(t, now)).length;
      final parts = [
        (TaskFact.overdue, Ic.clockAlert, (int k) => tr('$k overdue', '$k ${k == 1 ? 'vencida' : 'vencidas'}'), C.late),
        (TaskFact.week, Ic.calendar, (int k) => tr('$k for this week', '$k para esta semana'), C.text),
        (TaskFact.high, Ic.flag, (int k) => tr('$k high priority', '$k de prioridad alta'), C.text),
        (TaskFact.loose, Ic.circleDashed, (int k) => tr('$k with no date', '$k sin fecha'), C.slate),
      ].where((p) => c(p.$1) > 0).toList();
      grey(parts.isEmpty ? '.' : tr(': ', ': '));
      for (final (i, (f, icon, label, tint)) in parts.indexed) {
        if (i > 0) grey(i == parts.length - 1 ? tr(' and ', ' y ') : ', ');
        chip(icon, label(c(f)), tint: tint, f: f);
      }
      if (parts.isNotEmpty) grey('.');
    }
    return Padding(
      padding: Nav.instance.wide ? const EdgeInsets.fromLTRB(kSide, 0, kSide, Sp.lg) : const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, Sp.sm),
      child: Align(alignment: Alignment.centerLeft, child: HoldHeight(key: ValueKey((Nav.instance.sel, fact)), child: SentenceText(spans))),
    );
  }
}

class _Appear extends StatefulWidget {
  const _Appear({super.key, required this.id, required this.seen, required this.index, required this.child});
  final String id;
  final Set<String> seen;
  final int index;
  final Widget child;

  @override
  State<_Appear> createState() => _AppearState();
}

class _AppearState extends State<_Appear> {
  late final bool _play = widget.index < 14 && widget.seen.add(widget.id) && !Task.kept.containsKey(widget.id);

  @override
  Widget build(BuildContext context) =>
      _play ? Entrance(delay: Duration(milliseconds: widget.index.clamp(0, 12) * 18), child: widget.child) : widget.child;
}

class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final s = AppState.instance;
    final tasks = [for (final id in nav.selected) s.tasks[id]].whereType<Task>().toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(nav.wide ? 24 : 12, 4, nav.wide ? 24 : 12, 4),
      child: Container(
        height: nav.wide ? 52 : 60,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(color: nav.wide ? C.s6 : M.card, borderRadius: BorderRadius.circular(nav.wide ? R.pill : M.radius), boxShadow: nav.wide ? Sh.lifted : null),
        child: Row(mainAxisSize: nav.wide ? MainAxisSize.min : MainAxisSize.max, children: [
          IconBtn(Ic.mClose, tip: tr('Clear selection', 'Quitar selección'), onTap: nav.clearSelection),
          if (nav.wide)
            Text(tr('${tasks.length} selected', '${tasks.length} ${tasks.length == 1 ? 'seleccionada' : 'seleccionadas'}'), style: TextStyle(fontWeight: FontWeight.w600, color: C.text2, fontSize: Fs.sm))
          else ...[
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .7, end: 1.0).animate(a), child: c)),
              child: Text('${tasks.length}', key: ValueKey(tasks.length), style: TextStyle(fontWeight: FontWeight.w700, color: C.text, fontSize: 17, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            const SizedBox(width: 12),
            Container(width: 1, height: 22, color: C.line),
          ],
          if (nav.wide) const SizedBox(width: Sp.lg) else const Spacer(),
          IconBtn(
            Ic.mCheckCircleOutline, tip: tr('Complete', 'Completar'),
            onTap: () {
              for (final t in tasks) {
                if (t.isOpen) finishTask(context, t);
              }
              nav.clearSelection();
            },
          ),
          IconBtn(
            Ic.calendar, tip: tr('Date', 'Fecha'),
            onTap: () async {
              await editDue(context, tasks);
              nav.clearSelection();
            },
          ),
          IconBtn(
            Ic.flag, tip: tr('Priority', 'Prioridad'),
            onTap: () async {
              final p = await pickPriority(context, null, Priority.none);
              if (p == null) return;
              s.batch(tr('Change priority', 'Cambiar prioridad'), tasks, (t) => t.priority = p);
              nav.clearSelection();
            },
          ),
          IconBtn(
            Ic.folderInput, tip: tr('Move', 'Mover'),
            onTap: () async {
              final l = await pickList(context);
              if (l == null) return;
              s.batch(tr('Move', 'Mover'), tasks, (t) {
                t.listId = l.isEmpty ? null : l;
                t.sectionId = null;
              });
              nav.clearSelection();
            },
          ),
          if (nav.wide) IconBtn(
            Ic.hash, tip: tr('Tag', 'Etiqueta'),
            onTap: () async {
              final tag = await askText(context, tr('Add tag', 'Añadir etiqueta'), hint: tr('name or parent/child', 'nombre o padre/hija'), ok: tr('Add', 'Añadir'));
              final v = tag?.trim().replaceAll('#', '').replaceAll(' ', '-');
              if (v == null || v.isEmpty) return;
              s.batch(tr('Add tag', 'Añadir etiqueta'), tasks, (t) {
                if (!t.tags.contains(v)) t.tags = [...t.tags, v];
              });
              nav.clearSelection();
            },
          ),
          if (nav.wide) IconBtn(
            Ic.pin, tip: tr('Pin to top', 'Fijar arriba'),
            onTap: () {
              final pin = tasks.any((t) => !t.pinned);
              s.batch(pin ? tr('Pin', 'Fijar') : tr('Unpin', 'Desfijar'), tasks, (t) => t.pinned = pin);
              nav.clearSelection();
            },
          ),
          IconBtn(
            Ic.trash2, tip: tr('Delete', 'Borrar'),
            onTap: () {
              nav.clearSelection();
              deleteTasks(context, tasks);
            },
          ),
        ]),
      ),
    );
  }
}
