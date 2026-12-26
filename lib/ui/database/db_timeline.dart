import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/models.dart' show dateOnly;
import '../../data/vault.dart';
import '../calendar/blocks.dart' show Paint2;
import '../common.dart';
import '../kit.dart';
import '../today/day_strip.dart' show nowColor;
import 'db_actions.dart';
import 'db_cells.dart';

const _zooms = {'weeks': 40.0, 'months': 14.0, 'year': 4.0};
const _headH = 44.0, _edge = 9.0;

String _zoomLabel(String z) => switch (z) {
      'weeks' => tr('Weeks', 'Semanas'),
      'months' => tr('Months', 'Meses'),
      _ => tr('Year', 'Año'),
    };

DbProp? guessEnd(Database db, String? start) {
  final re = RegExp(r'\b(end|ends|finish|until|fin|final|hasta|termina)\b', caseSensitive: false);
  return db.props.where((p) => p.type == PropType.date && p.id != start && re.hasMatch(p.name)).firstOrNull;
}

DateTime _plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

enum _Grab { move, start, end }

class DbTimeline extends StatefulWidget {
  const DbTimeline({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  State<DbTimeline> createState() => DbTimelineState();
}

class DbTimelineState extends State<DbTimeline> {
  final _h = ScrollController(keepScrollOffset: false);
  final _area = GlobalKey();
  late DateTime _from, _to;
  bool _ready = false;

  Database get db => widget.db;
  DbView get view => widget.view;
  String get _zoom => _zooms.containsKey(view.zoom) ? view.zoom! : 'weeks';
  double get _day => _zooms[_zoom]!;

  @override
  void dispose() {
    _h.dispose();
    super.dispose();
  }

  double _x(DateTime d) => daysFrom(_from, d) * _day;

  void _range(Iterable<(DateTime, DateTime)> spans) {
    final today = dateOnly(DateTime.now());
    var a = _plus(today, -120), b = _plus(today, 240);
    for (final (s, e) in spans) {
      if (_plus(s, -60).isBefore(a)) a = _plus(s, -60);
      if (_plus(e, 60).isAfter(b)) b = _plus(e, 60);
    }
    if (!_ready) {
      _ready = true;
      _from = a;
      _to = b;
      WidgetsBinding.instance.addPostFrameCallback((_) => _show(today, jump: true));
      return;
    }
    if (a.isBefore(_from)) {
      final more = daysFrom(a, _from) * _day;
      _from = a;
      if (_h.hasClients) _h.position.correctBy(more);
    }
    if (b.isAfter(_to)) _to = b;
  }

  void _show(DateTime d, {bool jump = false}) {
    if (!mounted || !_h.hasClients) return;
    final p = _h.position;
    final to = (_x(d) - p.viewportDimension * .22).clamp(0.0, p.maxScrollExtent);
    jump || reduceMotion ? _h.jumpTo(to) : _h.animateTo(to, duration: Mo.slow, curve: Mo.settle);
  }

  void _setZoom(String z) {
    final mid = _h.hasClients ? (_h.offset + _h.position.viewportDimension / 2) / _day : 0.0;
    view.zoom = z;
    saveDb(db);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _h.hasClients) _h.jumpTo((mid * _day - _h.position.viewportDimension / 2).clamp(0.0, _h.position.maxScrollExtent));
    });
  }

  void _commit(DbRow r, DbProp start, DbProp? end, (DateTime, DateTime) was, _Grab g, int by) {
    if (by == 0) return;
    void put() {
      if (g != _Grab.end) putDay(r, start, _plus(was.$1, by));
      if (g != _Grab.start && (g == _Grab.end || (end != null && r.cells[end.id] != null))) {
        final p = end ?? db.addProp(PropType.date, name: tr('End', 'Fin'));
        view.endProp = p.id;
        putDay(r, p, _plus(was.$2, by));
      } else if (g == _Grab.start && end == null) {
        final p = db.addProp(PropType.date, name: tr('End', 'Fin'));
        view.endProp = p.id;
        putDay(r, p, was.$2);
      } else if (g == _Grab.start && r.cells[end!.id] == null) {
        putDay(r, end, was.$2);
      }
      r.updated = DateTime.now();
    }

    haptic(true);
    if (end == null && g != _Grab.move) {
      withUndo(context, db, tr('Added an End date', 'Añadida una fecha de fin'), put);
    } else {
      put();
      saveDb(db, r);
    }
  }

  void _drop(DbRow r, DbProp start, Offset global) {
    final b = _area.currentContext!.findRenderObject() as RenderBox;
    putDay(r, start, _plus(_from, ((b.globalToLocal(global).dx + _h.offset) / _day).floor()));
    haptic(true);
    saveDb(db, r);
  }

  @override
  Widget build(BuildContext context) {
    final start = db.prop(view.dateProp) ?? db.props.where((p) => p.type == PropType.date).firstOrNull;
    if (start == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('A timeline needs a Date property to know when each row starts.', 'Un cronograma necesita una propiedad de fecha para saber cuándo empieza cada fila.'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
            const SizedBox(height: Sp.md),
            Btn(tr('Add Date', 'Añadir Fecha'), icon: Ic.plus, onTap: () {
              view.dateProp = db.addProp(PropType.date, name: tr('Date', 'Fecha')).id;
              saveDb(db);
            }),
          ]),
        ),
      );
    }
    final end = db.prop(view.endProp);
    final spans = <(DbRow, (DateTime, DateTime))>[], loose = <DbRow>[];
    for (final r in widget.rows) {
      final s = rowSpan(r, start, end);
      s == null ? loose.add(r) : spans.add((r, s));
    }
    _range(spans.map((s) => s.$2));
    final touch = touchUI(context);
    final side = widget.embedded ? 0.0 : pageSide(context);
    final rowH = touch ? 48.0 : 38.0;
    final wide = (daysFrom(_from, _to) + 1) * _day;
    final lines = widget.embedded ? min(spans.length, 12) : spans.length;

    final body = LayoutBuilder(builder: (context, c) {
      void add(double dx) {
        view.dateProp ??= start.id;
        addRow(context, db, view, day: _plus(_from, (dx / _day).floor()), open: true);
      }

      final list = CustomScrollView(
        physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 6)),
          SliverFixedExtentList.builder(
            itemExtent: rowH,
            itemCount: lines,
            itemBuilder: (_, i) {
              final (r, s) = spans[i];
              return Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
                _Blank(onAdd: add),
                _BarLine(
                  key: ValueKey(r.id),
                  db: db,
                  row: r,
                  span: s,
                  from: _from,
                  day: _day,
                  scroll: _h,
                  view: c.maxWidth,
                  touch: touch,
                  onOpen: () => openRow(context, db, r, among: widget.rows),
                  onMenu: (at) => rowMenu(context, db, r, at, among: widget.rows),
                  onDone: (g, by) => _commit(r, start, end, s, g, by),
                  onShow: () => _show(s.$1),
                ),
              ]);
            },
          ),
          SliverFillRemaining(hasScrollBody: false, child: ConstrainedBox(constraints: BoxConstraints(minHeight: widget.embedded ? 0 : (touch ? 120 : 72)), child: _Blank(onAdd: add))),
        ],
      );
      return Stack(key: _area, children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Days(scroll: _h, from: _from, day: _day, light: C.light, lang: Lang.code)))),
        Positioned.fill(
          child: SingleChildScrollView(
            controller: _h,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: max(wide, c.maxWidth),
              child: Column(children: [
                const SizedBox(height: _headH),
                Expanded(
                  child: list,
                ),
              ]),
            ),
          ),
        ),
      ]);
    });

    final board = DragTarget<DbRow>(
      onWillAcceptWithDetails: (d) => db.rows.contains(d.data),
      onAcceptWithDetails: (d) => _drop(d.data, start, d.offset),
      builder: (_, cand, _) => AnimatedContainer(
        duration: Mo.fast,
        clipBehavior: Clip.antiAlias,
        decoration: sqBox(color: cand.isEmpty ? (C.light ? C.s2 : C.s3) : Color.alphaBlend(C.lineSoft, C.light ? C.s2 : C.s3), r: R.lg),
        foregroundDecoration: C.light ? BoxDecoration(borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line)) : null,
        child: spans.isEmpty
            ? Stack(children: [
                body,
                Center(
                  child: IgnorePointer(
                    child: Text(tr('Nothing with a date yet. Double click a day to start.', 'Aún no hay nada con fecha. Haz doble clic en un día para empezar.'),
                        textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
                  ),
                ),
              ])
            : body,
      ),
    );

    final head = Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm),
      child: Row(children: [
        Expanded(
          child: ListenableBuilder(
            listenable: _h,
            builder: (_, _) {
              final at = _h.hasClients && _h.position.hasContentDimensions ? _plus(_from, ((_h.offset + 60) / _day).floor()) : DateTime.now();
              return Text(toBeginningOfSentenceCase(DateFormat('MMMM y', Lang.code).format(at)),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2));
            },
          ),
        ),
        Btn(tr('Today', 'Hoy'), ghost: true, dense: true, onTap: () => _show(dateOnly(DateTime.now()))),
        const SizedBox(width: Sp.xs),
        Builder(
          builder: (bc) => Btn(_zoomLabel(_zoom), icon: Ic.chevronDown, ghost: true, dense: true, onTap: () async {
            final z = await menuAt<String>(context, belowOf(bc), [for (final z in _zooms.keys) MenuOpt(z, _zoomLabel(z), selected: z == _zoom)], title: tr('Scale', 'Escala'));
            if (z != null && mounted) _setZoom(z);
          }),
        ),
      ]),
    );
    final tray = loose.isEmpty ? null : _tray(start, loose);
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 0, side, widget.embedded ? Sp.xs : (touch ? 0 : Sp.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max, children: [
        head,
        if (tray != null) ...[tray, const SizedBox(height: Sp.sm)],
        widget.embedded ? SizedBox(height: _headH + 12 + max(3, lines) * rowH, child: board) : Expanded(child: board),
      ]),
    );
  }

  Widget _tray(DbProp start, List<DbRow> loose) {
    Widget chip(DbRow r) {
      final tone = Paint2.of(rowColor(db, r));
      final face = Container(
        height: 24,
        constraints: const BoxConstraints(maxWidth: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: tone.fill, borderRadius: BorderRadius.circular(R.xs)),
        child: Center(widthFactor: 1, child: Text(rowName(db, r), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, height: 1.1, color: tone.ink))),
      );
      final lifted = Material(type: MaterialType.transparency, child: Transform.rotate(angle: .02, child: face));
      final child = Pressable(onTap: () => openRow(context, db, r, among: loose), child: face);
      final ghost = Opacity(opacity: .3, child: face);
      return touchUI(context) ? LongPressDraggable<DbRow>(data: r, feedback: lifted, childWhenDragging: ghost, child: child) : Draggable<DbRow>(data: r, feedback: lifted, childWhenDragging: ghost, child: child);
    }

    return SizedBox(
      height: 36,
      child: Row(children: [
        Text(tr('No date', 'Sin fecha'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
        const SizedBox(width: Sp.md),
        Expanded(
          child: EdgeFade(
            horizontal: true,
            top: 16,
            bottom: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: loose.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) => Center(child: chip(loose[i])),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Blank extends StatelessWidget {
  const _Blank({required this.onAdd});
  final ValueChanged<double> onAdd;

  @override
  Widget build(BuildContext context) {
    var x = 0.0;
    return GestureDetector(behavior: HitTestBehavior.opaque, onDoubleTapDown: (d) => x = d.localPosition.dx, onDoubleTap: () => onAdd(x));
  }
}

class _Days extends CustomPainter {
  _Days({required this.scroll, required this.from, required this.day, required this.light, required this.lang}) : super(repaint: scroll);
  final ScrollController scroll;
  final DateTime from;
  final double day;
  final bool light;
  final String lang;

  static final _text = <(String, int, bool, double), TextPainter>{};

  TextPainter _write(String s, Color c, {bool bold = false, double size = Fs.xs}) {
    if (_text.length > 400) _text.clear();
    return _text.putIfAbsent(
        (s, c.toARGB32(), bold, size),
        () => TextPainter(
              text: TextSpan(text: s, style: TextStyle(fontFamily: 'Inter', fontSize: size, height: 1.2, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: c, fontFeatures: const [ui.FontFeature.tabularFigures()])),
              textDirection: ui.TextDirection.ltr,
            )..layout());
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!scroll.hasClients || !scroll.position.hasPixels) return;
    final off = scroll.offset;
    final first = (off / day).floor() - 1, last = ((off + size.width) / day).ceil();
    final today = daysFrom(from, dateOnly(DateTime.now()));
    final soft = Paint()..color = C.veil(light ? .025 : .022), line = Paint()..color = C.lineSoft;
    var pinned = false;
    for (var i = first; i <= last; i++) {
      final d = _plus(from, i), x = i * day - off;
      if (day >= 10 && d.weekday > 5) canvas.drawRect(Rect.fromLTWH(x, _headH, day, size.height - _headH), soft);
      if (d.day == 1) {
        canvas.drawRect(Rect.fromLTWH(x, _headH, 1, size.height - _headH), line);
        if (x > 0) {
          if (!pinned) _pin(canvas, _plus(d, -1), x);
          pinned = true;
          _write(_month(d), C.faint, bold: true).paint(canvas, Offset(x + 6, 6));
        }
      } else if (day < 40 && day >= 10 && d.weekday == 1) {
        canvas.drawRect(Rect.fromLTWH(x, _headH, 1, size.height - _headH), line);
      }
      if (day >= 30 || (day >= 10 && d.weekday == 1)) {
        final t = _write('${d.day}', i == today ? C.text : (d.weekday > 5 ? C.dim : C.muted), bold: i == today, size: Fs.sm);
        t.paint(canvas, Offset(day >= 30 ? x + (day - t.width) / 2 : x + 4, 23));
      }
    }
    if (!pinned) _pin(canvas, _plus(from, (off / day).floor()), size.width);
    final tx = (today + .5) * day - off;
    if (tx > -4 && tx < size.width + 4) {
      final red = Paint()..color = nowColor;
      canvas.drawRect(Rect.fromLTWH(tx - .75, _headH, 1.5, size.height - _headH), red);
      canvas.drawCircle(Offset(tx, _headH), 3, red);
    }
    canvas.drawRect(Rect.fromLTWH(0, _headH - .5, size.width, 1), line);
  }

  String _month(DateTime d) => toBeginningOfSentenceCase(DateFormat(d.month == 1 ? 'MMM y' : 'MMM', lang).format(d).replaceAll('.', ''));

  void _pin(Canvas canvas, DateTime d, double room) {
    final t = _write(_month(d), C.faint, bold: true);
    t.paint(canvas, Offset(min(10, room - t.width - 8), 6));
  }

  @override
  bool shouldRepaint(_Days o) => o.from != from || o.day != day || o.light != light || o.lang != lang || o.scroll != scroll;
}

class _BarLine extends StatefulWidget {
  const _BarLine({super.key, required this.db, required this.row, required this.span, required this.from, required this.day, required this.scroll, required this.view, required this.touch, required this.onOpen, required this.onMenu, required this.onDone, required this.onShow});
  final Database db;
  final DbRow row;
  final (DateTime, DateTime) span;
  final DateTime from;
  final double day, view;
  final ScrollController scroll;
  final bool touch;
  final VoidCallback onOpen, onShow;
  final ValueChanged<Offset> onMenu;
  final void Function(_Grab, int) onDone;

  @override
  State<_BarLine> createState() => _BarLineState();
}

class _BarLineState extends State<_BarLine> {
  bool _hot = false;
  _Grab? _grab;
  double _dx = 0;
  int _last = 0;

  int get _len => daysFrom(widget.span.$1, widget.span.$2) + 1;

  int _by(double dx) {
    final n = (dx / widget.day).round();
    return switch (_grab) {
      _Grab.start => min(n, _len - 1),
      _Grab.end => max(n, 1 - _len),
      _ => n,
    };
  }

  void _begin(double x, double width) {
    final edge = min(widget.touch ? 22.0 : _edge, width / 3);
    haptic();
    setState(() {
      _grab = x < edge ? _Grab.start : (x > width - edge ? _Grab.end : _Grab.move);
      _dx = 0;
      _last = 0;
    });
  }

  void _drag(double dx) {
    final n = _by(dx);
    if (n != _last) haptic();
    setState(() {
      _dx = dx;
      _last = n;
    });
  }

  void _drop() {
    final g = _grab, n = _by(_dx);
    setState(() {
      _grab = null;
      _dx = 0;
    });
    if (g != null) widget.onDone(g, n);
  }

  String _dates(int a, int b) {
    final s = _plus(widget.span.$1, a), e = _plus(widget.span.$2, b);
    return s == e ? dateLabel(dayKey(s)) : '${dateLabel(dayKey(s))} – ${dateLabel(dayKey(e))}';
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final n = _grab == null ? 0 : _by(_dx);
    final a = _grab == _Grab.end ? 0 : n, b = _grab == _Grab.start ? 0 : n;
    final left = (daysFrom(w.from, w.span.$1) + a) * w.day + 1, width = max((_len - a + b) * w.day - 2, 6.0);
    final tone = Paint2.of(rowColor(w.db, w.row), hot: _hot || _grab != null);
    final name = rowName(w.db, w.row);
    final style = TextStyle(fontSize: Fs.sm, height: 1.15, fontWeight: FontWeight.w600, letterSpacing: -.1);
    final tp = TextPainter(text: TextSpan(text: name, style: DefaultTextStyle.of(context).style.merge(style)), textDirection: ui.TextDirection.ltr, maxLines: 1, textScaler: MediaQuery.textScalerOf(context))..layout();
    final text = min(tp.width, 260.0) + 1;
    tp.dispose();
    final inside = width >= text + 22;

    final bar = Tooltip(
      message: '$name\n${_dates(0, 0)}',
      waitDuration: const Duration(milliseconds: 700),
      child: MouseRegion(
        cursor: _grab == null || _grab == _Grab.move ? SystemMouseCursors.click : SystemMouseCursors.resizeLeftRight,
        onEnter: (_) => setState(() => _hot = true),
        onExit: (_) => setState(() => _hot = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTap: w.onOpen,
          onSecondaryTapUp: (d) => w.onMenu(d.globalPosition),
          onHorizontalDragStart: w.touch ? null : (d) => _begin(d.localPosition.dx, width),
          onHorizontalDragUpdate: w.touch ? null : (d) => _drag(_dx + d.delta.dx),
          onHorizontalDragEnd: w.touch ? null : (_) => _drop(),
          onHorizontalDragCancel: w.touch ? null : () => setState(() => _grab = null),
          onLongPressStart: w.touch ? (d) => _begin(d.localPosition.dx, width) : null,
          onLongPressMoveUpdate: w.touch ? (d) => _drag(d.offsetFromOrigin.dx) : null,
          onLongPressEnd: w.touch ? (_) => _drop() : null,
          child: AnimatedContainer(
            duration: Mo.fast,
            decoration: BoxDecoration(color: tone.fill, borderRadius: BorderRadius.circular(R.xs), boxShadow: _grab == null ? null : Sh.lifted),
            child: Stack(fit: StackFit.expand, children: [
              if (!w.touch && width > 24)
                for (final l in const [true, false])
                  Positioned(
                    left: l ? 0 : null,
                    right: l ? null : 0,
                    top: 0,
                    bottom: 0,
                    width: _edge,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeLeftRight,
                      child: Center(child: AnimatedOpacity(duration: Mo.fast, opacity: _hot ? .5 : 0, child: Container(width: 2, height: 12, decoration: BoxDecoration(color: tone.ink, borderRadius: BorderRadius.circular(1))))),
                    ),
                  ),
            ]),
          ),
        ),
      ),
    );

    final label = IgnorePointer(
      child: AnimatedBuilder(
        animation: w.scroll,
        builder: (_, child) {
          final off = w.scroll.hasClients && w.scroll.position.hasPixels ? w.scroll.offset : 0.0;
          return Transform.translate(offset: Offset(inside ? (off - left).clamp(0.0, max(0.0, width - text - 22)) : 0, 0), child: child);
        },
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(_grab == null ? name : (inside && width > 150 ? _dates(a, b) : name), maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(color: inside ? tone.ink : C.text2)),
        ),
      ),
    );

    return Stack(clipBehavior: Clip.none, children: [
      Positioned(left: left, width: width, top: 4, bottom: 4, child: AnimatedSlide(duration: Mo.fast, offset: Offset(0, _grab == null || reduceMotion ? 0 : -.06), child: bar)),
      Positioned(left: inside ? left + 11 : left + width + 7, width: text, top: 4, bottom: 4, child: label),
      if (_grab != null && !(inside && width > 150))
        Positioned(
          left: left + width + (inside ? 7 : text + 16),
          top: 4,
          bottom: 4,
          child: Center(child: Text(_dates(a, b), maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()]))),
        ),
      if (_grab == null)
        AnimatedBuilder(
          animation: w.scroll,
          builder: (_, _) {
            if (!w.scroll.hasClients || !w.scroll.position.hasPixels) return const SizedBox.shrink();
            final off = w.scroll.offset;
            final before = left + width + (inside ? 0 : text) < off, after = left > off + w.view;
            if (!before && !after) return const SizedBox.shrink();
            final arrow = Icon(before ? Ic.chevronLeft : Ic.chevronRight, size: 13, color: C.dim);
            return Positioned(
              left: before ? off + 6 : off + w.view - 206,
              width: 200,
              top: 4,
              bottom: 4,
              child: Align(
                alignment: before ? Alignment.centerLeft : Alignment.centerRight,
                child: Hover(
                  r: R.xs,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  onTap: w.onShow,
                  builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
                    if (before) ...[arrow, const SizedBox(width: 4)],
                    Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text2 : C.faint))),
                    if (after) ...[const SizedBox(width: 4), arrow],
                  ]),
                ),
              ),
            );
          },
        ),
    ]);
  }
}
