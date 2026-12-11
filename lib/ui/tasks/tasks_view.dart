import 'dart:math';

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
import '../mascot.dart';
import '../dust.dart';
import '../lists/list_dialogs.dart';
import 'due_picker.dart';
import 'quick_add.dart';
import 'task_actions.dart';
import 'task_tile.dart';
import '../today/today_view.dart';
import '../../app/icons.dart';
import 'board.dart';
import '../lists/filter_dialog.dart';
import '../timeline/timeline_phone.dart';
import '../timeline/timeline_simple.dart';
import '../timeline/timeline_view.dart';

const groupNames = {
  GroupBy.auto: 'automático',
  GroupBy.list: 'lista',
  GroupBy.date: 'fecha',
  GroupBy.priority: 'prioridad',
  GroupBy.tag: 'etiqueta',
  GroupBy.none: 'sin grupos',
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

  bool _keep(Task t) =>
      (_prio == null || t.priority == _prio) && (_q.isEmpty || '${t.title} ${t.notes} ${t.tags.join(' ')}'.toLowerCase().contains(_q.toLowerCase()));

  int _rev = 0;
  Object? _memoKey;
  List<Task> _memo = const [];

  void _bump() => _rev++;

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_bump);
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_bump);
    super.dispose();
  }

  List<Task> _tasks(AppState s, Sel sel) {
    final key = (_rev, sel, _q, _prio);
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
    final view = s.viewOf(sel);
    final kanban = view == 'kanban';
    final timeline = view == 'timeline';
    final filter = sel.filter == null ? null : s.filters[sel.filter];
    final all = _tasks(s, sel);
    final readOnly = sel.smart == SmartList.trash || sel.smart == SmartList.completed || sel.smart == SmartList.wontDo;

    final openCount = all.where((t) => t.isOpen).length;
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
              label: 'Vaciar',
              onTap: () async {
                if (!await confirmSq(context, '¿Vaciar la papelera?', '${all.length} ${all.length == 1 ? 'tarea se borra' : 'tareas se borran'} para siempre. Puedes deshacerlo justo después.', ok: 'Vaciar')) return;
                s.emptyTrash();
                if (context.mounted) toast(context, 'Papelera vaciada', undo: true);
              },
            ),
          KMenu<String>(
            tip: 'Más',
            onSelected: (v) async {
              if (v == 'completed') s.setSetting('showCompleted', !s.showCompleted);
              if (v == 'details') s.setSetting('showDetails', !s.showDetails);
              if (v.startsWith('group:')) s.setSetting('groupBy', int.parse(v.substring(6)));
              if (v == 'edit' && list != null) editListDialog(context, list);
              if (v == 'section' && list != null) addSectionDialog(context, list);
              if (v == 'filter' && filter != null) filterDialog(context, filter);
              if (v == 'template') insertTemplate(context, sel);
              if (v == 'listTemplate' && list != null) {
                s.saveListTemplate(list);
                toast(context, 'Plantilla de lista guardada');
              }
              if (v == 'archive' && list != null) {
                s.updateList(list, (l) => l.archived = !l.archived);
                toast(context, list.archived ? 'Lista archivada' : 'Lista recuperada', undo: true);
              }
              if (v == 'select') {
                for (final t in all) {
                  if (!nav.selected.contains(t.id)) nav.toggleSelected(t.id);
                }
              }
            },
            items: () => [
              MenuOpt('completed', 'Mostrar completadas', icon: Ic.mCheckCircleOutline, selected: s.showCompleted),
              MenuOpt('details', 'Mostrar detalles', icon: Ic.list, selected: s.showDetails),
              for (final (i, g) in GroupBy.values.indexed)
                MenuOpt('group:${g.index}', 'Agrupar: ${groupNames[g]}', icon: i == 0 ? Ic.columns3 : null, selected: s.groupBy == g, divider: i == 0),
              const MenuOpt('select', 'Seleccionar todo', icon: Ic.squareCheck, divider: true),
              if (!readOnly) const MenuOpt('template', 'Añadir desde plantilla', icon: Ic.bookmark),
              if (filter != null) const MenuOpt('filter', 'Editar filtro', icon: Ic.slidersHorizontal),
              if (list != null) ...[
                const MenuOpt('section', 'Añadir sección', icon: Ic.plus, divider: true),
                const MenuOpt('edit', 'Editar lista', icon: Ic.pencil),
                const MenuOpt('listTemplate', 'Guardar como plantilla', icon: Ic.copy),
                MenuOpt('archive', list.archived ? 'Desarchivar' : 'Archivar lista', icon: Ic.archive),
              ],
            ],
            child: nav.wide ? SoftButton(icon: Ic.ellipsis, onTap: () {}) : const MRound(Ic.ellipsis, tip: 'Más'),
          ),
        ],
      ),
      AnimatedSize(
        duration: springMs,
        curve: spring,
        child: nav.selecting && nav.wide ? const SelectionBar() : const SizedBox(width: double.infinity),
      ),
      if (!readOnly && !kanban && !timeline && nav.wide)
        Padding(
          padding: EdgeInsets.fromLTRB(nav.wide ? 22 : 10, 4, nav.wide ? 22 : 10, 6),
          child: QuickAdd(sel: sel, focusNode: nav.quickAddFocus),
        ),
      Expanded(
        child: AnimatedSwitcher(
          duration: Mo.page,
          switchInCurve: Mo.ease,
          child: KeyedSubtree(
            key: ValueKey('${sel.hashCode}-$view'),
            child: kanban
                ? Board(sel: sel, filter: _keep)
                : timeline
                    ? (MediaQuery.sizeOf(context).width < 600
                        ? TimelinePhone(tasks: all.where((t) => !t.inTrash).toList(), sections: list?.sections ?? const [])
                        : s.setting('timelineStyle', 'full') == 'simple'
                        ? TimelineSimple(tasks: all.where((t) => !t.inTrash).toList())
                            : TimelineView(tasks: all.where((t) => !t.inTrash).toList(), sections: list?.sections ?? const [], listId: list?.id))
                    : _buildList(context, s, sel, all, tq, nav),
          ),
        ),
      ),
    ]);
  }

  Widget _buildList(BuildContext context, AppState s, Sel sel, List<Task> all, Tq tq, Nav nav) {
    if (all.isEmpty) {
      return switch (sel.smart) {
        SmartList.trash => const EmptyState(icon: Ic.trash2, title: 'Papelera vacía', subtitle: 'Lo borrado se guarda aquí 30 días'),
        SmartList.today => const EmptyState(icon: Ic.sun, title: 'Nada para hoy', subtitle: 'Disfruta, o añade algo arriba'),
        SmartList.completed => const EmptyState(icon: Ic.circleCheck, title: 'Aún nada completado'),
        _ => EmptyState(icon: Ic.inbox, title: 'Sin tareas', subtitle: touchUI(context) ? 'Pulsa + para añadir una' : 'Escribe arriba y pulsa Intro'),
      };
    }
    final groups = <(String key, String title, Color? color, List<Task> tasks)>[];
    final now = DateTime.now();
    final today = dateOnly(now);
    final open = all.where((t) => t.status == TaskStatus.open || t.inTrash).toList();
    final closed = all.where((t) => t.status != TaskStatus.open && !t.inTrash).toList();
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
        final title = n == 0 ? 'Hoy' : (n == 1 ? 'Ayer' : toBeginningOfSentenceCase(DateFormat(d.year == today.year ? 'EEE d MMM' : 'd MMM y', 'es').format(d).replaceAll('.', '')));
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
      if (none.isNotEmpty) groups.add(('none', 'Sin sección', null, none));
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
      const titles = {
        'overdue': 'Vencidas',
        'today': 'Hoy',
        'running': 'En curso',
        'tomorrow': 'Mañana',
        'week': 'Próximos 7 días',
        'later': 'Más adelante',
        'nodate': 'Sin fecha',
      };
      for (final k in titles.keys) {
        if (buckets[k]?.isNotEmpty ?? false) {
          groups.add((k, titles[k]!, k == 'overdue' ? C.red : null, buckets[k]!));
        }
      }
    }
    if (!flat && s.showCompleted && closed.isNotEmpty) groups.add(('done', 'Completadas', null, closed));

    final side = nav.wide ? 26.0 : M.side;
    final rows = <Widget Function()>[];
    final rowKeys = <String, int>{};
    var i = 0;
    final seenKey = '${sel.hashCode}-${s.viewOf(sel)}';
    if (_seenFor != seenKey) {
      _seenFor = seenKey;
      _seen.clear();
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
          child: TaskTile(task: t, showList: sel.listId == null, draggable: true, showDate: !dayGrouped.contains(t.id), todayLabel: sel.smart != SmartList.today),
        );

    final indent = nav.wide ? 170.0 : 0.0;
    for (final (key, title, color, tasks) in groups) {
      final collapsed = _collapsed.contains(key);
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
              tip: 'Sección',
              child: Padding(padding: const EdgeInsets.all(6), child: Icon(Ic.ellipsis, size: 16, color: tq.muted)),
              onSelected: (v) {
                if (v == 'rename') renameSectionDialog(context, list!, sec);
                if (v == 'delete') s.deleteSection(list!, sec.id);
                if (v == 'up') s.moveSection(list!, list.sections.indexOf(sec), list.sections.indexOf(sec) - 1);
                if (v == 'down') s.moveSection(list!, list.sections.indexOf(sec), list.sections.indexOf(sec) + 1);
              },
              items: () => [
                const MenuOpt('rename', 'Renombrar', icon: Ic.pencil),
                if (list!.sections.indexOf(sec) > 0) const MenuOpt('up', 'Subir', icon: Ic.arrowUp),
                if (list.sections.indexOf(sec) < list.sections.length - 1) const MenuOpt('down', 'Bajar', icon: Ic.arrowDown),
                const MenuOpt('delete', 'Borrar sección', icon: Ic.trash2, danger: true, divider: true),
              ],
            )
          : key == 'overdue'
              ? Btn('Pasar a hoy', icon: Ic.sun, dense: true, ghost: true, onTap: () {
                  s.batch('Pasar a hoy', tasks, (t) {
                    final d = t.due!;
                    t.due = DateTime(today.year, today.month, today.day, d.hour, d.minute);
                  });
                  toast(context, '${tasks.length} pasadas a hoy', undo: true);
                })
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
                child: const SizedBox(width: 18, height: 18, child: Icon(Ic.mExpandMoreRounded, size: 16, color: C.faint)),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: FitText(title,
                    minScale: .85,
                    style: TextStyle(fontSize: Fs.lg, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.3, color: color ?? C.text)),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 22, top: 2),
              child: Text('${tasks.length} ${tasks.length == 1 ? 'tarea' : 'tareas'}',
                  style: const TextStyle(color: C.faint, fontSize: Fs.sm, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            if (trailing != null) Padding(padding: const EdgeInsets.only(left: 14, top: Sp.sm), child: trailing),
          ]),
        ),
      );
      final phoneLabel = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => collapsed ? _collapsed.remove(key) : _collapsed.add(key)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.lg, 0, Sp.sm),
          child: Row(children: [
            Expanded(
              child: Row(children: [
                Flexible(child: FitText(title, minScale: .85, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: color ?? C.muted))),
                const SizedBox(width: 6),
                Text('${tasks.length}', style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
                const SizedBox(width: 2),
                AnimatedRotation(
                  turns: collapsed ? -.25 : 0,
                  duration: MMo.base,
                  curve: MMo.ease,
                  child: const Icon(Ic.mExpandMoreRounded, size: 16, color: C.dim),
                ),
              ]),
            ),
            if (key == 'overdue')
              MLink('Pasar a hoy', onTap: () {
                s.batch('Pasar a hoy', tasks, (t) {
                  final d = t.due!;
                  t.due = DateTime(today.year, today.month, today.day, d.hour, d.minute);
                });
                toast(context, '${tasks.length} pasadas a hoy', undo: true);
              })
            else
              ?trailing,
          ]),
        ),
      );
      final shown = collapsed ? const <Task>[] : tasks;
      final head = nav.wide ? shown.take(2).toList() : const <Task>[];
      final rest = shown.skip(head.length).toList();
      final headN = [for (final _ in head) i++];
      final lastIsHead = rest.isEmpty;
      rowKeys['g-$key'] = rows.length;
      rows.add(() => DragTarget<String>(
            key: ValueKey('g-$key'),
            onWillAcceptWithDetails: (_) => sec != null || key == 'none',
            onAcceptWithDetails: (d) {
              final t = s.tasks[d.data];
              if (t != null) s.update(t, (t) => t.sectionId = sec?.id, label: 'Mover a sección');
            },
            builder: (ctx, cand, _) => AnimatedContainer(
              duration: Mo.fast,
              curve: Mo.ease,
              padding: nav.wide ? EdgeInsets.only(top: Sp.md, bottom: lastIsHead ? Sp.md : 0) : EdgeInsets.zero,
              decoration: BoxDecoration(
                color: cand.isNotEmpty ? C.active : Colors.transparent,
                borderRadius: BorderRadius.circular(R.sm),
                border: lastIsHead && nav.wide ? const Border(bottom: BorderSide(color: C.lineSoft)) : null,
              ),
              child: nav.wide
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: indent, child: label),
                      Expanded(child: Column(children: [for (var k = 0; k < head.length; k++) tile(head[k], headN[k])])),
                    ])
                  : phoneLabel,
            ),
          ));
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
                decoration: last ? const BoxDecoration(border: Border(bottom: BorderSide(color: C.lineSoft))) : null,
                child: tile(t, n),
              )
            : Container(
                key: ValueKey('r-${t.id}'),
                margin: EdgeInsets.only(bottom: last ? Sp.sm : 0),
                padding: EdgeInsets.only(top: first ? 6 : 0, bottom: last ? 6 : 0),
                decoration: BoxDecoration(
                  color: M.card,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(first ? M.radius : 0), bottom: Radius.circular(last ? M.radius : 0)),
                ),
                child: tile(t, n),
              ));
      }
    }
    return LayoutBuilder(builder: (context, c) {
      final pad = max(side, (c.maxWidth - _maxListWidth) / 2);
      return EdgeFade(
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(pad, 6, pad, 120),
          itemCount: rows.length,
          itemBuilder: (_, k) => rows[k](),
          findChildIndexCallback: (k) => k is ValueKey<String> ? rowKeys[k.value] : null,
        ),
      );
    });
  }
}

const _maxListWidth = 1200.0;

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
  late final bool _play = widget.index < 14 && widget.seen.add(widget.id);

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
        height: nav.wide ? null : 60,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(color: nav.wide ? C.s4 : M.card, borderRadius: BorderRadius.circular(nav.wide ? R.md : M.radius), border: nav.wide ? Border.all(color: C.line) : null),
        child: Row(children: [
          IconBtn(Ic.mClose, tip: 'Quitar selección', onTap: nav.clearSelection),
          if (nav.wide)
            Text('${tasks.length} ${tasks.length == 1 ? 'seleccionada' : 'seleccionadas'}', style: const TextStyle(fontWeight: FontWeight.w600, color: C.text2, fontSize: Fs.sm))
          else ...[
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .7, end: 1.0).animate(a), child: c)),
              child: Text('${tasks.length}', key: ValueKey(tasks.length), style: const TextStyle(fontWeight: FontWeight.w700, color: C.text, fontSize: 17, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            const SizedBox(width: 12),
            Container(width: 1, height: 22, color: C.line),
          ],
          const Spacer(),
          IconBtn(
            Ic.mCheckCircleOutline, tip: 'Completar',
            onTap: () {
              for (final t in tasks) {
                if (t.isOpen) s.complete(t);
              }
              MascotCheer.fire();
              nav.clearSelection();
            },
          ),
          IconBtn(
            Ic.calendar, tip: 'Fecha',
            onTap: () async {
              final d = await pickDue(context);
              if (d == null) return;
              s.batch('Cambiar fecha', tasks, (t) {
                t.due = d.due;
                t.hasTime = d.hasTime;
                if (d.recurrence != null) t.recurrence = d.recurrence;
              });
              nav.clearSelection();
            },
          ),
          IconBtn(
            Ic.flag, tip: 'Prioridad',
            onTap: () async {
              final p = await pickPriority(context, null, Priority.none);
              if (p == null) return;
              s.batch('Cambiar prioridad', tasks, (t) => t.priority = p);
              nav.clearSelection();
            },
          ),
          IconBtn(
            Ic.folderInput, tip: 'Mover',
            onTap: () async {
              final l = await pickList(context);
              if (l == null) return;
              s.batch('Mover', tasks, (t) {
                t.listId = l.isEmpty ? null : l;
                t.sectionId = null;
              });
              nav.clearSelection();
            },
          ),
          if (nav.wide) IconBtn(
            Ic.hash, tip: 'Etiqueta',
            onTap: () async {
              final tag = await askText(context, 'Añadir etiqueta', hint: 'nombre o padre/hija', ok: 'Añadir');
              final v = tag?.trim().replaceAll('#', '').replaceAll(' ', '-');
              if (v == null || v.isEmpty) return;
              s.batch('Añadir etiqueta', tasks, (t) {
                if (!t.tags.contains(v)) t.tags = [...t.tags, v];
              });
              nav.clearSelection();
            },
          ),
          if (nav.wide) IconBtn(
            Ic.pin, tip: 'Fijar arriba',
            onTap: () {
              final pin = tasks.any((t) => !t.pinned);
              s.batch(pin ? 'Fijar' : 'Desfijar', tasks, (t) => t.pinned = pin);
              nav.clearSelection();
            },
          ),
          IconBtn(
            Ic.trash2, tip: 'Borrar', color: C.red,
            onTap: () async {
              nav.clearSelection();
              await dissolve(context, tasks);
              if (!context.mounted) return;
              toast(context, '${tasks.length} a la papelera', undo: true);
            },
          ),
        ]),
      ),
    );
  }
}

class KanbanBoard extends StatelessWidget {
  const KanbanBoard({super.key, required this.list});
  final TaskList list;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    final tasks = s.tasksFor(Sel.list(list.id)).where((t) => t.isOpen).toList();
    final known = list.sections.map((x) => x.id).toSet();
    final cols = <(Section?, List<Task>)>[
      (null, tasks.where((t) => t.sectionId == null || !known.contains(t.sectionId)).toList()),
      for (final sec in list.sections) (sec, tasks.where((t) => t.sectionId == sec.id).toList()),
    ];
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(Nav.instance.wide ? 24 : 12, 8, 12, 24),
      children: [
        for (final (sec, ts) in cols)
          DragTarget<String>(
            onAcceptWithDetails: (d) {
              final t = s.tasks[d.data];
              if (t != null && t.sectionId != sec?.id) {
                haptic(true);
                s.update(t, (t) => t.sectionId = sec?.id, label: 'Mover columna');
              }
            },
            builder: (ctx, cand, _) => AnimatedContainer(
              duration: springMs,
              curve: spring,
              width: 290,
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cand.isNotEmpty ? tq.accent.withValues(alpha: .1) : tq.surface2.withValues(alpha: tq.surface2.a * (tq.dark ? .5 : .7)),
                borderRadius: BorderRadius.circular(tq.radius + 4),
                border: Border.all(color: cand.isNotEmpty ? tq.accent.withValues(alpha: .5) : Colors.transparent),
              ),
              child: Column(children: [
                SectionHeader(title: sec?.name ?? 'Sin sección', count: ts.length),
                Expanded(
                  child: ListView(children: [
                    for (final t in ts) TaskTile(key: ValueKey(t.id), task: t, showList: false, draggable: true),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: QuickAdd(sel: Sel.list(list.id), sectionId: sec?.id, compact: true),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        SizedBox(
          width: 200,
          child: Align(
            alignment: Alignment.topLeft,
            child: Btn('Añadir columna', icon: Ic.plus, ghost: true, onTap: () => addSectionDialog(context, list)),
          ),
        ),
      ],
    );
  }
}
