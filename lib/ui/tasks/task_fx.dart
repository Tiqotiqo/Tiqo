import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../dust.dart';
import '../kit.dart' show FocusRing, keyboardNav, reduceMotion;
import '../mascot.dart' show MascotCheer;
import '../../logic/task_event.dart';
import 'ask_subtasks.dart';
import 'task_actions.dart';
import 'task_detail.dart';

///
class TaskFx extends ChangeNotifier {
  TaskFx._() {
    Nav.instance.addListener(_place);
  }
  static final instance = TaskFx._();

  final _timers = <String, Timer>{};
  final _rects = <String, Rect>{};
  Object? _at;

  void _place() {
    final n = Nav.instance;
    final at = (n.dest, n.sel, n.tab, n.split);
    if (at == _at) return;
    _at = at;
    Task.kept.clear();
  }

  bool closing(String id) => _timers.containsKey(id);

  Rect? takeRect(String id) => _rects.remove(id);

  void drop(String id, Rect from) {
    _rects[id] = from;
    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) => _rects.remove(id)));
  }

  void cancel(String id) {
    final t = _timers.remove(id);
    if (t == null) return;
    t.cancel();
    notifyListeners();
  }

  void _run(String id, VoidCallback done) {
    if (reduceMotion) return done();
    _timers[id] = Timer(const Duration(milliseconds: 560), () {
      _timers.remove(id);
      done();
      notifyListeners();
    });
    notifyListeners();
  }

  static Rect? rectOf(String id) {
    for (final k in dustKeys[id] ?? const <GlobalKey>{}) {
      final box = k.currentContext?.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) return box.localToGlobal(Offset.zero) & box.size;
    }
    return null;
  }
}

Future<void> finishTask(BuildContext context, Task t, {bool moved = false}) async {
  final s = AppState.instance;
  final fx = TaskFx.instance;
  if (t.inTrash || t.isNote) return;
  if (fx.closing(t.id)) return fx.cancel(t.id);
  if (!t.isOpen) {
    if (!t.shownOpen) {
      final from = TaskFx.rectOf(t.id);
      if (from != null) fx.drop(t.id, from);
      Wipe.instance.comeBack([t.id]);
    }
    s.toggle(t);
    return;
  }
  final kids = t.recurrence == null && !Nav.instance.selecting ? s.openSubtasks(t) : const <Task>[];
  final all = kids.isEmpty ? true : await askSubtasks(context, t, kids);
  if (all == null || !context.mounted) return;
  if (moved) {
    s.group(tr('Complete task', 'Completar tarea'), () {
      if (t.column != null) s.update(t, (x) => x.column = null);
      all ? s.complete(t, keep: false) : s.completeAlone(t);
    });
    Task.kept.remove(t.id);
    MascotCheer.fire();
    return doneToast(context, t);
  }
  fx._run(t.id, () {
    final now = s.tasks[t.id];
    if (now == null || !now.isOpen) return;
    all ? s.complete(now) : s.completeAlone(now);
    MascotCheer.fire();
    doneToast(context, now);
  });
}

DateTime _lastDone = DateTime(2000);

void doneToast(BuildContext context, Task t) {
  final next = t.isOpen && t.recurrence != null && t.due != null;
  final text = next ? tr('Done. Next: ${fmtDue(t, DateTime.now())}', 'Hecha. Siguiente: ${fmtDue(t, DateTime.now())}') : tr('Task completed', 'Tarea completada');
  final now = DateTime.now();
  final together = now.difference(_lastDone).inMilliseconds < 200;
  _lastDone = now;
  String many(int n) => n == 1 ? text : tr('$n tasks completed', '$n tareas completadas');
  if (!together) endPile();
  toast(context, text, undo: true, many: many);
}

class TaskLeave extends StatelessWidget {
  const TaskLeave({super.key, required this.task, required this.child});
  final Task task;
  final Widget child;

  @override
  Widget build(BuildContext context) => Leave(ids: [task.id], child: child);
}

class TaskSpot extends StatefulWidget {
  const TaskSpot({super.key, required this.id, required this.child});
  final String id;
  final Widget child;

  @override
  State<TaskSpot> createState() => _TaskSpotState();
}

class _TaskSpotState extends State<TaskSpot> {
  final _k = GlobalKey();

  @override
  void initState() {
    super.initState();
    registerDust(widget.id, _k);
  }

  @override
  void didUpdateWidget(TaskSpot old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    unregisterDust(old.id, _k);
    registerDust(widget.id, _k);
  }

  @override
  void dispose() {
    unregisterDust(widget.id, _k);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(key: _k, child: widget.child);
}

class _Snap {
  _Snap(this.rect, this.at, this.image);

  final Rect rect;
  final Offset at;
  final ui.Image image;
}

class TaskMorph {
  TaskMorph._(this._area, this._from, this._old, this._tone);
  final Rect _area;
  final Map<String, _Snap> _from;
  final Set<GlobalKey> _old;
  final Color _tone;

  static const time = Duration(milliseconds: 460);

  static const Curve arrive = _Arrive();

  static Color _toneOf(String view) => view == 'kanban' ? C.s4 : C.s4.withValues(alpha: 0);

  static TaskMorph? capture(RenderObject? area, {required String view}) {
    if (reduceMotion || area is! RenderBox || !area.attached || !area.hasSize) return null;
    final box = area.localToGlobal(Offset.zero) & area.size;
    final from = <String, _Snap>{};
    final old = <GlobalKey>{};
    dustKeys.forEach((id, keys) {
      old.addAll(keys);
      if (from.length >= 24) return;
      final r = _snap(keys, box);
      if (r != null) from[id] = r;
    });
    return from.isEmpty ? null : TaskMorph._(box, from, old, _toneOf(view));
  }

  static _Snap? _snap(Iterable<GlobalKey> keys, Rect area) {
    for (final k in keys) {
      final ctx = k.currentContext, b = ctx?.findRenderObject();
      if (ctx == null || b is! RenderRepaintBoundary || !b.attached || !b.hasSize || b.size.width > 2600) continue;
      final r = b.localToGlobal(Offset.zero) & b.size, cut = r.intersect(area);
      if (cut.width < 8 || cut.height < 8) continue;
      try {
        return _Snap(cut, r.topLeft - cut.topLeft, b.toImageSync(pixelRatio: View.of(ctx).devicePixelRatio));
      } catch (_) {}
    }
    return null;
  }

  void _drop() {
    for (final s in _from.values) {
      s.image.dispose();
    }
  }

  void play(BuildContext context, {required String view, int tries = 3}) {
    final tone = _toneOf(view);
    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) {
          final overlay = context.mounted ? Overlay.maybeOf(context, rootOverlay: true) : null;
          final obox = overlay?.context.findRenderObject();
          if (overlay == null || obox is! RenderBox) return _drop();
          final shift = obox.globalToLocal(Offset.zero);
          final trips = <(_Snap, _Snap)>[];
          for (final MapEntry(key: id, value: a) in _from.entries) {
            final b = _snap((dustKeys[id] ?? const <GlobalKey>{}).where((k) => !_old.contains(k)), _area);
            if (b != null) trips.add((a, b));
          }
          if (trips.isEmpty) return tries > 0 && context.mounted ? play(context, view: view, tries: tries - 1) : _drop();
          final dpr = View.of(context).devicePixelRatio;
          late OverlayEntry e;
          e = OverlayEntry(
            builder: (_) => IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: time,
                onEnd: () => e.remove(),
                builder: (_, v, _) => CustomPaint(size: Size.infinite, painter: _MorphPainter(trips, _area, shift, _tone, tone, v, dpr)),
              ),
            ),
          );
          e.addListener(() {
            if (e.mounted) return;
            _drop();
            for (final (_, b) in trips) {
              b.image.dispose();
            }
          });
          overlay.insert(e);
        }));
  }
}

class _Arrive extends Curve {
  const _Arrive();

  @override
  double transformInternal(double t) => .004 + .996 * const Interval(.66, .9, curve: Mo.enter).transform(t);
}

class _MorphPainter extends CustomPainter {
  _MorphPainter(this.trips, this.area, this.shift, this.from, this.to, this.v, this.dpr);
  final List<(_Snap, _Snap)> trips;
  final Rect area;
  final Offset shift;
  final Color from, to;
  final double v, dpr;

  static const _go = SpringCurve(stiffness: 240, damping: 30);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(shift.dx, shift.dy)
      ..clipRect(area);
    final gone = 1 - ((v - .9) / .1).clamp(0.0, 1.0);
    for (final (i, (a, b)) in trips.indexed) {
      final late = min(i, 10) * .016, k = ((v - late) / (.8 - late)).clamp(0.0, 1.0);
      final r = Rect.lerp(a.rect, b.rect, _go.transform(k))!, turn = Mo.move.transform(((k - .08) / .5).clamp(0.0, 1.0));
      final card = Color.lerp(from, to, turn)!;
      final shape = RRect.fromRectAndRadius(r, const Radius.circular(R.md));
      canvas
        ..save()
        ..clipRRect(shape);
      if (card.a > 0) canvas.drawRRect(shape, Paint()..color = card.withValues(alpha: card.a * gone));
      void draw(_Snap s, double o) {
        if (o <= 0) return;
        final w = s.image.width / dpr, h = s.image.height / dpr;
        canvas.drawImageRect(s.image, Offset.zero & Size(s.image.width * 1.0, s.image.height * 1.0), (r.topLeft + s.at) & Size(w, h), Paint()
          ..color = Color.fromRGBO(0, 0, 0, o)
          ..filterQuality = FilterQuality.low);
      }

      draw(a, (1 - turn) * gone);
      draw(b, turn * gone);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MorphPainter o) => o.v != v;
}

final taskCursor = ValueNotifier<String?>(null);

class CursorMark extends StatelessWidget {
  const CursorMark({super.key, required this.id, required this.child, this.r = R.sm});
  final String id;
  final double r;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: taskCursor,
        child: child,
        builder: (_, at, child) => FocusRing(on: at == id, r: r, child: child!),
      );
}

class TaskKeys extends StatefulWidget {
  const TaskKeys({super.key, required this.columns, required this.child});
  final List<List<Task>> Function() columns;
  final Widget child;

  @override
  State<TaskKeys> createState() => _TaskKeysState();
}

class _TaskKeysState extends State<TaskKeys> {
  final _node = FocusNode(debugLabel: 'tareas', skipTraversal: true);
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    if (taskCursor.value != null) WidgetsBinding.instance.addPostFrameCallback((_) => taskCursor.value = null);
    FocusManager.instance.addListener(_reclaim);
    _reclaim();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reclaim);
    _node.dispose();
    super.dispose();
  }

  void _reclaim() {
    if (_asked || !Nav.instance.wide) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => scheduleMicrotask(() {
          _asked = false;
          if (!mounted || _node.hasFocus || !(ModalRoute.of(context)?.isCurrent ?? true) || !TickerMode.valuesOf(context).enabled) return;
          final p = FocusManager.instance.primaryFocus;
          if (p == null || _node.ancestors.contains(p)) _node.requestFocus();
        }));
  }

  Task? get _at => AppState.instance.tasks[taskCursor.value ?? Nav.instance.openTask];

  void _move(int dx, int dy) {
    final cols = widget.columns().where((c) => c.isNotEmpty).toList();
    if (cols.isEmpty) return;
    final id = taskCursor.value ?? Nav.instance.openTask;
    var c = cols.indexWhere((l) => l.any((t) => t.id == id));
    int r;
    if (c < 0) {
      c = 0;
      r = 0;
    } else {
      r = cols[c].indexWhere((t) => t.id == id);
      c = (c + dx).clamp(0, cols.length - 1);
      r = (r + dy).clamp(0, cols[c].length - 1);
    }
    final next = cols[c][r].id;
    keyboardNav.value = true;
    taskCursor.value = next;
    if (Nav.instance.openTask != null) Nav.instance.open(next);
    for (final k in dustKeys[next] ?? const <GlobalKey>{}) {
      final ctx = k.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject();
      final view = context.findRenderObject();
      if (box is! RenderBox || view is! RenderBox || !box.hasSize) continue;
      final y = view.globalToLocal(box.localToGlobal(Offset.zero)).dy;
      if (dx == 0 && y > 48 && y + box.size.height < view.size.height - 72) continue;
      Scrollable.ensureVisible(ctx, alignment: .4, duration: reduceMotion ? Duration.zero : Mo.base, curve: Mo.enter);
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final kb = HardwareKeyboard.instance;
    if (kb.isControlPressed || kb.isMetaPressed || kb.isAltPressed) return KeyEventResult.ignored;
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText || FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final mine = _node.hasPrimaryFocus;
    final step = switch (k) {
      LogicalKeyboardKey.keyJ => (0, 1),
      LogicalKeyboardKey.keyK => (0, -1),
      LogicalKeyboardKey.arrowDown when mine => (0, 1),
      LogicalKeyboardKey.arrowUp when mine => (0, -1),
      LogicalKeyboardKey.arrowRight when mine => (1, 0),
      LogicalKeyboardKey.arrowLeft when mine => (-1, 0),
      _ => null,
    };
    if (step != null) {
      _move(step.$1, step.$2);
      return KeyEventResult.handled;
    }
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.escape && taskCursor.value != null && Nav.instance.openTask == null && !Nav.instance.selecting) {
      taskCursor.value = null;
      return KeyEventResult.handled;
    }
    final s = AppState.instance;
    final nav = Nav.instance;
    final many = nav.selecting ? [for (final id in nav.selected) s.tasks[id]].whereType<Task>().toList() : [?_at];
    final list = many.where((t) => !t.inTrash).toList();
    if (list.isEmpty) return KeyEventResult.ignored;
    final t = list.first;
    final prio = switch (k) {
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => Priority.high,
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => Priority.medium,
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => Priority.low,
      LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => Priority.none,
      _ => null,
    };
    if (prio != null) {
      s.batch(tr('Change priority', 'Cambiar prioridad'), list, (t) => t.priority = prio);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyX || (mine && k == LogicalKeyboardKey.space)) {
      final cols = widget.columns();
      if (!nav.selecting && t.isOpen && !TaskFx.instance.closing(t.id)) {
        for (final c in cols) {
          final i = c.indexWhere((x) => x.id == t.id);
          if (i < 0 || c.length < 2) continue;
          final next = c[i + 1 < c.length ? i + 1 : i - 1].id;
          Future.delayed(const Duration(milliseconds: 600), () {
            if (mounted && taskCursor.value == t.id && !t.isOpen) taskCursor.value = next;
          });
        }
      }
      for (final t in list) {
        finishTask(context, t);
      }
      nav.clearSelection();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyD) {
      editDue(context, list);
      return KeyEventResult.handled;
    }
    if (nav.selecting) return KeyEventResult.ignored;
    if (mine && (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter)) {
      taskCursor.value = t.id;
      openTask(context, t);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyE) {
      taskCursor.value = t.id;
      editTaskTitle.value = t.id;
      if (nav.openTask != t.id) openTask(context, t);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.delete) {
      taskCursor.value = null;
      deleteTasks(context, [t]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => taskCursor.value = null,
        child: Focus(focusNode: _node, onKeyEvent: _key, child: widget.child),
      );
}
