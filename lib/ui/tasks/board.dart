import '../../mobile/m_kit.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import '../../app/nav.dart';
import '../common.dart' show fmtTime, listColors, EdgeFade, CheckBurst, haptic, toast;
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../glyph.dart';
import '../kit.dart' show SegTabs, PillTabs, PillTab, reduceMotion, KMenu, MenuOpt, askText, PageHead, Field;
import '../color_picker.dart';
import '../lists/list_dialogs.dart';
import 'quick_add.dart';
import 'task_actions.dart';
import 'task_detail.dart';
import 'task_fx.dart';
import 'task_tile.dart' show StepDots;
import '../../app/lang.dart';
import '../motion/motion.dart' show StrikeText;

const bText = C.text;
const bMuted = C.muted;
const bFaint = C.faint;
const bLine = C.line;
const bCol = C.s1;
const bCard = C.s4;
const bCardHover = C.s6;

// La esquina de fuera es la de dentro más el hueco: así las dos curvas van a la par.
const _colPad = 8.0;
const _cardR = 12.0;

/// Abre la búsqueda de la lista en el móvil (la pide la opción «Buscar» del menú ⋮).
final openListSearch = ValueNotifier(0);

class TasksHeader extends StatefulWidget {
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
  State<TasksHeader> createState() => _TasksHeaderState();
}

class _TasksHeaderState extends State<TasksHeader> {
  late final _qc = TextEditingController(text: widget.query);

  @override
  void didUpdateWidget(TasksHeader old) {
    super.didUpdateWidget(old);
    if (widget.query.isEmpty && old.query.isNotEmpty && _qc.text.isNotEmpty) _qc.clear();
  }

  @override
  void dispose() {
    _qc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TasksHeader(:sel, :openCount, :total, :query, :onQuery, :prio, :onPrio, :onMenu, :extra) = widget;
    final s = context.watch<AppState>();
    final list = sel.listId == null ? null : s.lists[sel.listId];
    final view = s.viewOf(sel);
    final color = list?.colorValue ?? bMuted;
    final crumb = list?.folder?.isNotEmpty == true ? list!.folder! : (sel.tag != null ? tr('Tags', 'Etiquetas') : (sel.filter != null ? tr('Filters', 'Filtros') : tr('Tasks', 'Tareas')));

    final phone = MediaQuery.sizeOf(context).width < 600;
    final archive = sel.smart == SmartList.completed || sel.smart == SmartList.trash || sel.smart == SmartList.wontDo;
    if (phone) {
      return _PhoneHeader(sel: sel, openCount: openCount, query: query, onQuery: onQuery, prio: prio, onPrio: onPrio, onMenu: onMenu, extra: extra, crumb: crumb, count: archive ? total : null);
    }

    final count = '$total ${total == 1 ? tr('task', 'tarea') : tr('tasks', 'tareas')}';
    final nested = list?.folder?.isNotEmpty == true || sel.tag != null || sel.filter != null;
    final views = SizedBox(
      width: 312 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.3),
      child: SegTabs<String>(
        items: [
          ('list', tr('List', 'Lista'), Ic.list),
          ('kanban', tr('Board', 'Tablero'), Ic.columns3),
          ('timeline', tr('Timeline', 'Cronograma'), Ic.timeline),
        ],
        value: view,
        onChanged: (v) => s.setView(sel, v),
      ),
    );
    final search = Field(controller: _qc, hint: tr('Search tasks', 'Buscar tareas'), icon: Ic.search, dense: true, onChanged: widget.onQuery);
    final tools = Row(mainAxisSize: MainAxisSize.min, children: [
      _FilterButton(prio: prio, onPrio: onPrio),
      const SizedBox(width: 4),
      const Flexible(child: _SortButton()),
    ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: s.titleOf(sel),
        sub: archive ? count : (nested ? crumb.replaceAll('/', ' / ') : null),
        onMenu: onMenu,
        leading: list == null
            ? null
            : SizedBox(
                height: Fs.x3 * 1.15,
                child: Center(child: list.emoji.isNotEmpty ? Glyph(list.emoji, color: color, size: 24) : Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle))),
              ),
        actions: extra,
      ),
      if (!archive) Padding(
        padding: const EdgeInsets.fromLTRB(26, 0, 26, Sp.md),
        child: LayoutBuilder(builder: (context, c) {
          final k = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
          if (c.maxWidth >= 860 * k) {
            return Row(children: [views, const Spacer(), SizedBox(width: 200, child: search), const SizedBox(width: Sp.sm), tools]);
          }
          final few = [_FilterButton(prio: prio, onPrio: onPrio), const _SortButton(short: true)];
          if (c.maxWidth >= 640 * k) return Row(children: [views, const Spacer(), SizedBox(width: 170, child: search), const SizedBox(width: Sp.xs), ...few]);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Expanded(child: Align(alignment: Alignment.centerLeft, child: views)), ...few]),
            const SizedBox(height: Sp.sm),
            search,
          ]);
        }),
      ),
    ]);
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
    final opts = [(SortBy.smart, tr('Smart', 'Inteligente'), Ic.sparkle), (SortBy.date, tr('Date', 'Fecha'), Ic.calendar), (SortBy.priority, tr('Priority', 'Prioridad'), Ic.flag), (SortBy.title, tr('Title', 'Título'), Ic.alignLeft), (SortBy.created, tr('Created', 'Creación'), Ic.clock), (SortBy.manual, tr('Your own', 'La tuya'), Ic.layers)];
    final cur = opts.firstWhere((o) => o.$1 == s.sortBy, orElse: () => opts.first).$2;
    return KMenu<SortBy>(
      tip: tr('Sort', 'Ordenar'),
      title: tr('Sort', 'Ordenar'),
      onSelected: (v) => s.setSetting('sortBy', v.index),
      items: () => [for (final (by, label, icon) in opts) MenuOpt(by, label, icon: icon, selected: s.sortBy == by)],
      child: IgnorePointer(
        child: short
            ? MRound(Ic.arrowDownUp, tip: tr('Sort', 'Ordenar'), color: MediaQuery.sizeOf(context).width < 600 ? null : bMuted)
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

class Board extends StatefulWidget {
  const Board({super.key, required this.sel, required this.filter});
  final Sel sel;
  final bool Function(Task) filter;

  /// Las tareas del tablero columna a columna, para moverse con el teclado.
  static List<List<Task>> columns(AppState s, Sel sel, bool Function(Task) filter) {
    final list = sel.listId == null ? null : s.lists[sel.listId];
    if (list != null && list.sections.isNotEmpty && s.setting('boardBy', 'status') == 'section') {
      final open = s.tasksFor(sel).where((t) => t.isOpen && t.parentId == null).where(filter);
      final known = {for (final x in list.sections) x.id};
      return [
        [for (final t in open) if (!known.contains(t.sectionId)) t],
        for (final x in list.sections) [for (final t in open) if (t.sectionId == x.id) t],
      ];
    }
    final custom = {for (final c in _BoardState._custom(s)) c['id'] as String};
    final hidden = _BoardState._hidden(s);
    final open = s.tasksFor(sel).where((t) => t.isOpen && t.parentId == null).where(filter).toList();
    bool own(Task t) => custom.contains(t.column);
    return [
      if (!hidden.contains('todo')) [for (final t in open) if (!own(t) && s.stageOf(t) == 0) t],
      if (!hidden.contains('doing')) [for (final t in open) if (!own(t) && s.stageOf(t) == 1) t],
      for (final id in custom) [for (final t in open) if (t.column == id) t],
    ];
  }

  @override
  State<Board> createState() => _BoardState();
}

class _BoardState extends State<Board> {
  final _scroll = ScrollController();
  Sel get sel => widget.sel;
  bool Function(Task) get filter => widget.filter;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Nav>();
    final side = MediaQuery.sizeOf(context).width < 600 ? M.side : 26.0;
    final list = sel.listId == null ? null : s.lists[sel.listId];
    final bySection = list != null && list.sections.isNotEmpty && s.setting('boardBy', 'status') == 'section';
    final cols = bySection ? _sectionCols(s, list) : _statusCols(s, context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (list != null && list.sections.isNotEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(side, 4, 20, 8),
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
      Expanded(
        child: LayoutBuilder(builder: (context, box) => _ColWidth(
          scroll: _scroll,
          done: !bySection && !_hidden(s).contains('done'),
          width: ((box.maxWidth - 26 - 20 - (cols.length <= 4 ? 150 : 0)) / cols.length - 12).clamp(300, 420),
          child: EdgeFade(
          horizontal: true,
          top: 60,
          bottom: 160,
          child: ListView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.fromLTRB(side, 8, 20, 20),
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
        ))),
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
      if (st == 2 && t.isOpen) {
        finishTask(context, t);
      } else {
        s.setStage(t, st);
      }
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
        tasks: open.where((t) => s.stageOf(t) == 0).toList(),
        accept: (t) => toStage(t, 0),
        onHide: hide('todo'),
      ),
      if (!hidden.contains('doing'))
      _Column(
        sel: sel,
        title: tr('In progress', 'En curso'),
        hint: tr('What you\'re working on', 'Lo que tienes entre manos'),
        icon: Ic.timer,
        color: bText,
        tasks: open.where((t) => s.stageOf(t) == 1).toList(),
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

class _ColWidth extends InheritedWidget {
  const _ColWidth({required this.width, required this.scroll, required this.done, required super.child});
  final double width;
  final ScrollController scroll;
  final bool done;

  static bool keeps(BuildContext context) => context.getInheritedWidgetOfExactType<_ColWidth>()?.done ?? true;

  /// Llevar una ficha al borde desliza el tablero: la columna de destino puede no verse.
  static void pan(BuildContext context, double x) {
    final c = context.getInheritedWidgetOfExactType<_ColWidth>()?.scroll;
    if (c == null || !c.hasClients) return;
    final p = c.position;
    final box = p.context.storageContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final at = box.globalToLocal(Offset(x, 0)).dx;
    final push = at < 56 ? at - 56 : (at > box.size.width - 56 ? at - box.size.width + 56 : 0.0);
    if (push != 0) c.jumpTo((c.offset + push * .35).clamp(0.0, p.maxScrollExtent));
  }

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_ColWidth>()?.width ?? 300;

  @override
  bool updateShouldNotify(_ColWidth old) => old.width != width;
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

  Widget _card(BuildContext context, Task t) {
    final s = AppState.instance;
    final w = _ColWidth.of(context) - _colPad * 2;
    final card = BoardCard(key: ValueKey(t.id), task: t, stays: _ColWidth.keeps(context), showList: widget.sel.listId == null);
    final lifted = Material(color: Colors.transparent, child: SizedBox(width: w, child: TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1), duration: Mo.slow, curve: Mo.settle, builder: (_, v, child) => Transform.rotate(angle: -.02 * v, child: Transform.scale(scale: 1 + .02 * v, child: child)), child: BoardCard(task: t, lifted: true))));
    final hole = _DropHole(child: BoardCard(task: t, lifted: true));
    void move(DragUpdateDetails d) => _ColWidth.pan(context, d.globalPosition.dx);
    // Con el dedo hay que mantener pulsado: si no, no se podría deslizar la columna.
    final drag = Nav.instance.wide
        ? Draggable<String>(data: t.id, feedback: lifted, childWhenDragging: hole, onDragUpdate: move, child: card)
        : LongPressDraggable<String>(data: t.id, delay: const Duration(milliseconds: 220), onDragStarted: () => haptic(true), feedback: lifted, childWhenDragging: hole, onDragUpdate: move, child: card);
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != t.id && widget.tasks.any((x) => x.id == d.data),
      onAcceptWithDetails: (d) {
        final moved = s.tasks[d.data];
        if (moved == null) return;
        haptic(true);
        final all = [...widget.tasks];
        final down = all.indexWhere((x) => x.id == moved.id) < all.indexWhere((x) => x.id == t.id);
        final i = all.indexWhere((x) => x.id == t.id) + (down ? 1 : 0);
        if (s.sortBy != SortBy.manual) {
          s.batch(tr('Move task', 'Mover tarea'), [...all]..removeWhere((x) => x.id == moved.id)..insert(down ? i - 1 : i, moved), (() {
            var n = 0.0;
            return (Task x) => x.order = n++;
          })());
          s.setSetting('sortBy', SortBy.manual.index);
          toast(context, tr('Now in your own order', 'Ahora en tu propio orden'));
        } else {
          s.moveBefore(moved, i < all.length ? all[i] : null, all);
        }
      },
      builder: (_, cand, _) => AnimatedContainer(
        duration: Mo.fast,
        curve: Mo.ease,
        foregroundDecoration: BoxDecoration(color: cand.isEmpty ? Colors.transparent : C.active, borderRadius: BorderRadius.circular(_cardR)),
        child: drag,
      ),
    );
  }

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
        width: _ColWidth.of(context),
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.fromLTRB(_colPad, 4, _colPad, _colPad),
        decoration: BoxDecoration(color: cand.isNotEmpty ? C.s3 : bCol, borderRadius: BorderRadius.circular(_cardR + _colPad)),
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
            child: EdgeFade(top: 16, bottom: 40, child: ListView(padding: EdgeInsets.zero, children: [
              for (final t in widget.tasks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _card(context, t),
                ),
              if (widget.tasks.isEmpty)
                Container(
                  height: 64,
                  margin: const EdgeInsets.only(bottom: 8),
                  alignment: Alignment.center,
                  child: CustomPaint(
                    painter: _DashPainter(),
                    child: SizedBox.expand(child: Center(child: Text(cand.isEmpty ? tr('Drag a task here', 'Arrastra aquí una tarea') : tr('Drop it', 'Suéltala'), style: TextStyle(color: bFaint, fontSize: Fs.xs)))),
                  ),
                ),
              if (_adding)
                TapRegion(
                  onTapOutside: (_) => setState(() => _adding = false),
                  child: QuickAdd(sel: widget.sel, sectionId: widget.sectionId, compact: true, autofocus: true, onAdded: widget.onAdded),
                )
              else if (widget.canAdd)
                _AddRow(onTap: () => setState(() => _adding = true)),
            ])),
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
  const BoardCard({super.key, required this.task, this.lifted = false, this.stays = true, this.showList = false});
  final Task task;
  final bool lifted;

  /// Al completarla sigue en el tablero (vuela a «Hecho») en vez de recogerse.
  final bool stays;
  final bool showList;
  @override
  State<BoardCard> createState() => _BoardCardState();
}

class _BoardCardState extends State<BoardCard> {
  bool _h = false;
  bool _hidden = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    if (widget.lifted) return;
    TaskFx.instance.addListener(_fx);
    _closing = TaskFx.instance.closing(widget.task.id);
    final from = TaskFx.instance.takeRect(widget.task.id);
    if (from != null && !reduceMotion) {
      _hidden = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fly(from));
    }
  }

  void _fx() {
    final v = TaskFx.instance.closing(widget.task.id);
    if (mounted && v != _closing) setState(() => _closing = v);
  }

  @override
  void dispose() {
    TaskFx.instance.removeListener(_fx);
    super.dispose();
  }

  void _fly(Rect from) {
    final box = mounted ? context.findRenderObject() as RenderBox? : null;
    final overlay = mounted ? Overlay.maybeOf(context, rootOverlay: true) : null;
    final obox = overlay?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null || obox == null || !box.attached) {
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
    final nav = Nav.instance;
    final t = widget.task;
    final now = DateTime.now();
    final subs = s.subtasksOf(t.id);
    final total = t.checklist.length + subs.length;
    final doneN = t.checklist.where((c) => c.done).length + subs.where((x) => x.isDone).length;
    final done = !t.isOpen || _closing;
    final picked = nav.selected.contains(t.id);
    final on = picked || (nav.wide && nav.openTask == t.id);
    Color? dueColor;
    String? due;
    if (t.due != null) {
      final diff = calDays(dateOnly(now), dateOnly(t.due!));
      due = diff == 0
          ? tr('Today', 'Hoy')
          : diff == 1
              ? tr('Tomorrow', 'Mañana')
              : diff == -1
                  ? tr('Yesterday', 'Ayer')
                  : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!).replaceAll('.', '');
      dueColor = t.isOverdue(now) ? C.late : (diff == 0 ? bText : bMuted);
    }
    final list = widget.showList ? s.listOf(t) : null;
    final bits = <Widget>[
      if (t.priority != Priority.none) _PrioBars(t.priority),
      if (due != null) Text(t.hasTime ? '$due, ${fmtTime(t.due!)}' : due, style: TextStyle(color: dueColor, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()])),
      if (s.isBlocked(t)) Tooltip(message: tr('Blocked', 'Bloqueada'), child: const Icon(Ic.lock, size: 13, color: bMuted)),
      if (t.recurrence != null) const Icon(Ic.repeat, size: 13, color: bMuted),
      if (t.notes.isNotEmpty) const Icon(Ic.alignLeft, size: 13, color: bMuted),
      if (list != null) _Dotted(list.name, list.colorValue),
      for (final tag in t.tags.take(3)) _Dotted(tag, tagColor(tag)),
    ];
    final face = AnimatedContainer(
      duration: Mo.fast,
      padding: const EdgeInsets.fromLTRB(4, 3, 14, 13),
      decoration: BoxDecoration(
        color: on ? C.picked : (_h || widget.lifted ? bCardHover : bCard),
        borderRadius: BorderRadius.circular(_cardR),
        boxShadow: widget.lifted ? Sh.lifted : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CheckBurst(
            checked: done,
            wontDo: t.status == TaskStatus.wontDo,
            color: priorityColor(t.priority, C.dim),
            half: s.inProgress(t),
            size: 16,
            square: false,
            onTap: () => finishTask(context, t),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: done ? bFaint : bText, fontSize: Fs.md, fontWeight: FontWeight.w500, height: 1.35),
                child: StrikeText(t.title, struck: done, maxLines: 3, color: bFaint),
              ),
            ),
          ),
        ]),
        if (!done && (bits.isNotEmpty || total > 0))
          Padding(
            padding: const EdgeInsets.only(left: 34, top: 7),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Wrap(spacing: 10, runSpacing: 5, crossAxisAlignment: WrapCrossAlignment.center, children: bits)),
              if (total > 0) Padding(padding: const EdgeInsets.only(left: 12), child: StepDots(doneN, total)),
            ]),
          ),
      ]),
    );
    if (widget.lifted) return face;
    final card = Opacity(
      opacity: _hidden ? 0 : 1,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: () => nav.selecting ? nav.toggleSelected(t.id) : openTask(context, t),
          onSecondaryTapUp: (d) => showTaskMenu(context, t, d.globalPosition),
          child: face,
        ),
      ),
    );
    return TaskLeave(task: t, enabled: !widget.stays, child: CursorMark(id: t.id, r: _cardR, child: TaskSpot(id: t.id, child: card)));
  }
}

class _Dotted extends StatelessWidget {
  const _Dotted(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: bMuted, fontSize: Fs.xs, fontWeight: FontWeight.w500))),
      ]);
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
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 3,
            height: 5.0 + i * 3,
            margin: const EdgeInsets.only(right: 1.5),
            decoration: BoxDecoration(color: i < n ? c : C.ghost, borderRadius: BorderRadius.circular(1)),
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

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), const Radius.circular(_cardR)));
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
  const _PhoneHeader({required this.sel, required this.openCount, required this.query, required this.onQuery, required this.prio, required this.onPrio, required this.onMenu, required this.extra, required this.crumb, this.count});
  final int? count;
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
      if (w.count != null) (w.count == 1 ? tr('1 task', '1 tarea') : tr('${w.count} tasks', '${w.count} tareas')) else if (w.crumb != tr('Tasks', 'Tareas')) w.crumb else w.openCount == 0 ? tr('All caught up', 'Al día') : (w.openCount == 1 ? tr('1 pending', '1 pendiente') : tr('${w.openCount} pending', '${w.openCount} pendientes')),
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
        if (w.count == null) const SizedBox(height: Sp.md),
        if (w.count == null) Row(children: [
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
