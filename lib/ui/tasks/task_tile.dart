import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../motion/motion.dart' show StrikeText, SwipeAct, SwipeDo;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../dots.dart';
import '../dust.dart';
import 'priority_mark.dart';
import 'task_actions.dart';
import 'task_detail.dart';
import 'task_fx.dart';
import '../../app/icons.dart';
import '../glyph.dart';
import '../kit.dart';
import '../postits/postits.dart';
import '../focus/focus_view.dart';
import '../../app/lang.dart';

class TagPill extends StatelessWidget {
  const TagPill(this.tag, {super.key, this.onTap});
  final String tag;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = tagColor(tag);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 20,
        constraints: const BoxConstraints(maxWidth: 140),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(color: tintBg(c), borderRadius: BorderRadius.circular(R.xs)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Flexible(child: Text(tag, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xxs, height: 1, fontWeight: FontWeight.w500, color: tintInk(c)))),
        ]),
      ),
    );
  }
}

class MetaPill extends StatelessWidget {
  const MetaPill({super.key, this.icon, this.emoji, required this.text, this.color, this.bg});
  final IconData? icon;
  final String? emoji;
  final String text;
  final Color? color;
  final Color? bg;

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    final c = C.ink(color ?? tq.muted);
    return Container(
      height: 20,
      padding: EdgeInsets.symmetric(horizontal: bg == null ? 0 : 7),
      decoration: bg == null ? null : BoxDecoration(color: bg, borderRadius: BorderRadius.circular(R.xs)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: c), const SizedBox(width: 4)],
        Text(text, style: TextStyle(fontSize: Fs.xxs, height: 1, fontWeight: FontWeight.w500, color: c, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}

List<Task> subtasksFast(String id) {
  final s = AppState.instance;
  if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) return s.subtasksOf(id);
  var idx = _subIdx;
  if (idx == null) {
    idx = <String, List<Task>>{};
    for (final t in s.tasks.values) {
      final p = t.parentId;
      if (p != null && t.deletedAt == null) (idx[p] ??= []).add(t);
    }
    for (final l in idx.values) {
      l.sort((a, b) => a.order.compareTo(b.order));
    }
    _subIdx = idx;
    SchedulerBinding.instance.addPostFrameCallback((_) => _subIdx = null);
  }
  return idx[id] ?? const [];
}

Map<String, List<Task>>? _subIdx;

String? leftLabel(Task t, DateTime now) {
  if (t.due == null || !t.isOpen) return null;
  final target = t.hasTime ? t.due! : DateTime(t.due!.year, t.due!.month, t.due!.day, 23, 59);
  final d = target.difference(now);
  if (d.isNegative) return null;
  if (d.inMinutes < 60) return tr('in ${max(1, d.inMinutes)} min', 'en ${max(1, d.inMinutes)} min');
  if (d.inHours < 24) return tr('in ${d.inHours} h', 'en ${d.inHours} h');
  final days = calDays(now, t.due!);
  if (days > 30) return null;
  return tr('in $days d', 'en $days d');
}

bool repeats(Task t) => t.recurrence != null || t.shownOpen && Task.kept[t.id] != null;

/// [calm] quita el rojo de lo vencido cuando la sección ya lo dice; [showTime] esconde la hora si ya se ve al lado.
List<Widget> taskMeta(BuildContext context, Task t, {bool showList = true, bool showDate = true, bool todayLabel = true, bool calm = false, bool showTime = true, String? hideTag}) {
  final s = AppState.instance;
  final tq = Tq.of(context);
  final now = DateTime.now();
  final out = <Widget>[];
  if (t.priority != Priority.none) out.add(Tooltip(message: priorityNames[t.priority]!, child: PriorityMark(t.priority, off: !t.isOpen, size: 12)));
  if (repeats(t)) out.add(Icon(Ic.repeat, size: 12, color: tq.muted));
  if (t.due != null && (showDate || (t.hasTime && showTime))) {
    final today = dateOnly(now);
    final d = dateOnly(t.due!);
    final diff = calDays(today, d);
    final hot = t.isOverdue(now) || diff == 0;
    String day;
    if (diff == 0) {
      day = '';
    } else if (diff == 1) {
      day = tr('Tomorrow', 'Mañana');
    } else if (diff == -1) {
      day = tr('Yesterday', 'Ayer');
    } else {
      day = fmtShortDay(t.due!, now);
    }
    if (!showDate) day = '';
    final span = t.start != null && dateOnly(t.start!) != d && !t.isOverdue(now) && !dateOnly(t.start!).isBefore(today);
    if (span && showDate) day = '${calDays(today, dateOnly(t.start!)) == 0 ? tr('Today', 'Hoy') : fmtShortDay(t.start!, now)} → ${diff == 0 ? tr('today', 'hoy') : fmtShortDay(t.due!, now)}';
    out.add(Row(mainAxisSize: MainAxisSize.min, children: [
      if (day.isNotEmpty) Flexible(child: Text(day, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: t.isOverdue(now) && !t.hasTime && !calm ? C.late : tq.muted))),
      if (day.isNotEmpty && t.hasTime) const SizedBox(width: 5),
      if (t.hasTime && showTime)
        Text(fmtTime(t.due!),
            style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: !t.isOpen ? C.muted : (t.isOverdue(now) ? (calm ? C.muted : C.late) : (hot ? C.text : C.muted)), fontFeatures: const [FontFeature.tabularFigures()])),
      if (showDate && todayLabel && day.isEmpty && !t.hasTime) Text(tr('Today', 'Hoy'), style: TextStyle(fontSize: Fs.xs, color: C.text2, fontWeight: FontWeight.w500)),
    ]));
  }
  final left = leftLabel(t, now);
  if (left != null && t.hasTime && calDays(dateOnly(now), dateOnly(t.due!)) == 0 && !(t.due != null && dateOnly(t.due!) == dateOnly(now) && !t.hasTime)) out.add(MetaPill(text: left));
  if (t.duration != null) out.add(MetaPill(icon: Ic.clock, text: t.duration! >= 60 ? '${t.duration! ~/ 60} h${t.duration! % 60 > 0 ? ' ${t.duration! % 60}' : ''}' : '${t.duration} min'));
  if (s.isBlocked(t)) out.add(MetaPill(icon: Ic.lock, text: tr('Blocked', 'Bloqueada')));
  final subs = subtasksFast(t.id);
  if (subs.isNotEmpty || t.checklist.isNotEmpty) out.add(StepDots(subs.where((c) => c.isDone).length + t.checklist.where((c) => c.done).length, subs.length + t.checklist.length));
  if (t.focusMinutes > 0) out.add(MetaPill(icon: Ic.hourglass, text: '${t.focusMinutes} min'));
  if (t.notes.isNotEmpty) out.add(Icon(Ic.alignLeft, size: 12, color: tq.muted));
  if (t.reminders.isNotEmpty && t.due != null && t.isOpen) out.add(Icon(Ic.bell, size: 12, color: tq.muted));
  if (t.attachments.isNotEmpty) out.add(MetaPill(icon: Ic.paperclip, text: '${t.attachments.length}'));
  if (t.comments.isNotEmpty) out.add(MetaPill(icon: Ic.chatText, text: '${t.comments.length}'));
  if (!showDate && t.start != null && t.due != null && dateOnly(t.start!) != dateOnly(t.due!)) {
    out.add(MetaPill(icon: Ic.calendarPlus, text: '${t.start!.day}/${t.start!.month} - ${t.due!.day}/${t.due!.month}'));
  }
  final list = s.listOf(t);
  if (showList && list != null) out.add(_ListPill(icon: list.emoji.isEmpty ? Ic.list : glyphIcon(glyphKey(list.emoji)) ?? Ic.list, name: list.name, color: list.colorValue));
  for (final tag in t.tags.where((x) => x != hideTag).take(3)) {
    out.add(TagPill(tag));
  }
  return out;
}

class HushedMeta extends StatelessWidget {
  const HushedMeta({super.key, required this.on, required this.child});
  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(opacity: on ? .45 : 1, duration: reduceMotion ? Duration.zero : Mo.panel, curve: Mo.ease, child: child);
}

class TaskTile extends StatefulWidget {
  const TaskTile({
    super.key,
    required this.task,
    this.depth = 0,
    this.showList = true,
    this.showDate = true,
    this.todayLabel = true,
    this.calm = false,
    this.showTime = true,
    this.dense = false,
    this.draggable = false,
    this.reorder = true,
    this.card = false,
    this.columns = false,
    this.hideTag,
  });

  final Task task;
  final int depth;
  final bool showList;
  final bool showDate;
  final bool todayLabel;
  final bool calm;
  final bool showTime;
  final bool dense;
  final bool draggable;
  final bool reorder;
  final bool card;

  final bool columns;

  final String? hideTag;

  @override
  State<TaskTile> createState() => _TaskTileState();
}

bool _lastTouch = false;

class _TaskTileState extends State<TaskTile> {
  bool _closing = false;
  bool _expanded = true;
  bool _hover = false;
  final _dustKey = GlobalKey();

  Task get t => widget.task;

  @override
  void initState() {
    super.initState();
    registerDust(widget.task.id, _dustKey);
    _closing = TaskFx.instance.closing(widget.task.id);
    TaskFx.instance.addListener(_fx);
  }

  void _fx() {
    final v = TaskFx.instance.closing(t.id);
    if (mounted && v != _closing) setState(() => _closing = v);
  }

  @override
  void didUpdateWidget(TaskTile old) {
    super.didUpdateWidget(old);
    if (old.task.id != widget.task.id) {
      unregisterDust(old.task.id, _dustKey);
      registerDust(widget.task.id, _dustKey);
    }
  }

  @override
  void dispose() {
    TaskFx.instance.removeListener(_fx);
    unregisterDust(widget.task.id, _dustKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    final s = AppState.instance;
    final nav = Nav.instance;
    final done = t.status != TaskStatus.open || _closing;
    final ring = t.priority == Priority.none ? C.dim : priorityColor(t.priority, tq.muted);
    final subs = subtasksFast(t.id);
    final selected = nav.selected.contains(t.id);
    final isOpenInPanel = nav.wide && nav.openTask == t.id;
    final progress = s.inProgress(t);
    final meta = taskMeta(context, t, showList: widget.showList, showDate: widget.showDate, todayLabel: widget.todayLabel, calm: widget.calm, showTime: widget.showTime, hideTag: widget.hideTag);
    final phone = !nav.wide;
    final wideCols = widget.columns && !phone;

    Widget buildBody(Key? key, {bool dragged = false}) {
      final cols = wideCols && !dragged;
      return RepaintBoundary(key: key, child: Listener(
      onPointerDown: (e) {
        final touch = e.kind == PointerDeviceKind.touch;
        if (touch != _lastTouch) {
          _lastTouch = touch;
          setState(() {});
        }
      },
      child: MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: Mo.fast,
        margin: EdgeInsets.only(left: widget.depth * 26.0 + (selected && phone ? 6 : 0), right: selected && phone ? 6 : 0, bottom: widget.card ? 8 : (phone ? 0 : 2)),
        decoration: BoxDecoration(
          color: selected && phone
              ? C.s6
              : selected || isOpenInPanel
              ? C.active
              : widget.card
                  ? (_hover ? (C.light ? C.s6 : C.s5) : C.s3)
                  : (_hover ? C.hover : Colors.transparent),
          borderRadius: BorderRadius.circular(phone && !widget.card ? R.lg : (widget.card ? R.md : R.sm)),
          border: Border.all(color: Colors.transparent),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(R.sm),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            hoverColor: Colors.transparent,
            focusColor: Colors.transparent,
            onTap: () => nav.selecting ? nav.toggleSelected(t.id) : openTask(context, t),
            onLongPress: () {
              haptic(true);
              nav.toggleSelected(t.id);
            },
            onSecondaryTapUp: (d) => showTaskMenu(context, t, d.globalPosition),
            child: Stack(children: [
              if (phone && !nav.selecting && !t.isNote) Positioned(left: 0, top: 0, width: 48, height: 48, child: GestureDetector(behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTap: () => finishTask(context, t))),
              Padding(
              padding: EdgeInsets.fromLTRB(phone ? (selected ? 2 : 8) : 4, widget.dense ? 1 : (phone ? 5 : 3), phone ? 14 : 10, widget.dense ? 1 : (phone ? 5 : 3)),
              child: Row(crossAxisAlignment: cols ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
                if (nav.selecting)
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: Center(
                      child: AnimatedContainer(
                      duration: Mo.fast,
                      curve: Mo.ease,
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: selected ? (phone ? C.text : tq.accent) : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(color: selected ? (phone ? C.text : tq.accent) : C.dim, width: 1.5),
                      ),
                      child: selected ? Icon(Ic.mCheck, size: 12, color: phone ? C.onPrimary : onAccent(tq.accent)) : null,
                    ),
                    ),
                  )
                else if (t.isNote)
                  SizedBox(width: 34, height: 34, child: Center(child: Icon(Ic.stickyNote, size: 16, color: tq.muted)))
                else
                  CheckBurst(checked: done, wontDo: t.status == TaskStatus.wontDo, color: ring, half: progress, onTap: () => finishTask(context, t), size: phone ? 18 : 16, square: false),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: cols ? 0 : 8),
                    child: _Giveway(enabled: !cols && !phone, on: _hover && !_lastTouch && !nav.selecting && !t.inTrash, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      AnimatedDefaultTextStyle(
                        duration: Mo.base,
                        style: TextStyle(
                          fontFamily: appFont,
                          fontSize: phone ? Fs.base : Fs.md,
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -.1,
                          color: done ? C.faint : tq.text,
                        ),
                        child: Row(children: [
                          if (t.pinned) Padding(padding: EdgeInsets.only(right: 5), child: Icon(IcF.pin, size: 12, color: C.muted)),
                          Flexible(child: StrikeText(t.title, struck: done, maxLines: cols ? 1 : 2, color: C.faint)),
                          if (s.postItsOn('t:${t.id}').isNotEmpty) Padding(padding: const EdgeInsets.only(left: Sp.sm), child: PostItMark(place: 't:${t.id}')),
                        ]),
                      ),
                      if (!cols && meta.isNotEmpty && (t.shownOpen || t.inTrash) && s.showDetails)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 2),
                          child: HushedMeta(on: done, child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: meta)),
                        ),
                      if (!cols) SizedBox(height: meta.isNotEmpty && (t.shownOpen || t.inTrash) && s.showDetails ? 4 : 8),
                    ])),
                  ),
                ),
                if (cols) HushedMeta(on: done, child: _TaskCols(task: t, hover: _hover && !_lastTouch && !nav.selecting, showList: widget.showList, showDate: widget.showDate, calm: widget.calm, details: s.showDetails && (t.shownOpen || t.inTrash))),
                if (subs.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: cols ? 0 : 3),
                    child: Hover(
                      onTap: () => setState(() => _expanded = !_expanded),
                      builder: (h) => SizedBox(
                        width: 28,
                        height: 28,
                        child: AnimatedRotation(
                            turns: _expanded ? 0 : -.25,
                            duration: Mo.base,
                            curve: Mo.ease,
                            child: Icon(Ic.mExpandMoreRounded, size: 18, color: h ? C.text : C.faint)),
                      ),
                    ),
                  ),
              ]),
            ),
            ]),
          ),
        ),
      ),
    )));
    }
    final body = buildBody(_dustKey);

    Future<void> trash() => deleteTasks(context, [t]).done;

    Widget tile = t.inTrash
        ? body
        : Nav.instance.wide && !_lastTouch
            ? _HoverActions(
                inset: widget.card ? 8 : 2,
                actions: [
                  (Ic.calendar, tr('Date', 'Fecha'), () => editDue(context, [t])),
                  (Ic.timer, tr('Start Focus', 'Empezar Focus'), () {
                    FocusController.instance.setTask(t.id);
                    FocusController.instance.start();
                  }),
                  (Ic.trash2, tr('Delete', 'Borrar'), trash),
                ],
                child: body,
              )
            : ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SwipeAct(
            key: ValueKey('d-${t.id}'),
            right: SwipeDo(done ? tr('Mark as not done', 'Marcar sin hacer') : tr('Complete', 'Completar'), done ? Ic.rotateCcw : Ic.mCheckRounded, C.green, () async => finishTask(context, t)),
            left: SwipeDo(tr('Move to trash', 'Mover a la papelera'), Ic.trash2, C.red, trash),
            child: body,
          ),
        );

    if (widget.draggable && widget.reorder && !t.inTrash) {
      final inner = tile;
      tile = DragTarget<String>(
        onWillAcceptWithDetails: (d) => d.data != t.id && s.tasks[d.data]?.parentId == t.parentId,
        onAcceptWithDetails: (d) {
          final moved = s.tasks[d.data];
          if (moved == null) return;
          haptic(true);
          final siblings = s.tasks.values
              .where((x) => x.parentId == t.parentId && x.listId == t.listId && x.deletedAt == null && x.isOpen)
              .toList()
            ..sort((a, b) => a.order.compareTo(b.order));
          if (moved.listId != t.listId || moved.sectionId != t.sectionId) {
            s.update(moved, (m) {
              m.listId = t.listId;
              m.sectionId = t.sectionId;
            }, label: tr('Move task', 'Mover tarea'));
          }
          s.moveBefore(moved, t, siblings);
          if (s.sortBy != SortBy.manual) {
            s.setSetting('sortBy', SortBy.manual.index);
            toast(context, tr('Sort changed to manual', 'Orden cambiado a manual'));
          }
        },
        builder: (ctx, cand, _) => Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: cand.isNotEmpty ? 3 : 0,
            margin: EdgeInsets.only(left: widget.depth * 26.0 + 8, right: 8, bottom: cand.isNotEmpty ? 3 : 0),
            decoration: BoxDecoration(color: tq.accent, borderRadius: BorderRadius.circular(2)),
          ),
          inner,
        ]),
      );
    }

    if (widget.draggable) {
      final feedback = _DragFeedback(child: SizedBox(width: 300, child: Container(clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.lineStrong)), child: buildBody(null, dragged: true))));
      final ghost = Opacity(opacity: .3, child: buildBody(null));
      tile = nav.wide && !_lastTouch
          ? Draggable<String>(
              data: t.id,
              onDragStarted: () => haptic(true),
              feedback: feedback,
              childWhenDragging: ghost,
              child: tile,
            )
          : LongPressDraggable<String>(
              data: t.id,
              delay: const Duration(milliseconds: 220),
              onDragStarted: () => haptic(true),
              feedback: feedback,
              childWhenDragging: ghost,
              child: tile,
            );
    }

    return TaskLeave(task: t, child: Column(mainAxisSize: MainAxisSize.min, children: [
      CursorMark(id: t.id, child: t.inTrash ? tile : PostItTarget(place: 't:${t.id}', r: R.sm, child: tile)),
      AnimatedSize(
        duration: springMs,
        curve: spring,
        alignment: Alignment.topCenter,
        child: subs.isEmpty || !_expanded
            ? const SizedBox(width: double.infinity)
            : Column(children: [
                for (final sub in subs)
                  if (sub.shownOpen || s.showCompleted) TaskTile(key: ValueKey(sub.id), task: sub, depth: widget.depth + 1, showList: false, dense: true, columns: widget.columns),
              ]),
      ),
    ]));
  }
}

class _DragFeedback extends StatefulWidget {
  const _DragFeedback({required this.child});
  final Widget child;

  @override
  State<_DragFeedback> createState() => _DragFeedbackState();
}

class _DragFeedbackState extends State<_DragFeedback> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Mo.slow)..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final v = Mo.settle.transform(_c.value);
        return Transform.rotate(angle: -.02 * v, child: Transform.scale(scale: 1 + .02 * v, child: child));
      },
      child: Material(
        color: Colors.transparent,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: Sh.lifted,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _Giveway extends StatelessWidget {
  const _Giveway({required this.enabled, required this.on, required this.child});
  final bool enabled;
  final bool on;
  final Widget child;

  static const _room = 94.0;

  @override
  Widget build(BuildContext context) => !enabled
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(end: on ? 1 : 0),
          duration: reduceMotion ? Duration.zero : Mo.fast,
          builder: (_, v, child) => ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) {
              final end = ((r.width - _room) / r.width).clamp(0.0, 1.0);
              return LinearGradient(colors: [Colors.black, Colors.black.withValues(alpha: 1 - v)], stops: [(end - 24 / r.width).clamp(0.0, 1.0), end]).createShader(r);
            },
            child: child,
          ),
          child: SizedBox(width: double.infinity, child: child),
        );
}

class _HoverActions extends StatefulWidget {
  const _HoverActions({required this.child, required this.actions, this.inset = 0});
  final Widget child;
  final double inset;
  final List<(IconData, String, VoidCallback)> actions;
  @override
  State<_HoverActions> createState() => _HoverActionsState();
}

class _HoverActionsState extends State<_HoverActions> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: Stack(children: [
        widget.child,
        Positioned(
          right: 8,
          top: 0,
          bottom: widget.inset,
          child: IgnorePointer(
            ignoring: !_h,
            child: AnimatedOpacity(
              opacity: _h ? 1 : 0,
              duration: Mo.fast,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: C.s5,
                    borderRadius: BorderRadius.circular(R.sm + 2),
                    border: Border.all(color: C.line),
                    boxShadow: C.light ? Sh.thumb : null,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final (icon, tip, onTap) in widget.actions) IconBtn(icon, tip: tip, size: 28, iconSize: 14, onTap: onTap),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _ListPill extends StatelessWidget {
  const _ListPill({required this.icon, required this.name, required this.color});
  final IconData icon;
  final String name;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: C.tone(color)),
        const SizedBox(width: 4),
        Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted))),
      ]);
}

class _TaskCols extends StatelessWidget {
  const _TaskCols({required this.task, this.hover = false, required this.showList, required this.showDate, required this.calm, required this.details});
  final Task task;
  final bool hover;
  final bool showList;
  final bool showDate;
  final bool calm;
  final bool details;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final t = task;
    final now = DateTime.now();
    final list = s.listOf(t);
    final subs = subtasksFast(t.id);
    final total = subs.length + t.checklist.length;
    final made = subs.where((x) => x.isDone).length + t.checklist.where((x) => x.done).length;
    final late = t.isOverdue(now) && !calm;
    String when = '';
    if (t.due != null) {
      final diff = calDays(dateOnly(now), dateOnly(t.due!));
      final day = switch (diff) {
        0 => showDate || !t.hasTime ? tr('Today', 'Hoy') : '',
        1 => showDate || !t.hasTime ? tr('Tomorrow', 'Mañana') : '',
        -1 => tr('Yesterday', 'Ayer'),
        > 1 && < 7 => fmtShortDay(t.due!, now),
        _ => DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!).replaceAll('.', ''),
      };
      when = [if (day.isNotEmpty) day, if (t.hasTime) fmtTime(t.due!)].join(' ');
    }
    final st = TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]);
    Widget mark(IconData i, String tip) => Padding(padding: const EdgeInsets.only(left: 10), child: Tooltip(message: tip, child: Icon(i, size: 13, color: C.dim)));
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (details) ...[
        for (final tag in t.tags.take(2)) Padding(padding: const EdgeInsets.only(left: 6), child: TagPill(tag)),
        if (s.isBlocked(t)) mark(Ic.lock, tr('Blocked', 'Bloqueada')),
        if (repeats(t)) mark(Ic.repeat, tr('Repeats', 'Se repite')),
        if (t.notes.isNotEmpty) mark(Ic.alignLeft, tr('Has notes', 'Tiene notas')),
        if (t.attachments.isNotEmpty) mark(Ic.paperclip, tr('Attachments', 'Adjuntos')),
        if (t.comments.isNotEmpty) mark(Ic.chatText, tr('Comments', 'Comentarios')),
        if (t.reminders.isNotEmpty && t.due != null) mark(Ic.bell, tr('Reminder', 'Recordatorio')),
        if (total > 0) ...[
          const SizedBox(width: 12),
          StepDots(made, total),
        ],
      ],
      const SizedBox(width: Sp.lg),
      if (showList)
        SizedBox(
          width: 164,
          child: list == null ? null : _ListPill(icon: list.emoji.isEmpty ? Ic.list : glyphIcon(glyphKey(list.emoji)) ?? Ic.list, name: list.name, color: list.colorValue),
        ),
      AnimatedOpacity(
        duration: Mo.fast,
        opacity: hover ? 0 : 1,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 104,
        child: Text(when, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: st.copyWith(color: !t.isOpen ? C.dim : (late ? C.late : C.muted))),
      ),
      const SizedBox(width: Sp.md),
      SizedBox(
        width: 18,
        child: t.priority == Priority.none ? null : Tooltip(message: priorityNames[t.priority]!, child: Center(child: PriorityMark(t.priority, off: !t.isOpen))),
      ),
        ]),
      ),
    ]);
  }
}

class StepDots extends StatelessWidget {
  const StepDots(this.done, this.total, {super.key});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('$done of $total steps', '$done de $total pasos'),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (total <= 8) ...[
            SizedBox(width: total * 9 - 4, height: 14, child: Center(child: DotTrack.count(done, total))),
            const SizedBox(width: 6),
          ],
          Text('$done/$total', style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      );
}
