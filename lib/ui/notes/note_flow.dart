import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../logic/note_blocks.dart';
import '../../logic/note_columns.dart';
import '../common.dart';
import '../kit.dart';
import 'note_columns.dart';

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

class FlowScope extends InheritedWidget {
  const FlowScope({super.key, required this.flow, required this.held, required super.child});
  final NoteFlowState flow;
  final Object? held;

  static NoteFlowState? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FlowScope>()?.flow;

  @override
  bool updateShouldNotify(FlowScope old) => old.held != held;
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
  NoteSpot? _spot;
  String? _next;
  bool _moved = false;

  (ColumnsViewState, int, int, NoteBlock)? _inside;
  double _fromX = 0;
  final _views = <ColumnsViewState, _FlowRowState?>{};

  bool get idle => _drag == null;
  bool holds(ColumnsViewState v, int col, int i) => _inside?.$1 == v && _inside?.$2 == col && _inside?.$3 == i;
  void join(ColumnsViewState v) => _views[v] = v.context.findAncestorStateOfType<_FlowRowState>();
  void leave(ColumnsViewState v) => _views.remove(v);

  _Row? _rowOf(ColumnsViewState v) => _views[v] == null ? null : _rows.where((r) => r.key.currentState == _views[v]).firstOrNull;
  ColumnsViewState? _viewOf(_Row r) => _views.entries.where((e) => e.value != null && e.value == r.key.currentState && e.key.mounted).firstOrNull?.key;

  NoteSpot get _from => NoteSpot(_rows.indexOf(_drag!), _inside?.$2, _inside?.$3);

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
    _lifted(r, rect, global);
  }

  void startInside(ColumnsViewState v, int col, int i, Offset global) {
    final r = _rowOf(v), s = _box, rect = v.blockRect(col, i);
    final b = splitBlocks(v.data.cols[col].text).elementAtOrNull(i);
    if (r == null || s == null || rect == null || b == null || b.fixed) return;
    _lifted(r, s.globalToLocal(rect.topLeft) & rect.size, global, (v, col, i, b));
  }

  void _lifted(_Row r, Rect rect, Offset global, [(ColumnsViewState, int, int, NoteBlock)? inside]) {
    final s = _box!;
    haptic(true);
    _settle.value = 0;
    setState(() {
      _shift = const {};
      _landed = null;
      _drag = r;
      _inside = inside;
      _moved = false;
      _at = s.globalToLocal(global);
      _fromX = _at.dx;
      _grab = Offset(_at.dx - rect.left, min(_at.dy - rect.top, 190));
      _size = rect.size;
      _spot = null;
      _next = null;
    });
    _lift.value = 0;
    if (reduceMotion) {
      _lift.value = 1;
    } else {
      _lift.animateWith(SpringSimulation(Spr.lively, 0, 1, 0));
    }
  }

  void moveTo(Offset global) {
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
    final from = _from;
    var to = _asideSpot();
    if (to == null) {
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
      to = NoteSpot(slot);
    }
    if (to == _spot) return;
    final next = from.col == null && to.col == null ? moveBlock(_text, from.row, to.row) : relocateBlock(_text, from, to);
    if (next != null) haptic();
    setState(() {
      _spot = to;
      _next = next;
    });
  }

  double get _width => (_box?.size.width ?? 0) - widget.left - widget.right;

  NoteSpot? _asideSpot() {
    final drag = _drag!;
    final asides = (_at.dx - _fromX).abs() >= 48;
    for (final (i, r) in _rows.indexed) {
      final rect = _rectOf(r);
      if (rect == null || _at.dy < rect.top || _at.dy > rect.bottom) continue;
      final view = _viewOf(r), mine = _inside != null && r == drag;
      if (r == drag && !mine || r.block.fixed) return null;
      if (view != null) {
        final near = min(10.0, rect.height * .2);
        if (_at.dy < rect.top + near || _at.dy > rect.bottom - near) return null;
        return view.spotAt(i, _box!.localToGlobal(_at), mine: mine, asides: asides);
      }
      if (!asides || !ColumnsView.fits(context, _width, 2)) return null;
      final left = rect.left + widget.left, right = rect.right - widget.right, edge = min(140.0, (right - left) * .24);
      if (_at.dx > right - edge) return NoteSpot(i, 1);
      if (_at.dx > left + 6 && _at.dx < left + edge) return NoteSpot(i, 0);
      return null;
    }
    return null;
  }

  void _cancel() {
    _auto.stop();
    _drag = null;
    _inside = null;
    _next = null;
    _spot = null;
  }

  void letGo({bool drop = true, VoidCallback? tapped}) {
    final still = !_moved && _drag != null;
    _end(drop: drop);
    if (still && drop) tapped?.call();
  }

  void _end({bool drop = true, bool menu = false}) {
    final r = _drag;
    if (r == null) return;
    final from = _rows.indexOf(r), to = _spot, next = drop ? _next : null;
    final lifted = _at - _grab + (menu ? Offset.zero : _aside * _lift.value);
    final rect = _rectOf(r);
    if (next == null || to == null) {
      final inner = _inside != null;
      setState(() {
        _cancel();
        _landed = inner ? null : r;
        _landFrom = rect == null ? Offset.zero : lifted - rect.topLeft;
      });
      _spring();
      return;
    }
    if (_inside != null || to.col != null) return _regroup(next, to);
    final h = _size.height, slot = to.row;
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

  void _regroup(String next, NoteSpot? to) {
    final made = to?.col != null && to?.i == null;
    setState(() {
      _cancel();
      final before = {for (final r in _rows) r.block.source};
      _sync(next);
      _shift = const {};
      _landFrom = Offset.zero;
      _landed = _rows.where((r) => !before.contains(r.block.source)).firstOrNull;
    });
    if (made) AppState.instance.setSettingQuiet(_known, true);
    haptic(true);
    widget.onChange(next, made ? tr('Side by side', 'Uno al lado del otro') : tr('Block moved', 'Bloque movido'));
    _spring();
  }

  static const _known = 'notesAside';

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
    final cols = NoteColumns.parse(r.block.source), before = i() > 0 ? NoteColumns.parse(_rows[i() - 1].block.source) : null;
    final aside = NoteSpot(i() - 1, before?.cols.length ?? 1);
    final can = cols == null && i() > 0 && ColumnsView.fits(context, _width, (before?.cols.length ?? 1) + 1) && relocateBlock(_text, NoteSpot(i()), aside) != null;
    final pick = await menuAt<String>(context, at, [
      if (widget.onEdit != null) MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil),
      if (up) MenuOpt('up', tr('Move up', 'Subir'), icon: Ic.arrowUp),
      if (down) MenuOpt('down', tr('Move down', 'Bajar'), icon: Ic.arrowDown),
      if (can) MenuOpt('aside', tr('Put beside the one above', 'Poner al lado del de arriba'), icon: Ic.daysCols),
      if (cols != null) ...[
        if (cols.cols.length < NoteColumns.most) MenuOpt('more', tr('Add a column', 'Añadir una columna'), icon: Ic.plus, divider: true),
        if (!cols.even) MenuOpt('even', tr('Same width', 'Mismo ancho'), icon: Ic.daysCols),
        MenuOpt('single', tr('Back to one column', 'Volver a una columna'), icon: Ic.alignLeft),
      ],
      if (r.block.kind != BlockKind.front && !r.block.fixed) MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('del', tr('Delete block', 'Borrar bloque'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (pick == null || !mounted || i() < 0) return;
    switch (pick) {
      case 'edit':
        widget.onEdit!(r.block);
      case 'up' || 'down':
        _nudge(r, pick == 'up' ? i() - 1 : i() + 2);
      case 'aside':
        final next = relocateBlock(_text, NoteSpot(i()), aside);
        if (next != null) _regroup(next, aside);
      case 'single':
        _regroup(unstackColumns(_text, i()), null);
      case 'more' || 'even':
        pick == 'more' ? (cols!..cols.add(NoteCol(''))..level()) : cols!.level();
        widget.onChange(_text.replaceRange(r.block.start, r.block.end, cols.source), pick == 'more' ? tr('Column added', 'Columna añadida') : tr('Same width', 'Mismo ancho'));
      case 'copy':
        widget.onChange(duplicateBlock(_text, i()), tr('Block duplicated', 'Bloque duplicado'));
      case 'del':
        widget.onChange(removeBlock(_text, i()), tr('Block deleted', 'Bloque borrado'));
    }
  }

  Future<void> menuInside(ColumnsViewState v, int col, int i, Offset at) async {
    final n = splitBlocks(v.data.cols[col].text).length;
    final pick = await menuAt<String>(context, at, [
      if (widget.onEdit != null) MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil),
      if (i > 0) MenuOpt('up', tr('Move up', 'Subir'), icon: Ic.arrowUp),
      if (i < n - 1) MenuOpt('down', tr('Move down', 'Bajar'), icon: Ic.arrowDown),
      MenuOpt('out', tr('Take out of the columns', 'Sacar de las columnas'), icon: Ic.maximize2),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('all', tr('Column options', 'Opciones de las columnas'), icon: Ic.daysCols, divider: true),
      MenuOpt('del', tr('Delete block', 'Borrar bloque'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    final r = _rowOf(v), row = r == null ? -1 : _rows.indexOf(r);
    if (pick == null || !mounted || row < 0) return;
    final from = NoteSpot(row, col, i);
    void put(String text, String label) {
      final cols = [for (final (k, c) in v.data.cols.indexed) NoteCol(k == col ? text : c.text, width: c.width)];
      widget.onChange(_text.replaceRange(r!.block.start, r.block.end, NoteColumns(cols, title: v.data.title, kind: v.data.kind).source), label);
    }

    switch (pick) {
      case 'edit':
        editInside(v, col, i);
      case 'up' || 'down':
        final next = relocateBlock(_text, from, NoteSpot(row, col, pick == 'up' ? i - 1 : i + 2));
        if (next != null) widget.onChange(next, tr('Block moved', 'Bloque movido'));
      case 'out':
        final next = relocateBlock(_text, from, NoteSpot(row + 1));
        if (next != null) _regroup(next, NoteSpot(row + 1));
      case 'copy':
        put(duplicateBlock(v.data.cols[col].text, i), tr('Block duplicated', 'Bloque duplicado'));
      case 'all':
        await _menu(r!, at);
      case 'del':
        put(removeBlock(v.data.cols[col].text, i), tr('Block deleted', 'Bloque borrado'));
    }
  }

  void editInside(ColumnsViewState v, int col, int i) {
    final r = _rowOf(v);
    if (r == null || widget.onEdit == null) return;
    final at = columnOffset(_text, NoteSpot(_rows.indexOf(r), col, i));
    widget.onEdit!(NoteBlock(r.block.kind, r.block.start, at, r.block.source));
  }

  void _nudge(_Row r, int slot) {
    final from = _rows.indexOf(r), rect = _rectOf(r);
    final next = moveBlock(_text, from, slot);
    if (rect == null || next == null) return;
    _drag = r;
    _size = rect.size;
    _grab = Offset.zero;
    _at = rect.topLeft;
    _spot = NoteSpot(slot);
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

  (Rect, Rect?)? _mark() {
    final to = _spot, s = _box;
    if (_drag == null || _next == null || to == null || s == null) return null;
    if (to.col == null) {
      final after = to.row < _rows.length ? _rectOf(_rows[to.row]) : null;
      final y = after != null ? after.top - 1 : (to.row == 0 ? null : (_rectOf(_rows[to.row - 1])?.bottom ?? 0) - 1);
      return y == null ? null : (Rect.fromLTRB(max(0, widget.left - 9), y, s.size.width - widget.right, y), null);
    }
    final r = _rows[to.row], view = _viewOf(r), rect = _rectOf(r);
    if (view != null) {
      final m = view.markOf(to);
      return m == null ? null : (m.$1.shift(-s.localToGlobal(Offset.zero)), null);
    }
    if (rect == null) return null;
    final top = rect.top + (to.row == 0 ? 0 : blockAir(_rows[to.row - 1].block, r.block)), left = rect.left + widget.left, right = rect.right - widget.right;
    final x = to.col == 0 ? left - 7 : right + 7, mid = (left + right) / 2;
    return (Rect.fromLTRB(x, top, x, max(rect.bottom, top + 24)), Rect.fromLTRB(to.col == 0 ? left - 4 : mid, top - 4, to.col == 0 ? mid : right + 4, rect.bottom + 4));
  }

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context);
    final mark = _mark(), inside = _inside;
    final upright = mark != null && mark.$1.width == 0;
    final slim = inside != null || upright, room = _box?.size.width ?? 0;
    final wide = slim ? min(inside != null ? _size.width + 24 : double.infinity, upright ? max(ColumnsView.minCol, mark.$2 != null ? mark.$2!.width - 28 : 220.0) : double.infinity) : _size.width;
    final ghost = Rect.fromLTWH(slim ? (_at.dx - min(_grab.dx, 24)).clamp(8.0, max(8.0, room - widget.right - wide - 8)) : _at.dx - _grab.dx, _at.dy - _grab.dy + (upright ? 10 : 0), wide, 0);
    final drag = _drag;
    return Stack(key: _stack, clipBehavior: Clip.hardEdge, children: [
      Positioned.fill(
        child: FlowScope(flow: this, held: _drag == null ? null : (inside?.$1, inside?.$2, inside?.$3, _drag), child: EdgeFade(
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
                  gapTop: i == 0 ? 0 : blockAir(_rows[i - 1].block, r.block),
                  touch: touch,
                  fixed: r.block.fixed,
                  dragging: drag == r && inside == null,
                  hold: drag == r,
                  wide: !touch && NoteColumns.parse(r.block.source) != null,
                  idle: drag == null,
                  settle: _settle,
                  offset: () => r == _landed ? _landFrom : Offset(0, _shift[r] ?? 0),
                  landed: () => r == _landed,
                  onStart: (p) => _start(r, p),
                  onMove: moveTo,
                  onEnd: () {
                    final at = _at;
                    letGo(tapped: touch ? () => _menu(r, _box!.localToGlobal(at)) : null);
                  },
                  onCancel: () => _end(drop: false),
                  onMenu: (p) => _menu(r, p),
                  child: _childOf(r),
                ),
              if (widget.footer != null) Padding(padding: EdgeInsets.only(left: widget.left, right: widget.right), child: widget.footer),
            ],
          ),
        )),
      ),
      if (drag != null) ...[
        if (mark?.$2 case final wash?)
          Positioned.fromRect(rect: wash, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(color: C.active, borderRadius: BorderRadius.circular(R.md))))),
        Positioned(
          left: ghost.left,
          top: ghost.top,
          width: ghost.width,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _lift,
              builder: (_, child) => Transform.translate(offset: _aside * _lift.value, child: Transform.scale(scale: 1 + .015 * _lift.value, alignment: Alignment.centerLeft, child: Opacity(opacity: _lift.value.clamp(0, 1), child: child))),
              child: Padding(
                padding: slim ? EdgeInsets.zero : EdgeInsets.only(left: max(0, widget.left - 12), right: max(0, widget.right - 12)),
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: (C.light ? C.s4 : C.s6).withValues(alpha: .9), border: Border.all(color: C.line), borderRadius: BorderRadius.circular(R.md), boxShadow: Sh.lifted),
                  child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: widget.block(inside?.$4 ?? drag.block, () => -1)),
                ),
              ),
            ),
          ),
        ),
        if (!AppState.instance.setting<bool>(_known, false) && ColumnsView.fits(context, _width, 2))
          Positioned(
            left: 0,
            right: 0,
            bottom: Sp.lg,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
                  decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.pill), border: Border.all(color: C.line)),
                  child: Text(tr('Drop it on one side of another block to put them side by side', 'Suéltalo en un lado de otro bloque para ponerlos juntos'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.text2)),
                ),
              ),
            ),
          ),
        AnimatedPositioned(
          key: ValueKey(upright),
          duration: reduceMotion ? Duration.zero : Mo.fast,
          curve: Mo.settle,
          left: (mark?.$1.left ?? max(0, widget.left - 9)) - (upright ? 3.5 : 0),
          width: upright ? 7 : (mark?.$1.width ?? max(0, _width)),
          top: (mark?.$1.top ?? _at.dy) - (upright ? 0 : 3),
          height: upright ? mark.$1.height : 7,
          child: IgnorePointer(child: AnimatedOpacity(opacity: mark == null ? 0 : 1, duration: Mo.fast, child: CustomPaint(painter: _MarkPainter(upright)))),
        ),
      ],
    ]);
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
    required this.hold,
    required this.wide,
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

  final bool hold;

  final bool wide;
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
  bool get wantKeepAlive => widget.hold;

  @override
  void didUpdateWidget(_FlowRow old) {
    super.didUpdateWidget(old);
    if (old.hold != widget.hold) updateKeepAlive();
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
          Padding(padding: EdgeInsets.only(left: w.left - (w.wide ? ColumnsView.lane : 0), right: w.right, top: w.wide ? max(16, w.gapTop) : w.gapTop), child: content),
          if (!w.fixed)
            Positioned(
              left: w.wide ? w.left : w.left - 26,
              right: w.wide ? w.right : null,
              top: w.wide ? max(16, w.gapTop) - 16 : w.gapTop - 1,
              child: AnimatedOpacity(
                opacity: (_h && w.idle) || w.dragging ? 1 : 0,
                duration: Mo.fast,
                child: Center(widthFactor: w.wide ? null : 1, heightFactor: 1, child: BlockGrip(flat: w.wide, onStart: w.onStart, onMove: w.onMove, onEnd: w.onEnd, onCancel: w.onCancel, onMenu: w.onMenu)),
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
  const BlockGrip({super.key, this.flat = false, required this.onStart, required this.onMove, required this.onEnd, required this.onCancel, required this.onMenu});
  final void Function(Offset global) onStart, onMove, onMenu;
  final VoidCallback onEnd, onCancel;
  final bool flat;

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
                width: widget.flat ? 34 : 20,
                height: widget.flat ? 16 : 26,
                decoration: BoxDecoration(color: _h || _down ? C.active : Colors.transparent, borderRadius: BorderRadius.circular(R.xs)),
                child: CustomPaint(painter: _GripPainter(_h || _down ? C.text2 : C.dim, widget.flat)),
              ),
            ),
          ),
        ),
      );
}

class _GripPainter extends CustomPainter {
  _GripPainter(this.color, this.flat);
  final Color color;
  final bool flat;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (final x in [-2.5, 2.5]) {
      for (final y in [-5.0, 0.0, 5.0]) {
        canvas.drawCircle(size.center(flat ? Offset(y, x) : Offset(x, y)), 1.35, p);
      }
    }
  }

  @override
  bool shouldRepaint(_GripPainter o) => o.color != color || o.flat != flat;
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.upright);
  final bool upright;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final p = Paint()
      ..color = C.text
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    if (upright) {
      final x = size.width / 2;
      canvas
        ..drawLine(Offset(x, 10), Offset(x, max(11, size.height - 1)), p)
        ..drawCircle(Offset(x, 3.5), 3, p);
      return;
    }
    canvas.drawLine(Offset(10, y), Offset(size.width - 1, y), p);
    canvas.drawCircle(Offset(3.5, y), 3, p);
  }

  @override
  bool shouldRepaint(_MarkPainter o) => o.upright != upright;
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
