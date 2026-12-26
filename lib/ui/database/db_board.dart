import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../dots.dart' show pigment;
import '../kit.dart';
import 'db_actions.dart';
import 'db_card.dart';
import 'db_cells.dart';
import 'db_cover.dart';

class DbBoard extends StatefulWidget {
  const DbBoard({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  State<DbBoard> createState() => _DbBoardState();
}

typedef _Slot = (String? column, String before);

class _DbBoardState extends State<DbBoard> {
  final _h = ScrollController();
  final _lists = <String?, ScrollController>{};
  final _cards = <String, BuildContext>{};
  final _gaps = <_Slot, BuildContext>{};

  DbRow? _drag;
  double _tall = 0;
  Offset _lift = Offset.zero, _finger = Offset.zero;
  Timer? _creep;

  bool _inside = false;
  String? _over;
  _Slot? _slot;

  _Slot? _left;
  bool _snap = false;

  String? _landing;
  OverlayEntry? _flight;

  Database get db => widget.db;
  DbView get view => widget.view;

  @override
  void dispose() {
    _creep?.cancel();
    _flight?.remove();
    _h.dispose();
    for (final c in _lists.values) {
      c.dispose();
    }
    super.dispose();
  }

  RenderBox? _box(BuildContext? c) {
    if (c == null || !c.mounted) return null;
    final b = c.findRenderObject();
    return b is RenderBox && b.attached && b.hasSize ? b : null;
  }

  void _start(DbRow r) {
    haptic();
    _flight?.remove();
    _flight = null;
    setState(() {
      _landing = null;
      _drag = r;
      _tall = _box(_cards[r.id])?.size.height ?? 80;
    });
    _creep?.cancel();
    _creep = Timer.periodic(const Duration(milliseconds: 16), (_) => _nudge());
  }

  void _stop() {
    _creep?.cancel();
    _creep = null;
    _drag = null;
    _inside = false;
    _over = null;
    _slot = null;
  }

  void _nudge() {
    final box = _box(context);
    if (box == null || _drag == null || !_inside) return;
    double pull(double at, double from, double to) => at < from + 56 ? -((from + 56 - at) / 56).clamp(0, 1) * 9 : (at > to - 56 ? ((at - to + 56) / 56).clamp(0, 1) * 9 : 0);
    void slide(ScrollController? c, double by) {
      if (c == null || by == 0 || !c.hasClients) return;
      final to = (c.offset + by).clamp(c.position.minScrollExtent, c.position.maxScrollExtent);
      if (to != c.offset) c.jumpTo(to);
    }

    final o = box.localToGlobal(Offset.zero);
    slide(_h, pull(_finger.dx, o.dx, o.dx + box.size.width));
    if (!widget.embedded) {
      slide(_lists[_over], pull(_finger.dy, o.dy + 36, o.dy + box.size.height));
      _aim(_over, _rowsOf(_over));
    }
  }

  DbProp? get _group => db.prop(view.groupProp) ?? db.props.where(groupable).firstOrNull;
  List<DbRow> _rowsOf(String? key) => _group == null ? const [] : groupRows(_group!, widget.rows).where((g) => g.$1 == key).firstOrNull?.$4 ?? const [];

  void _aim(String? key, List<DbRow> rows) {
    final held = _drag;
    if (held == null) return;
    _Slot? to;
    if (view.sortProp == null) {
      final y = _lift.dy + _tall / 2;
      var open = 0.0, at = rows.length;
      var seen = false;
      for (final (i, r) in rows.indexed) {
        open += _box(_gaps[(key, r.id)])?.size.height ?? 0;
        final b = _box(_cards[r.id]);
        if (b == null) {
          if (seen) {
            at = i;
            break;
          }
          continue;
        }
        seen = true;
        if (y < b.localToGlobal(Offset.zero).dy - open + b.size.height / 2) {
          at = i;
          break;
        }
      }
      final own = rows.indexOf(held);
      if (own < 0 || (at != own && at != own + 1)) to = (key, at < rows.length ? rows[at].id : '');
    }
    if (_inside && _over == key && _slot == to) return;
    setState(() {
      _inside = true;
      _over = key;
      _slot = to;
    });
  }

  void _drop(DbProp p, String? key, List<DbRow> rows, Offset at) {
    final r = _drag;
    if (r == null) return;
    final slot = _slot, from = _keyOf(p, r), stay = from == key && slot == null;
    final own = _rowsOf(from);
    final i = own.indexOf(r);
    setState(() {
      _stop();
      _snap = true;
      if (!stay && i >= 0) _left = (from, i + 1 < own.length ? own[i + 1].id : '');
    });
    if (!stay) {
      haptic(true);
      if (from != key) key == null ? r.cells.remove(p.id) : r.cells[p.id] = p.type == PropType.check ? true : key;
      if (slot != null) db.moveRow(r, next: slot.$2.isEmpty ? null : db.row(slot.$2), prev: slot.$2.isEmpty ? rows.lastOrNull : null);
      saveDb(db, r);
    }
    _fly(r, at);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _snap = false;
        _left = null;
      });
    });
  }

  String? _keyOf(DbProp p, DbRow r) {
    final v = r.cells[p.id];
    return p.type == PropType.check ? (v == true ? 'true' : null) : p.option(v)?.id;
  }

  void _fly(DbRow r, Offset from) {
    if (reduceMotion || !mounted) return;
    final overlay = Overlay.of(context);
    final origin = _box(overlay.context), wide = _box(_cards[r.id])?.size.width;
    if (origin == null || wide == null) return;
    final skip = _group?.id;
    late final OverlayEntry e;
    e = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Mo.slow,
          curve: Mo.settle,
          onEnd: () {
            if (_flight != e) return;
            e.remove();
            _flight = null;
            if (mounted) setState(() => _landing = null);
          },
          builder: (_, t, _) {
            final to = _box(_cards[r.id])?.localToGlobal(Offset.zero) ?? from;
            final at = origin.globalToLocal(Offset.lerp(from, to, t)!);
            return Stack(children: [
              Positioned(
                left: at.dx,
                top: at.dy,
                width: wide,
                child: Transform.rotate(
                  angle: .02 * (1 - t),
                  child: Material(type: MaterialType.transparency, child: DbCard(db: db, view: view, row: r, skip: skip, lifted: t < .4)),
                ),
              ),
            ]);
          },
        ),
      ),
    );
    _flight = e;
    overlay.insert(e);
    setState(() => _landing = r.id);
  }

  Future<void> _newColumn(DbProp p) async {
    final n = await askText(context, tr('New column', 'Nueva columna'), hint: tr('Name', 'Nombre'), ok: tr('Add', 'Añadir'));
    if (n == null || n.trim().isEmpty) return;
    optionFor(p, n.trim());
    saveDb(db);
  }

  Widget _gap(_Slot s) {
    final open = _drag != null && _slot == s, closing = _left == s;
    return Builder(builder: (c) {
      _gaps[s] = c;
      return AnimatedContainer(
        duration: _snap || reduceMotion ? Duration.zero : Mo.base,
        curve: Mo.enter,
        height: open || closing ? _tall + Sp.sm : 0,
        padding: const EdgeInsets.only(bottom: Sp.sm),
        child: AnimatedContainer(
          duration: _snap || reduceMotion ? Duration.zero : Mo.base,
          decoration: sqBox(color: C.veil(open ? .06 : 0), r: R.md),
        ),
      );
    });
  }

  Widget _card(DbProp p, DbRow r, bool touch) {
    final face = DbCard(db: db, view: view, row: r, skip: p.id);
    final ghost = Opacity(opacity: .3, child: face);
    return LayoutBuilder(builder: (context, c) {
      final feedback = Material(
        type: MaterialType.transparency,
        child: SizedBox(
          width: c.maxWidth,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
            duration: Mo.slow,
            curve: Mo.settle,
            builder: (_, t, child) => Transform.rotate(angle: .02 * t, child: child),
            child: DbCard(db: db, view: view, row: r, skip: p.id, lifted: true),
          ),
        ),
      );
      final card = CoverSpot(
        row: r,
        child: _Warm(builder: (hot) => Pressable(onTap: () => openRow(context, db, r, among: widget.rows), child: DbCard(db: db, view: view, row: r, skip: p.id, hot: hot))),
      );
      void back(Offset at) {
        setState(_stop);
        _fly(r, at);
      }

      return Builder(builder: (at) {
        _cards[r.id] = at;
        return Opacity(
          opacity: _landing == r.id ? 0 : 1,
          child: GestureDetector(
            onSecondaryTapUp: (d) => rowMenu(context, db, r, d.globalPosition, among: widget.rows),
            child: touch
                ? LongPressDraggable<DbRow>(data: r, feedback: feedback, childWhenDragging: ghost, onDragStarted: () => _start(r), onDragUpdate: (d) => _finger = d.globalPosition, onDraggableCanceled: (_, o) => back(o), child: card)
                : Draggable<DbRow>(data: r, feedback: feedback, childWhenDragging: ghost, onDragStarted: () => _start(r), onDragUpdate: (d) => _finger = d.globalPosition, onDraggableCanceled: (_, o) => back(o), child: card),
          ),
        );
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _group;
    final side = widget.embedded ? 0.0 : pageSide(context);
    final touch = touchUI(context);
    if (p == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('A board needs a Select property for its columns.', 'Un tablero necesita una propiedad de opción para sus columnas.'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
            const SizedBox(height: Sp.md),
            Btn(tr('Add Status', 'Añadir Estado'), icon: Ic.plus, onTap: () {
              view.groupProp = addStatusProp(db).id;
              saveDb(db);
            }),
          ]),
        ),
      );
    }
    final wide = cardWidth(view, 272);
    final cols = [for (final g in groupRows(p, widget.rows)) if (g.$1 != null || g.$4.isNotEmpty || _drag != null || p.type == PropType.check || p.options.isEmpty) g];

    Widget column((String?, String, int, List<DbRow>) g) {
      final (key, label, color, rows) = g;
      final shown = widget.embedded ? rows.take(6).toList() : rows;
      final cards = [
        for (final r in shown)
          Column(key: ValueKey(r.id), crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            _gap((key, r.id)),
            Padding(padding: const EdgeInsets.only(bottom: Sp.sm), child: _card(p, r, touch)),
          ]),
        KeyedSubtree(key: const ValueKey(''), child: _gap((key, ''))),
      ];
      final over = _inside && _over == key;
      final body = AnimatedContainer(
        duration: Mo.slow,
        curve: Mo.ease,
        width: wide,
        padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.sm, Sp.sm, 0),
        decoration: BoxDecoration(color: over ? Color.alphaBlend(C.active, C.s1) : C.s1, borderRadius: BorderRadius.circular(R.lg)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.sm),
            child: Row(children: [
              Expanded(
                child: Hover(
                  r: R.sm,
                  onTap: p.type == PropType.select ? () => editOptions(context, db, p) : null,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 4),
                  builder: (_) => Row(children: [
                    Container(width: 8, height: 8, decoration: sqBox(color: pigment(Color(color)), r: 3)),
                    const SizedBox(width: 8),
                    Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text))),
                    const SizedBox(width: 6),
                    Text('${rows.length}', style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
                  ]),
                ),
              ),
              IconBtn(Ic.plus, size: 26, iconSize: 14, tip: tr('New', 'Nueva'), onTap: () => addRow(context, db, view, group: key)),
            ]),
          ),
          if (widget.embedded) ...[
            ...cards,
            if (rows.length > 6)
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: Sp.sm),
                child: Text(tr('${rows.length - 6} more', '${rows.length - 6} más'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ),
          ] else
            Expanded(
              child: EdgeFade(
                top: 16,
                bottom: 32,
                child: ListView(controller: _lists.putIfAbsent(key, ScrollController.new), padding: EdgeInsets.only(bottom: touch ? 120 : Sp.sm), children: cards),
              ),
            ),
        ]),
      );
      return DragTarget<DbRow>(
        key: ValueKey(key ?? ''),
        onWillAcceptWithDetails: (d) => db.rows.contains(d.data),
        onMove: (d) {
          _lift = d.offset;
          _aim(key, shown);
        },
        onLeave: (_) {
          if (_inside && _over == key) {
            setState(() {
              _inside = false;
              _slot = null;
            });
          }
        },
        onAcceptWithDetails: (d) => _drop(p, key, shown, d.offset),
        builder: (_, _, _) => Stack(children: [
          Padding(padding: const EdgeInsets.only(right: Sp.md), child: body),
          if (!touch)
            Positioned(
              right: 3,
              top: 0,
              bottom: 0,
              width: 8,
              child: DbGrip(
                tall: 32,
                onDrag: (dx) => setState(() => setCardWidth(view, cardWidth(view, 272) + dx)),
                onEnd: () => saveDb(db),
                onReset: () {
                  view.widths.remove('#card');
                  saveDb(db);
                },
              ),
            ),
        ]),
      );
    }

    final list = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final g in cols) column(g),
      if (p.type == PropType.select && !widget.embedded)
        Padding(padding: const EdgeInsets.only(top: Sp.xs), child: IconBtn(Ic.plus, size: 34, iconSize: 16, tip: tr('New column', 'Nueva columna'), onTap: () => _newColumn(p))),
    ]);
    return Scrollbar(
      controller: _h,
      child: SingleChildScrollView(
        controller: _h,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(side, 0, side, widget.embedded ? Sp.sm : 0),
        child: widget.embedded ? list : LayoutBuilder(builder: (context, c) => SizedBox(height: c.maxHeight, child: list)),
      ),
    );
  }
}

class _Warm extends StatefulWidget {
  const _Warm({required this.builder});
  final Widget Function(bool hot) builder;

  @override
  State<_Warm> createState() => _WarmState();
}

class _WarmState extends State<_Warm> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hot = true),
        onExit: (_) => setState(() => _hot = false),
        child: widget.builder(_hot),
      );
}
