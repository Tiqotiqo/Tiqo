import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../../logic/recurrence.dart';
import '../common.dart';
import '../kit.dart';
import 'due_picker.dart';
import 'task_actions.dart';
import 'task_extras.dart';
import 'task_tile.dart';
import '../../app/icons.dart';
import '../../mobile/m_kit.dart';
import '../../app/lang.dart';

void openTask(BuildContext context, Task t) {
  final nav = Nav.instance;
  if (nav.wide) {
    nav.open(nav.openTask == t.id ? null : t.id);
    return;
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => TaskDetailPage(id: t.id)));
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

  @override
  void dispose() {
    flushSaves('t:');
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
    final tq = Tq.of(context);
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
    final now = DateTime.now();
    final color = s.colorOf(task);
    final subs = s.subtasksOf(task.id);
    final list = s.listOf(task);
    final parent = task.parentId == null ? null : s.tasks[task.parentId];
    final phone = !Nav.instance.wide;
    Widget head(IconData icon, String title, {int? count, Widget? trailing}) => !phone
        ? SectionHeader(icon: icon, title: title, count: count, trailing: trailing)
        : Padding(
            padding: EdgeInsets.fromLTRB(4, trailing == null ? 14 : 6, 0, trailing == null ? 6 : 0),
            child: Row(children: [
              Icon(icon, size: 16, color: C.faint),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted)),
              if (count != null) ...[const SizedBox(width: 6), Text('$count', style: const TextStyle(fontSize: Fs.sm, color: C.dim))],
              const Spacer(),
              ?trailing,
            ]),
          );
    Widget card(List<Widget> children) => phone
        ? Container(
            margin: const EdgeInsets.only(top: Sp.sm),
            padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
            decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    Future<void> prio() async {
      final box = context.findRenderObject() as RenderBox?;
      final p = await pickPriority(context, box?.localToGlobal(Offset(box.size.width - 120, 50)), task.priority);
      if (p != null) s.update(task, (t) => t.priority = p);
    }

    return Column(
      children: [
        if (phone)
          Padding(
            padding: const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, 0),
            child: Row(
              children: [
                MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: widget.onClose),
                const Spacer(),
                MRound(task.priority == Priority.none ? Ic.flag : IcF.flag, tip: tr('Priority', 'Prioridad'), color: task.priority == Priority.none ? null : priorityColor(task.priority, tq.muted), onTap: prio),
                const SizedBox(width: 6),
                Builder(
                  builder: (bctx) => MRound(
                    Ic.ellipsis,
                    tip: tr('More', 'Más'),
                    onTap: () {
                      final box = bctx.findRenderObject() as RenderBox;
                      showTaskMenu(context, task, box.localToGlobal(Offset(0, box.size.height)), fromDetail: true);
                    },
                  ),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, 0),
            child: Row(
              children: [
                IconBtn(Ic.mCloseRounded, onTap: widget.onClose, tip: tr('Close', 'Cerrar')),
                const SizedBox(width: Sp.xs),
                if (!task.isNote)
                  CheckBurst(
                    checked: task.status != TaskStatus.open,
                    wontDo: task.status == TaskStatus.wontDo,
                    color: task.priority == Priority.none ? color : priorityColor(task.priority, tq.muted),
                    onTap: () => s.toggle(task),
                  ),
                const Spacer(),
                IconBtn(task.priority == Priority.none ? Ic.flag : IcF.flag, tip: tr('Priority', 'Prioridad'), color: task.priority == Priority.none ? null : priorityColor(task.priority, tq.muted), onTap: prio),
                Builder(
                  builder: (bctx) => IconBtn(
                    Ic.ellipsis,
                    tip: tr('More', 'Más'),
                    onTap: () {
                      final box = bctx.findRenderObject() as RenderBox;
                      showTaskMenu(context, task, box.localToGlobal(Offset(0, box.size.height)), fromDetail: true);
                    },
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: EdgeFade(
            bottom: 0,
            child: ListView(
            padding: phone ? EdgeInsets.fromLTRB(M.side, Sp.md, M.side, MediaQuery.paddingOf(context).bottom + Sp.x3) : const EdgeInsets.fromLTRB(Sp.xl, Sp.xs, Sp.xl, Sp.x3),
            children: [
              if (parent != null)
                Align(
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
                        Flexible(
                          child: Text(
                            parent.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text2 : C.faint),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (phone)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!task.isNote && !phone)
                      Transform.translate(
                        offset: const Offset(-9, 0),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2, right: 1),
                          child: CheckBurst(
                            checked: task.status != TaskStatus.open,
                            wontDo: task.status == TaskStatus.wontDo,
                            size: 24,
                            square: !phone,
                            color: task.priority == Priority.none ? color : priorityColor(task.priority, tq.muted),
                            onTap: () => s.toggle(task),
                          ),
                        ),
                      ),
                    Expanded(
                      child: TextField(
                        controller: _title,
                        focusNode: _titleFocus,
                        maxLines: null,
                        style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.2, color: C.text),
                        decoration: InputDecoration(
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: tr('Title', 'Título'),
                          hintStyle: TextStyle(color: C.dim),
                          contentPadding: EdgeInsets.symmetric(vertical: Sp.sm),
                        ),
                        onChanged: (v) => saveSoon('t:${task.id}:title', () => s.update(task, (t) => t.title = v)),
                      ),
                    ),
                  ],
                )
              else
                TextField(
                  controller: _title,
                  focusNode: _titleFocus,
                  maxLines: null,
                  style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w600, letterSpacing: -.5, height: 1.2, color: C.text),
                  decoration: InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: tr('Title', 'Título'),
                    hintStyle: TextStyle(color: C.dim),
                    contentPadding: EdgeInsets.symmetric(vertical: Sp.sm),
                  ),
                  onChanged: (v) => saveSoon('t:${task.id}:title', () => s.update(task, (t) => t.title = v)),
                ),
              const SizedBox(height: Sp.md),
              _Props(
                phone: phone,
                children: [
                  _Prop(
                    icon: Ic.calendar,
                    label: tr('Date', 'Fecha'),
                    value: task.due == null ? null : fmtDue(task, now),
                    valueColor: task.isOverdue(now) ? C.red : null,
                    empty: tr('No date', 'Sin fecha'),
                    onTap: () async {
                      final d = await pickDue(context, due: task.due, hasTime: task.hasTime, recurrence: task.recurrence, duration: task.duration);
                      if (d != null) {
                        s.update(task, (t) {
                          t.due = d.due;
                          t.hasTime = d.hasTime;
                          t.recurrence = d.recurrence;
                          t.duration = d.duration;
                        });
                      }
                    },
                  ),
                  if (task.recurrence != null)
                    _Prop(
                      icon: Ic.repeat,
                      label: tr('Repeat', 'Repetir'),
                      value: describeRecurrence(task.recurrence!),
                      onTap: () async {
                        final r = await pickRecurrence(context, task.recurrence, task.due ?? now);
                        if (r != null) s.update(task, (t) => t.recurrence = r.freq == null ? null : r.value);
                      },
                    ),
                  _Prop(
                    icon: Ic.list,
                    label: tr('List', 'Lista'),
                    value: list?.name ?? tr('Inbox', 'Bandeja de entrada'),
                    dot: list?.colorValue.toARGB32(),
                    onTap: () async {
                      final l = await pickList(context, current: task.listId);
                      if (l != null) {
                        s.update(task, (t) {
                          t.listId = l.isEmpty ? null : l;
                          t.sectionId = null;
                        });
                      }
                    },
                  ),
                  if (list != null && list.sections.isNotEmpty)
                    Builder(
                      builder: (bctx) => _Prop(
                        icon: Ic.columns3,
                        label: tr('Section', 'Sección'),
                        value: list.sections.where((x) => x.id == task.sectionId).firstOrNull?.name,
                        empty: tr('No section', 'Sin sección'),
                        onTap: () async {
                          final box = bctx.findRenderObject() as RenderBox;
                          final r = await menuAt<String>(bctx, box.localToGlobal(Offset(112, box.size.height)), [
                            MenuOpt('', tr('No section', 'Sin sección'), selected: task.sectionId == null),
                            for (final sec in list.sections) MenuOpt(sec.id, sec.name, selected: task.sectionId == sec.id),
                          ]);
                          if (r != null) s.update(task, (t) => t.sectionId = r.isEmpty ? null : r);
                        },
                      ),
                    ),
                  _Prop(
                    icon: Ic.tag,
                    label: tr('Tags', 'Etiquetas'),
                    empty: tr('Add tag', 'Añadir etiqueta'),
                    onTap: () => _addTag(context, task),
                    child: task.tags.isEmpty
                        ? null
                        : Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final tag in task.tags) Pill(icon: Ic.hash, label: tag, color: tagColor(tag), selected: true, onTap: () => s.update(task, (t) => t.tags = [...t.tags]..remove(tag))),
                            ],
                          ),
                  ),
                  Builder(
                    builder: (bctx) => _Prop(
                      icon: Ic.hourglass,
                      label: tr('Estimate', 'Estimación'),
                      value: task.estimate > 0 ? '${task.focusMinutes} / ${task.estimate * 25} min' : null,
                      empty: tr('Not estimated', 'Sin estimar'),
                      onTap: () async {
                        final box = bctx.findRenderObject() as RenderBox;
                        final r = await menuAt<int>(bctx, box.localToGlobal(Offset(112, box.size.height)), [
                          for (var i = 0; i <= 8; i++) MenuOpt(i, i == 0 ? tr('No estimate', 'Sin estimación') : '$i ${i == 1 ? 'pomodoro' : 'pomodoros'} · ${i * 25} min', selected: task.estimate == i),
                        ]);
                        if (r != null) s.update(task, (t) => t.estimate = r);
                      },
                    ),
                  ),
                ],
              ),
              Builder(
                builder: (_) {
                  final extras = taskExtraPills(context, task);
                  if (extras.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: Sp.sm),
                    child: Wrap(spacing: 6, runSpacing: 6, children: extras),
                  );
                },
              ),
              if (s.isBlocked(task))
                Padding(
                  padding: const EdgeInsets.only(top: Sp.md),
                  child: Row(
                    children: [
                      const Icon(Ic.lock, size: 14, color: C.amber),
                      const SizedBox(width: Sp.sm),
                      Expanded(
                        child: Text(
                          tr('Waiting on: ${task.dependsOn.map((d) => s.tasks[d]?.title).whereType<String>().join(', ')}', 'Espera a: ${task.dependsOn.map((d) => s.tasks[d]?.title).whereType<String>().join(', ')}'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: C.muted, fontSize: Fs.sm),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: Sp.lg),
              if (phone)
                Container(
                  padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
                  decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
                  child: NotesEditor(key: ValueKey('notes-${task.id}'), task: task, controller: _notes),
                )
              else
                NotesEditor(key: ValueKey('notes-${task.id}'), task: task, controller: _notes),
              SizedBox(height: phone ? Sp.sm : 18),
              card([
                head(
                  Ic.listChecks,
                  'Checklist',
                  count: task.checklist.isEmpty ? null : task.checklist.length,
                  trailing: task.checklist.isEmpty ? null : Btn(tr('Turn into subtasks', 'Pasar a subtareas'), ghost: true, dense: true, onTap: () => s.checklistToSubtasks(task)),
                ),
                if (task.checklist.isNotEmpty)
                  ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    proxyDecorator: (child, i, a) => AnimatedBuilder(
                      animation: a,
                      child: child,
                      builder: (_, child) {
                        final v = Mo.enter.transform(a.value);
                        return Transform.scale(
                          scale: 1 + .03 * v,
                          child: Material(
                            color: Color.lerp(M.card, M.card2, v),
                            borderRadius: BorderRadius.circular(14),
                            elevation: 0,
                            shadowColor: Colors.transparent,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .45 * v), blurRadius: 24, offset: const Offset(0, 10), spreadRadius: -6)],
                              ),
                              child: child,
                            ),
                          ),
                        );
                      },
                    ),
                    onReorder: (a, b) => s.update(task, (t) {
                      if (b > a) b--;
                      final item = t.checklist.removeAt(a);
                      t.checklist.insert(b, item);
                    }),
                    children: [for (var i = 0; i < task.checklist.length; i++) _CheckRow(key: ValueKey(task.checklist[i].id), task: task, item: task.checklist[i], index: i, color: color)],
                  ),
                TextField(
                  controller: _newCheck,
                  style: const TextStyle(fontSize: Fs.md, color: C.text),
                  decoration: _addField(tr('Add item', 'Añadir elemento')), onEditingComplete: () {},
                  onSubmitted: (v) {
                    if (v.trim().isEmpty) return;
                    s.update(task, (t) => t.checklist.add(ChecklistItem(id: newId(), title: v.trim())));
                    _newCheck.clear();
                  },
                ),
              ]),
              SizedBox(height: phone ? 0 : 10),
              card([
                head(
                  Ic.gitBranch,
                  tr('Subtasks', 'Subtareas'),
                  count: subs.isEmpty ? null : subs.length,
                  trailing: subs.isEmpty ? null : Btn(tr('Turn into checklist', 'Pasar a checklist'), ghost: true, dense: true, onTap: () => s.subtasksToChecklist(task)),
                ),
                for (final sub in subs) TaskTile(key: ValueKey(sub.id), task: sub, showList: false, dense: true),
                TextField(
                  controller: _newSub,
                  style: const TextStyle(fontSize: Fs.md, color: C.text),
                  decoration: _addField(tr('Add subtask', 'Añadir subtarea')), onEditingComplete: () {},
                  onSubmitted: (v) {
                    if (v.trim().isEmpty) return;
                    s.addParsed(parseQuick(v.trim(), DateTime.now(), listNames: [for (final l in s.activeLists) l.name]), parentId: task.id);
                    _newSub.clear();
                  },
                ),
              ]),
              SizedBox(height: phone ? 0 : 10),
              card([
                head(
                  Ic.link,
                  tr('Depends on', 'Depende de'),
                  trailing: Btn(tr('Add', 'Añadir'), icon: Ic.plus, ghost: true, dense: true, onTap: () => _addDependency(context, task)),
                ),
                for (final d in task.dependsOn)
                  if (s.tasks[d] != null)
                    SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Icon(s.tasks[d]!.isOpen ? Ic.lock : Ic.lockOpen, size: 15, color: C.faint),
                          const SizedBox(width: Sp.sm + 2),
                          Expanded(
                            child: Text(
                              s.tasks[d]!.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: Fs.md,
                                color: s.tasks[d]!.isOpen ? C.text2 : C.faint,
                                decoration: s.tasks[d]!.isOpen ? null : TextDecoration.lineThrough,
                                decorationColor: C.faint,
                              ),
                            ),
                          ),
                          IconBtn(Ic.mClose, size: 28, iconSize: 14, tip: tr('Remove', 'Quitar'), onTap: () => s.update(task, (t) => t.dependsOn = [...t.dependsOn]..remove(d))),
                        ],
                      ),
                    ),
              ]),
              SizedBox(height: phone ? 0 : 10),
              if (phone) card([AttachmentsSection(task: task)]) else AttachmentsSection(task: task),
              SizedBox(height: phone ? 0 : 10),
              if (phone) card([CommentsSection(key: ValueKey('c-${task.id}'), task: task)]) else CommentsSection(key: ValueKey('c-${task.id}'), task: task),
              const SizedBox(height: Sp.xl),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: phone ? 4 : 0),
                child: Text(
                tr('Created ${DateFormat('MMM d, y, HH:mm', 'en').format(task.createdAt)} · Edited ${DateFormat('MMM d, HH:mm', 'en').format(task.updatedAt)}', 'Creada ${DateFormat(Lang.es ? 'd MMM y, HH:mm' : 'MMM d, y, HH:mm', Lang.code).format(task.createdAt)} · Editada ${DateFormat(Lang.es ? 'd MMM, HH:mm' : 'MMM d, HH:mm', Lang.code).format(task.updatedAt)}') +
                (task.completedAt != null ? tr(' · Done ${DateFormat('MMM d, HH:mm', 'en').format(task.completedAt!)}', ' · Hecha ${DateFormat(Lang.es ? 'd MMM, HH:mm' : 'MMM d, HH:mm', Lang.code).format(task.completedAt!)}') : ''),
                textAlign: phone ? TextAlign.center : TextAlign.start,
                style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontFeatures: [FontFeature.tabularFigures()]),
              ),
              ),
            ],
          ),
          ),
        ),
      ],
    );
  }

  Future<void> _addTag(BuildContext context, Task task) async {
    final s = AppState.instance;
    final c = TextEditingController();
    final tags = s.allTags.where((x) => !task.tags.contains(x)).toList();
    final r = await showSqDialog<String>(
      context,
      width: 420,
      scroll: true,
      builder: (ctx) => SqAlert(
        title: tr('Tag', 'Etiqueta'),
        actions: dialogActions(ctx, ok: tr('Add', 'Añadir'), onOk: () => Navigator.pop(ctx, c.text)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Field(controller: c, autofocus: true, hint: tr('name or parent/child', 'nombre o padre/hija'), icon: Ic.hash, onSubmit: (v) => Navigator.pop(ctx, v)),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: Sp.md),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final t in tags) Chip2('#$t', color: tagColor(t), raised: true, onTap: () => Navigator.pop(ctx, t))],
              ),
            ],
          ],
        ),
      ),
    );
    Future.delayed(Mo.slow + const Duration(milliseconds: 200), c.dispose);
    final v = r?.trim().replaceAll('#', '').replaceAll(' ', '-');
    if (v != null && v.isNotEmpty && !task.tags.contains(v)) s.update(task, (t) => t.tags = [...t.tags, v]);
  }

  Future<void> _addDependency(BuildContext context, Task task) async {
    final s = AppState.instance;
    final r = await pickTask(context, title: tr('Depends on', 'Depende de'), exclude: {task.id, ...task.dependsOn});
    if (r != null) s.update(task, (t) => t.dependsOn = [...t.dependsOn, r.id]);
  }
}

class _CheckRow extends StatefulWidget {
  const _CheckRow({super.key, required this.task, required this.item, required this.index, required this.color});
  final Task task;
  final ChecklistItem item;
  final int index;
  final Color color;

  @override
  State<_CheckRow> createState() => _CheckRowState();
}

class _CheckRowState extends State<_CheckRow> {
  late final _c = TextEditingController(text: widget.item.title);
  final _focus = FocusNode();

  @override
  void didUpdateWidget(_CheckRow old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _c.text != widget.item.title) _c.text = widget.item.title;
  }

  @override
  void dispose() {
    flushSaves('t:${widget.task.id}:c${widget.item.id}');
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
        if (touch)
          SizedBox(
            width: 28,
            height: 40,
            child: OverflowBox(
              maxWidth: 80,
              maxHeight: 80,
              child: Transform.translate(offset: const Offset(-2, 0), child: CheckBurst(checked: widget.item.done, color: widget.color, size: 18, square: true, onTap: () => _edit((c) => c.done = !c.done))),
            ),
          )
        else ...[
          ReorderableDragStartListener(index: widget.index, child: Icon(Ic.mDragIndicator, size: 16, color: tq.muted)),
          CheckBurst(checked: widget.item.done, color: widget.color, size: 18, square: true, onTap: () => _edit((c) => c.done = !c.done)),
        ],
        Expanded(
          child: TextField(
            controller: _c,
            focusNode: _focus,
            style: TextStyle(color: widget.item.done ? tq.muted : tq.text, decoration: widget.item.done ? TextDecoration.lineThrough : null),
            decoration: InputDecoration(filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: touch ? 0 : 8, vertical: 10)),
            onChanged: (v) => saveSoon('t:${widget.task.id}:c${widget.item.id}', () => _edit((c) => c.title = v)),
          ),
        ),
        IconBtn(
          Ic.mClose,
          size: 30,
          iconSize: 15,
          tip: tr('Remove', 'Quitar'),
          onTap: () {
            final id = widget.item.id;
            s.update(widget.task, (t) => t.checklist.removeWhere((c) => c.id == id));
          },
        ),
      ],
    );
    if (!touch) return row;
    return ReorderableDelayedDragStartListener(
      index: widget.index,
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: row),
    );
  }
}

InputDecoration _addField(String hint) => InputDecoration(
  filled: false,
  hintText: hint,
  hintStyle: const TextStyle(color: C.faint, fontSize: Fs.md),
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  isDense: true,
  contentPadding: const EdgeInsets.symmetric(vertical: Sp.sm + 2),
  prefixIcon: const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Ic.plus, size: 16, color: C.faint)),
  prefixIconConstraints: const BoxConstraints(minWidth: 24, maxWidth: 24, minHeight: 20),
);

class _Props extends StatelessWidget {
  const _Props({required this.phone, required this.children});
  final bool phone;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => phone ? MGroup(inset: 52, children: children) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
}

class _Prop extends StatelessWidget {
  const _Prop({required this.icon, required this.label, required this.onTap, this.value, this.empty, this.valueColor, this.dot, this.child});
  final IconData icon;
  final String label;
  final String? value;
  final String? empty;
  final Color? valueColor;
  final int? dot;
  final Widget? child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!Nav.instance.wide) {
      return MPress(
        onTap: onTap,
        scale: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Sp.lg, 10, Sp.md, 10),
            child: Row(
              children: [
                SizedBox(width: 22, child: Icon(icon, size: 19, color: C.muted)),
                const SizedBox(width: 14),
                Text(
                  label,
                  style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text),
                ),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child:
                        child ??
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (dot != null) ...[
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(color: Color(dot!), shape: BoxShape.circle),
                              ),
                              const SizedBox(width: Sp.sm),
                            ],
                            Flexible(
                              child: Text(
                                value ?? empty ?? tr('Empty', 'Vacío'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: Fs.md,
                                  fontWeight: FontWeight.w500,
                                  color: value == null ? C.dim : (valueColor ?? C.muted),
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Ic.chevronRight, size: 16, color: C.dim),
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            height: 32,
            child: Row(
              children: [
                Icon(icon, size: 15, color: C.faint),
                const SizedBox(width: Sp.sm + 2),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: Fs.sm, color: C.faint),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Hover(
              onTap: onTap,
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              builder: (h) => ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: child != null
                      ? Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: child)
                      : Row(
                          children: [
                            if (dot != null) ...[
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(color: Color(dot!), shape: BoxShape.circle),
                              ),
                              const SizedBox(width: Sp.sm),
                            ],
                            Expanded(
                              child: Text(
                                value ?? empty ?? tr('Empty', 'Vacío'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: Fs.sm,
                                  fontWeight: FontWeight.w500,
                                  color: value == null ? (h ? C.muted : C.dim) : (valueColor ?? C.text2),
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
