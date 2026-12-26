import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../logic/note_blocks.dart';
import '../../logic/note_columns.dart';
import '../common.dart' show haptic;
import '../kit.dart';
import 'note_flow.dart';
import 'note_md.dart';
import 'note_refs.dart' show SourceChange;

double blockAir(NoteBlock a, NoteBlock b) {
  if (a.kind == BlockKind.item && b.kind == BlockKind.item) return 5;
  if (b.kind == BlockKind.heading) return 18;
  if (a.kind == BlockKind.heading) return 6;
  return 12;
}

bool rawBlock(NoteBlock b) => b.kind == BlockKind.math || b.kind == BlockKind.indented || b.kind == BlockKind.fence;

final _check = RegExp(r'^(\s*(?:>\s?)*\s*(?:[-*+]|\d+[.)]) \[)([ xX])\]', multiLine: true);

int checksIn(String source) => _check.allMatches(source).length;

final _bullet = RegExp(r'^([-*+]|\d+[.)])(\s+)(\[[ xX]\](?=\s|$))?');

List<int> checkOrder(String source) {
  final out = <int>[], open = <({int inner, int? check})>[];
  var n = 0, gap = false;
  void close(int indent) {
    while (open.isNotEmpty && indent < open.last.inner) {
      final c = open.removeLast().check;
      if (c != null) out.add(c);
    }
  }

  for (final line in source.replaceAll('\t', '    ').split('\n')) {
    final text = line.replaceFirst(RegExp(r'^\s*(?:>\s?)+'), ''), body = text.trimLeft();
    if (body.isEmpty) {
      gap = true;
      continue;
    }
    final indent = text.length - body.length, m = _bullet.firstMatch(body);
    if (m != null || gap) close(indent);
    if (m != null) open.add((inner: indent + m[1]!.length + 1, check: m[3] == null ? null : n++));
    gap = false;
  }
  close(-1);
  return out;
}

String? toggledCheck(String source, int index) {
  final m = _check.allMatches(source).elementAtOrNull(index);
  if (m == null) return null;
  final at = m.start + m[1]!.length;
  return source.replaceRange(at, at + 1, m[2] == ' ' ? 'x' : ' ');
}

class InnerBlock extends StatelessWidget {
  const InnerBlock(this.b, {super.key, required this.folder, required this.trail, required this.depth, this.onSource});
  final NoteBlock b;
  final String folder;
  final Set<String> trail;
  final int depth;
  final SourceChange? onSource;

  @override
  Widget build(BuildContext context) => NoteMd(
        b.source,
        folder: folder,
        trail: trail,
        depth: depth,
        raw: rawBlock(b),
        onSource: onSource,
        onCheck: onSource == null
            ? null
            : (i) {
                final next = toggledCheck(b.source, i);
                if (next == null) return;
                haptic(next.length > b.source.length);
                onSource!(next, null);
              },
      );
}

class InnerStack extends StatelessWidget {
  const InnerStack(this.text, {super.key, this.folder = '', this.trail = const {}, this.depth = 0, this.onSource});
  final String text, folder;
  final Set<String> trail;
  final int depth;
  final SourceChange? onSource;

  @override
  Widget build(BuildContext context) {
    final bs = splitBlocks(text);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      for (final (i, b) in bs.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : blockAir(bs[i - 1], b)),
          child: InnerBlock(b, folder: folder, trail: trail, depth: depth, onSource: onSource == null ? null : (s, label) => onSource!(text.replaceRange(b.start, b.end, s), label)),
        ),
    ]);
  }
}

class ColumnsView extends StatefulWidget {
  const ColumnsView(this.data, {super.key, this.folder = '', this.trail = const {}, this.depth = 0, this.onSource});
  final NoteColumns data;
  final String folder;
  final Set<String> trail;
  final int depth;
  final SourceChange? onSource;

  static const minCol = 150.0;

  static const lane = 26.0, grip = 10.0;

  static bool fits(BuildContext context, double width, int cols) => (!touchUI(context) || MediaQuery.sizeOf(context).width >= 600) && width >= cols * minCol + (cols - 1) * (lane + grip);

  @override
  State<ColumnsView> createState() => ColumnsViewState();
}

class ColumnsViewState extends State<ColumnsView> {
  NoteFlowState? _flow;
  final _keys = <(int, int), GlobalKey>{}, _cols = <int, GlobalKey>{};
  List<double>? _live;
  int _pull = -1, _hot = -1;
  bool side = true;

  NoteColumns get data => widget.data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final f = widget.depth == 0 && widget.onSource != null && context.findAncestorStateOfType<ColumnsViewState>() == null ? FlowScope.of(context) : null;
    if (f == _flow) return;
    _flow?.leave(this);
    _flow = f?..join(this);
  }

  @override
  void didUpdateWidget(ColumnsView old) {
    super.didUpdateWidget(old);
    if (_pull < 0) _live = null;
  }

  @override
  void dispose() {
    _flow?.leave(this);
    super.dispose();
  }

  Rect? _of(GlobalKey? k) {
    final b = k?.currentContext?.findRenderObject() as RenderBox?;
    return b == null || !b.attached || !b.hasSize ? null : b.localToGlobal(Offset.zero) & b.size;
  }

  Rect? columnRect(int c) {
    final r = _of(_cols[c]);
    return r == null ? null : Rect.fromLTRB(r.left + _lane, r.top, r.right, r.bottom);
  }

  double _lane = 0;
  Rect? blockRect(int c, int i) => _of(_keys[(c, i)]);

  NoteSpot? spotAt(int row, Offset p, {required bool mine, required bool asides}) {
    final n = data.cols.length;
    if (side) {
      for (var c = 0; c < n; c++) {
        final r = columnRect(c);
        if (r == null) return null;
        final from = c == 0 ? (mine ? double.negativeInfinity : r.left) : r.left - ColumnsView.lane - ColumnsView.grip / 2;
        final to = c == n - 1 ? double.infinity : r.right + ColumnsView.grip / 2;
        if (p.dx < from || p.dx >= to) continue;
        if (asides) {
          final edge = min(48.0, r.width * .2);
          if (p.dx < r.left + edge && p.dx >= r.left) return NoteSpot(row, c);
          if (p.dx > r.right - edge) return NoteSpot(row, c + 1);
        }
        return NoteSpot(row, c, _slot(c, p.dy));
      }
      return null;
    }
    for (var c = 0; c < n; c++) {
      final r = columnRect(c);
      if (r != null && (p.dy < r.bottom + Sp.sm || c == n - 1)) return NoteSpot(row, c, _slot(c, p.dy));
    }
    return null;
  }

  int _slot(int c, double y) {
    final n = splitBlocks(data.cols[c].text).length;
    for (var i = 0; i < n; i++) {
      final r = blockRect(c, i);
      if (r != null && y < r.center.dy) return i;
    }
    return n;
  }

  (Rect, Rect?)? markOf(NoteSpot s) {
    final c = s.col!;
    if (s.i == null) {
      final all = [for (var i = 0; i < data.cols.length; i++) columnRect(i)].nonNulls.toList();
      if (all.length < data.cols.length) return null;
      final top = all.map((r) => r.top).reduce(min), bottom = all.map((r) => r.bottom).reduce(max);
      final x = c == 0 ? all.first.left - 6 : (c == all.length ? all.last.right + 6 : (all[c - 1].right + all[c].left) / 2);
      return (Rect.fromLTRB(x, top, x, bottom), null);
    }
    final col = columnRect(c), n = splitBlocks(data.cols[c].text).length;
    if (col == null) return null;
    final y = n == 0 ? col.top + 2 : (s.i! < n ? (blockRect(c, s.i!)?.top ?? col.top) - 4 : (blockRect(c, n - 1)?.bottom ?? col.bottom) + 4);
    return (Rect.fromLTRB(col.left, y, col.right, y), null);
  }

  void _swap(int c, String text, String? label) {
    final d = NoteColumns([for (final (i, x) in data.cols.indexed) NoteCol(i == c ? text : x.text, width: x.width)], title: data.title, kind: data.kind);
    widget.onSource!(d.source, label);
  }

  void _resize(int c, double dx, double room) {
    final now = [...(_live ?? data.shares)], least = min(ColumnsView.minCol * .8 / room, .8 / now.length);
    final pair = now[c] + now[c + 1], a = (now[c] + dx / room).clamp(least, max(least, pair - least)).toDouble();
    now[c] = a;
    now[c + 1] = pair - a;
    setState(() => _live = now);
  }

  void _keepWidths() {
    final l = _live;
    setState(() => _pull = -1);
    if (l == null) return;
    final w = [for (final x in l) (x * 100).round()];
    w.last = 100 - w.take(w.length - 1).fold(0, (a, b) => a + b);
    _writeWidths(w);
  }

  void _writeWidths(List<int>? w) => widget.onSource!(NoteColumns([for (final (i, x) in data.cols.indexed) NoteCol(x.text, width: w?[i])], title: data.title, kind: data.kind).source, null);

  Widget _column(int c, bool lanes) {
    final text = data.cols[c].text, bs = splitBlocks(text), f = _flow, touch = touchUI(context);
    final Widget inside;
    if (bs.isEmpty) {
      inside = widget.onSource == null || widget.depth > 0
          ? const SizedBox(height: Sp.x2)
          : Padding(padding: EdgeInsets.only(left: lanes ? ColumnsView.lane : 0), child: _Empty(onTap: f == null ? null : () => f.editInside(this, c, 0)));
    } else {
      inside = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (final (i, b) in bs.indexed)
          _Piece(
            flow: f,
            view: this,
            col: c,
            i: i,
            block: b,
            lanes: lanes,
            touch: touch,
            top: i == 0 ? 0 : blockAir(bs[i - 1], b),
            boxKey: _keys.putIfAbsent((c, i), GlobalKey.new),
            child: InnerBlock(b, folder: widget.folder, trail: widget.trail, depth: widget.depth, onSource: widget.onSource == null ? null : (s, label) => _swap(c, text.replaceRange(b.start, b.end, s), label)),
          ),
      ]);
    }
    return KeyedSubtree(key: _cols.putIfAbsent(c, GlobalKey.new), child: inside);
  }

  @override
  Widget build(BuildContext context) {
    if (_flow != null) FlowScope.of(context);
    final n = data.cols.length, lanes = _flow != null && !touchUI(context);
    _lane = lanes ? ColumnsView.lane : 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.xs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (data.title.isNotEmpty)
          Padding(padding: EdgeInsets.only(bottom: Sp.sm, left: lanes ? ColumnsView.lane : 0), child: Text(data.title, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text))),
        LayoutBuilder(builder: (context, box) {
          final own = box.maxWidth - (lanes ? ColumnsView.lane : 0);
          side = ColumnsView.fits(context, own, n);
          if (!side) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, spacing: Sp.lg, children: [for (var c = 0; c < n; c++) _column(c, lanes)]);
          const between = ColumnsView.lane + ColumnsView.grip;
          final room = own - between * (n - 1), w = [for (final s in _live ?? data.shares) s * room];
          final lane = lanes ? ColumnsView.lane : 0.0, gap = between - lane;
          final edges = <double>[];
          var x = 0.0;
          for (var c = 0; c < n - 1; c++) {
            x += lane + w[c];
            edges.add(x);
            x += gap;
          }
          return Stack(clipBehavior: Clip.none, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var c = 0; c < n; c++) ...[
                if (c > 0) SizedBox(width: gap),
                SizedBox(width: lane + w[c], child: _column(c, lanes)),
              ],
            ]),
            if (widget.onSource != null && widget.depth == 0)
              for (final (c, e) in edges.indexed)
                Positioned(
                  left: e + (lanes ? 0 : (gap - 20) / 2),
                  width: lanes ? ColumnsView.grip : 20,
                  top: 0,
                  bottom: 0,
                  child: Semantics(
                    label: tr('Column width', 'Ancho de la columna'),
                    slider: true,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeColumn,
                      onEnter: (_) => setState(() => _hot = c),
                      onExit: (_) => setState(() => _hot = -1),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (_) => setState(() => _pull = c),
                        onHorizontalDragUpdate: (d) => _resize(c, d.delta.dx, room),
                        onHorizontalDragEnd: (_) => _keepWidths(),
                        onHorizontalDragCancel: () => setState(() => _pull = -1),
                        onDoubleTap: () {
                          _live = null;
                          _writeWidths(null);
                        },
                        child: Center(
                          child: AnimatedContainer(
                            duration: Mo.fast,
                            width: 2,
                            decoration: BoxDecoration(color: _pull == c ? C.dim : (_hot == c || touchUI(context) ? C.lineStrong : C.lineStrong.withValues(alpha: 0)), borderRadius: BorderRadius.circular(1)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
          ]);
        }),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.md,
        color: C.fill,
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.md),
        builder: (h) => Text(tr('Write here or drop a block', 'Escribe aquí o suelta un bloque'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text2 : C.dim)),
      );
}

class _Piece extends StatefulWidget {
  const _Piece({required this.flow, required this.view, required this.col, required this.i, required this.block, required this.lanes, required this.touch, required this.top, required this.boxKey, required this.child});
  final NoteFlowState? flow;
  final ColumnsViewState view;
  final int col, i;
  final NoteBlock block;
  final bool lanes, touch;
  final double top;
  final GlobalKey boxKey;
  final Widget child;

  @override
  State<_Piece> createState() => _PieceState();
}

class _PieceState extends State<_Piece> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final w = widget, f = w.flow, held = f != null && f.holds(w.view, w.col, w.i);
    final Widget body = KeyedSubtree(key: w.boxKey, child: AnimatedOpacity(opacity: held ? .28 : 1, duration: Mo.fast, child: w.child));
    if (f == null) return Padding(padding: EdgeInsets.only(top: w.top), child: body);
    void start(Offset p) => f.startInside(w.view, w.col, w.i, p);
    if (w.touch) {
      return Padding(
        padding: EdgeInsets.only(top: w.top),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPressStart: (d) => start(d.globalPosition),
          onLongPressMoveUpdate: (d) => f.moveTo(d.globalPosition),
          onLongPressEnd: (d) => f.letGo(tapped: () => f.menuInside(w.view, w.col, w.i, d.globalPosition)),
          onLongPressCancel: () {
            if (f.holds(w.view, w.col, w.i)) f.letGo(drop: false);
          },
          child: body,
        ),
      );
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: Stack(children: [
        Padding(padding: EdgeInsets.only(left: w.lanes ? ColumnsView.lane : 0, top: w.top), child: body),
        if (w.lanes)
          Positioned(
            left: 0,
            top: max(0, w.top - 1),
            child: AnimatedOpacity(
              opacity: (_h && f.idle) || held ? 1 : 0,
              duration: Mo.fast,
              child: BlockGrip(onStart: start, onMove: f.moveTo, onEnd: f.letGo, onCancel: () => f.letGo(drop: false), onMenu: (p) => f.menuInside(w.view, w.col, w.i, p)),
            ),
          ),
      ]),
    );
  }
}
