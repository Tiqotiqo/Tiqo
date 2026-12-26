import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../app/lang.dart';
import '../app/nav.dart';
import '../app/tokens.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import 'common.dart' show toast;
import 'kit.dart' show reduceMotion;

final Map<String, Set<GlobalKey>> dustKeys = {};

void registerDust(String id, GlobalKey k) => dustKeys.putIfAbsent(id, () => {}).add(k);

void unregisterDust(String id, GlobalKey k) {
  final set = dustKeys[id];
  set?.remove(k);
  if (set != null && set.isEmpty) dustKeys.remove(id);
}

class _Grain {
  _Grain(this.x, this.y, this.color, this.vx, this.vy, this.delay, this.spin);
  final double x;
  final double y;
  final int color;
  final double vx;
  final double vy;
  final double delay;
  final double spin;
}

class Wipe extends ChangeNotifier {
  Wipe._();
  static final instance = Wipe._();

  static const time = Duration(milliseconds: 720);

  static double gap(double t) => 1 - Mo.move.transform(((t - .42) / .58).clamp(0.0, 1.0));

  final _jobs = <WipeJob>[];
  final _ids = <String>{};
  final _back = <String>{};

  bool has(String id) => _ids.contains(id);

  bool takeBack(String id) => _back.remove(id);

  void comeBack(Iterable<String> ids) {
    _back.addAll(ids);
    final some = ids.toList();
    final b = WidgetsBinding.instance;
    b.addPostFrameCallback((_) => b.addPostFrameCallback((_) => _back.removeAll(some)));
  }

  void _sync() {
    _ids
      ..clear()
      ..addAll([for (final j in _jobs) ...j.ids]);
    AppState.beforeUndo = _jobs.isEmpty ? null : flush;
    notifyListeners();
  }

  void flush() {
    for (final j in [..._jobs]) {
      j._commit();
    }
  }
}

class WipeJob {
  WipeJob._(this._roots, this.ids);
  final List<String> _roots;
  final Set<String> ids;
  final _done = Completer<void>();
  Timer? _timer;
  Object? _mark;
  OverlayEntry? _dust;

  Future<void> get done => _done.future;

  void _commit() {
    if (_done.isCompleted) return;
    _timer?.cancel();
    final s = AppState.instance;
    final list = [for (final id in _roots) ?s.tasks[id]].where((t) => !t.inTrash).toList();
    Wipe.instance._jobs.remove(this);
    if (list.isNotEmpty) {
      s.trash(list);
      _mark = s.undoMark;
    }
    _done.complete();
    Wipe.instance._sync();
  }

  void undo() {
    _dust?.remove();
    _dust = null;
    if (!_done.isCompleted) {
      _timer?.cancel();
      Wipe.instance._jobs.remove(this);
      _done.complete();
      Wipe.instance._sync();
      return;
    }
    final s = AppState.instance;
    Wipe.instance.comeBack(ids);
    if (s.undoOnly(_mark)) return;
    for (final id in _roots) {
      final t = s.tasks[id];
      if (t != null && t.inTrash) s.restore(t);
    }
  }
}

WipeJob deleteTasks(BuildContext context, Iterable<Task> tasks) {
  final job = _wipe(context, tasks);
  final nav = Nav.instance;
  if (job.ids.contains(nav.openTask)) nav.open(null);
  final n = job._roots.length;
  String many(int n) => n == 1 ? tr('Moved to trash', 'Movida a la papelera') : tr('$n moved to trash', '$n a la papelera');
  if (n > 0) toast(context, many(n), n: n, many: many, onUndo: job.undo);
  return job;
}

Future<void> dissolve(BuildContext context, Iterable<Task> tasks) => _wipe(context, tasks).done;

WipeJob _wipe(BuildContext context, Iterable<Task> tasks) {
  final s = AppState.instance;
  final roots = [for (final t in tasks) if (!t.inTrash && !Wipe.instance.has(t.id)) t];
  final job = WipeJob._([for (final t in roots) t.id], {for (final t in roots) for (final x in s.familyOf(t)) x.id});
  if (roots.isEmpty) return job.._done.complete();
  OverlayState? overlay;
  if (context.mounted) overlay = Overlay.maybeOf(context, rootOverlay: true);
  overlay ??= Nav.instance.navigatorKey.currentState?.overlay;
  final shots = overlay == null || reduceMotion ? const <_Shot>[] : _shoot(overlay, job.ids);
  if (shots.isEmpty) return job.._commit();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _DustLayer(
      shots: shots,
      onDone: () {
        if (job._dust == entry) {
          entry.remove();
          job._dust = null;
        }
      },
    ),
  );
  overlay!.insert(entry);
  job
    .._dust = entry
    .._timer = Timer(Wipe.time, job._commit);
  Wipe.instance
    .._jobs.add(job)
    .._sync();
  return job;
}

class _Shot {
  _Shot(this.rect, this.img, this.hole);
  final Rect rect;
  final ui.Image img;

  final RenderBox? hole;
  var grains = const <_Grain>[];
  Offset at = Offset.zero;
  double floor = double.infinity;

  void track(RenderBox overlay) {
    final h = hole;
    if (h == null) return;
    if (!h.attached || !h.hasSize) {
      floor = min(floor, rect.top + at.dy);
      return;
    }
    final top = overlay.globalToLocal(h.localToGlobal(Offset.zero));
    _from ??= top;
    at = top - _from!;
    floor = top.dy + h.size.height;
  }

  Offset? _from;
}

List<_Shot> _shoot(OverlayState overlay, Set<String> ids) {
  final obox = overlay.context.findRenderObject();
  if (obox is! RenderBox || !obox.hasSize) return const [];
  final dpr = View.of(overlay.context).devicePixelRatio;
  final screen = Offset.zero & obox.size;
  final out = <_Shot>[];
  for (final id in ids) {
    for (final k in [...?dustKeys[id]]) {
      final ctx = k.currentContext;
      final ro = ctx?.findRenderObject();
      if (ctx == null || ro is! RenderRepaintBoundary || !ro.attached || !ro.hasSize || ro.size.isEmpty) continue;
      if (!(ModalRoute.of(ctx)?.isCurrent ?? true)) continue;
      final rect = obox.globalToLocal(ro.localToGlobal(Offset.zero)) & ro.size;
      if (!rect.overlaps(screen)) continue;
      try {
        out.add(_Shot(rect, ro.toImageSync(pixelRatio: dpr), _holeOf(ctx, ids)));
      } catch (_) {}
    }
  }
  return out;
}

RenderBox? _holeOf(BuildContext ctx, Set<String> ids) {
  _LeaveState? hole;
  ctx.visitAncestorElements((e) {
    if (e is StatefulElement && e.state is _LeaveState && (e.state as _LeaveState).widget.ids.every(ids.contains)) hole = e.state as _LeaveState;
    return true;
  });
  final box = hole?.context.findRenderObject();
  return box is RenderBox ? box : null;
}

class Leave extends StatefulWidget {
  const Leave({super.key, required this.ids, required this.child, this.fades = false});
  final Iterable<String> ids;
  final Widget child;

  final bool fades;

  @override
  State<Leave> createState() => _LeaveState();
}

class _LeaveState extends State<Leave> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280), value: 1);
  bool _out = false, _hid = false;
  double _from = 0;

  @override
  void initState() {
    super.initState();
    Wipe.instance.addListener(_tick);
    var back = false;
    for (final id in widget.ids) {
      back = Wipe.instance.takeBack(id) || back;
    }
    if (back && !reduceMotion) _c.forward(from: 0);
  }

  bool get _gone => widget.ids.isNotEmpty && widget.ids.every(Wipe.instance.has);

  bool get _carried {
    var yes = false;
    context.visitAncestorElements((e) {
      if (e is StatefulElement && e.state is _LeaveState && (e.state as _LeaveState)._gone) yes = true;
      return !yes;
    });
    return yes;
  }

  void _tick() {
    if (!mounted) return;
    final out = _gone;
    if (out == _out && !_hid) return;
    if (out && _hid) return;
    if (out && _carried) return setState(() => _hid = true);
    if (_hid) return setState(() => _hid = false);
    setState(() {
      final now = _gap;
      _out = out;
      if (out) {
        _c
          ..value = 0
          ..animateTo(1, duration: Wipe.time);
      } else {
        _from = now;
        _c.forward(from: 0);
      }
    });
  }

  double get _gap => _out ? Wipe.gap(_c.value) : _from + (1 - _from) * Mo.enter.transform(_c.value);

  @override
  void dispose() {
    Wipe.instance.removeListener(_tick);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final v = _gap;
          return ClipRect(
            clipBehavior: v == 1 ? Clip.none : Clip.hardEdge,
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: v,
              child: IgnorePointer(ignoring: _out, child: Opacity(opacity: _hid ? (widget.fades ? 1 : 0) : _out ? (widget.fades ? v : 0) : (_c.isAnimating ? _c.value : 1), child: child)),
            ),
          );
        },
      );
}

class _DustLayer extends StatefulWidget {
  const _DustLayer({required this.shots, required this.onDone});
  final List<_Shot> shots;
  final VoidCallback onDone;

  @override
  State<_DustLayer> createState() => _DustLayerState();
}

class _DustLayerState extends State<_DustLayer> with SingleTickerProviderStateMixin {
  static const _maxGrains = 24000;
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();
  late final double _step;

  @override
  void initState() {
    super.initState();
    var area = 0.0;
    for (final x in widget.shots) {
      area += x.rect.width * x.rect.height;
    }
    _step = max(2, sqrt(area / _maxGrains).ceil()).toDouble();
    for (final x in widget.shots) {
      unawaited(_grind(x));
    }
  }

  Future<void> _grind(_Shot x) async {
    final ByteData? data;
    final int w = x.img.width, h = x.img.height;
    try {
      data = await x.img.toByteData(format: ui.ImageByteFormat.rawRgba);
    } catch (_) {
      return;
    }
    if (!mounted || data == null) return;
    final rand = Random();
    final sx = w / x.rect.width, sy = h / x.rect.height;
    final out = <_Grain>[];
    for (var y = 0.0; y < x.rect.height; y += _step) {
      final row = min<int>(h - 1, (y * sy).floor()) * w;
      for (var px = 0.0; px < x.rect.width; px += _step) {
        final i = (row + min<int>(w - 1, (px * sx).floor())) * 4;
        final a = data.getUint8(i + 3);
        if (a < 24) continue;
        out.add(_Grain(
          x.rect.left + px,
          x.rect.top + y,
          (a << 24) | (data.getUint8(i) << 16) | (data.getUint8(i + 1) << 8) | data.getUint8(i + 2),
          18 + rand.nextDouble() * 70,
          -(10 + rand.nextDouble() * 55),
          (px / x.rect.width) * .5 + rand.nextDouble() * .12,
          rand.nextDouble() * 2 - 1,
        ));
      }
    }
    setState(() => x.grains = out);
  }

  @override
  void dispose() {
    _c.dispose();
    for (final x in widget.shots) {
      x.img.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: Builder(
            builder: (c) => CustomPaint(size: Size.infinite, painter: _DustPainter(widget.shots, _c, _step, () => c.findRenderObject())),
          ),
        ),
      );
}

class _DustPainter extends CustomPainter {
  _DustPainter(this.shots, this.anim, this.size, this.box) : super(repaint: anim);
  final List<_Shot> shots;
  final Animation<double> anim;
  final double size;
  final RenderObject? Function() box;

  @override
  void paint(Canvas canvas, Size area) {
    final me = box();
    if (me is! RenderBox) return;
    for (final x in shots) {
      x.track(me);
      canvas.save();
      if (x.floor.isFinite) canvas.clipRect(Rect.fromLTRB(0, 0, area.width, max(0, x.floor)));
      canvas.translate(x.at.dx, x.at.dy);
      if (x.grains.isEmpty) {
        final a = 1 - ((anim.value - .1) / .3).clamp(0.0, 1.0);
        if (a > 0) canvas.drawImageRect(x.img, Offset.zero & Size(x.img.width.toDouble(), x.img.height.toDouble()), x.rect, Paint()..color = Colors.black.withValues(alpha: a));
      } else {
        _dust(canvas, x.grains);
      }
      canvas.restore();
    }
  }

  static final _enter = _table(Mo.enter), _exit = _table(Mo.exit);
  static Float32List _table(Curve c) => Float32List.fromList([for (var i = 0; i <= 256; i++) c.transform(i / 256)]);

  void _dust(Canvas canvas, List<_Grain> grains) {
    final t = anim.value;
    final n = grains.length;
    final pos = Float32List(n * 12);
    final cols = Int32List(n * 6);
    var k = 0;
    var c = 0;
    for (final g in grains) {
      final local = ((t - g.delay) / .55).clamp(0.0, 1.0);
      final e = _enter[(local * 256).round()];
      final x = g.x + g.vx * e + g.spin * 6 * e * e;
      final y = g.y + g.vy * e - 14 * e * e;
      final s = size * (1 - local * .6);
      final alpha = ((g.color >> 24) & 0xFF) * (1 - _exit[(local * 256).round()]);
      if (alpha <= 1) continue;
      final col = (alpha.round() << 24) | (g.color & 0xFFFFFF);
      pos[k++] = x;
      pos[k++] = y;
      pos[k++] = x + s;
      pos[k++] = y;
      pos[k++] = x;
      pos[k++] = y + s;
      pos[k++] = x + s;
      pos[k++] = y;
      pos[k++] = x + s;
      pos[k++] = y + s;
      pos[k++] = x;
      pos[k++] = y + s;
      for (var j = 0; j < 6; j++) {
        cols[c++] = col;
      }
    }
    if (k == 0) return;
    final v = ui.Vertices.raw(ui.VertexMode.triangles, Float32List.sublistView(pos, 0, k), colors: Int32List.sublistView(cols, 0, c));
    canvas.drawVertices(v, BlendMode.dst, Paint());
    v.dispose();
  }

  @override
  bool shouldRepaint(_DustPainter o) => true;
}
