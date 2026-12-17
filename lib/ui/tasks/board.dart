import '../../mobile/m_kit.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import '../common.dart' show fmtTime, listColors, EdgeFade;
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../glyph.dart';
import '../kit.dart' show SegTabs, PillTabs, PillTab, reduceMotion, KMenu, MenuOpt, askText, touchUI;
import '../color_picker.dart';
import '../lists/list_dialogs.dart';
import 'quick_add.dart';
import 'task_detail.dart';
import '../../app/lang.dart';
import '../motion/motion.dart' show StrikeText;

const bText = C.text;
const bMuted = C.muted;
const bFaint = C.faint;
const bLine = C.line;
const bCol = C.s1;
const bCard = C.s4;
const bCardHover = C.s6;

/// Abre la búsqueda de la lista en el móvil (la pide la opción «Buscar» del menú ⋮).
final openListSearch = ValueNotifier(0);

String shortId(Task t) => 'TQ-${t.id.replaceAll('-', '').substring(0, 4).toUpperCase()}';

class TasksHeader extends StatelessWidget {
  const TasksHeader({
    super.key,
    required this.sel,
    required this.openCount,
    required this.query,
    required this.onQuery,
    required this.prio,
    required this.onPrio,
    this.onMenu,
    this.extra = const [],
    this.total = 0,
  });
  final Sel sel;
  final int openCount;
  final int total;
  final String query;
  final ValueChanged<String> onQuery;
  final Priority? prio;
  final ValueChanged<Priority?> onPrio;
  final VoidCallback? onMenu;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = sel.listId == null ? null : s.lists[sel.listId];
    final view = s.viewOf(sel);
    final color = list?.colorValue ?? bMuted;
    final crumb = list?.folder?.isNotEmpty == true ? list!.folder! : (sel.tag != null ? tr('Tags', 'Etiquetas') : (sel.filter != null ? tr('Filters', 'Filtros') : tr('Tasks', 'Tareas')));

    Widget tab(String label, IconData icon, bool on, VoidCallback onTap) => _Tab(label: label, icon: icon, on: on, onTap: onTap);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final archive = sel.smart == SmartList.completed || sel.smart == SmartList.trash || sel.smart == SmartList.wontDo;
    final double l = phone ? 16 : 28;
    final double r = phone ? 12 : 20;

    if (phone) {
      return _PhoneHeader(sel: sel, openCount: openCount, query: query, onQuery: onQuery, prio: prio, onPrio: onPrio, onMenu: onMenu, extra: extra, crumb: crumb);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(l, phone ? 12 : 18, r, 0),
        child: Row(children: [
          if (onMenu != null) ...[MenuDots(onTap: onMenu), const SizedBox(width: 4)],
          Text(crumb, style: const TextStyle(color: bMuted, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('/', style: TextStyle(color: bFaint, fontSize: Fs.sm))),
          Flexible(
            child: Text(s.titleOf(sel),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: bText, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
          ),
        ]),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(l, phone ? 14 : 18, r, 0),
        child: Row(children: [
          list != null && list.emoji.isNotEmpty
              ? Glyph(list.emoji, color: color, size: 22)
              : Icon(sel.tag != null ? Ic.hash : (sel.filter != null ? Ic.funnel : Ic.squareCheckBig), size: 22, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Row(children: [
          Flexible(
            child: Text(s.titleOf(sel),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: bText, fontSize: Fs.xl, fontWeight: FontWeight.w600, letterSpacing: -.4)),
          ),
          if (!archive || total > 0) ...[
          const SizedBox(width: 12),
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(color: C.hover, borderRadius: BorderRadius.circular(R.xs), border: Border.all(color: C.line)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 6, height: 6, decoration: BoxDecoration(color: archive ? C.faint : (openCount == 0 ? C.green : C.blue), shape: BoxShape.circle)),
              const SizedBox(width: 7),
              Text(archive ? '$total ${total == 1 ? tr('task', 'tarea') : tr('tasks', 'tareas')}' : (openCount == 0 ? tr('All caught up', 'Al día') : tr('$openCount open', '$openCount abiertas')),
                  style: const TextStyle(color: C.text2, fontSize: Fs.xs, height: 1, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
          ),
          ],
            ]),
          ),
          ...extra,
        ]),
      ),
      const SizedBox(height: Sp.md + 2),
      Stack(alignment: Alignment.bottomLeft, children: [
      Container(height: 1, color: C.lineSoft),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: phone ? 8 : 20),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
          tab(tr('List', 'Lista'), Ic.list, view == 'list', () => s.setView(sel, 'list')),
          tab(tr('Board', 'Tablero'), Ic.columns3, view == 'kanban', () => s.setView(sel, 'kanban')),
          tab(tr('Timeline', 'Cronograma'), Ic.timeline, view == 'timeline', () => s.setView(sel, 'timeline')),
          if (list != null)
            _Tab(label: tr('Section', 'Sección'), icon: Ic.plus, on: false, faint: true, onTap: () => addSectionDialog(context, list)),
        ]),
        ),
      ),
      ]),
      Padding(
        padding: EdgeInsets.fromLTRB(l, 12, r, 6),
        child: Row(children: [
          Flexible(
            flex: phone ? 3 : 1,
            child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: ShadInput(
              initialValue: query,
              placeholder: Text(phone ? tr('Search', 'Buscar') : tr('Search tasks', 'Buscar tareas'), maxLines: 1, style: const TextStyle(fontSize: Fs.sm)),
              leading: const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Ic.search, size: 14, color: bMuted)),
              style: const TextStyle(fontSize: Fs.sm, color: bText),
              onChanged: onQuery,
            ),
          ),
          ),
          const SizedBox(width: 8),
          _FilterButton(prio: prio, onPrio: onPrio),
          const SizedBox(width: 4),
          if (phone) const _SortButton(short: true) else Flexible(child: const _SortButton()),
        ]),
      ),
    ]);
  }
}

class _Tab extends StatefulWidget {
  const _Tab({required this.label, required this.icon, required this.on, required this.onTap, this.faint = false});
  final String label;
  final IconData icon;
  final bool on;
  final bool faint;
  final VoidCallback onTap;
  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.on ? bText : (_h ? bText : (widget.faint ? bFaint : bMuted));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: Mo.fast,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          margin: const EdgeInsets.only(right: 4),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: widget.on ? C.text : Colors.transparent, width: 1.5)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(widget.on ? widget.icon : widget.icon, size: 15, color: c),
            const SizedBox(width: 6),
            Text(widget.label, style: TextStyle(color: c, fontSize: Fs.sm, height: 1, fontWeight: widget.on ? FontWeight.w600 : FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.prio, required this.onPrio, this.round = false});
  final bool round;
  final Priority? prio;
  final ValueChanged<Priority?> onPrio;

  @override
  Widget build(BuildContext context) {
    return KMenu<int>(
      tip: tr('Filter by priority', 'Filtrar por prioridad'),
      title: tr('Filter by priority', 'Filtrar por prioridad'),
      onSelected: (i) => onPrio(i < 0 ? null : Priority.values[i]),
      items: () => [
        MenuOpt(-1, tr('All', 'Todas'), icon: Ic.list, selected: prio == null),
        for (final (i, p) in [Priority.high, Priority.medium, Priority.low, Priority.none].indexed)
          MenuOpt(p.index, priorityNames[p]!, icon: Ic.flag, color: priorityColor(p, bMuted), selected: prio == p, divider: i == 0),
      ],
      child: IgnorePointer(
        child: round
            ? MRound(Ic.slidersHorizontal, tip: tr('Filter', 'Filtro'), fill: prio == null ? null : M.card2, color: prio == null ? null : priorityColor(prio!, bMuted))
            : ShadButton.ghost(
          size: ShadButtonSize.sm,
          leading: Icon(Ic.slidersHorizontal, size: 14, color: prio == null ? bMuted : bText),
          onPressed: () {},
          child: Text(prio == null ? tr('Filter', 'Filtro') : priorityNames[prio]!, style: TextStyle(fontSize: Fs.sm, color: prio == null ? bMuted : bText, fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton({this.short = false});
  final bool short;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final opts = [(SortBy.smart, tr('Smart', 'Inteligente'), Ic.sparkle), (SortBy.date, tr('Date', 'Fecha'), Ic.calendar), (SortBy.priority, tr('Priority', 'Prioridad'), Ic.flag), (SortBy.title, tr('Title', 'Título'), Ic.alignLeft), (SortBy.created, tr('Created', 'Creación'), Ic.clock)];
    final cur = opts.firstWhere((o) => o.$1 == s.sortBy, orElse: () => opts.first).$2;
    return KMenu<SortBy>(
      tip: tr('Sort', 'Ordenar'),
      title: tr('Sort', 'Ordenar'),
      onSelected: (v) => s.setSetting('sortBy', v.index),
      items: () => [for (final (by, label, icon) in opts) MenuOpt(by, label, icon: icon, selected: s.sortBy == by)],
      child: IgnorePointer(
        child: short
            ? MRound(Ic.arrowDownUp, tip: tr('Sort', 'Ordenar'))
            : ShadButton.ghost(
          size: ShadButtonSize.sm,
          leading: const Icon(Ic.arrowDownUp, size: 14, color: bMuted),
          onPressed: () {},
          child: short ? const SizedBox.shrink() : Flexible(child: Text(tr('Order: $cur', 'Orden: $cur'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: bMuted, fontWeight: FontWeight.w500))),
        ),
      ),
    );
  }
}

class Board extends StatelessWidget {
  const Board({super.key, required this.sel, required this.filter});
  final Sel sel;
  final bool Function(Task) filter;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = sel.listId == null ? null : s.lists[sel.listId];
    final bySection = list != null && list.sections.isNotEmpty && s.setting('boardBy', 'status') == 'section';
    final cols = bySection ? _sectionCols(s, list) : _statusCols(s, context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (list != null && list.sections.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 4, 20, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 280,
              child: SegTabs<String>(
                dense: true,
                items: [('status', tr('By status', 'Por estado'), Ic.circleDashed), ('section', tr('By section', 'Por sección'), Ic.columns3)],
                value: bySection ? 'section' : 'status',
                onChanged: (v) => s.setSetting('boardBy', v),
              ),
            ),
          ),
        ),
      // Como Próximos: la columna que no cabe se apaga hacia el borde en vez de cortarse en seco.
      Expanded(
        child: EdgeFade(
          horizontal: true,
          top: 60,
          bottom: 160,
          child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(28, 8, 20, 20),
          children: [
            ...cols,
            Align(
              alignment: Alignment.topLeft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                ShadButton.ghost(
                  size: ShadButtonSize.sm,
                  leading: const Icon(Ic.plus, size: 14, color: bMuted),
                  onPressed: () => bySection ? addSectionDialog(context, list) : _newCol(context, s),
                  child: Text(tr('Add column', 'Añadir columna'), style: TextStyle(fontSize: Fs.sm, color: bMuted)),
                ),
                if (!bySection)
                  for (final k in _hidden(s))
                    ShadButton.ghost(
                      size: ShadButtonSize.sm,
                      leading: const Icon(Ic.eye, size: 14, color: bFaint),
                      onPressed: () => s.setSetting('boardHidden', [for (final x in _hidden(s)) if (x != k) x]),
                      child: Text(tr('Show "${_builtinName[k]}"', 'Mostrar «${_builtinName[k]}»'), style: const TextStyle(fontSize: Fs.xs, color: bFaint)),
                    ),
              ]),
            ),
          ],
        ),
        ),
      ),
    ]);
  }

  static final _builtinName = {'todo': tr('To do', 'Por hacer'), 'doing': tr('In progress', 'En curso'), 'done': tr('Done', 'Hecho')};

  static List<String> _hidden(AppState s) => [for (final x in s.setting<List>('boardHidden', const [])) x as String];

  static List<Map<String, dynamic>> _custom(AppState s) => [for (final x in s.setting<List>('boardCols', const [])) Map<String, dynamic>.from(x as Map)];

  Future<void> _newCol(BuildContext context, AppState s, {Map<String, dynamic>? edit}) async {
    final name = await askText(context, edit == null ? tr('New column', 'Nueva columna') : tr('Rename', 'Cambiar nombre'), initial: edit?['name'] as String? ?? '', hint: tr('Review, Waiting, SEO…', 'Revisión, Esperando, SEO…'), ok: edit == null ? tr('Create column', 'Crear columna') : tr('Save', 'Guardar'));
    if (name == null || name.trim().isEmpty) return;
    final cols = _custom(s);
    if (edit == null) {
      cols.add({'id': newId(), 'name': name.trim(), 'color': listColors[cols.length % listColors.length]});
    } else {
      for (final c in cols) {
        if (c['id'] == edit['id']) c['name'] = name.trim();
      }
    }
    s.setSetting('boardCols', cols);
  }

  List<Widget> _statusCols(AppState s, BuildContext context) {
    final all = s.tasksFor(sel).where((t) => !t.inTrash && t.parentId == null).where(filter).toList();
    final custom = _custom(s);
    final ids = {for (final c in custom) c['id'] as String};
    final hidden = _hidden(s);
    final open = all.where((t) => t.isOpen && (t.column == null || !ids.contains(t.column)));
    final since = addDays(DateTime.now(), -14);
    final done = all.where((t) => t.isDone && (t.completedAt?.isAfter(since) ?? false)).toList()
      ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
    void toStage(Task t, int st) {
      if (t.column != null) s.update(t, (x) => x.column = null, label: tr('Move column', 'Mover columna'));
      s.setStage(t, st);
    }

    void toCustom(Task t, String id) {
      if (!t.isOpen) s.setStage(t, 0);
      s.update(t, (x) => x.column = id, label: tr('Move column', 'Mover columna'));
    }

    VoidCallback hide(String k) => () => s.setSetting('boardHidden', [...hidden, k]);
    return [
      if (!hidden.contains('todo'))
      _Column(
        sel: sel,
        title: tr('To do', 'Por hacer'),
        hint: tr('What\'s next to start', 'Lo que toca empezar'),
        icon: Ic.circleDashed,
        color: bMuted,
        tasks: open.where((t) => t.stage == 0).toList(),
        accept: (t) => toStage(t, 0),
        onHide: hide('todo'),
      ),
      if (!hidden.contains('doing'))
      _Column(
        sel: sel,
        title: tr('In progress', 'En curso'),
        hint: tr('What you\'re working on', 'Lo que tienes entre manos'),
        icon: Ic.timer,
        color: C.amber,
        tasks: open.where((t) => t.stage == 1).toList(),
        accept: (t) => toStage(t, 1),
        onAdded: (t) => s.setStage(t, 1),
        onHide: hide('doing'),
      ),
      for (final c in custom)
        _Column(
          sel: sel,
          title: c['name'] as String? ?? tr('Column', 'Columna'),
          icon: Ic.mRadioButtonUnchecked,
          color: Color((c['color'] as num?)?.toInt() ?? 0xFF8A8A90),
          tasks: all.where((t) => t.isOpen && t.column == c['id']).toList(),
          accept: (t) => toCustom(t, c['id'] as String),
          onAdded: (t) => s.update(t, (x) => x.column = c['id'] as String, label: tr('Move column', 'Mover columna')),
          onRename: () => _newCol(context, s, edit: c),
          onColor: (v) => s.setSetting('boardCols', [for (final x in custom) x['id'] == c['id'] ? {...x, 'color': v} : x]),
          onDelete: () {
            for (final t in all.where((t) => t.column == c['id'])) {
              s.update(t, (x) => x.column = null, label: tr('Delete column', 'Borrar columna'));
            }
            s.setSetting('boardCols', [for (final x in custom) if (x['id'] != c['id']) x]);
          },
        ),
      if (!hidden.contains('done'))
      _Column(
        sel: sel,
        title: tr('Done', 'Hecho'),
        hint: tr('Finished in the last two weeks', 'Terminado estas dos semanas'),
        icon: Ic.circleCheck,
        color: C.green,
        tasks: done,
        accept: (t) => toStage(t, 2),
        canAdd: false,
        onHide: hide('done'),
      ),
    ];
  }

  List<Widget> _sectionCols(AppState s, TaskList list) {
    final tasks = s.tasksFor(Sel.list(list.id)).where((t) => t.isOpen && t.parentId == null).where(filter).toList();
    final known = list.sections.map((x) => x.id).toSet();
    final loose = tasks.where((t) => t.sectionId == null || !known.contains(t.sectionId)).toList();
    void move(Task t, String? id) {
      if (t.sectionId != id) s.update(t, (t) => t.sectionId = id, label: tr('Move column', 'Mover columna'));
    }

    return [
      if (loose.isNotEmpty)
        _Column(sel: Sel.list(list.id), title: tr('No section', 'Sin sección'), icon: Ic.circleDashed, color: bMuted, tasks: loose, accept: (t) => move(t, null)),
      for (final sec in list.sections)
        _Column(
          sel: Sel.list(list.id),
          sectionId: sec.id,
          title: sec.name,
          icon: Ic.mRadioButtonUnchecked,
          color: bMuted,
          tasks: tasks.where((t) => t.sectionId == sec.id).toList(),
          accept: (t) => move(t, sec.id),
          onDelete: () => s.updateList(list, (l) => l.sections.removeWhere((x) => x.id == sec.id)),
        ),
    ];
  }
}

class _Column extends StatefulWidget {
  const _Column({
    required this.sel,
    required this.title,
    required this.icon,
    required this.color,
    required this.tasks,
    required this.accept,
    this.hint,
    this.sectionId,
    this.onAdded,
    this.onDelete,
    this.onHide,
    this.onRename,
    this.onColor,
    this.canAdd = true,
  });
  final VoidCallback? onHide;
  final VoidCallback? onRename;
  final ValueChanged<int>? onColor;
  final Sel sel;
  final String title;
  final String? hint;
  final IconData icon;
  final Color color;
  final List<Task> tasks;
  final void Function(Task) accept;
  final String? sectionId;
  final void Function(Task)? onAdded;
  final VoidCallback? onDelete;
  final bool canAdd;
  @override
  State<_Column> createState() => _ColumnState();
}

class _ColumnState extends State<_Column> {
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => !widget.tasks.any((t) => t.id == d.data),
      onAcceptWithDetails: (d) {
        final t = s.tasks[d.data];
        if (t != null) widget.accept(t);
      },
      builder: (ctx, cand, _) => AnimatedContainer(
        duration: Mo.fast,
        width: 300,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        decoration: BoxDecoration(
          color: cand.isNotEmpty ? C.s2 : bCol,
          borderRadius: BorderRadius.circular(R.md),
          border: Border.all(color: cand.isNotEmpty ? widget.color.withValues(alpha: .45) : bLine),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 42,
            child: Row(children: [
              const SizedBox(width: 6),
              Icon(widget.icon, size: 15, color: widget.color),
              const SizedBox(width: 8),
              Expanded(
                child: Row(children: [
                  Flexible(
                    child: Text(widget.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: bText, fontSize: Fs.sm, height: 1, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    height: 18,
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: C.active, borderRadius: BorderRadius.circular(R.xs)),
                    child: Text('${widget.tasks.length}',
                        style: const TextStyle(color: C.muted, fontSize: Fs.xxs, height: 1, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
                  ),
                ]),
              ),
              if (widget.canAdd) _Mini(Ic.plus, () => setState(() => _adding = true)),
              if (widget.onDelete != null || widget.onHide != null)
                KMenu<String>(
                  tip: tr('Column', 'Columna'),
                  onSelected: (v) async {
                    if (v == 'delete') widget.onDelete!();
                    if (v == 'hide') widget.onHide!();
                    if (v == 'rename') widget.onRename!();
                    if (v == 'color') {
                      final c = await pickColorSq(context, widget.color.toARGB32());
                      if (c != null) widget.onColor!(c);
                    }
                  },
                  items: () => [
                    if (widget.onRename != null) MenuOpt('rename', tr('Rename', 'Cambiar nombre'), icon: Ic.pencil),
                    if (widget.onColor != null) MenuOpt('color', tr('Change color', 'Cambiar color'), icon: Ic.palette),
                    if (widget.onHide != null) MenuOpt('hide', tr('Hide column', 'Ocultar columna'), icon: Ic.eyeOff),
                    if (widget.onDelete != null) MenuOpt('delete', tr('Delete column', 'Borrar columna'), icon: Ic.trash2, danger: true, divider: true),
                  ],
                  child: const _Mini(Ic.ellipsis, null),
                ),
            ]),
          ),
          if (widget.hint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              child: Text(widget.hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: bFaint, fontSize: Fs.xs)),
            ),
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              for (final t in widget.tasks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Draggable<String>(
                    data: t.id,
                    feedback: Material(color: Colors.transparent, child: SizedBox(width: 282, child: Transform.rotate(angle: -.02, child: BoardCard(task: t, lifted: true)))),
                    childWhenDragging: _DropHole(child: BoardCard(task: t)),
                    child: BoardCard(task: t),
                  ),
                ),
              if (widget.tasks.isEmpty && !widget.canAdd)
                Container(
                  height: 64,
                  margin: const EdgeInsets.only(bottom: 8),
                  alignment: Alignment.center,
                  child: CustomPaint(
                    painter: _DashPainter(),
                    child: SizedBox.expand(child: Center(child: Text(tr('Drag here', 'Arrastra aquí'), style: TextStyle(color: bFaint, fontSize: Fs.xs)))),
                  ),
                ),
              if (_adding)
                TapRegion(
                  onTapOutside: (_) => setState(() => _adding = false),
                  child: QuickAdd(sel: widget.sel, sectionId: widget.sectionId, compact: true, autofocus: true, onAdded: widget.onAdded),
                )
              else if (widget.canAdd)
                _AddRow(onTap: () => setState(() => _adding = true)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _AddRow extends StatefulWidget {
  const _AddRow({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_AddRow> createState() => _AddRowState();
}

class _AddRowState extends State<_AddRow> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: _h ? C.hover : Colors.transparent, borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              Icon(Ic.plus, size: 14, color: _h ? bText : bMuted),
              const SizedBox(width: 8),
              Text(tr('Add task', 'Añadir tarea'), style: TextStyle(color: _h ? bText : bMuted, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
            ]),
          ),
        ),
      );
}

class _Mini extends StatefulWidget {
  const _Mini(this.icon, this.onTap);
  final IconData icon;
  final VoidCallback? onTap;
  @override
  State<_Mini> createState() => _MiniState();
}

class _MiniState extends State<_Mini> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: _h ? C.active : Colors.transparent, borderRadius: BorderRadius.circular(7)),
            child: Icon(widget.icon, size: 14, color: _h ? bText : bMuted),
          ),
        ),
      );
}

class BoardCard extends StatefulWidget {
  const BoardCard({super.key, required this.task, this.lifted = false});
  final Task task;
  final bool lifted;
  @override
  State<BoardCard> createState() => _BoardCardState();
}

class _BoardCardState extends State<BoardCard> {
  bool _h = false;

  static final Map<String, Rect> _from = {};
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    final from = widget.lifted ? null : _from.remove(widget.task.id);
    if (from != null && !reduceMotion) {
      _hidden = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fly(from));
    }
  }

  void _fly(Rect from) {
    final box = context.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final obox = overlay?.context.findRenderObject() as RenderBox?;
    if (!mounted || box == null || overlay == null || obox == null || !box.attached) {
      if (mounted) setState(() => _hidden = false);
      return;
    }
    final to = obox.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
    final start = obox.globalToLocal(from.topLeft) & from.size;
    late OverlayEntry e;
    e = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 460),
          curve: Mo.settle,
          onEnd: () {
            e.remove();
            if (mounted) setState(() => _hidden = false);
          },
          builder: (_, v, _) {
            final r = Rect.lerp(start, to, v)!;
            final lift = sin(v * pi);
            return Stack(children: [
              Positioned(
                left: r.left,
                top: r.top - 18 * lift,
                width: r.width,
                child: Transform.scale(scale: 1 + .04 * lift, child: Material(color: Colors.transparent, child: BoardCard(task: widget.task, lifted: true))),
              ),
            ]);
          },
        ),
      ),
    );
    overlay.insert(e);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final t = widget.task;
    final now = DateTime.now();
    final subs = s.subtasksOf(t.id);
    final total = t.checklist.length + subs.length;
    final doneN = t.checklist.where((c) => c.done).length + subs.where((x) => x.isDone).length;
    Color? dueColor;
    String? due;
    if (t.due != null) {
      final diff = dateOnly(t.due!).difference(dateOnly(now)).inDays;
      due = diff == 0
          ? tr('Today', 'Hoy')
          : diff == 1
              ? tr('Tomorrow', 'Mañana')
              : diff == -1
                  ? tr('Yesterday', 'Ayer')
                  : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!);
      dueColor = diff < 0 ? C.red : (diff == 0 ? C.amber : bMuted);
    }
    return Opacity(
      opacity: _hidden ? 0 : 1,
      child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: () => openTask(context, t),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            color: _h || widget.lifted ? bCardHover : bCard,
            borderRadius: BorderRadius.circular(R.sm + 2),
            border: Border.all(color: _h || widget.lifted ? C.lineStrong : bLine),
            boxShadow: widget.lifted ? Sh.lifted : null,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (t.tags.isNotEmpty) ...[
              Wrap(spacing: 5, runSpacing: 5, children: [
                for (final tag in t.tags.take(3))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: bLine), color: C.hover),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 6, height: 6, decoration: BoxDecoration(color: tagColor(tag), shape: BoxShape.circle)),
                      const SizedBox(width: 5),
                      Text(tag, style: const TextStyle(color: C.text2, fontSize: Fs.xxs, fontWeight: FontWeight.w500)),
                    ]),
                  ),
              ]),
              const SizedBox(height: 9),
            ],
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  final box = context.findRenderObject() as RenderBox?;
                  if (box != null && box.attached) {
                    _from[t.id] = box.localToGlobal(Offset.zero) & box.size;
                    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) => _from.remove(t.id)));
                  }
                  s.toggle(t);
                },
                child: Padding(
                  padding: const EdgeInsets.only(top: 2, right: 9),
                  child: Container(
                    width: 15,
                    height: 15,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: t.isDone ? C.green : null,
                      border: t.isDone ? null : Border.all(color: priorityColor(t.priority, C.dim), width: 1.5),
                    ),
                    child: t.isDone
                        ? const Icon(Ic.check, size: 10, color: C.s1)
                        : t.stage == 1
                            ? CustomPaint(painter: _HalfPainter(priorityColor(t.priority, C.muted)))
                            : null,
                  ),
                ),
              ),
              Expanded(
                child: DefaultTextStyle.merge(style: TextStyle(color: t.isDone ? bMuted : bText, fontSize: Fs.sm + .5, fontWeight: FontWeight.w500, height: 1.4), child: StrikeText(t.title, struck: t.isDone, maxLines: 3, color: bFaint)),
              ),
            ]),
            if (total > 0) ...[
              const SizedBox(height: 10),
              Row(children: [
                const Icon(Ic.listChecks, size: 13, color: bMuted),
                const SizedBox(width: 6),
                Text('$doneN/$total', style: const TextStyle(color: bMuted, fontSize: Fs.xs, fontFeatures: [FontFeature.tabularFigures()])),
                const SizedBox(width: 10),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(value: total == 0 ? 0 : doneN / total, minHeight: 3, backgroundColor: C.s7, color: C.blue),
                  ),
                ),
              ]),
            ],
            // Pie: solo lo que dice algo. Sin prioridad no se pintan barras vacías, y en el móvil el código TQ-… sobra.
            Builder(builder: (context) {
              final bits = <Widget>[
                if (!touchUI(context)) Text(shortId(t), style: const TextStyle(fontFamily: 'GeistMono', color: bFaint, fontSize: Fs.xxs)),
                if (t.priority != Priority.none) _PrioBars(t.priority),
                if (due != null && !t.isDone)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Ic.calendar, size: 13, color: dueColor),
                    const SizedBox(width: 5),
                    Text(t.hasTime ? '$due, ${fmtTime(t.due!)}' : due, style: TextStyle(color: dueColor, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
                  ]),
                if (t.recurrence != null) const Icon(Ic.repeat, size: 13, color: bMuted),
              ];
              if (bits.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(children: [for (final (i, b) in bits.indexed) ...[if (i > 0) const SizedBox(width: 10), b]]),
              );
            }),
          ]),
        ),
      ),
    ),
    );
  }
}

class _PrioBars extends StatelessWidget {
  const _PrioBars(this.p);
  final Priority p;
  @override
  Widget build(BuildContext context) {
    final n = switch (p) {
      Priority.high => 3,
      Priority.medium => 2,
      Priority.low => 1,
      Priority.none => 0,
    };
    final c = p == Priority.high ? C.red : C.text2;
    return Tooltip(
      message: priorityNames[p]!,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 3,
            height: 5.0 + i * 3,
            margin: const EdgeInsets.only(right: 1.5),
            decoration: BoxDecoration(color: i < n ? c : C.s6, borderRadius: BorderRadius.circular(1)),
          ),
      ]),
    );
  }
}

class _DropHole extends StatelessWidget {
  const _DropHole({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _DashPainter(),
        child: Opacity(opacity: 0, child: child),
      );
}

class _HalfPainter extends CustomPainter {
  _HalfPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.shortestSide / 2 - 2.5);
    canvas.drawArc(r, -1.5708, 3.1416, true, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_HalfPainter o) => o.color != color;
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), const Radius.circular(R.sm + 2)));
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = C.lineStrong;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => false;
}

class _PhoneHeader extends StatefulWidget {
  const _PhoneHeader({required this.sel, required this.openCount, required this.query, required this.onQuery, required this.prio, required this.onPrio, required this.onMenu, required this.extra, required this.crumb});
  final Sel sel;
  final int openCount;
  final String query;
  final ValueChanged<String> onQuery;
  final Priority? prio;
  final ValueChanged<Priority?> onPrio;
  final VoidCallback? onMenu;
  final List<Widget> extra;
  final String crumb;

  @override
  State<_PhoneHeader> createState() => _PhoneHeaderState();
}

class _PhoneHeaderState extends State<_PhoneHeader> {
  late bool _search = widget.query.isNotEmpty;

  void _open() => setState(() => _search = true);

  @override
  void initState() {
    super.initState();
    openListSearch.addListener(_open);
  }

  @override
  void dispose() {
    openListSearch.removeListener(_open);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final s = context.watch<AppState>();
    final sel = w.sel;
    final list = sel.listId == null ? null : s.lists[sel.listId];
    final view = s.viewOf(sel);
    final sub = [
      if (w.crumb != 'Tareas') w.crumb,
      w.openCount == 0 ? tr('All caught up', 'Al día') : (w.openCount == 1 ? tr('1 pending', '1 pendiente') : tr('${w.openCount} pending', '${w.openCount} pendientes')),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, Sp.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (w.onMenu != null) ...[MenuDots(onTap: w.onMenu), const SizedBox(width: Sp.md)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const SizedBox(height: M.titleNudge), 
                // El icono de la lista va en la misma línea que el título, centrado con él; el subtítulo empieza bajo el icono.
                SizedBox(height: Fs.x3 * 1.1, child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (list != null && list.emoji.isNotEmpty) ...[Glyph(list.emoji, color: list.colorValue, size: 24), const SizedBox(width: 10)],
                    Text(s.titleOf(sel), maxLines: 1, softWrap: false, style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                  ]),
                )),
                const SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
              ]),
            ),
            // Arriba solo el menú, el título y sus opciones: así un nombre largo no aprieta la cabecera.
            // La búsqueda se abre desde ⋮ y se cierra con la X de su propia caja.
            for (final e in w.extra) ...[const SizedBox(width: 6), e],
          ]),
        ),
        AnimatedSize(
          duration: MMo.enter,
          curve: MMo.ease,
          alignment: Alignment.topCenter,
          child: !_search
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: Sp.md),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.only(left: 14, right: 6),
                    decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(22)),
                    child: Row(children: [
                      const Icon(Ic.search, size: 18, color: C.faint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey(_search),
                          initialValue: w.query,
                          autofocus: w.query.isEmpty,
                          onChanged: w.onQuery,
                          style: const TextStyle(fontSize: Fs.base, color: C.text),
                          decoration: InputDecoration(isCollapsed: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, hintText: tr('Search the list', 'Buscar en la lista'), hintStyle: TextStyle(fontSize: Fs.base, color: C.faint)),
                        ),
                      ),
                      MPress(
                        radius: 999,
                        onTap: () {
                          setState(() => _search = false);
                          w.onQuery('');
                        },
                        child: Semantics(
                          button: true,
                          label: tr('Close search', 'Cerrar búsqueda'),
                          child: const SizedBox(width: 32, height: 32, child: Icon(Ic.mClose, size: 18, color: C.muted)),
                        ),
                      ),
                    ]),
                  ),
                ),
        ),
        const SizedBox(height: Sp.md),
        Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: PillTabs<String>(
                height: 44,
                items: [
                  PillTab('list', tr('List', 'Lista'), Ic.list),
                  PillTab('kanban', tr('Board', 'Tablero'), Ic.columns3),
                  PillTab('timeline', tr('Timeline', 'Cronograma'), Ic.timeline),
                ],
                value: view == 'kanban' || view == 'timeline' ? view : 'list',
                onChanged: (v) => s.setView(sel, v),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _FilterButton(prio: w.prio, onPrio: w.onPrio, round: true),
          const SizedBox(width: 6),
          const _SortButton(short: true),
        ]),
      ]),
    );
  }
}
