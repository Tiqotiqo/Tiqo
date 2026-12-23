import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../logic/note_blocks.dart';
import '../common.dart';
import '../kit.dart';

class NoteFlow extends StatefulWidget {
  const NoteFlow({super.key, required this.text, required this.block, required this.onChange, this.onEdit, this.header, this.footer, this.left = 28, this.right = 28, this.bottom = 40, this.at});
  final String text;
  final Widget Function(NoteBlock b, int Function() index) block;
  final void Function(String text, String label) onChange;
  final void Function(NoteBlock b)? onEdit;
  final Widget? header;
  final Widget? footer;
  final double left;
  final double right;
  final double bottom;

  final ValueNotifier<int>? at;

  @override
  State<NoteFlow> createState() => NoteFlowState();
}

class _Row {
  _Row(this.block);
  NoteBlock block;
  Widget? child;
  NoteFlow? builtBy;
  String? builtFor;
  final key = GlobalKey<_FlowRowState>();
}

class NoteFlowState extends State<NoteFlow> with TickerProviderStateMixin {
  final _scroll = ScrollController();
  final _stack = GlobalKey();
  late List<_Row> _rows = [for (final b in splitBlocks(widget.text)) _Row(b)];
  late String _text = widget.text;

  late final _lift = AnimationController.unbounded(vsync: this);

  late final _settle = AnimationController.unbounded(vsync: this, value: 0);
  late final Ticker _auto = createTicker(_autoScroll);
  Map<_Row, double> _shift = const {};
  _Row? _landed;
  Offset _landFrom = Offset.zero;

  _Row? _drag;
  Offset _grab = Offset.zero;
  Offset _at = Offset.zero;
  Size _size = Size.zero;
  int _slot = 0;
  String? _next;
  bool _moved = false;

  @override
  void initState() {
    super.initState();
    _auto;
    _lift;
    _settle;
    if (widget.at != null) _scroll.addListener(_reading);
  }

  static const _line = 56.0;

  static const _aside = Offset(14, 16);

  void _reading() {
    _Row? seen;
    for (final r in _rows) {
      final rect = _rectOf(r);
      if (rect == null) continue;
      if (seen != null && rect.top > _line) break;
      seen = r;
    }
    if (seen == null) return;
    final p = _scroll.position;
    widget.at!.value = p.pixels >= p.maxScrollExtent - 1 && p.maxScrollExtent > 0 ? _rows.last.block.start : seen.block.start;
  }

  Future<void> goTo(int start) async {
    final i = _rows.lastIndexWhere((r) => r.block.start <= start);
    if (i < 0 || !_scroll.hasClients) return;
    final r = _rows[i];
    for (var n = 0; n < 60 && r.key.currentContext == null; n++) {
      final first = _rows.indexWhere((x) => x.key.currentContext != null);
      final p = _scroll.position;
      final to = (p.pixels + (first > i ? -1 : 1) * p.viewportDimension).clamp(p.minScrollExtent, p.maxScrollExtent);
      if (to == p.pixels) return;
      _scroll.jumpTo(to);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_rows.contains(r)) return;
    }
    final rect = _rectOf(r);
    if (rect == null) return;
    final p = _scroll.position;
    final to = (p.pixels + rect.top - 20).clamp(p.minScrollExtent, p.maxScrollExtent);
    if (reduceMotion) {
      _scroll.jumpTo(to);
    } else {
      await _scroll.animateTo(to, duration: Mo.panel, curve: Mo.settle);
    }
    if (mounted) widget.at?.value = start;
  }

  @override
  void didUpdateWidget(NoteFlow old) {
    super.didUpdateWidget(old);
    if (widget.text != _text) _sync(widget.text);
  }

  void _sync(String text) {
    _text = text;
    final bs = splitBlocks(text), old = _rows;
    var a = 0;
    while (a < bs.length && a < old.length && bs[a].source == old[a].block.source) {
      a++;
    }
    var z = 0;
    while (z < bs.length - a && z < old.length - a && bs[bs.length - 1 - z].source == old[old.length - 1 - z].block.source) {
      z++;
    }
    final mid = old.length - a - z;
    _rows = [
      for (final (i, b) in bs.indexed)
        (i < a ? old[i] : (i >= bs.length - z ? old[old.length - (bs.length - i)] : (i - a < mid ? old[i] : _Row(b))))..block = b,
    ];
    if (_drag != null && !_rows.contains(_drag)) _cancel();
  }

  @override
  void dispose() {
    _auto.dispose();
    _lift.dispose();
    _settle.dispose();
    _scroll.dispose();
    super.dispose();
  }

  RenderBox? get _box => _stack.currentContext?.findRenderObject() as RenderBox?;

  Rect? _rectOf(_Row r) {
    final b = r.key.currentContext?.findRenderObject() as RenderBox?, s = _box;
    if (b == null || s == null || !b.attached || !b.hasSize) return null;
    return b.localToGlobal(Offset.zero, ancestor: s) & b.size;
  }

  void _start(_Row r, Offset global) {
    final rect = _rectOf(r), s = _box;
    if (rect == null || s == null || r.block.fixed) return;
    haptic(true);
    _settle.value = 0;
    setState(() {
      _shift = const {};
      _landed = null;
      _drag = r;
      _moved = false;
      _at = s.globalToLocal(global);
      _grab = Offset(_at.dx - rect.left, min(_at.dy - rect.top, 190));
      _size = rect.size;
      _slot = _rows.indexOf(r);
      _next = null;
    });
    _lift.value = 0;
    if (reduceMotion) {
      _lift.value = 1;
    } else {
      _lift.animateWith(SpringSimulation(Spr.lively, 0, 1, 0));
    }
  }

  void _update(Offset global) {
    final s = _box;
    if (_drag == null || s == null) return;
    final p = s.globalToLocal(global);
    if ((p - _at).distance > 0) _moved = true;
    setState(() => _at = p);
    _aim();
    final near = _at.dy < 64 || _at.dy > s.size.height - 64;
    if (near && !_auto.isActive) _auto.start();
    if (!near && _auto.isActive) _auto.stop();
  }

  void _autoScroll(Duration _) {
    final s = _box;
    if (_drag == null || s == null || !_scroll.hasClients) {
      _auto.stop();
      return;
    }
    final over = _at.dy < 64 ? _at.dy - 64 : _at.dy - (s.size.height - 64);
    final pos = _scroll.position;
    final to = (pos.pixels + over.clamp(-64, 64) * .18).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (to == pos.pixels) return;
    _scroll.jumpTo(to);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _drag != null) _aim();
    });
  }

  void _aim() {
    final from = _rows.indexOf(_drag!);
    var slot = _rows.length;
    var last = -1;
    for (final (i, r) in _rows.indexed) {
      final rect = _rectOf(r);
      if (rect == null) continue;
      last = i;
      if (_at.dy < rect.center.dy) {
        slot = i;
        break;
      }
    }
    if (last >= 0 && slot == _rows.length) slot = last + 1;
    if (slot == 0 && _rows.first.block.kind == BlockKind.front) slot = 1;
    if (slot == _rows.length && _rows.last.block.fixed && _rows.length > 1) slot--;
    if (slot == _slot) return;
    final next = moveBlock(_text, from, slot);
    if (next != null) haptic();
    setState(() {
      _slot = slot;
      _next = next;
    });
  }

  void _cancel() {
    _auto.stop();
    _drag = null;
    _next = null;
  }

  void _end({bool drop = true, bool menu = false}) {
    final r = _drag;
    if (r == null) return;
    final from = _rows.indexOf(r), slot = _slot, next = drop ? _next : null;
    final lifted = _at - _grab + (menu ? Offset.zero : _aside * _lift.value);
    final rect = _rectOf(r);
    if (next == null) {
      setState(() {
        _cancel();
        _landed = r;
        _landFrom = rect == null ? Offset.zero : lifted - rect.topLeft;
      });
      _spring();
      return;
    }
    final h = _size.height;
    final shift = <_Row, double>{};
    double? top;
    if (slot > from) {
      for (var i = from + 1; i < slot; i++) {
        shift[_rows[i]] = h;
      }
      final before = _rectOf(_rows[slot - 1]);
      if (before != null) top = before.bottom - h;
    } else {
      for (var i = slot; i < from; i++) {
        shift[_rows[i]] = -h;
      }
      top = _rectOf(_rows[slot])?.top;
    }
    setState(() {
      _cancel();
      _rows.removeAt(from);
      _rows.insert(slot > from ? slot - 1 : slot, r);
      final bs = splitBlocks(next);
      for (final (i, b) in bs.indexed) {
        _rows[i].block = b;
      }
      _text = next;
      _shift = shift;
      _landed = r;
      _landFrom = top == null || rect == null ? Offset.zero : Offset(lifted.dx - rect.left, lifted.dy - top);
    });
    haptic(true);
    widget.onChange(next, tr('Block moved', 'Bloque movido'));
    _spring();
  }

  void _spring() {
    if (reduceMotion) {
      _settle.value = 0;
      return;
    }
    _settle.value = 1;
    _settle.animateWith(SpringSimulation(Spr.back, 1, 0, 0));
  }

  Future<void> _menu(_Row r, Offset at) async {
    int i() => _rows.indexOf(r);
    final up = moveBlock(_text, i(), i() - 1) != null, down = moveBlock(_text, i(), i() + 2) != null;
    final pick = await menuAt<String>(context, at, [
      if (widget.onEdit != null) MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil),
      if (up) MenuOpt('up', tr('Move up', 'Subir'), icon: Ic.arrowUp),
      if (down) MenuOpt('down', tr('Move down', 'Bajar'), icon: Ic.arrowDown),
      if (r.block.kind != BlockKind.front && !r.block.fixed) MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('del', tr('Delete block', 'Borrar bloque'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (pick == null || !mounted || i() < 0) return;
    switch (pick) {
      case 'edit':
        widget.onEdit!(r.block);
      case 'up' || 'down':
        _nudge(r, pick == 'up' ? i() - 1 : i() + 2);
      case 'copy':
        widget.onChange(duplicateBlock(_text, i()), tr('Block duplicated', 'Bloque duplicado'));
      case 'del':
        widget.onChange(removeBlock(_text, i()), tr('Block deleted', 'Bloque borrado'));
    }
  }

  void _nudge(_Row r, int slot) {
    final from = _rows.indexOf(r), rect = _rectOf(r);
    final next = moveBlock(_text, from, slot);
    if (rect == null || next == null) return;
    _drag = r;
    _size = rect.size;
    _grab = Offset.zero;
    _at = rect.topLeft;
    _slot = slot;
    _next = next;
    _end(menu: true);
  }

  Widget _childOf(_Row r) {
    if (r.child == null || !identical(r.builtBy, widget) || r.builtFor != r.block.source) {
      r
        ..builtBy = widget
        ..builtFor = r.block.source
        ..child = widget.block(r.block, () => _rows.indexOf(r));
    }
    return r.child!;
  }

  double? _markY() {
    if (_drag == null || _next == null) return null;
    if (_slot < _rows.length) {
      final r = _rectOf(_rows[_slot]);
      if (r != null) return r.top - 1;
    }
    return _slot == 0 ? null : (_rectOf(_rows[_slot - 1])?.bottom ?? 0) - 1;
  }

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context);
    final mark = _markY();
    final drag = _drag;
    return Stack(key: _stack, clipBehavior: Clip.hardEdge, children: [
      Positioned.fill(
        child: EdgeFade(
          top: 24,
          bottom: 48,
          child: ListView(
            controller: _scroll,
            padding: EdgeInsets.only(bottom: widget.bottom),
            children: [
              if (widget.header != null) Padding(padding: EdgeInsets.only(left: widget.left, right: widget.right), child: widget.header),
              for (final (i, r) in _rows.indexed)
                _FlowRow(
                  key: r.key,
                  left: widget.left,
                  right: widget.right,
                  gapTop: i == 0 ? 0 : _gap(_rows[i - 1].block, r.block),
                  touch: touch,
                  fixed: r.block.fixed,
                  dragging: drag == r,
                  idle: drag == null,
                  settle: _settle,
                  offset: () => r == _landed ? _landFrom : Offset(0, _shift[r] ?? 0),
                  landed: () => r == _landed,
                  onStart: (p) => _start(r, p),
                  onMove: _update,
                  onEnd: () {
                    final tap = touch && !_moved && _drag == r;
                    final at = _at;
                    _end();
                    if (tap) _menu(r, _box!.localToGlobal(at));
                  },
                  onCancel: () => _end(drop: false),
                  onMenu: (p) => _menu(r, p),
                  child: _childOf(r),
                ),
              if (widget.footer != null) Padding(padding: EdgeInsets.only(left: widget.left, right: widget.right), child: widget.footer),
            ],
          ),
        ),
      ),
      if (drag != null) ...[
        Positioned(
          left: _at.dx - _grab.dx,
          top: _at.dy - _grab.dy,
          width: _size.width,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _lift,
              builder: (_, child) => Transform.translate(offset: _aside * _lift.value, child: Transform.scale(scale: 1 + .015 * _lift.value, alignment: Alignment.centerLeft, child: Opacity(opacity: _lift.value.clamp(0, 1), child: child))),
              child: Padding(
                padding: EdgeInsets.only(left: max(0, widget.left - 12), right: max(0, widget.right - 12)),
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: (C.light ? C.s4 : C.s6).withValues(alpha: .9), border: Border.all(color: C.line), borderRadius: BorderRadius.circular(R.md), boxShadow: Sh.lifted),
                  child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: widget.block(drag.block, () => -1)),
                ),
              ),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: reduceMotion ? Duration.zero : Mo.fast,
          curve: Mo.settle,
          left: max(0, widget.left - 9),
          right: widget.right,
          top: (mark ?? _at.dy) - 3,
          height: 7,
          child: AnimatedOpacity(opacity: mark == null ? 0 : 1, duration: Mo.fast, child: const CustomPaint(painter: _MarkPainter())),
        ),
      ],
    ]);
  }

  static double _gap(NoteBlock a, NoteBlock b) {
    if (a.kind == BlockKind.item && b.kind == BlockKind.item) return 5;
    if (b.kind == BlockKind.heading) return 18;
    if (a.kind == BlockKind.heading) return 6;
    return 12;
  }
}

class _FlowRow extends StatefulWidget {
  const _FlowRow({
    super.key,
    required this.left,
    required this.right,
    required this.gapTop,
    required this.touch,
    required this.fixed,
    required this.dragging,
    required this.idle,
    required this.settle,
    required this.offset,
    required this.landed,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
    required this.onCancel,
    required this.onMenu,
    required this.child,
  });
  final double left, right, gapTop;
  final bool touch, fixed, dragging, idle;
  final Animation<double> settle;
  final Offset Function() offset;
  final bool Function() landed;
  final void Function(Offset global) onStart, onMove, onMenu;
  final VoidCallback onEnd, onCancel;
  final Widget child;

  @override
  State<_FlowRow> createState() => _FlowRowState();
}

class _FlowRowState extends State<_FlowRow> with AutomaticKeepAliveClientMixin {
  bool _h = false;

  @override
  bool get wantKeepAlive => widget.dragging;

  @override
  void didUpdateWidget(_FlowRow old) {
    super.didUpdateWidget(old);
    if (old.dragging != widget.dragging) updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final w = widget;
    final content = AnimatedOpacity(
      opacity: w.dragging ? .28 : 1,
      duration: Mo.fast,
      child: AnimatedBuilder(
        animation: w.settle,
        builder: (_, child) {
          final v = w.settle.value.clamp(0.0, 1.0);
          return CustomPaint(painter: w.landed() && v > .01 ? _LandPainter(v) : null, child: child);
        },
        child: w.child,
      ),
    );
    Widget row;
    if (w.touch) {
      row = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPressStart: w.fixed ? null : (d) => w.onStart(d.globalPosition),
        onLongPressMoveUpdate: w.fixed ? null : (d) => w.onMove(d.globalPosition),
        onLongPressEnd: w.fixed ? null : (_) => w.onEnd(),
        onLongPressCancel: w.fixed ? null : () {
          if (w.dragging) w.onCancel();
        },
        child: Padding(padding: EdgeInsets.only(left: w.left, right: w.right, top: w.gapTop), child: content),
      );
    } else {
      row = MouseRegion(
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: Stack(children: [
          Padding(padding: EdgeInsets.only(left: w.left, right: w.right, top: w.gapTop), child: content),
          if (!w.fixed)
            Positioned(
              left: w.left - 26,
              top: w.gapTop - 1,
              child: AnimatedOpacity(
                opacity: (_h && w.idle) || w.dragging ? 1 : 0,
                duration: Mo.fast,
                child: BlockGrip(onStart: w.onStart, onMove: w.onMove, onEnd: w.onEnd, onCancel: w.onCancel, onMenu: w.onMenu),
              ),
            ),
        ]),
      );
    }
    return AnimatedBuilder(
      animation: w.settle,
      builder: (_, child) => Transform.translate(offset: w.offset() * w.settle.value, child: child),
      child: row,
    );
  }
}

class BlockGrip extends StatefulWidget {
  const BlockGrip({super.key, required this.onStart, required this.onMove, required this.onEnd, required this.onCancel, required this.onMenu});
  final void Function(Offset global) onStart, onMove, onMenu;
  final VoidCallback onEnd, onCancel;

  @override
  State<BlockGrip> createState() => _BlockGripState();
}

class _BlockGripState extends State<BlockGrip> {
  bool _h = false, _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Drag to move the block', 'Arrastra para mover el bloque'),
        child: Tooltip(
          message: tr('Drag to move · click for options', 'Arrastra para mover · clic para opciones'),
          waitDuration: const Duration(milliseconds: 700),
          child: MouseRegion(
            cursor: _down ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
            onEnter: (_) => setState(() => _h = true),
            onExit: (_) => setState(() => _h = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: (d) => widget.onMenu(d.globalPosition),
              onPanStart: (d) {
                setState(() => _down = true);
                widget.onStart(d.globalPosition);
              },
              onPanUpdate: (d) => widget.onMove(d.globalPosition),
              onPanEnd: (_) {
                setState(() => _down = false);
                widget.onEnd();
              },
              onPanCancel: () {
                if (!_down) return;
                setState(() => _down = false);
                widget.onCancel();
              },
              child: AnimatedContainer(
                duration: Mo.fast,
                width: 20,
                height: 26,
                decoration: BoxDecoration(color: _h || _down ? C.active : Colors.transparent, borderRadius: BorderRadius.circular(R.xs)),
                child: CustomPaint(painter: _GripPainter(_h || _down ? C.text2 : C.dim)),
              ),
            ),
          ),
        ),
      );
}

class _GripPainter extends CustomPainter {
  _GripPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (final x in [-2.5, 2.5]) {
      for (final y in [-5.0, 0.0, 5.0]) {
        canvas.drawCircle(size.center(Offset(x, y)), 1.35, p);
      }
    }
  }

  @override
  bool shouldRepaint(_GripPainter o) => o.color != color;
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final p = Paint()
      ..color = C.text
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(10, y), Offset(size.width - 1, y), p);
    canvas.drawCircle(Offset(3.5, y), 3, p);
  }

  @override
  bool shouldRepaint(_MarkPainter o) => false;
}

class _LandPainter extends CustomPainter {
  _LandPainter(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(-12, -6, size.width + 12, size.height + 6), const Radius.circular(R.md)),
      Paint()..color = C.active.withValues(alpha: C.active.a * v),
    );
  }

  @override
  bool shouldRepaint(_LandPainter o) => o.v != v;
}
