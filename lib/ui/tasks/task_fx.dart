import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../dust.dart';
import '../kit.dart' show FocusRing, keyboardNav, reduceMotion;
import '../mascot.dart' show MascotCheer;
import 'task_actions.dart';
import 'task_detail.dart';

/// Lo que está pasando con una tarea al marcarla. Es común: si se ve en la lista y en su ficha, las dos la cierran a la vez.
class TaskFx extends ChangeNotifier {
  TaskFx._();
  static final instance = TaskFx._();

  final _phase = <String, int>{};
  final _timers = <String, List<Timer>>{};
  final _gone = <String>{};
  final _rects = <String, Rect>{};

  bool closing(String id) => _phase.containsKey(id);
  bool leaving(String id) => (_phase[id] ?? 0) > 1;

  bool takeReturn(Task t) => t.isOpen && _gone.remove(t.id);

  /// Dónde estaba la ficha al completarse, para que vuele desde ahí a su columna nueva.
  Rect? takeRect(String id) => _rects.remove(id);

  void _set(String id, int? v) {
    v == null ? _phase.remove(id) : _phase[id] = v;
    notifyListeners();
  }

  void cancel(String id) {
    for (final t in _timers.remove(id) ?? const <Timer>[]) {
      t.cancel();
    }
    if (_phase.containsKey(id)) _set(id, null);
  }

  void _run(Task t, VoidCallback done) {
    final id = t.id;
    if (reduceMotion) return done();
    _set(id, 1);
    _timers[id] = [
      if (t.recurrence == null) Timer(const Duration(milliseconds: 300), () => _set(id, 2)),
      Timer(const Duration(milliseconds: 560), () {
        _timers.remove(id);
        final r = rectOf(id);
        if (r != null) {
          _rects[id] = r;
          WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) => _rects.remove(id)));
        }
        done();
        if (!t.isOpen) _gone.add(id);
        _set(id, null);
      }),
    ];
  }

  static Rect? rectOf(String id) {
    for (final k in dustKeys[id] ?? const <GlobalKey>{}) {
      final box = k.currentContext?.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) return box.localToGlobal(Offset.zero) & box.size;
    }
    return null;
  }
}

/// La única forma de marcar una tarea en estas pantallas: se cierra el aro, se tacha, sale y se puede deshacer.
/// Tocarla otra vez mientras se cierra la deja como estaba.
void finishTask(BuildContext context, Task t) {
  final s = AppState.instance;
  final fx = TaskFx.instance;
  if (t.inTrash || t.isNote) return;
  if (fx.closing(t.id)) return fx.cancel(t.id);
  if (!t.isOpen) {
    s.toggle(t);
    return;
  }
  fx._run(t, () {
    if (!t.isOpen) return;
    s.complete(t);
    MascotCheer.fire();
    doneToast(context, t);
  });
}

void doneToast(BuildContext context, Task t) {
  final next = t.isOpen && t.recurrence != null && t.due != null;
  toast(
    context,
    next ? tr('Done. Next: ${fmtDue(t, DateTime.now())}', 'Hecha. Siguiente: ${fmtDue(t, DateTime.now())}') : tr('Task completed', 'Tarea completada'),
    undo: true,
  );
}

/// La fila se recoge al completarse y vuelve a abrirse si se deshace.
class TaskLeave extends StatefulWidget {
  const TaskLeave({super.key, required this.task, required this.child, this.enabled = true});
  final Task task;
  final Widget child;
  final bool enabled;

  @override
  State<TaskLeave> createState() => _TaskLeaveState();
}

class _TaskLeaveState extends State<TaskLeave> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), reverseDuration: const Duration(milliseconds: 250), value: 1);

  @override
  void initState() {
    super.initState();
    TaskFx.instance.addListener(_tick);
    if (widget.enabled && !reduceMotion && TaskFx.instance.takeReturn(widget.task)) _c.forward(from: 0);
  }

  void _tick() {
    if (!mounted || !widget.enabled) return;
    if (TaskFx.instance.leaving(widget.task.id)) {
      _c.reverse();
    } else if (_c.value < 1 && _c.status != AnimationStatus.forward) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    TaskFx.instance.removeListener(_tick);
    _c.dispose();
    super.dispose();
  }

  static const _in = SpringCurve(stiffness: 260, damping: 26);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final out = _c.status == AnimationStatus.reverse;
          final v = _c.value >= 1 ? 1.0 : (out ? 1 - Mo.settle.transform(1 - _c.value) : _in.transform(_c.value));
          return ClipRect(
            clipBehavior: v == 1 ? Clip.none : Clip.hardEdge,
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: max(0, v),
              child: Opacity(opacity: _c.value, child: Transform.translate(offset: Offset(out ? (1 - v) * 18 : 0, 0), child: child)),
            ),
          );
        },
      );
}

/// Marca dónde está una tarea en pantalla. Con eso se deshace en polvo al borrarla y viaja al cambiar de vista.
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

/// Al pasar de lista a tablero o cronograma, cada tarea va de su sitio viejo al nuevo.
class TaskMorph {
  TaskMorph._(this._area, this._from, this._old);
  final Rect _area;
  final Map<String, Rect> _from;
  final Set<GlobalKey> _old;

  static const time = Duration(milliseconds: 440);

  static TaskMorph? capture(RenderObject? area) {
    if (reduceMotion || area is! RenderBox || !area.attached || !area.hasSize) return null;
    final box = area.localToGlobal(Offset.zero) & area.size;
    final from = <String, Rect>{};
    final old = <GlobalKey>{};
    dustKeys.forEach((id, keys) {
      old.addAll(keys);
      final r = _seen(keys, box);
      if (r != null) from[id] = r;
    });
    return from.isEmpty ? null : TaskMorph._(box, from, old);
  }

  static Rect? _seen(Iterable<GlobalKey> keys, Rect area) {
    for (final k in keys) {
      final b = k.currentContext?.findRenderObject();
      if (b is! RenderBox || !b.attached || !b.hasSize) continue;
      final r = b.localToGlobal(Offset.zero) & b.size;
      final cut = r.intersect(area);
      if (cut.width > 12 && cut.height > 12) return r;
    }
    return null;
  }

  void play(BuildContext context) {
    // Dos fotogramas: el cronograma salta a hoy en el primero.
    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          final overlay = Overlay.maybeOf(context, rootOverlay: true);
          final obox = overlay?.context.findRenderObject();
          if (overlay == null || obox is! RenderBox) return;
          final shift = obox.globalToLocal(Offset.zero);
          final trips = <(Task, Rect, Rect)>[];
          for (final MapEntry(key: id, value: a) in _from.entries) {
            final t = AppState.instance.tasks[id];
            final b = _seen((dustKeys[id] ?? const <GlobalKey>{}).where((k) => !_old.contains(k)), _area);
            if (t == null || b == null) continue;
            trips.add((t, a.shift(shift), b.shift(shift)));
            if (trips.length == 24) break;
          }
          if (trips.isEmpty) return;
          late OverlayEntry e;
          e = OverlayEntry(
            builder: (_) => IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: time,
                onEnd: () => e.remove(),
                builder: (_, v, _) => ClipRect(
                  clipper: _AreaClip(_area.shift(shift)),
                  child: Stack(children: [
                    for (final (i, (t, a, b)) in trips.indexed) _trip(t, a, b, v, i),
                  ]),
                ),
              ),
            ),
          );
          overlay.insert(e);
        }));
  }

  static const _go = SpringCurve(stiffness: 240, damping: 28);

  Widget _trip(Task t, Rect a, Rect b, double v, int i) {
    final late = min(i, 10) * .018;
    final k = ((v - late) / (.82 - late)).clamp(0.0, 1.0);
    final r = Rect.lerp(a, b, _go.transform(k))!;
    final fade = min((v / .12).clamp(0.0, 1.0), 1 - ((v - .78) / .22).clamp(0.0, 1.0));
    return Positioned.fromRect(
      rect: r,
      child: Opacity(
        opacity: fade,
        child: Container(
          decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.md)),
          padding: const EdgeInsets.symmetric(horizontal: Sp.md),
          alignment: Alignment.centerLeft,
          clipBehavior: Clip.hardEdge,
          child: Text(t.title, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: TextStyle(fontFamily: appFont, decoration: TextDecoration.none, fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
        ),
      ),
    );
  }
}

class _AreaClip extends CustomClipper<Rect> {
  _AreaClip(this.r);
  final Rect r;
  @override
  Rect getClip(Size size) => r;
  @override
  bool shouldReclip(_AreaClip o) => o.r != r;
}

/// La tarea en la que está el teclado.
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

/// Atajos de las pantallas de tareas. [columns] da las tareas tal y como se leen: una columna en la lista, varias en el tablero.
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
    taskCursor.value = null;
    FocusManager.instance.addListener(_reclaim);
    _reclaim();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reclaim);
    _node.dispose();
    super.dispose();
  }

  // Si nadie tiene el foco (al soltar un campo, al entrar), lo recoge la vista para que los atajos funcionen sin hacer clic.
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
      dissolve(context, [t]);
      toast(context, tr('Moved to trash', 'Movida a la papelera'), undo: true);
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
