import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart' show priorityColor;
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart' show CheckBurst, EdgeFade, Entrance, haptic;
import 'package:intl/intl.dart';
import '../../mobile/m_kit.dart' show M, MRound;
import '../kit.dart';
import '../tasks/task_tile.dart';
import '../tasks/task_actions.dart';
import '../tasks/task_detail.dart' show openTask;
import '../tasks/task_fx.dart';
import '../motion/motion.dart' show StrikeText;
import '../today/day_sentence.dart';
import '../common.dart' show fmtTime;
import '../../app/lang.dart';

class _Quad {
  const _Quad(this.n, this.title, this.hint, this.color, this.imp, this.urg, this.icon);
  final int n;
  final String title;
  final String hint;
  final Color color;
  final bool imp;
  final bool urg;
  final IconData icon;
}

final _quads = [
  _Quad(1, tr('Do it now', 'Hazlo ya'), tr('Urgent and important', 'Urgente e importante'), C.late, true, true, Ic.clockAlert),
  _Quad(2, tr('Schedule it', 'Planifícalo'), tr('Important, not urgent', 'Importante, no urgente'), C.blue, true, false, Ic.calendar),
  _Quad(3, tr('Delegate it', 'Delégalo'), tr('Urgent, not important', 'Urgente, no importante'), C.amber, false, true, Ic.send),
  _Quad(4, tr('Drop it', 'Déjalo'), tr('Neither urgent nor important', 'Ni urgente ni importante'), C.slate, false, false, Ic.archive),
];

class MatrixView extends StatelessWidget {
  const MatrixView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  static int get _days => AppState.instance.setting('mxUrgentDays', 1);
  static int get _minPrio => AppState.instance.setting('mxImportant', 2);
  static List<String> get _lists => [for (final v in AppState.instance.setting<List>('mxLists', const [])) v as String];

  static bool urgent(Task t, DateTime today) => t.due != null && !dateOnly(t.due!).isAfter(addDays(today, _days));
  static bool important(Task t) => t.priority.index >= _minPrio;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final wide = Nav.instance.wide;
    final today = dateOnly(DateTime.now());
    final scope = _lists;
    final open = s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && (scope.isEmpty || scope.contains(t.listId ?? '')) && !(t.parentId != null && (s.tasks[t.parentId]?.isOpen ?? false))).toList()
      ..sort(s.compareFor(SortBy.smart));
    List<Task> items(_Quad q) => open.where((t) => important(t) == q.imp && urgent(t, today) == q.urg).toList();
    final total = open.length;
    InlineSpan grey(String t) => TextSpan(text: t, style: SentenceText.grey);
    InlineSpan fact(IconData icon, String t, int order) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: icon, text: t, order: order, tint: C.text2, onTap: () => _configure(context)));
    final rule = SentenceText([
      grey(tr('Urgent is ', 'Urgente es ')),
      fact(Ic.calendar, _days == 0 ? tr('due today', 'lo que vence hoy') : (_days == 1 ? tr('due by tomorrow', 'lo que vence de aquí a mañana') : tr('due within $_days days', 'lo que vence en $_days días')), 0),
      grey(tr('. Important means priority ', '. Importante, prioridad ')),
      fact(Ic.flag, const [('any', 'cualquiera'), ('low or higher', 'baja o más'), ('medium or higher', 'media o más'), ('high', 'alta')].map((e) => tr(e.$1, e.$2)).elementAt(_minPrio), 1),
      if (scope.isNotEmpty) ...[
        grey(tr('. Looking at ', '. Mirando ')),
        fact(Ic.list, scope.length == 1 ? (s.lists[scope.first]?.name ?? tr('1 list', '1 lista')) : tr('${scope.length} lists', '${scope.length} listas'), 2),
      ],
      grey('.'),
    ]);

    return TaskKeys(columns: () => [for (final q in _quads) items(q)], child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: tr('Matrix', 'Matriz'),
        phoneSub: '$total ${total == 1 ? tr('task', 'tarea') : tr('tasks', 'tareas')}',
        onMenu: onMenu,
        actions: [
          if (wide)
            Btn(tr('Set up', 'Configurar'), icon: Ic.slidersHorizontal, onTap: () => _configure(context))
          else
            MRound(Ic.slidersHorizontal, tip: tr('Set up', 'Configurar'), onTap: () => _configure(context)),
        ],
      ),
      Padding(padding: EdgeInsets.fromLTRB(pageSide(context), 0, pageSide(context), Sp.lg), child: rule),
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          final grid = wide && c.maxWidth >= 640 && c.maxHeight >= 440;
          if (!grid) {
            return EdgeFade(
              bottom: 0,
              child: ListView(
              padding: EdgeInsets.fromLTRB(pageSide(context), 0, pageSide(context), MediaQuery.paddingOf(context).bottom + 24),
              children: [
                for (final q in _quads)
                  Builder(builder: (_) {
                    final its = items(q);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _QuadCard(q: q, items: its, flow: true),
                    );
                  }),
              ],
            ),
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide),
            child: _Plane(items: items),
          );
        }),
      ),
    ]));
  }

  static void apply(Task t, bool imp, bool urg, DateTime today) {
    final minP = _minPrio;
    if (imp && !important(t)) t.priority = Priority.values[minP.clamp(1, 3)];
    if (!imp && important(t)) t.priority = Priority.values[(minP - 1).clamp(0, 3)];
    if (urg && !urgent(t, today)) t.due = today;
    if (!urg && urgent(t, today)) t.due = addDays(today, _days + 6);
  }
}

class _QuadCard extends StatefulWidget {
  const _QuadCard({required this.q, required this.items, this.flow = false});
  final bool flow;
  final _Quad q;
  final List<Task> items;

  @override
  State<_QuadCard> createState() => _QuadCardState();
}

class _QuadCardState extends State<_QuadCard> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _adding = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _apply(Task t, DateTime today) => MatrixView.apply(t, widget.q.imp, widget.q.urg, today);

  void _add(String text) {
    final title = text.trim();
    if (title.isEmpty) return;
    final today = dateOnly(DateTime.now());
    final now = DateTime.now();
    final t = Task(id: newId(), title: title, createdAt: now, updatedAt: now);
    _apply(t, today);
    AppState.instance.addTask(t);
    _ctrl.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    final s = AppState.instance;
    return DragTarget<String>(
      onAcceptWithDetails: (d) {
        final t = s.tasks[d.data];
        if (t == null) return;
        final today = dateOnly(DateTime.now());
        s.update(t, (t) => _apply(t, today), label: tr('Move in the matrix', 'Mover en la matriz'));
        haptic(true);
      },
      builder: (ctx, cand, _) {
        final hot = cand.isNotEmpty;
        final phone = MediaQuery.sizeOf(ctx).width < 600;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: phone ? (hot ? M.card2 : M.card) : (hot ? C.s4 : C.s2),
            borderRadius: BorderRadius.circular(phone ? M.radius : R.md),
            border: phone ? null : Border.all(color: hot ? C.lineStrong : C.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
              child: Row(children: [
                SizedBox(width: 26, height: 26, child: Center(child: Icon(q.icon, size: phone ? 20 : 18, color: q.color))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(q.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, letterSpacing: -.3, color: kText)),
                    Text(q.hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: kFaint)),
                  ]),
                ),
                Text('${widget.items.length}', style: const TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()])),
                const SizedBox(width: 4),
                IconBtn(Ic.plus, size: 28, iconSize: 15, tip: tr('Add here', 'Añadir aquí'), onTap: () {
                  setState(() => _adding = true);
                  _focus.requestFocus();
                }),
              ]),
            ),
            if (_adding)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: Focus(
                  onFocusChange: (f) {
                    if (!f && _ctrl.text.trim().isEmpty) setState(() => _adding = false);
                  },
                  child: Field(controller: _ctrl, focus: _focus, dense: true, hint: tr('New task in "${q.title}"', 'Nueva tarea en «${q.title}»'), icon: Ic.plus, onSubmit: _add),
                ),
              ),
            if (widget.flow)
              widget.items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                      child: Text(hot ? tr('Drop here', 'Suelta aquí') : tr('Empty. Tap + to add', 'Vacío. Pulsa + para añadir'), style: const TextStyle(color: kFaint, fontSize: Fs.xs)),
                    )
                  : Padding(
                      padding: EdgeInsets.fromLTRB(phone ? 0 : 6, 0, phone ? 0 : 6, 8),
                      child: Column(children: [for (final t in widget.items) TaskTile(key: ValueKey(t.id), task: t, draggable: true, reorder: false, dense: true)]),
                    )
            else
            Expanded(
              child: widget.items.isEmpty
                  ? Center(
                      child: Text(hot ? tr('Drop here', 'Suelta aquí') : tr('Empty. Drag a task here from another quadrant or press +', 'Vacío. Arrastra aquí una tarea de otro cuadrante o pulsa +'), textAlign: TextAlign.center, style: const TextStyle(color: kFaint, fontSize: Fs.xs)),
                    )
                  : EdgeFade(
                      top: 0,
                      bottom: 40,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(6, 0, 6, 28),
                        children: [for (final t in widget.items) TaskTile(key: ValueKey(t.id), task: t, draggable: true, reorder: false, dense: true)],
                      ),
                    ),
            ),
          ]),
        );
      },
    );
  }
}

Future<void> _configure(BuildContext context) => showSqDialog(
      context,
      width: 440,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final s = AppState.instance;
        final days = s.setting('mxUrgentDays', 1);
        final prio = s.setting('mxImportant', 2);
        final lists = [for (final v in s.setting<List>('mxLists', const [])) v as String];
        Widget label(String t) => Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Text(t, style: const TextStyle(fontSize: Fs.xs, color: kMuted, fontWeight: FontWeight.w500)),
            );
        return Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Set up the matrix', 'Configurar la matriz'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: kText, letterSpacing: -.3)),
            label(tr('Urgent if due within', 'Urgente si vence en')),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final d in [0, 1, 2, 3, 7]) Chip2(d == 0 ? tr('Today', 'Hoy') : '$d ${d == 1 ? tr('day', 'día') : tr('days', 'días')}', on: days == d, onTap: () => set(() => s.setSetting('mxUrgentDays', d))),
            ]),
            label(tr('Important from priority', 'Importante desde la prioridad')),
            Wrap(spacing: 6, children: [
              for (final p in [1, 2, 3]) Chip2(['', tr('Low', 'Baja'), tr('Medium', 'Media'), tr('High', 'Alta')][p], on: prio == p, onTap: () => set(() => s.setSetting('mxImportant', p))),
            ]),
            label(tr('Lists (none checked = all)', 'Listas (ninguna marcada = todas)')),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final l in s.activeLists)
                Chip2(l.name, on: lists.contains(l.id), onTap: () => set(() => s.setSetting('mxLists', lists.contains(l.id) ? [for (final x in lists) if (x != l.id) x] : [...lists, l.id]))),
            ]),
            const SizedBox(height: 22),
            SizedBox(width: double.infinity, child: Btn(tr('Done', 'Listo'), pill: true, primary: true, onTap: () => Navigator.pop(ctx))),
          ]),
        );
      }),
    );

/// La matriz en escritorio: un solo plano cruzado por dos ejes (más importante hacia arriba, más urgente
/// hacia la izquierda) en vez de cuatro cajas. «Hazlo ya» es la zona que manda: tono más claro y título
/// en blanco. Las tareas van sin fichas, con su círculo, su título y su fecha; se arrastran entre zonas.
class _Plane extends StatelessWidget {
  const _Plane({required this.items});
  final List<Task> Function(_Quad) items;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(R.xl),
        child: ColoredBox(
          color: C.s1,
          child: Stack(children: [
            Column(children: [
              Expanded(child: Row(children: [Expanded(child: _Zone(q: _quads[0], items: items(_quads[0]))), const _Axis(vertical: true), Expanded(child: _Zone(q: _quads[1], items: items(_quads[1])))])),
              const _Axis(vertical: false),
              Expanded(child: Row(children: [Expanded(child: _Zone(q: _quads[2], items: items(_quads[2]))), const _Axis(vertical: true), Expanded(child: _Zone(q: _quads[3], items: items(_quads[3])))])),
            ]),
          ]),
        ),
      );
}

class _Axis extends StatelessWidget {
  const _Axis({required this.vertical});
  final bool vertical;

  @override
  Widget build(BuildContext context) => vertical ? Container(width: 1, color: C.line) : Container(height: 1, color: C.line);
}

class _Zone extends StatefulWidget {
  const _Zone({required this.q, required this.items});
  final _Quad q;
  final List<Task> items;

  @override
  State<_Zone> createState() => _ZoneState();
}

class _ZoneState extends State<_Zone> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _adding = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _apply(Task t, DateTime today) => MatrixView.apply(t, widget.q.imp, widget.q.urg, today);

  void _add(String text) {
    final title = text.trim();
    if (title.isEmpty) return;
    final now = DateTime.now();
    final t = Task(id: newId(), title: title, createdAt: now, updatedAt: now);
    _apply(t, dateOnly(now));
    AppState.instance.addTask(t);
    _ctrl.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    final s = AppState.instance;
    final lead = q.n == 1;
    return DragTarget<String>(
      onAcceptWithDetails: (d) {
        final t = s.tasks[d.data];
        if (t == null) return;
        s.update(t, (t) => _apply(t, dateOnly(DateTime.now())), label: tr('Move in the matrix', 'Mover en la matriz'));
        haptic(true);
      },
      builder: (ctx, cand, _) {
        final hot = cand.isNotEmpty;
        return AnimatedContainer(
          duration: Mo.fast,
          color: hot ? Color.alphaBlend(tintBg(q.color, .1), C.s4) : (lead ? Color.alphaBlend(tintBg(q.color, .05), C.s3) : Colors.transparent),
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.md, Sp.sm),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Padding(padding: const EdgeInsets.only(right: Sp.sm + 2, bottom: 5), child: Icon(q.icon, size: 18, color: q.color)),
                  Flexible(child: Text(q.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, color: lead ? C.text : C.text2))),
                  const SizedBox(width: Sp.sm),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('${widget.items.length}', style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                  ),
                ]),
              ),
              IconBtn(Ic.plus, size: 32, iconSize: 16, tip: tr('Add here', 'Añadir aquí'), onTap: () {
                setState(() => _adding = true);
                _focus.requestFocus();
              }),
            ]),
            Text(q.hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
            const SizedBox(height: Sp.md),
            if (_adding)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.sm),
                child: Focus(
                  onFocusChange: (f) {
                    if (!f && _ctrl.text.trim().isEmpty) setState(() => _adding = false);
                  },
                  child: Field(controller: _ctrl, focus: _focus, dense: true, hint: tr('New task in "${q.title}"', 'Nueva tarea en «${q.title}»'), icon: Ic.plus, onSubmit: _add),
                ),
              ),
              ]),
            ),
            Expanded(
              child: widget.items.isEmpty
                  ? Align(
                      alignment: Alignment.topLeft,
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.sm), child: Text(
                        hot ? tr('Drop here', 'Suelta aquí') : (lead ? tr('Nothing urgent and important. Well done.', 'Nada urgente e importante. Bien hecho.') : tr('Empty', 'Vacío')),
                        style: const TextStyle(color: C.faint, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                      )),
                    )
                  : EdgeFade(
                      top: 0,
                      bottom: 36,
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: Sp.xl),
                        children: [for (final (i, t) in widget.items.indexed) Entrance(key: ValueKey(t.id), delay: Duration(milliseconds: (i < 10 ? i : 10) * 30), offset: 10, child: _MxRow(task: t, lead: lead))],
                      ),
                    ),
            ),
          ]),
        );
      },
    );
  }
}

/// Una tarea en el plano: círculo, título y fecha. Se arrastra a otra zona.
class _MxRow extends StatefulWidget {
  const _MxRow({required this.task, required this.lead});
  final Task task;
  final bool lead;

  @override
  State<_MxRow> createState() => _MxRowState();
}

class _MxRowState extends State<_MxRow> {
  late bool _closing = TaskFx.instance.closing(widget.task.id);

  @override
  void initState() {
    super.initState();
    TaskFx.instance.addListener(_fx);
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

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final nav = Nav.instance;
    final today = dateOnly(DateTime.now());
    final late = t.due != null && dateOnly(t.due!).isBefore(today);
    final when = t.due == null
        ? ''
        : dateOnly(t.due!) == today
            ? (t.hasTime ? fmtTime(t.due!) : tr('today', 'hoy'))
            : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!).replaceAll('.', '');
    final row = Hover(
      onTap: () => openTask(context, t),
      onSecondaryTap: () => showTaskMenu(context, t, TapOrigin.last ?? Offset.zero),
      r: R.sm,
      on: nav.wide && nav.openTask == t.id,
      onColor: C.picked,
      padding: const EdgeInsets.only(right: Sp.sm),
      builder: (h) => Row(children: [
        SizedBox(
          width: 34,
          height: 36,
          child: OverflowBox(
            maxWidth: 80,
            maxHeight: 80,
            child: CheckBurst(checked: _closing, half: AppState.instance.inProgress(t), size: 16, square: false, color: priorityColor(t.priority, C.muted), onTap: () => finishTask(context, t)),
          ),
        ),
        Expanded(
          child: DefaultTextStyle.merge(
            style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: _closing ? C.faint : (widget.lead ? C.text : C.text2)),
            child: StrikeText(t.title, struck: _closing, maxLines: 1, color: C.faint),
          ),
        ),
        if (when.isNotEmpty) ...[
          const SizedBox(width: Sp.md),
          Text(when, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: late ? C.late : C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ]),
    );
    return TaskLeave(
      task: t,
      child: CursorMark(
        id: t.id,
        child: TaskSpot(
          id: t.id,
          child: Draggable<String>(
            data: t.id,
            feedback: Material(
              color: Colors.transparent,
              child: Container(
                width: 280,
                padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
                decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.md), boxShadow: Sh.lifted),
                child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
              ),
            ),
            childWhenDragging: Opacity(opacity: .3, child: row),
            child: row,
          ),
        ),
      ),
    );
  }
}
