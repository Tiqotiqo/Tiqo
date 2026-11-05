import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../kit.dart';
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
  String _q = '';
  Priority? _prio;

  bool _keep(Task t) =>
      (_prio == null || t.priority == _prio) && (_q.isEmpty || '${t.title} ${t.notes} ${t.tags.join(' ')}'.toLowerCase().contains(_q.toLowerCase()));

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
    final all = s.tasksFor(sel).where(_keep).toList();
    final readOnly = sel.smart == SmartList.trash || sel.smart == SmartList.completed || sel.smart == SmartList.wontDo;

    final openCount = all.where((t) => t.isOpen).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TasksHeader(
        sel: sel,
        openCount: openCount,
        query: _q,
        onQuery: (v) => setState(() => _q = v),
        prio: _prio,
        onPrio: (p) => setState(() => _prio = p),
        onMenu: widget.onMenu,
        extra: [
          if (sel.smart == SmartList.trash && all.isNotEmpty)
            SoftButton(
              label: 'Vaciar',
              onTap: () {
                s.emptyTrash();
                toast(context, 'Papelera vaciada', undo: true);
              },
            ),
          PopupMenuButton<String>(
            tooltip: 'Más',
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
            itemBuilder: (_) => [
              CheckedPopupMenuItem(value: 'completed', checked: s.showCompleted, child: const Text('Mostrar completadas')),
              CheckedPopupMenuItem(value: 'details', checked: s.showDetails, child: const Text('Mostrar detalles')),
              const PopupMenuDivider(),
              for (final g in GroupBy.values)
                CheckedPopupMenuItem(value: 'group:${g.index}', checked: s.groupBy == g, child: Text('Agrupar: ${groupNames[g]}')),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'select', child: Text('Seleccionar todo')),
              if (!readOnly) const PopupMenuItem(value: 'template', child: Text('Añadir desde plantilla')),
              if (filter != null) const PopupMenuItem(value: 'filter', child: Text('Editar filtro')),
              if (list != null) ...[
                const PopupMenuDivider(),
                const PopupMenuItem(value: 'section', child: Text('Añadir sección')),
                const PopupMenuItem(value: 'edit', child: Text('Editar lista')),
                const PopupMenuItem(value: 'listTemplate', child: Text('Guardar como plantilla')),
                PopupMenuItem(value: 'archive', child: Text(list.archived ? 'Desarchivar' : 'Archivar lista')),
              ],
            ],
            child: IgnorePointer(child: SoftButton(icon: Ic.ellipsis, onTap: () {})),
          ),
        ],
      ),
      AnimatedSize(
        duration: springMs,
        curve: spring,
        child: nav.selecting ? const _SelectionBar() : const SizedBox(width: double.infinity),
      ),
      if (!readOnly && !kanban && !timeline)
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
                    ? (s.setting('timelineStyle', 'full') == 'simple'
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
        _ => const EmptyState(icon: Ic.inbox, title: 'Sin tareas', subtitle: 'Escribe arriba y pulsa Intro'),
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
    if (flat) {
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

    final side = nav.wide ? 26.0 : 10.0;
    final children = <Widget>[];
    var i = 0;
    for (final (key, title, color, tasks) in groups) {
      final collapsed = _collapsed.contains(key);
      final sec = key.startsWith('sec-') ? list?.sections.where((x) => 'sec-${x.id}' == key).firstOrNull : null;
      final items = AnimatedSize(
        duration: springMs,
        curve: spring,
        alignment: Alignment.topCenter,
        child: collapsed
            ? const SizedBox(width: double.infinity)
            : Column(children: [
                for (final t in tasks)
                  Entrance(
                    key: ValueKey(t.id),
                    delay: Duration(milliseconds: (i++).clamp(0, 12) * 18),
                    child: TaskTile(task: t, showList: sel.listId == null, draggable: true, todayLabel: sel.smart != SmartList.today),
                  ),
              ]),
      );
      if (title.isEmpty) {
        children.add(items);
        continue;
      }
      Widget? trailing = sec != null
          ? PopupMenuButton<String>(
              iconSize: 16,
              padding: EdgeInsets.zero,
              icon: Icon(Ic.ellipsis, size: 16, color: tq.muted),
              onSelected: (v) {
                if (v == 'rename') renameSectionDialog(context, list!, sec);
                if (v == 'delete') s.deleteSection(list!, sec.id);
                if (v == 'up') s.moveSection(list!, list.sections.indexOf(sec), list.sections.indexOf(sec) - 1);
                if (v == 'down') s.moveSection(list!, list.sections.indexOf(sec), list.sections.indexOf(sec) + 1);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Renombrar')),
                PopupMenuItem(value: 'up', child: Text('Subir')),
                PopupMenuItem(value: 'down', child: Text('Bajar')),
                PopupMenuItem(value: 'delete', child: Text('Borrar sección')),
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
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
      children.add(DragTarget<String>(
        onWillAcceptWithDetails: (_) => sec != null || key == 'none',
        onAcceptWithDetails: (d) {
          final t = s.tasks[d.data];
          if (t != null) s.update(t, (t) => t.sectionId = sec?.id, label: 'Mover a sección');
        },
        builder: (ctx, cand, _) => AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          padding: const EdgeInsets.symmetric(vertical: Sp.md),
          decoration: BoxDecoration(
            color: cand.isNotEmpty ? C.active : Colors.transparent,
            borderRadius: BorderRadius.circular(R.sm),
            border: const Border(bottom: BorderSide(color: C.lineSoft)),
          ),
          child: nav.wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 170, child: label),
                  Expanded(child: items),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [label, const SizedBox(height: 4), items]),
        ),
      ));
    }
    return EdgeFade(child: ListView(padding: EdgeInsets.fromLTRB(side, 6, side, 120), children: children));
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar();

  @override
  Widget build(BuildContext context) {
    final nav = Nav.instance;
    final s = AppState.instance;
    final tq = Tq.of(context);
    final tasks = [for (final id in nav.selected) s.tasks[id]].whereType<Task>().toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(nav.wide ? 24 : 12, 4, nav.wide ? 24 : 12, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(color: tq.accent.withValues(alpha: .14), borderRadius: BorderRadius.circular(tq.radius)),
        child: Row(children: [
          IconButton(onPressed: nav.clearSelection, icon: const Icon(Ic.mClose)),
          Text('${tasks.length}', style: const TextStyle(fontWeight: FontWeight.w500)),
          const Spacer(),
          IconButton(
            tooltip: 'Completar',
            icon: const Icon(Ic.mCheckCircleOutline),
            onPressed: () {
              for (final t in tasks) {
                if (t.isOpen) s.complete(t);
              }
              nav.clearSelection();
            },
          ),
          IconButton(
            tooltip: 'Fecha',
            icon: const Icon(Ic.calendar),
            onPressed: () async {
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
          IconButton(
            tooltip: 'Prioridad',
            icon: const Icon(Ic.flag),
            onPressed: () async {
              final p = await pickPriority(context, null, Priority.none);
              if (p == null) return;
              s.batch('Cambiar prioridad', tasks, (t) => t.priority = p);
              nav.clearSelection();
            },
          ),
          IconButton(
            tooltip: 'Mover',
            icon: const Icon(Ic.folderInput),
            onPressed: () async {
              final l = await pickList(context);
              if (l == null) return;
              s.batch('Mover', tasks, (t) {
                t.listId = l.isEmpty ? null : l;
                t.sectionId = null;
              });
              nav.clearSelection();
            },
          ),
          IconButton(
            tooltip: 'Etiqueta',
            icon: const Icon(Ic.hash),
            onPressed: () async {
              final c = TextEditingController();
              final tag = await showDialog<String>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Añadir etiqueta'),
                  content: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
                  actions: [FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Añadir'))],
                ),
              );
              final v = tag?.trim().replaceAll('#', '').replaceAll(' ', '-');
              if (v == null || v.isEmpty) return;
              s.batch('Añadir etiqueta', tasks, (t) {
                if (!t.tags.contains(v)) t.tags = [...t.tags, v];
              });
              nav.clearSelection();
            },
          ),
          IconButton(
            tooltip: 'Fijar arriba',
            icon: const Icon(Ic.pin),
            onPressed: () {
              final pin = tasks.any((t) => !t.pinned);
              s.batch(pin ? 'Fijar' : 'Desfijar', tasks, (t) => t.pinned = pin);
              nav.clearSelection();
            },
          ),
          IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Ic.trash2, color: C.red),
            onPressed: () async {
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
            child: TextButton.icon(onPressed: () => addSectionDialog(context, list), icon: const Icon(Ic.mAdd), label: const Text('Añadir columna')),
          ),
        ),
      ],
    );
  }
}
