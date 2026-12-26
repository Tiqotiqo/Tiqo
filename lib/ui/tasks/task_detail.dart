import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../logic/tiqo_context.dart';
import '../ai/tiqo_views.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../common.dart';
import '../kit.dart';
import '../postits/postits.dart';
import 'priority_mark.dart';
import 'task_actions.dart';
import 'task_extras.dart';
import 'task_fx.dart';
import 'task_says.dart';
import 'task_tile.dart';
import '../../app/icons.dart';
import '../../mobile/m_kit.dart';
import '../../app/lang.dart';
import '../motion/motion.dart' show OriginRoute, StrikeText, spotOf;

final editTaskTitle = ValueNotifier<String?>(null);

void openTask(BuildContext context, Task t) {
  final nav = Nav.instance;
  if (nav.wide) {
    final over = ModalRoute.of(context);
    if (over is PopupRoute && over.isCurrent) {
      Navigator.of(context).pop();
      nav.open(t.id);
      return;
    }
    nav.open(nav.openTask == t.id ? null : t.id);
    return;
  }
  Navigator.of(context).push(OriginRoute<void>(spot: () => spotOf(context), builder: (_) => TaskDetailPage(id: t.id)));
}

class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: M.bg,
      body: SafeArea(
        child: TaskDetail(id: id, onClose: () => Navigator.of(context).maybePop()),
      ),
    );
  }
}

class TaskDetail extends StatefulWidget {
  const TaskDetail({super.key, required this.id, required this.onClose});
  final String id;
  final VoidCallback onClose;

  @override
  State<TaskDetail> createState() => _TaskDetailState();
}

class _TaskDetailState extends State<TaskDetail> {
  bool _closing = false;
  late final _title = TextEditingController();
  late final _notes = TextEditingController();
  final _newCheck = TextEditingController();
  final _newSub = TextEditingController();
  String? _loaded;
  bool _subOpen = false;

  @override
  void initState() {
    super.initState();
    TaskFx.instance.addListener(_fx);
    TiqoContext.show(this, () {
      final t = AppState.instance.tasks[widget.id];
      return t == null ? null : taskView(t);
    });
    editTaskTitle.addListener(_wantTitle);
    _wantTitle();
  }

  void _fx() {
    if (mounted) setState(() {});
  }

  void _wantTitle() {
    if (editTaskTitle.value != widget.id) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || editTaskTitle.value != widget.id) return;
      editTaskTitle.value = null;
      _titleFocus.requestFocus();
      _title.selection = TextSelection.collapsed(offset: _title.text.length);
    });
  }

  @override
  void didUpdateWidget(TaskDetail old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    _subOpen = false;
    _wantTitle();
  }

  @override
  void dispose() {
    TiqoContext.hide(this);
    TaskFx.instance.removeListener(_fx);
    editTaskTitle.removeListener(_wantTitle);
    closeSaves('t:');
    _title.dispose();
    _notes.dispose();
    _titleFocus.dispose();
    _newCheck.dispose();
    _newSub.dispose();
    super.dispose();
  }

  void _sync(Task t) {
    if (_loaded == t.id) {
      if (_title.text != t.title && !_titleFocus.hasFocus) _title.text = t.title;
      if (_notes.text != t.notes && !_notesFocused) _notes.text = t.notes;
      return;
    }
    _loaded = t.id;
    _title.text = t.title;
    _notes.text = t.notes;
  }

  final _titleFocus = FocusNode();
  bool get _notesFocused => FocusManager.instance.primaryFocus?.context?.widget is EditableText && (FocusManager.instance.primaryFocus!.context!.widget as EditableText).controller == _notes;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final task = s.tasks[widget.id];
    if (task == null || task.inTrash) {
      if (!_closing) {
        _closing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onClose();
        });
      }
      return EmptyState(icon: Ic.squareDashed, title: tr('This task no longer exists', 'Esta tarea ya no existe'));
    }
    _sync(task);
    final subs = s.subtasksOf(task.id);
    final parent = task.parentId == null ? null : s.tasks[task.parentId];
    final phone = !Nav.instance.wide;
    final deps = [for (final d in task.dependsOn) ?s.tasks[d]];
    final waits = deps.where((d) => d.isOpen).toList();
    final side = phone ? M.side : Sp.xl;
    final iconSide = touchUI(context) ? 40.0 : 32.0, air = (iconSide - 18) / 2;
    final done = !task.isOpen || TaskFx.instance.closing(task.id);
    void more(BuildContext bctx) {
      final box = bctx.findRenderObject() as RenderBox;
      showTaskMenu(context, task, box.localToGlobal(Offset(0, box.size.height)), fromDetail: true);
    }

    return PostItTarget(place: 't:${task.id}', r: phone ? 0 : R.xl, child: Column(
      children: [
        Padding(
          padding: phone ? const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, 0) : EdgeInsets.fromLTRB(Sp.xl - air - 3.5, Sp.sm, Sp.xl - air - 1.5, 0),
          child: Row(
            children: [
              if (phone) MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: widget.onClose) else IconBtn(Ic.mCloseRounded, onTap: widget.onClose, tip: tr('Close', 'Cerrar')),
              const SizedBox(width: Sp.xs),
              Expanded(
                child: parent == null
                    ? const SizedBox.shrink()
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: Hover(
                          onTap: () => openTask(context, parent),
                          r: R.sm,
                          padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 6),
                          builder: (h) => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Ic.cornerLeftUp, size: 14, color: h ? C.text2 : C.faint),
                              const SizedBox(width: 6),
                              Flexible(child: Text(parent.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text2 : C.faint))),
                            ],
                          ),
                        ),
                      ),
              ),
              Builder(
                builder: (bctx) {
                  Future<void> prio() async {
                    final box = bctx.findRenderObject() as RenderBox;
                    final p = await pickPriority(context, box.localToGlobal(Offset(0, box.size.height + 4)), task.priority);
                    if (p != null) s.update(task, (t) => t.priority = p);
                  }

                  if (task.priority == Priority.none) return phone ? MRound(Ic.flag, tip: tr('Priority', 'Prioridad'), onTap: prio) : IconBtn(Ic.flag, tip: tr('Priority', 'Prioridad'), onTap: prio);
                  final mark = PriorityMark(task.priority, size: 16);
                  return Tooltip(
                    message: tr('Priority: ${priorityNames[task.priority]!.toLowerCase()}', 'Prioridad: ${priorityNames[task.priority]!.toLowerCase()}'),
                    child: phone
                        ? MPress(onTap: prio, radius: M.tap / 2, child: Container(width: M.tap, height: M.tap, alignment: Alignment.center, decoration: BoxDecoration(color: M.card, shape: BoxShape.circle), child: mark))
                        : Hover(onTap: prio, r: R.pill, scale: .92, builder: (_) => SizedBox(width: iconSide, height: iconSide, child: Center(child: mark))),
                  );
                },
              ),
              if (phone) const SizedBox(width: 6),
              Builder(builder: (bctx) => phone ? MRound(Ic.ellipsis, tip: tr('More', 'Más'), onTap: () => more(bctx)) : IconBtn(Ic.ellipsis, tip: tr('More', 'Más'), onTap: () => more(bctx))),
            ],
          ),
        ),
        Expanded(
          child: EdgeFade(
            bottom: 0,
            child: ListView(
              padding: EdgeInsets.fromLTRB(side, phone ? Sp.md : Sp.sm, side, phone ? MediaQuery.paddingOf(context).bottom + Sp.x3 : Sp.x3),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!task.isNote)
                      SizedBox(
                        width: 30,
                        height: 44,
                        child: OverflowBox(
                          maxWidth: 80,
                          maxHeight: 80,
                          child: Transform.translate(
                            offset: const Offset(-5, 0),
                            child: CheckBurst(
                              checked: done,
                              wontDo: task.status == TaskStatus.wontDo,
                              half: s.inProgress(task),
                              size: 20,
                              square: false,
                              color: task.priority == Priority.none ? C.muted : priorityColor(task.priority, C.muted),
                              onTap: () => finishTask(context, task),
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: TextField(
                        controller: _title,
                        focusNode: _titleFocus,
                        maxLines: null,
                        style: TextStyle(
                          fontSize: Fs.x2,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.6,
                          height: 1.2,
                          color: done ? C.faint : C.text,
                          decoration: done ? TextDecoration.lineThrough : null,
                          decorationColor: C.faint,
                        ),
                        decoration: InputDecoration(
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: tr('Title', 'Título'),
                          hintStyle: TextStyle(color: C.dim),
                          contentPadding: const EdgeInsets.symmetric(vertical: Sp.sm),
                        ),
                        onChanged: (v) => saveSoon('t:${task.id}:title', () {
                          if (s.tasks.containsKey(task.id)) s.update(task, (t) => t.title = v);
                        }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Sp.sm),
                TaskSays(
                  task: task,
                  onSubtask: () => setState(() => _subOpen = true),
                  onDependency: () => _addDependency(context, task),
                  onFile: () => attachFiles(context, task),
                ),
                PostItStrip(place: 't:${task.id}'),
                const SizedBox(height: Sp.xl),
                NotesEditor(key: ValueKey('notes-${task.id}'), task: task, controller: _notes),
                if (!task.isNote || task.checklist.isNotEmpty) ...[
                  const SizedBox(height: Sp.lg),
                  if (task.checklist.isNotEmpty)
                    _Label(
                      tr('Steps', 'Pasos'),
                      mark: StepDots(task.checklist.where((c) => c.done).length, task.checklist.length),
                      action: tr('Turn into subtasks', 'Pasar a subtareas'),
                      onAction: () => s.checklistToSubtasks(task),
                    ),
                  if (task.checklist.isNotEmpty)
                    ReorderableListView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      proxyDecorator: _lifted,
                      onReorder: (a, b) => s.update(task, (t) {
                        if (b > a) b--;
                        final item = t.checklist.removeAt(a);
                        t.checklist.insert(b, item);
                      }),
                      children: [for (var i = 0; i < task.checklist.length; i++) _CheckRow(key: ValueKey(task.checklist[i].id), task: task, item: task.checklist[i], index: i)],
                    ),
                  _AddLine(
                    controller: _newCheck,
                    hint: tr('Add a step', 'Añadir un paso'),
                    onAdd: (v) => s.update(task, (t) => t.checklist.add(ChecklistItem(id: newId(), title: v))),
                  ),
                ],
                if (subs.isNotEmpty || _subOpen) ...[
                  const SizedBox(height: Sp.lg),
                  _Label(
                    tr('Subtasks', 'Subtareas'),
                    mark: subs.isEmpty ? null : StepDots(subs.where((x) => x.isDone).length, subs.length),
                    action: subs.isEmpty ? null : tr('Turn into steps', 'Pasar a pasos'),
                    onAction: () => s.subtasksToChecklist(task),
                  ),
                  if (subs.isNotEmpty)
                    ReorderableListView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      clipBehavior: Clip.none,
                      buildDefaultDragHandles: false,
                      proxyDecorator: _lifted,
                      onReorder: (a, b) => _moveSub(subs, a, b),
                      children: [
                        for (final (i, sub) in subs.indexed)
                          _SubDrag(
                            key: ValueKey(sub.id),
                            index: i,
                            touch: touchUI(context),
                            child: Transform.translate(offset: const Offset(-10, 0), child: TaskTile(task: sub, showList: false, dense: true)),
                          ),
                      ],
                    ),
                  _AddLine(
                    controller: _newSub,
                    autofocus: _subOpen,
                    hint: tr('Add subtask', 'Añadir subtarea'),
                    onAdd: (v) => s.addParsed(parseQuick(v, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]), parentId: task.id),
                  ),
                ],
                if (deps.isNotEmpty) ...[
                  const SizedBox(height: Sp.lg),
                  _Label(
                    waits.isEmpty ? tr('Nothing holds it back', 'Ya nada la frena') : tr('Waits for', 'Espera a'),
                    action: tr('Add another', 'Añadir otra'),
                    onAction: () => _addDependency(context, task),
                  ),
                  for (final d in deps)
                    Hover(
                      onTap: () => openTask(context, d),
                      r: R.sm,
                      builder: (h) => SizedBox(
                        height: 40,
                        child: Row(
                          children: [
                            Icon(d.isOpen ? Ic.lock : Ic.circleCheck, size: 16, color: h ? C.text2 : C.faint),
                            const SizedBox(width: Sp.md),
                            Expanded(
                              child: DefaultTextStyle.merge(
                                style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: d.isOpen ? C.text2 : C.faint),
                                child: StrikeText(d.title, struck: !d.isOpen, maxLines: 1, color: C.faint),
                              ),
                            ),
                            IconBtn(Ic.mClose, size: 28, iconSize: 14, tip: tr('Remove', 'Quitar'), onTap: () => s.update(task, (t) => t.dependsOn = [...t.dependsOn]..remove(d.id))),
                          ],
                        ),
                      ),
                    ),
                ],
                if (task.attachments.isNotEmpty) ...[const SizedBox(height: Sp.lg), AttachmentsSection(task: task)],
                const SizedBox(height: Sp.xl),
                CommentsSection(key: ValueKey('c-${task.id}'), task: task),
                const SizedBox(height: Sp.lg),
                Text(
                  _dates(task),
                  style: TextStyle(color: C.dim, fontSize: Fs.xs, height: 1.5, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ),
        ),
      ],
    ));
  }

  static Widget _lifted(Widget child, int i, Animation<double> a) => AnimatedBuilder(
        animation: a,
        child: child,
        builder: (_, child) {
          final v = Mo.enter.transform(a.value);
          return Transform.scale(
            scale: 1 + .02 * v,
            child: Material(
              color: Colors.transparent,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Color.lerp(C.s3, C.s6, v), borderRadius: BorderRadius.circular(R.md), boxShadow: v > .5 ? Sh.lifted : null),
                child: child,
              ),
            ),
          );
        },
      );

  void _moveSub(List<Task> subs, int a, int b) {
    if (b == a || b == a + 1) return;
    AppState.instance.moveBefore(subs[a], b < subs.length ? subs[b] : null, subs);
  }

  static String _dates(Task t) {
    final f = DateFormat(Lang.es ? 'd MMM, $hourFmt' : 'MMM d, $hourFmt', Lang.code);
    return [
      tr('Created ${f.format(t.createdAt)}', 'Creada ${f.format(t.createdAt)}'),
      if (t.completedAt != null) tr('Done ${f.format(t.completedAt!)}', 'Hecha ${f.format(t.completedAt!)}') else if (t.updatedAt.difference(t.createdAt).inMinutes > 0) tr('Edited ${f.format(t.updatedAt)}', 'Editada ${f.format(t.updatedAt)}'),
    ].join(' · ');
  }

  Future<void> _addDependency(BuildContext context, Task task) async {
    final s = AppState.instance;
    final r = await pickTask(context, title: tr('Waits for', 'Espera a'), exclude: {task.id, ...task.dependsOn});
    if (r != null) s.update(task, (t) => t.dependsOn = [...t.dependsOn, r.id]);
  }
}

class _SubDrag extends ReorderableDragStartListener {
  const _SubDrag({super.key, required super.index, required super.child, required this.touch});
  final bool touch;

  @override
  MultiDragGestureRecognizer createRecognizer() =>
      touch ? DelayedMultiDragGestureRecognizer(delay: const Duration(milliseconds: 220), debugOwner: this) : super.createRecognizer();
}

class _CheckRow extends StatefulWidget {
  const _CheckRow({super.key, required this.task, required this.item, required this.index});
  final Task task;
  final ChecklistItem item;
  final int index;

  @override
  State<_CheckRow> createState() => _CheckRowState();
}

class _CheckRowState extends State<_CheckRow> {
  late final _c = TextEditingController(text: widget.item.title);
  final _focus = FocusNode();
  bool _h = false;

  @override
  void didUpdateWidget(_CheckRow old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _c.text != widget.item.title) _c.text = widget.item.title;
  }

  @override
  void dispose() {
    closeSaves('t:${widget.task.id}:c${widget.item.id}');
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _edit(void Function(ChecklistItem c) f) {
    final id = widget.item.id;
    if (!widget.task.checklist.any((c) => c.id == id)) return;
    AppState.instance.update(widget.task, (t) {
      final c = t.checklist.where((c) => c.id == id).firstOrNull;
      if (c != null) f(c);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final tq = Tq.of(context);
    final touch = touchUI(context);
    final row = Row(
      children: [
        SizedBox(
            width: 28,
            height: touch ? 40 : 32,
            child: OverflowBox(
              maxWidth: 80,
              maxHeight: 80,
              child: Transform.translate(offset: const Offset(-5, 0), child: CheckBurst(checked: widget.item.done, color: C.muted, size: 17, square: true, onTap: () => _edit((c) => c.done = !c.done))),
            ),
          ),
        Expanded(
          child: TextField(
            controller: _c,
            focusNode: _focus,
            style: TextStyle(fontSize: touch ? Fs.base : Fs.md, color: widget.item.done ? tq.muted : tq.text, decoration: widget.item.done ? TextDecoration.lineThrough : null, decorationColor: C.faint),
            decoration: InputDecoration(filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 0, vertical: touch ? 10 : 8)),
            onChanged: (v) => saveSoon('t:${widget.task.id}:c${widget.item.id}', () {
              if (AppState.instance.tasks.containsKey(widget.task.id)) _edit((c) => c.title = v);
            }),
          ),
        ),
        if (!touch)
          AnimatedOpacity(
            duration: Mo.fast,
            opacity: _h ? 1 : 0,
            child: ReorderableDragStartListener(index: widget.index, child: MouseRegion(cursor: SystemMouseCursors.grab, child: Padding(padding: EdgeInsets.all(6), child: Icon(Ic.mDragIndicator, size: 16, color: C.faint)))),
          ),
        AnimatedOpacity(duration: Mo.fast, opacity: touch || _h ? 1 : 0, child: IconBtn(
          Ic.mClose,
          size: 30,
          iconSize: 15,
          tip: tr('Remove', 'Quitar'),
          onTap: () {
            final id = widget.item.id;
            s.update(widget.task, (t) => t.checklist.removeWhere((c) => c.id == id));
          },
        )),
      ],
    );
    if (!touch) return MouseRegion(onEnter: (_) => setState(() => _h = true), onExit: (_) => setState(() => _h = false), child: row);
    return ReorderableDelayedDragStartListener(
      index: widget.index,
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: row),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.mark, this.action, this.onAction});
  final String text;
  final Widget? mark;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 34,
        child: Row(children: [
          Text(text, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
          if (mark != null) ...[const SizedBox(width: Sp.md), mark!],
          const SizedBox(width: Sp.sm),
          Expanded(
            child: action == null
                ? const SizedBox.shrink()
                : Align(
                    alignment: Alignment.centerRight,
                    child: Hover(
                      onTap: onAction,
                      r: R.sm,
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 5),
                      builder: (h) => Text(action!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text2 : C.dim)),
                    ),
                  ),
          ),
        ]),
      );
}

class _AddLine extends StatelessWidget {
  const _AddLine({required this.controller, required this.hint, required this.onAdd, this.autofocus = false});
  final TextEditingController controller;
  final String hint;
  final bool autofocus;
  final ValueChanged<String> onAdd;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: autofocus,
        style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text),
        decoration: InputDecoration(
          filled: false,
          hintText: hint,
          hintStyle: TextStyle(color: C.faint, fontSize: Fs.md, fontWeight: FontWeight.w500),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: Sp.sm + 2),
          prefixIcon: Align(alignment: Alignment.centerLeft, widthFactor: 1, child: Icon(Ic.plus, size: 17, color: C.faint)),
          prefixIconConstraints: const BoxConstraints(minWidth: 28, maxWidth: 28, minHeight: 20, maxHeight: 24),
        ),
        onEditingComplete: () {},
        onSubmitted: (v) {
          if (v.trim().isEmpty) return;
          onAdd(v.trim());
          controller.clear();
        },
      );
}
