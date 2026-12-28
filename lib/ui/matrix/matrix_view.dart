import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart' show priorityColor;
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart' show CheckBurst, EdgeFade, haptic, toast;
import 'package:intl/intl.dart';
import '../../mobile/m_kit.dart' show M, MRound;
import '../focus/focus_view.dart' show FocusController;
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
  const _Quad(this.n, this.title, this.hint, this.example, this.color, this.imp, this.urg, this.icon);
  final int n;
  final String title;
  final String hint;
  final String example;
  final Color color;
  final bool imp;
  final bool urg;
  final IconData icon;
}

List<_Quad> get _quads => [
  _Quad(1, tr('Now', 'Ahora'), tr('It matters and it is due soon', 'Importa y corre prisa'), tr('tomorrow\'s exam', 'el examen de mañana'), C.late, true, true, Ic.clockAlert),
  _Quad(2, tr('Make time for it', 'Búscale un hueco'), tr('It matters, and there is time', 'Importa, y hay tiempo'), tr('the paper due next month', 'el trabajo del mes que viene'), C.blue, true, false, Ic.calendar),
  _Quad(3, tr('Quick, off the list', 'Rápido y fuera'), tr('Due soon, but it matters little', 'Corre prisa, pero importa poco'), tr('return a book today', 'devolver un libro hoy'), C.amber, false, true, Ic.timer),
  _Quad(4, tr('It can wait', 'Puede esperar'), tr('Not due soon and matters little', 'Ni corre prisa ni importa mucho'), tr('sort your photos', 'ordenar las fotos'), C.slate, false, false, Ic.archive),
];

String _dayName(DateTime d) {
  final n = calDays(DateTime.now(), d);
  return switch (n) { 0 => tr('today', 'hoy'), 1 => tr('tomorrow', 'mañana'), _ => tr('on ${DateFormat('MMM d', 'en').format(d)}', 'el ${DateFormat('d MMM', Lang.code).format(d).replaceAll('.', '')}') };
}

String matrixWhy(Task t) {
  final due = t.due;
  final when = due == null
      ? ''
      : calDays(DateTime.now(), due) < 0
          ? tr('is overdue', 'va con retraso')
          : tr('is due ${_dayName(due)}', 'vence ${_dayName(due)}');
  final counts = MatrixView.important(t) ? tr('it matters', 'importa') : '';
  if (when.isEmpty) return counts;
  return counts.isEmpty ? tr('it $when', when) : tr('$counts and $when', '$counts y $when');
}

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
    final open = s.tasks.values.where((t) => t.shownOpen && !t.isNote && !t.template && (scope.isEmpty || scope.contains(t.listId ?? '')) && !(t.parentId != null && (s.tasks[t.parentId]?.isOpen ?? false))).toList()
      ..sort(s.compareFor(SortBy.smart));
    List<Task> items(_Quad q) => open.where((t) => important(t) == q.imp && urgent(t, today) == q.urg).toList();
    final total = open.where((t) => t.isOpen).length;
    TextSpan fact(String t) => TextSpan(text: t, style: TextStyle(color: C.text2, fontWeight: FontWeight.w600));
    final byQuad = [for (final q in _quads) items(q)];
    final calm = byQuad[3].where((t) => t.isOpen).firstOrNull;
    final rule = Hover(
      onTap: () => _configure(context),
      r: R.sm,
      hoverColor: Colors.transparent,
      builder: (h) => Text.rich(
        TextSpan(children: [
          TextSpan(text: touchUI(context) ? tr('Hold a task and take it to its place: its date and priority follow. ', 'Mantén pulsada una tarea y llévala a su sitio: su fecha y su prioridad cambian solas. ') : tr('Drag each task to its place and its date and priority follow. ', 'Arrastra cada tarea a su sitio y su fecha y su prioridad cambian solas. ')),
          if (wide) ...[
          TextSpan(text: tr('Due soon means ', 'Corre prisa ')),
          fact(_days == 0 ? tr('due today', 'lo que vence hoy') : (_days == 1 ? tr('due by tomorrow', 'lo que vence de aquí a mañana') : tr('due within $_days days', 'lo que vence en $_days días'))),
          TextSpan(text: tr(', and what matters has ', ', e importa lo que tiene prioridad ')),
          fact(const [('any priority', 'cualquiera'), ('low priority or higher', 'baja o más'), ('medium priority or higher', 'media o más'), ('high priority', 'alta')].map((e) => tr(e.$1, e.$2)).elementAt(_minPrio)),
          const TextSpan(text: '. '),
          ],
          if (calm != null) TextSpan(text: tr('"${_short(calm.title, 36)}", for example, can wait. ', '«${_short(calm.title, 36)}», por ejemplo, puede esperar. ')),
          if (scope.isNotEmpty) ...[
            TextSpan(text: tr('Looking at ', 'Mirando ')),
            fact(scope.length == 1 ? (s.lists[scope.first]?.name ?? tr('1 list', '1 lista')) : tr('${scope.length} lists', '${scope.length} listas')),
            const TextSpan(text: '.'),
          ],
        ]),
        style: TextStyle(fontSize: Fs.sm, height: 1.45, fontWeight: FontWeight.w500, color: h ? C.muted : C.faint),
      ),
    );

    final phone = MediaQuery.sizeOf(context).width < 600;
    return TaskKeys(columns: () => byQuad, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
      if (!phone) Padding(
        padding: EdgeInsets.fromLTRB(pageSide(context), 0, pageSide(context), Sp.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          MatrixStart(tasks: MatrixView.queue(byQuad), blank: total == 0),
          const SizedBox(height: Sp.sm),
          rule,
        ]),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          final grid = wide && c.maxWidth >= 640 && c.maxHeight >= 440;
          if (!grid) {
            return _DropPad(
              child: EdgeFade(
                bottom: 0,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(pageSide(context), 0, pageSide(context), MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    if (phone) Padding(padding: const EdgeInsets.only(bottom: Sp.xl), child: MatrixStart(tasks: MatrixView.queue(byQuad), blank: total == 0)),
                    for (final (i, q) in _quads.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _QuadCard(q: q, items: byQuad[i], blank: total == 0),
                      ),
                    if (phone) Padding(padding: const EdgeInsets.only(top: Sp.sm), child: rule),
                  ],
                ),
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide),
            child: _Plane(items: byQuad, blank: total == 0),
          );
        }),
      ),
    ]));
  }

  static List<Task> queue(List<List<Task>> quads) {
    final s = AppState.instance;
    return [
      for (final q in quads) ...[
        ...q.where((t) => !s.isBlocked(t) && s.inProgress(t)),
        ...q.where((t) => !s.isBlocked(t) && !s.inProgress(t)),
      ],
    ];
  }

  static void apply(Task t, bool imp, bool urg, DateTime today) {
    final minP = _minPrio;
    if (imp && !important(t)) t.priority = Priority.values[minP.clamp(1, 3)];
    if (!imp && important(t)) t.priority = Priority.values[(minP - 1).clamp(0, 3)];
    DateTime at(DateTime d) => t.hasTime && t.due != null ? DateTime(d.year, d.month, d.day, t.due!.hour, t.due!.minute) : d;
    if (urg && !urgent(t, today)) t.due = at(today);
    if (!urg && urgent(t, today)) t.due = at(addDays(today, _days + 6));
  }
}

String _effect(Task t, _Quad q) {
  final today = dateOnly(DateTime.now()), minP = MatrixView._minPrio;
  final imp = MatrixView.important(t), urg = MatrixView.urgent(t, today);
  String prio(int i) => [tr('no priority', 'sin prioridad'), tr('low priority', 'prioridad baja'), tr('medium priority', 'prioridad media'), tr('high priority', 'prioridad alta')][i];
  return [
    if (q.urg && !urg) tr('due today', 'vence hoy'),
    if (!q.urg && urg) tr('due ${_dayName(addDays(today, MatrixView._days + 6))}', 'vence ${_dayName(addDays(today, MatrixView._days + 6))}'),
    if (q.imp && !imp) prio(minP.clamp(1, 3)),
    if (!q.imp && imp) prio((minP - 1).clamp(0, 3)),
  ].join(', ');
}

String _short(String t, int n) => t.length > n ? '${t.substring(0, n - 2).trimRight()}…' : t;

void _drop(BuildContext context, String id, _Quad q) {
  final s = AppState.instance, t = s.tasks[id];
  if (t == null) return;
  final what = _effect(t, q);
  if (what.isEmpty) return;
  s.update(t, (t) => MatrixView.apply(t, q.imp, q.urg, dateOnly(DateTime.now())), label: tr('Move in the matrix', 'Mover en la matriz'));
  haptic(true);
  toast(context, tr('"${_short(t.title, 28)}": $what', '«${_short(t.title, 28)}»: $what'), undo: true);
}

String _dropHint(String? id, _Quad q) {
  final t = id == null ? null : AppState.instance.tasks[id];
  final what = t == null ? '' : _effect(t, q);
  return what.isEmpty ? tr('Drop here', 'Suelta aquí') : tr('Drop here: $what', 'Suelta aquí: $what');
}

class MatrixStart extends StatefulWidget {
  const MatrixStart({super.key, required this.tasks, this.blank = false});
  final List<Task> tasks;

  final bool blank;

  @override
  State<MatrixStart> createState() => _MatrixStartState();
}

class _MatrixStartState extends State<MatrixStart> {
  final _open = TapGestureRecognizer();
  final _passed = <String>{};

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final now = f.running ? AppState.instance.tasks[f.taskId] : null;
    final on = now != null && now.isOpen;
    final left = widget.tasks.where((t) => !_passed.contains(t.id)).toList();
    final t = on ? now : (left.firstOrNull ?? widget.tasks.firstOrNull);
    TextSpan grey(String x) => TextSpan(text: x, style: SentenceText.grey);
    final style = TextStyle(fontSize: MediaQuery.sizeOf(context).width < 600 ? Fs.xl : Fs.x2, fontWeight: FontWeight.w600, height: 1.4, letterSpacing: -.5);
    if (t == null) {
      return Text.rich(grey(widget.blank ? tr('Write down what is on your mind and I\'ll tell you where to start.', 'Apunta lo que tengas en la cabeza y te digo por dónde empezar.') : tr('Nothing to decide. Enjoy it.', 'Nada que decidir. Disfrútalo.')), style: style);
    }
    _open.onTap = () => openTask(context, t);
    final title = _short(t.title, 64), why = matrixWhy(t);
    final words = Text.rich(
      TextSpan(children: [
        grey(on ? tr("You're on ", 'Estás con ') : tr('Start with ', 'Empieza por ')),
        TextSpan(text: title, recognizer: _open, mouseCursor: SystemMouseCursors.click, style: TextStyle(color: C.text, fontWeight: FontWeight.w700)),
        grey(on ? '.' : (why.isEmpty ? tr('. The rest can wait.', '. Lo demás puede esperar.') : tr(': $why. The rest can wait.', ': $why. Lo demás puede esperar.'))),
      ]),
      style: style,
    );
    final buttons = Row(mainAxisSize: MainAxisSize.min, children: [
      if (destOn(Dest.focus))
        on
            ? Btn(tr('Open Focus', 'Ver Focus'), icon: Ic.timer, onTap: () => Nav.instance.go(Dest.focus))
            : Btn(tr('Start', 'Empezar'), icon: IcF.play, primary: true, onTap: () {
                haptic(true);
                f.setTask(t.id);
                f.start();
              }),
      if (!on && widget.tasks.length > 1) ...[
        const SizedBox(width: Sp.sm),
        Btn(tr('Another', 'Otra'), ghost: true, onTap: () => setState(() {
              _passed.add(t.id);
              if (widget.tasks.every((x) => _passed.contains(x.id))) _passed.clear();
            })),
      ],
    ]);
    final swap = AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : Mo.base,
      switchInCurve: Mo.enter,
      switchOutCurve: Mo.exit,
      layoutBuilder: (now, old) => Stack(alignment: Alignment.topLeft, children: [...old, ?now]),
      child: KeyedSubtree(key: ValueKey('${t.id}$on'), child: words),
    );
    return LayoutBuilder(
      builder: (_, c) => c.maxWidth >= 640
          ? Row(children: [Expanded(child: swap), const SizedBox(width: Sp.lg), buttons])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [swap, const SizedBox(height: Sp.md), buttons]),
    );
  }
}

class _QuadCard extends StatefulWidget {
  const _QuadCard({required this.q, required this.items, required this.blank});
  final bool blank;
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
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Container(
          decoration: BoxDecoration(
            color: phone ? M.card : C.s2,
            borderRadius: BorderRadius.circular(phone ? M.radius : R.md),
            border: phone ? null : Border.all(color: C.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
              child: Row(children: [
                SizedBox(width: 26, height: 26, child: Center(child: Icon(q.icon, size: phone ? 20 : 18, color: q.color))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(q.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, letterSpacing: -.3, color: kText)),
                    Text(q.hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: kFaint)),
                  ]),
                ),
                Text('${widget.items.where((t) => t.isOpen).length}', style: TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()])),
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
            if (widget.items.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                child: _Blank(q: q, blank: widget.blank, onTap: () {
                  setState(() => _adding = true);
                  _focus.requestFocus();
                }),
              )
            else
              Padding(
                padding: EdgeInsets.fromLTRB(phone ? 0 : 6, 0, phone ? 0 : 6, 8),
                child: Column(children: [for (final t in widget.items) TaskTile(key: ValueKey(t.id), task: t, draggable: true, reorder: false, dense: true)]),
              ),
          ]),
        );
  }
}

class _Blank extends StatelessWidget {
  const _Blank({required this.q, required this.blank, required this.onTap});
  final _Quad q;
  final bool blank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.sm,
        hoverColor: Colors.transparent,
        builder: (h) => Text(
          q.n == 1 && !blank ? tr('Nothing pressing. Well done.', 'Nada que corra prisa. Bien hecho.') : tr('For example, ${q.example}.', 'Por ejemplo, ${q.example}.'),
          style: TextStyle(color: h ? C.muted : C.faint, fontSize: Fs.sm, fontWeight: FontWeight.w500),
        ),
      );
}

class _DropPad extends StatefulWidget {
  const _DropPad({required this.child});
  final Widget child;

  @override
  State<_DropPad> createState() => _DropPadState();
}

class _DropPadState extends State<_DropPad> {
  @override
  Widget build(BuildContext context) => DragTarget<String>(
        onWillAcceptWithDetails: (d) => AppState.instance.tasks.containsKey(d.data),
        builder: (context, over, _) => _pad(context, over.isNotEmpty),
      );

  int _hot = 0;

  Widget _pad(BuildContext context, bool over) {
    final up = over || _hot > 0;
    Widget zone(_Quad q) => Expanded(
          child: DragTarget<String>(
            onWillAcceptWithDetails: (d) {
              if (!AppState.instance.tasks.containsKey(d.data)) return false;
              setState(() => _hot++);
              return true;
            },
            onLeave: (_) => setState(() => _hot = 0),
            onAcceptWithDetails: (d) {
              setState(() => _hot = 0);
              _drop(context, d.data, q);
            },
            builder: (_, cand, _) => AnimatedContainer(
              duration: Mo.fast,
              padding: const EdgeInsets.all(Sp.md),
              decoration: BoxDecoration(color: cand.isEmpty ? C.s4 : Color.alphaBlend(tintBg(q.color, .16), C.s5), borderRadius: BorderRadius.circular(R.md)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Row(children: [
                  Icon(q.icon, size: 16, color: q.color),
                  const SizedBox(width: Sp.sm),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(q.title, maxLines: 1, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.text)))),
                ]),
                const SizedBox(height: 2),
                Text(cand.isEmpty ? q.hint : _dropHint(cand.first, q), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: cand.isEmpty ? C.faint : C.text2)),
              ]),
            ),
          ),
        );
    return Stack(children: [
      Positioned.fill(child: widget.child),
      Positioned(
        left: Sp.md,
        right: Sp.md,
        bottom: MediaQuery.paddingOf(context).bottom + Sp.sm,
        child: IgnorePointer(
          ignoring: !up,
          child: AnimatedSlide(
            duration: reduceMotion ? Duration.zero : Mo.base,
            curve: Mo.settle,
            offset: up ? Offset.zero : const Offset(0, .25),
            child: AnimatedOpacity(
              duration: reduceMotion ? Duration.zero : Mo.fast,
              opacity: up ? 1 : 0,
              child: Container(
                key: const ValueKey('mx-pad'),
                height: 196,
                padding: const EdgeInsets.all(Sp.sm),
                decoration: BoxDecoration(color: C.s2, borderRadius: BorderRadius.circular(R.xl), border: Border.all(color: C.line), boxShadow: Sh.float),
                child: Column(children: [
                  for (final r in [0, 2]) ...[
                    if (r > 0) const SizedBox(height: Sp.sm),
                    Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [zone(_quads[r]), const SizedBox(width: Sp.sm), zone(_quads[r + 1])])),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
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
              child: Text(t, style: TextStyle(fontSize: Fs.xs, color: kMuted, fontWeight: FontWeight.w500)),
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
  const _Plane({required this.items, required this.blank});
  final List<List<Task>> items;
  final bool blank;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(R.xl),
        child: ColoredBox(
          color: C.s1,
          child: Stack(children: [
            Column(children: [
              Expanded(child: Row(children: [Expanded(child: _Zone(q: _quads[0], items: items[0], blank: blank)), const _Axis(vertical: true), Expanded(child: _Zone(q: _quads[1], items: items[1], blank: blank))])),
              const _Axis(vertical: false),
              Expanded(child: Row(children: [Expanded(child: _Zone(q: _quads[2], items: items[2], blank: blank)), const _Axis(vertical: true), Expanded(child: _Zone(q: _quads[3], items: items[3], blank: blank))])),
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
  const _Zone({required this.q, required this.items, required this.blank});
  final bool blank;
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
    final lead = q.n == 1;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => AppState.instance.tasks.containsKey(d.data),
      onAcceptWithDetails: (d) => _drop(context, d.data, q),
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
                    child: Text('${widget.items.where((t) => t.isOpen).length}', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                  ),
                ]),
              ),
              IconBtn(Ic.plus, size: 32, iconSize: 16, tip: tr('Add here', 'Añadir aquí'), onTap: () {
                setState(() => _adding = true);
                _focus.requestFocus();
              }),
            ]),
            Text(hot ? _dropHint(cand.first, q) : q.hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: hot ? FontWeight.w600 : FontWeight.w500, color: hot ? C.text2 : C.faint)),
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
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.sm), child: _Blank(q: q, blank: widget.blank, onTap: () {
                        setState(() => _adding = true);
                        _focus.requestFocus();
                      })),
                    )
                  : EdgeFade(
                      top: 0,
                      bottom: 36,
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: Sp.xl),
                        children: [for (final t in widget.items) _MxRow(key: ValueKey(t.id), task: t, lead: lead)],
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
  const _MxRow({super.key, required this.task, required this.lead});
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
    final done = _closing || !t.isOpen;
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
            child: CheckBurst(checked: done, half: AppState.instance.inProgress(t), size: 16, square: false, color: priorityColor(t.priority, C.muted), onTap: () => finishTask(context, t)),
          ),
        ),
        Expanded(
          child: DefaultTextStyle.merge(
            style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: done ? C.faint : (widget.lead ? C.text : C.text2)),
            child: StrikeText(t.title, struck: done, maxLines: 1, color: C.faint),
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
                child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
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
