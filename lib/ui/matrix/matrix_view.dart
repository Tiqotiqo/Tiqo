import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart' show EdgeFade, Entrance;
import 'package:intl/intl.dart';
import '../../mobile/m_kit.dart' show M;
import '../kit.dart';
import '../tasks/task_tile.dart';
import '../tasks/task_detail.dart' show openTask;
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
  _Quad(1, tr('Do it now', 'Hazlo ya'), tr('Urgent and important', 'Urgente e importante'), C.red, true, true, Ic.clockAlert),
  _Quad(2, tr('Schedule it', 'Planifícalo'), tr('Important, not urgent', 'Importante, no urgente'), C.amber, true, false, Ic.calendar),
  _Quad(3, tr('Delegate it', 'Delégalo'), tr('Urgent, not important', 'Urgente, no importante'), C.blue, false, true, Ic.send),
  _Quad(4, tr('Drop it', 'Déjalo'), tr('Neither urgent nor important', 'Ni urgente ni importante'), C.muted, false, false, Ic.archive),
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
    final rule = tr('Urgent: due ${_days == 0 ? 'today' : 'in $_days ${_days == 1 ? 'day' : 'days'}'} · ', 'Urgente: vence ${_days == 0 ? 'hoy' : 'en $_days ${_days == 1 ? 'día' : 'días'}'} · ') +
        tr('Important: priority ${const ['any', 'low or higher', 'medium or high', 'high'][_minPrio]}', 'Importante: prioridad ${const ['cualquiera', 'baja o más', 'media o alta', 'alta'][_minPrio]}');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: tr('Matrix', 'Matriz'),
        sub: '$total ${total == 1 ? tr('task', 'tarea') : tr('tasks', 'tareas')} · $rule',
        phoneSub: '$total ${total == 1 ? tr('task', 'tarea') : tr('tasks', 'tareas')}',
        onMenu: onMenu,
        actions: [Btn(tr('Set up', 'Configurar'), icon: Ic.slidersHorizontal, onTap: () => _configure(context))],
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          final grid = wide && c.maxWidth >= 640 && c.maxHeight >= 440;
          if (!grid) {
            return EdgeFade(
              bottom: 0,
              child: ListView(
              padding: EdgeInsets.fromLTRB(wide ? 22 : M.side, 2, wide ? 22 : M.side, MediaQuery.paddingOf(context).bottom + 24),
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
            padding: const EdgeInsets.fromLTRB(22, 2, 22, 22),
            child: _Plane(items: items),
          );
        }),
      ),
    ]);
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

  void _apply(Task t, DateTime today) {
    final q = widget.q;
    final minP = MatrixView._minPrio;
    if (q.imp && !MatrixView.important(t)) t.priority = Priority.values[minP.clamp(1, 3)];
    if (!q.imp && MatrixView.important(t)) t.priority = Priority.values[(minP - 1).clamp(0, 3)];
    if (q.urg && !MatrixView.urgent(t, today)) t.due = today;
    if (!q.urg && MatrixView.urgent(t, today)) t.due = addDays(today, MatrixView._days + 6);
  }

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
              // El icono va en gris: el color de cada tarea ya dice su prioridad, y repetirlo en el rótulo era ruido.
              child: Row(children: [
                SizedBox(width: 26, height: 26, child: Center(child: Icon(q.icon, size: phone ? 20 : 16, color: C.muted))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(q.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: phone ? Fs.lg : Fs.md, fontWeight: phone ? FontWeight.w700 : FontWeight.w500, color: kText)),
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
            Align(alignment: Alignment.centerRight, child: Btn(tr('Done', 'Listo'), primary: true, onTap: () => Navigator.pop(ctx))),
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
            // Los nombres de los ejes, pegados a la cruz.
            Positioned.fill(
              child: IgnorePointer(
                child: LayoutBuilder(builder: (context, c) {
                  const st = TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w700, letterSpacing: .8, color: C.dim);
                  return Stack(children: [
                    Positioned(left: c.maxWidth / 2 + Sp.sm, top: Sp.sm, child: Text(tr('MORE IMPORTANT ↑', 'MÁS IMPORTANTE ↑'), style: st)),
                    Positioned(left: Sp.sm, top: c.maxHeight / 2 + Sp.sm, child: Text(tr('← MORE URGENT', '← MÁS URGENTE'), style: st)),
                  ]);
                }),
              ),
            ),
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

  void _apply(Task t, DateTime today) {
    final q = widget.q;
    final minP = MatrixView._minPrio;
    if (q.imp && !MatrixView.important(t)) t.priority = Priority.values[minP.clamp(1, 3)];
    if (!q.imp && MatrixView.important(t)) t.priority = Priority.values[(minP - 1).clamp(0, 3)];
    if (q.urg && !MatrixView.urgent(t, today)) t.due = today;
    if (!q.urg && MatrixView.urgent(t, today)) t.due = addDays(today, MatrixView._days + 6);
  }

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
      },
      builder: (ctx, cand, _) {
        final hot = cand.isNotEmpty;
        return AnimatedContainer(
          duration: Mo.fast,
          color: hot ? C.s4 : (lead ? C.s3 : Colors.transparent),
          // Las filas tienen 8 px de aire para su gris al pasar el ratón; la cabecera los recupera para que
          // el círculo de cada tarea siga alineado con el título.
          padding: const EdgeInsets.fromLTRB(Sp.xl - Sp.sm, Sp.xl + Sp.md, Sp.lg - Sp.sm, Sp.sm),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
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
                      child: Text(
                        hot ? tr('Drop here', 'Suelta aquí') : (lead ? tr('Nothing urgent and important. Well done.', 'Nada urgente e importante. Bien hecho.') : tr('Empty', 'Vacío')),
                        style: const TextStyle(color: C.faint, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                      ),
                    )
                  : EdgeFade(
                      top: 0,
                      bottom: 36,
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: Sp.xl),
                        children: [for (final (i, t) in widget.items.indexed) Entrance(delay: Duration(milliseconds: (i < 10 ? i : 10) * 30), offset: 10, child: _MxRow(task: t, lead: lead))],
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
class _MxRow extends StatelessWidget {
  const _MxRow({required this.task, required this.lead});
  final Task task;
  final bool lead;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final today = dateOnly(DateTime.now());
    final late = t.due != null && dateOnly(t.due!).isBefore(today);
    final when = t.due == null
        ? ''
        : dateOnly(t.due!) == today
            ? (t.hasTime ? fmtTime(t.due!) : tr('today', 'hoy'))
            : DateFormat('d MMM', Lang.code).format(t.due!);
    final row = Hover(
      onTap: () => openTask(context, t),
      r: R.sm,
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: Sp.sm),
      builder: (h) => Row(children: [
        GestureDetector(
          onTap: () => AppState.instance.complete(t),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: h ? C.text2 : C.muted, width: 1.5)),
            ),
          ),
        ),
        const SizedBox(width: Sp.md),
        Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: lead ? C.text : C.text2))),
        if (when.isNotEmpty) ...[
          const SizedBox(width: Sp.md),
          Text(when, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: late ? C.amber : C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ]),
    );
    return Draggable<String>(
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
    );
  }
}

