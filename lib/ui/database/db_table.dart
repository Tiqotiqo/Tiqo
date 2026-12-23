import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../dots.dart';
import '../kit.dart';
import 'db_actions.dart';
import 'db_cells.dart';

class DbTable extends StatefulWidget {
  const DbTable({super.key, required this.db, required this.view, required this.rows, this.embedded = false, this.filtered = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;
  final bool filtered;

  @override
  State<DbTable> createState() => DbTableState();
}

class DbTableState extends State<DbTable> {
  final _h = ScrollController();
  final _node = FocusNode(debugLabel: 'tabla');
  final _slots = <String, DbCellState>{};
  final _picked = <String>{};
  String? _row, _prop, _anchor;

  @override
  void initState() {
    super.initState();
    _node.addListener(_redraw);
  }

  @override
  void dispose() {
    _node.removeListener(_redraw);
    _node.dispose();
    _h.dispose();
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  Database get db => widget.db;
  DbView get view => widget.view;
  List<DbProp> get _props => [for (final p in db.props) if (p == db.titleProp || !view.hidden.contains(p.id)) p];
  List<DbRow> get _chosen => [for (final r in db.rows) if (_picked.contains(r.id)) r];

  double _w(DbProp p) => view.widths[p.id] ?? defaultWidth(p, p == db.titleProp);

  void _go(String row, String prop) {
    if (!_node.hasFocus) _node.requestFocus();
    setState(() {
      _row = row;
      _prop = prop;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final at in [ScrollPositionAlignmentPolicy.keepVisibleAtEnd, ScrollPositionAlignmentPolicy.keepVisibleAtStart]) {
        final c = _slots['$row/$prop']?.context;
        if (c != null && c.mounted) Scrollable.ensureVisible(c, alignmentPolicy: at);
      }
    });
  }

  void _step(int dx, int dy, {bool wrap = false}) {
    final rows = widget.rows, props = _props;
    if (rows.isEmpty) return;
    var y = rows.indexWhere((r) => r.id == _row), x = props.indexWhere((p) => p.id == _prop);
    if (y < 0 || x < 0) return _go(rows.first.id, props.first.id);
    x += dx;
    y += dy;
    if (wrap && x >= props.length && y < rows.length - 1) {
      x = 0;
      y++;
    } else if (wrap && x < 0 && y > 0) {
      x = props.length - 1;
      y--;
    }
    _go(rows[y.clamp(0, rows.length - 1)].id, props[x.clamp(0, props.length - 1)].id);
  }

  void _moveFrom(int dx, int dy) {
    _node.requestFocus();
    if (dx != 0 || dy != 0) _step(dx, dy, wrap: true);
  }

  void _pick(DbRow r) {
    final shift = HardwareKeyboard.instance.isShiftPressed;
    setState(() {
      final a = widget.rows.indexWhere((x) => x.id == _anchor), b = widget.rows.indexOf(r);
      if (shift && a >= 0 && b >= 0) {
        _picked.addAll([for (var i = min(a, b); i <= max(a, b); i++) widget.rows[i].id]);
      } else {
        _picked.contains(r.id) ? _picked.remove(r.id) : _picked.add(r.id);
        _anchor = r.id;
      }
    });
    _node.requestFocus();
  }

  void _deletePicked() {
    final rows = _chosen;
    if (rows.isEmpty) return;
    deleteRows(context, db, rows);
    setState(_picked.clear);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || !_node.hasPrimaryFocus) return KeyEventResult.ignored;
    final k = e.logicalKey, hw = HardwareKeyboard.instance;
    final ctrl = hw.isControlPressed || hw.isMetaPressed, shift = hw.isShiftPressed;
    final row = _row == null ? null : db.row(_row!), prop = db.prop(_prop);
    final slot = _slots['$_row/$_prop'];
    const done = KeyEventResult.handled;
    if (ctrl) {
      if (k == LogicalKeyboardKey.keyA) {
        setState(() => _picked.addAll([for (final r in widget.rows) r.id]));
        return done;
      }
      if (row == null || prop == null) return KeyEventResult.ignored;
      if (k == LogicalKeyboardKey.keyC) {
        Clipboard.setData(ClipboardData(text: cellText(prop, row.cells[prop.id])));
        return done;
      }
      if (k == LogicalKeyboardKey.keyV) {
        _paste(row, prop);
        return done;
      }
      return KeyEventResult.ignored;
    }
    if (hw.isAltPressed) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.escape) {
      if (_picked.isEmpty && _row == null) return KeyEventResult.ignored;
      setState(() => _picked.isNotEmpty ? _picked.clear() : _row = _prop = null);
      return done;
    }
    if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) && _picked.isNotEmpty) {
      _deletePicked();
      return done;
    }
    final (int, int)? move = switch (k) {
      LogicalKeyboardKey.arrowUp => (0, -1),
      LogicalKeyboardKey.arrowDown => (0, 1),
      LogicalKeyboardKey.arrowLeft => (-1, 0),
      LogicalKeyboardKey.arrowRight => (1, 0),
      LogicalKeyboardKey.home => (-999, 0),
      LogicalKeyboardKey.end => (999, 0),
      LogicalKeyboardKey.pageUp => (0, -12),
      LogicalKeyboardKey.pageDown => (0, 12),
      _ => null,
    };
    if (move != null) {
      _step(move.$1, move.$2);
      return done;
    }
    if (row == null || prop == null || slot == null) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.tab) {
      _step(shift ? -1 : 1, 0, wrap: true);
      return done;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.f2) {
      shift ? openRow(context, db, row, among: widget.rows) : slot.open();
      return done;
    }
    if (k == LogicalKeyboardKey.space) {
      prop.type == PropType.check ? slot.open() : openRow(context, db, row, among: widget.rows);
      return done;
    }
    if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      slot.clear();
      return done;
    }
    final ch = e.character;
    if (ch != null && ch.trim().isNotEmpty && ch.codeUnitAt(0) >= 32) {
      slot.open(typed: ch);
      return done;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _paste(DbRow r, DbProp p) async {
    final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    final v = convertCell(t, p.type, p);
    if (v == null || !mounted) return;
    r.cells[p.id] = v;
    saveDb(db, r);
  }

  @override
  Widget build(BuildContext context) {
    final props = _props;
    final touch = touchUI(context);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    final rowH = (touch ? 44.0 : 36.0) * scale;
    final gutter = widget.embedded || touch ? 0.0 : 26.0;
    final side = widget.embedded ? 0.0 : (phone ? 6.0 : (touch ? Sp.lg : 0.0));
    final total = gutter + props.fold<double>(0, (a, p) => a + _w(p)) + 44;
    if (_picked.isNotEmpty) _picked.retainAll({for (final r in db.rows) r.id});
    final all = widget.rows.isNotEmpty && widget.rows.every((r) => _picked.contains(r.id));

    final header = SizedBox(
      height: 34 * scale,
      child: Row(children: [
        if (gutter > 0)
          SizedBox(
            width: gutter,
            child: _RowTick(
              on: all,
              show: _picked.isNotEmpty,
              tip: tr('Select all (Ctrl+A)', 'Elegir todas (Ctrl+A)'),
              onTap: () => setState(() => all ? _picked.clear() : _picked.addAll([for (final r in widget.rows) r.id])),
            ),
          ),
        for (final p in props)
          _Head(
            key: ValueKey(p.id),
            db: db,
            view: view,
            prop: p,
            width: _w(p),
            touch: touch,
            onResize: (dx) => setState(() => view.widths[p.id] = (_w(p) + dx).clamp(80, 640)),
          ),
        Builder(builder: (bc) => IconBtn(Ic.plus, size: 28, iconSize: 14, tip: tr('Add property', 'Añadir propiedad'), onTap: () => addProp(context, db, view, belowOf(bc)))),
      ]),
    );

    final newRow = Hover(
      r: R.sm,
      onTap: () => addRow(context, db, view),
      builder: (h) => SizedBox(
        height: rowH,
        child: Row(children: [
          SizedBox(width: gutter + 10),
          Icon(Ic.plus, size: 14, color: h ? C.text2 : C.dim),
          const SizedBox(width: Sp.sm),
          Text(tr('New', 'Nueva'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text2 : C.dim)),
        ]),
      ),
    );

    Widget line(DbRow r) => _TableRow(
          key: ValueKey(r.id),
          db: db,
          row: r,
          props: props,
          width: _w,
          height: rowH,
          gutter: gutter,
          slots: _slots,
          sel: _row == r.id && !touch && _node.hasFocus ? _prop : null,
          picked: _picked.contains(r.id),
          picking: _picked.isNotEmpty,
          onPick: () => _pick(r),
          onOpen: () => openRow(context, db, r, among: widget.rows),
          onMenu: (at) => _menu(r, at),
          onSelect: (p) => _go(r.id, p),
          onMove: touch ? null : _moveFrom,
          phone: phone,
        );
    final foot = SizedBox(
      height: 34 * scale,
      child: Row(children: [
        SizedBox(width: gutter),
        for (final p in props)
          SizedBox(
            width: _w(p),
            child: p == db.titleProp
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(widget.rows.length == db.rows.length ? rowCount(db.rows.length) : tr('${widget.rows.length} of ${db.rows.length}', '${widget.rows.length} de ${db.rows.length}'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                  )
                : _Calc(db: db, view: view, prop: p, rows: widget.rows, quiet: touch),
          ),
      ]),
    );

    if (widget.embedded) {
      return _keys(
        EdgeFade(
          horizontal: true,
          top: 24,
          bottom: 32,
          child: SingleChildScrollView(
            controller: _h,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: total,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [header, for (final r in widget.rows) line(r), newRow, if (view.calcs.isNotEmpty) foot]),
            ),
          ),
        ),
      );
    }
    return _keys(
      Stack(children: [
        LayoutBuilder(
          builder: (context, c) => EdgeFade(
            horizontal: true,
            top: 24,
            bottom: 40,
            child: Scrollbar(
              controller: _h,
              child: SingleChildScrollView(
                controller: _h,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: side),
                child: SizedBox(
                  width: max(total, c.maxWidth - 2 * side),
                  height: c.maxHeight,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    header,
                    Expanded(
                      child: EdgeFade(
                        top: phone ? 0 : 24,
                        bottom: 48,
                        child: ListView.builder(
                          padding: EdgeInsets.fromLTRB(0, 0, touch ? 0 : Sp.sm, touch ? 120 : 72),
                          itemCount: max(1, widget.rows.length) + (widget.rows.isEmpty ? 1 : 2),
                          findChildIndexCallback: (k) {
                            final i = k is ValueKey<String> ? widget.rows.indexWhere((r) => r.id == k.value) : -1;
                            return i < 0 ? null : i;
                          },
                          itemBuilder: (_, i) {
                            if (i < widget.rows.length) return line(widget.rows[i]);
                            if (widget.rows.isEmpty) return i == 0 ? _Nothing(filtered: widget.filtered || view.filters.isNotEmpty, left: gutter + 10) : newRow;
                            return i == widget.rows.length ? newRow : foot;
                          },
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: Sp.md,
          right: Sp.md,
          bottom: touch ? 104 : Sp.lg,
          child: Center(
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.slow,
              reverseDuration: Mo.fast,
              switchInCurve: Mo.settle,
              transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .5), end: Offset.zero).animate(a), child: w)),
              child: _picked.isEmpty ? const SizedBox.shrink() : _PickBar(db: db, rows: _chosen, onDelete: _deletePicked, onClose: () => setState(_picked.clear)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _keys(Widget child) => Focus(focusNode: _node, onKeyEvent: _key, child: child);

  Future<void> _menu(DbRow r, Offset at) => rowMenu(context, db, r, at, among: widget.rows, onPick: widget.embedded ? null : () => _pick(r));
}

class _Nothing extends StatelessWidget {
  const _Nothing({required this.filtered, required this.left});
  final bool filtered;
  final double left;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(left, Sp.lg, Sp.lg, Sp.md),
        child: Text(filtered ? tr('No row fits what you asked for.', 'Ninguna fila cumple lo que pides.') : tr('Nothing here yet. Write the first one.', 'Aún no hay nada. Escribe la primera.'),
            style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
      );
}

class _RowTick extends StatelessWidget {
  const _RowTick({required this.on, required this.show, required this.onTap, this.tip});
  final bool on;
  final bool show;
  final VoidCallback onTap;
  final String? tip;

  @override
  Widget build(BuildContext context) {
    final t = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedOpacity(
          duration: Mo.fast,
          opacity: on || show ? 1 : 0,
          child: Center(
            child: AnimatedContainer(
              duration: Mo.fast,
              width: 15,
              height: 15,
              decoration: BoxDecoration(shape: BoxShape.circle, color: on ? C.text2 : Colors.transparent, border: Border.all(color: on ? C.text2 : C.dim, width: 1.5)),
              child: on ? Icon(Ic.check, size: 9, color: C.onPrimary) : null,
            ),
          ),
        ),
      ),
    );
    return tip == null ? t : Tooltip(message: tip!, child: t);
  }
}

class _Head extends StatelessWidget {
  const _Head({super.key, required this.db, required this.view, required this.prop, required this.width, required this.touch, required this.onResize});
  final Database db;
  final DbView view;
  final DbProp prop;
  final double width;
  final bool touch;
  final ValueChanged<double> onResize;

  @override
  Widget build(BuildContext context) {
    final p = prop, right = p.type == PropType.number, sorted = view.sortProp == p.id;
    final arrow = Icon(view.asc ? Ic.arrowUp : Ic.arrowDown, size: 12, color: C.text2);
    Widget label = Builder(
      builder: (bc) => Hover(
        r: R.sm,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        onTap: () => propMenu(context, db, view, p, belowOf(bc)),
        builder: (h) => Row(mainAxisAlignment: right ? MainAxisAlignment.end : MainAxisAlignment.start, children: [
          if (sorted && right) ...[arrow, const SizedBox(width: 4)],
          Icon(propIcon(p.type), size: 13, color: h ? C.muted : C.dim),
          const SizedBox(width: 6),
          Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: h || sorted ? C.text2 : C.faint))),
          if (sorted && !right) ...[const SizedBox(width: 4), arrow],
        ]),
      ),
    );
    if (!touch && p != db.titleProp) {
      label = Draggable<DbProp>(
        data: p,
        axis: Axis.horizontal,
        feedback: Material(
          type: MaterialType.transparency,
          child: Container(
            height: 32,
            constraints: BoxConstraints(maxWidth: width),
            padding: const EdgeInsets.symmetric(horizontal: Sp.md),
            decoration: BoxDecoration(color: C.picked, borderRadius: BorderRadius.circular(R.pill), boxShadow: Sh.lifted),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(propIcon(p.type), size: 13, color: C.muted),
              const SizedBox(width: 6),
              Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text))),
            ]),
          ),
        ),
        childWhenDragging: Opacity(opacity: .3, child: label),
        child: label,
      );
    }
    return DragTarget<DbProp>(
      onWillAcceptWithDetails: (d) => d.data != p && db.props.contains(d.data),
      onAcceptWithDetails: (d) {
        final from = db.props.indexOf(d.data), to = db.props.indexOf(p);
        db.moveProp(d.data, from < to ? to + 1 : max(1, to));
        haptic();
        saveDb(db);
      },
      builder: (_, cand, _) {
        final after = cand.isNotEmpty && db.props.indexOf(cand.first!) < db.props.indexOf(p);
        return SizedBox(
          width: width,
          child: Stack(fit: StackFit.expand, children: [
            Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: label),
            if (cand.isNotEmpty)
              Positioned(
                left: after || p == db.titleProp ? null : 0,
                right: after || p == db.titleProp ? 0 : null,
                top: 4,
                bottom: 4,
                width: 2,
                child: DecoratedBox(decoration: BoxDecoration(color: C.text2, borderRadius: BorderRadius.all(Radius.circular(1)))),
              ),
            if (!touch) Positioned(right: 0, top: 0, bottom: 0, width: 8, child: _Grip(onDrag: onResize, onEnd: () => saveDb(db), onReset: () {
              view.widths.remove(p.id);
              saveDb(db);
            })),
          ]),
        );
      },
    );
  }
}

class _Grip extends StatefulWidget {
  const _Grip({required this.onDrag, required this.onEnd, required this.onReset});
  final ValueChanged<double> onDrag;
  final VoidCallback onEnd;
  final VoidCallback onReset;

  @override
  State<_Grip> createState() => _GripState();
}

class _GripState extends State<_Grip> {
  bool _h = false, _down = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => setState(() => _down = true),
          onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
          onHorizontalDragEnd: (_) {
            setState(() => _down = false);
            widget.onEnd();
          },
          onDoubleTap: widget.onReset,
          child: Align(
            alignment: Alignment.centerRight,
            child: AnimatedContainer(
              duration: Mo.fast,
              width: 2,
              height: _down ? 24 : 16,
              decoration: BoxDecoration(color: _down ? C.text2 : (_h ? C.dim : Colors.transparent), borderRadius: BorderRadius.circular(1)),
            ),
          ),
        ),
      );
}

class _Calc extends StatelessWidget {
  const _Calc({required this.db, required this.view, required this.prop, required this.rows, required this.quiet});
  final Database db;
  final DbView view;
  final DbProp prop;
  final List<DbRow> rows;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final k = view.calcs[prop.id];
    final v = k == null ? null : calcValue(k, prop, rows);
    final right = prop.type == PropType.number;
    final text = switch (v) {
      null => k == null ? '' : '—',
      final num n => '${n == n.roundToDouble() ? n.toInt() : n.toStringAsFixed(n.abs() < 100 ? 2 : 1)}${prop.type == PropType.progress ? ' %' : ''}',
      _ => dateLabel('$v'),
    };
    return Builder(
      builder: (bc) => Hover(
        r: R.sm,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        onTap: () async {
          final r = await menuAt<String>(context, belowOf(bc), [
            for (final c in calcsFor(prop.type)) MenuOpt(c, calcLabel(c), selected: c == k),
            if (k != null) MenuOpt('-', tr('Nothing', 'Nada'), icon: Ic.x, divider: true),
          ], title: tr('Below the column', 'Al pie de la columna'));
          if (r == null) return;
          r == '-' ? view.calcs.remove(prop.id) : view.calcs[prop.id] = r;
          saveDb(db);
        },
        builder: (h) => k == null
            ? AnimatedOpacity(
                duration: Mo.fast,
                opacity: h && !quiet ? 1 : 0,
                child: Align(alignment: right ? Alignment.centerRight : Alignment.centerLeft, child: Text(tr('Calculate', 'Calcular'), maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim))),
              )
            : Row(mainAxisAlignment: right ? MainAxisAlignment.end : MainAxisAlignment.start, children: [
                if (prop.type == PropType.progress && k == 'avg' && v is num) ...[SizedBox(width: 45, child: DotTrack(v / 100)), const SizedBox(width: Sp.sm)] else ...[
                  Flexible(child: Text(calcLabel(k), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
                  const SizedBox(width: 6),
                ],
                Text(text, maxLines: 1, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
      ),
    );
  }
}

class _PickBar extends StatelessWidget {
  const _PickBar({required this.db, required this.rows, required this.onDelete, required this.onClose});
  final Database db;
  final List<DbRow> rows;
  final VoidCallback onDelete;
  final VoidCallback onClose;

  Future<void> _set(BuildContext context, Offset at) async {
    final can = db.props.where((p) => p.type == PropType.select || p.type == PropType.check || p.type == PropType.date).toList();
    final r = await menuAt<(DbProp, Object?)>(context, at, [
      for (final p in can)
        MenuOpt((p, null), p.name, icon: propIcon(p.type), children: [
          if (p.type == PropType.select) for (final o in p.options) MenuOpt((p, o.id), o.name, icon: Ic.dot, color: Color(o.color)),
          if (p.type == PropType.check) MenuOpt((p, true), tr('Check', 'Marcar'), icon: Ic.squareCheckBig),
          if (p.type == PropType.date) ...[
            MenuOpt((p, dayKey(DateTime.now())), tr('Today', 'Hoy'), icon: Ic.sun),
            MenuOpt((p, dayKey(DateTime.now().add(const Duration(days: 1)))), tr('Tomorrow', 'Mañana'), icon: Ic.sunrise),
          ],
          MenuOpt((p, null), p.type == PropType.check ? tr('Uncheck', 'Desmarcar') : tr('Clear', 'Quitar'), icon: Ic.x, divider: true),
        ]),
    ]);
    if (r == null || !context.mounted) return;
    withUndo(context, db, tr('${rows.length} rows changed', '${rows.length} filas cambiadas'), () {
      for (final row in rows) {
        r.$2 == null ? row.cells.remove(r.$1.id) : row.cells[r.$1.id] = r.$2;
        row.updated = DateTime.now();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final n = rows.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(Sp.lg, 5, 5, 5),
      decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.pill), border: Border.all(color: C.line), boxShadow: Sh.float),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(phone ? '$n' : (n == 1 ? tr('1 selected', '1 elegida') : tr('$n selected', '$n elegidas')),
            style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
        const SizedBox(width: Sp.md),
        Builder(builder: (bc) => Btn(tr('Change', 'Cambiar'), icon: Ic.pencil, ghost: true, dense: true, onTap: () => _set(context, belowOf(bc)))),
        IconBtn(Ic.copy, size: 28, iconSize: 15, tip: tr('Duplicate', 'Duplicar'), onTap: () {
          withUndo(context, db, tr('Duplicated', 'Duplicadas'), () => rows.forEach(db.copyRow));
          onClose();
        }),
        IconBtn(Ic.trash2, size: 28, iconSize: 15, tip: tr('Delete (Del)', 'Borrar (Supr)'), onTap: onDelete),
        IconBtn(Ic.x, size: 28, iconSize: 15, tip: tr('Clear selection (Esc)', 'Quitar selección (Esc)'), onTap: onClose),
      ]),
    );
  }
}

class _TableRow extends StatefulWidget {
  const _TableRow({
    super.key,
    required this.db,
    required this.row,
    required this.props,
    required this.width,
    required this.height,
    required this.gutter,
    required this.slots,
    required this.sel,
    required this.picked,
    required this.picking,
    required this.onPick,
    required this.onOpen,
    required this.onMenu,
    required this.onSelect,
    required this.onMove,
    required this.phone,
  });
  final Database db;
  final DbRow row;
  final List<DbProp> props;
  final double Function(DbProp) width;
  final double height;
  final double gutter;
  final Map<String, DbCellState> slots;
  final String? sel;
  final bool picked;
  final bool picking;
  final VoidCallback onPick;
  final VoidCallback onOpen;
  final ValueChanged<Offset> onMenu;
  final ValueChanged<String> onSelect;
  final void Function(int, int)? onMove;
  final bool phone;

  @override
  State<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends State<_TableRow> {
  bool _hover = false;
  late final bool _focus = DbFocus.row == widget.row.id;

  @override
  void initState() {
    super.initState();
    if (_focus) DbFocus.row = null;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, db = w.db, r = w.row;
    final touch = touchUI(context);
    final title = db.titleProp;
    Widget cell(DbProp p) {
      final on = w.sel == p.id;
      final c = DbCell(
        db: db,
        prop: p,
        row: r,
        title: p == title,
        autofocus: _focus && p == title,
        slots: w.slots,
        onSelect: () => w.onSelect(p.id),
        onMove: w.onMove,
        padding: EdgeInsets.fromLTRB(10, 0, p == title && _hover && !touch ? 76 : 10, 0),
      );
      return SizedBox(
        width: w.width(p),
        child: Stack(fit: StackFit.expand, children: [
          if (on)
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: EdgeInsets.all(2),
                  child: DecoratedBox(decoration: BoxDecoration(color: C.hover, borderRadius: BorderRadius.all(Radius.circular(R.xs)), border: Border.fromBorderSide(BorderSide(color: C.muted, width: 1.5)))),
                ),
              ),
            ),
          if (p == title && touch) GestureDetector(behavior: HitTestBehavior.opaque, onTap: w.picking ? w.onPick : w.onOpen, child: AbsorbPointer(child: c)) else c,
          if (p == title && _hover && !touch)
            Positioned(
              right: 6,
              top: 0,
              bottom: 0,
              child: Center(
                child: Tooltip(
                  message: tr('Shift + Enter', 'Mayús + Intro'),
                  child: Hover(
                    r: R.pill,
                    color: C.s7,
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    onTap: w.onOpen,
                    builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Ic.maximize2, size: 11, color: h ? C.text : C.muted),
                      const SizedBox(width: 5),
                      Text(tr('Open', 'Abrir'), style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w600, color: h ? C.text : C.text2)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      );
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onSecondaryTapUp: (d) => w.onMenu(d.globalPosition),
        onLongPressStart: touch ? (d) => w.onMenu(d.globalPosition) : null,
        child: SizedBox(
          height: w.height,
          child: Stack(fit: StackFit.expand, children: [
            Padding(
              padding: EdgeInsets.only(left: w.gutter == 0 ? 0 : 2),
              child: AnimatedContainer(
                duration: Mo.fast,
                decoration: BoxDecoration(color: w.picked ? C.active : (_hover && !touch ? C.hover : C.hover.withValues(alpha: 0)), borderRadius: BorderRadius.circular(w.picked ? R.xs : R.sm)),
              ),
            ),
            Positioned(left: w.gutter + 10, right: 0, bottom: 0, height: 1, child: AnimatedOpacity(duration: Mo.fast, opacity: _hover || w.picked ? 0 : 1, child: ColoredBox(color: C.lineSoft))),
            Row(children: [
              if (w.gutter > 0) SizedBox(width: w.gutter, height: double.infinity, child: _RowTick(on: w.picked, show: _hover || w.picking, onTap: w.onPick)),
              if (w.gutter == 0 && w.picking) Padding(padding: const EdgeInsets.only(left: 6), child: SizedBox(width: 22, height: double.infinity, child: _RowTick(on: w.picked, show: true, onTap: w.onPick))),
              for (final (i, p) in w.props.indexed) i == 0 && w.gutter == 0 && w.picking ? SizedBox(width: max(60, w.width(p) - 28), child: ClipRect(child: OverflowBox(alignment: Alignment.centerLeft, minWidth: w.width(p), maxWidth: w.width(p), child: cell(p)))) : cell(p),
            ]),
          ]),
        ),
      ),
    );
  }
}
