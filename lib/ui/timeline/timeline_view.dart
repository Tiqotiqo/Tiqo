import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../kit.dart';
import '../tasks/task_detail.dart';

class TimelineView extends StatefulWidget {
  const TimelineView({super.key, required this.tasks, this.sections = const []});
  final List<Task> tasks;

  final List<Section> sections;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

const _rowH = 32.0;
const _headH = 52.0;
const _barH = 22.0;
const _labels = {'move': 'Mover en el cronograma', 'start': 'Cambiar inicio', 'end': 'Cambiar fin', 'link': 'Unir tareas'};

const _zooms = {'day': 40.0, 'week': 16.0, 'month': 5.0};

enum _Kind { group, task }

class _Row {
  _Row.group(this.key, this.label, this.color, this.count) : kind = _Kind.group, task = null;
  _Row.task(this.task, this.key, this.color) : kind = _Kind.task, label = '', count = 0;
  final _Kind kind;
  final Task? task;
  final String key;
  final String label;
  final Color color;
  final int count;
}

class _TimelineViewState extends State<TimelineView> with TickerProviderStateMixin {
  final _h = ScrollController();
  final _head = ScrollController();
  final _v = ScrollController();
  final _left = ScrollController();
  final Set<String> _collapsed = {};
  late final AnimationController _zoomAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 120));
  double _zoomFrom = _zooms['week']!;
  double _zoomTo = _zooms['week']!;
  DateTime? _anchor;
  double _anchorX = 0;
  bool _jumped = false;

  String? _dragId;
  String _dragMode = 'move';
  double _dragPx = 0;
  double _settleFrom = 0, _settleTo = 0;

  String? _linkFrom;
  Offset? _linkAt;

  int _hoverRow = -1;
  double? _hoverX;
  String? _hoverBar;
  String? _message;
  bool _messageBad = false;
  int _made = 0;

  @override
  void initState() {
    super.initState();
    final z = _zooms[AppState.instance.setting('timelineZoom', 'week')] ?? _zooms['week']!;
    _zoomFrom = _zoomTo = z;
    _h.addListener(() {
      if (_head.hasClients && _head.offset != _h.offset) _head.jumpTo(_h.offset);
    });
    _v.addListener(() {
      if (_left.hasClients && _left.offset != _v.offset) _left.jumpTo(_v.offset);
    });
    _left.addListener(() {
      if (_v.hasClients && _v.offset != _left.offset) _v.jumpTo(_left.offset);
    });
    _zoomAnim.addListener(_keepAnchor);
    _settle.addListener(() => setState(() => _dragPx = lerpDouble(_settleFrom, _settleTo, Curves.easeOut.transform(_settle.value))!));
  }

  @override
  void dispose() {
    _h.dispose();
    _head.dispose();
    _v.dispose();
    _left.dispose();
    _zoomAnim.dispose();
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final tq = Tq.of(context);
    final today = dateOnly(DateTime.now());
    final rows = [...widget.tasks.where((t) => !t.isNote)]
      ..sort((a, b) {
        final x = a.begin, y = b.begin;
        if (x == null && y == null) return a.order.compareTo(b.order);
        if (x == null) return 1;
        if (y == null) return -1;
        return x.compareTo(y);
      });
    var first = today.subtract(const Duration(days: 14));
    var last = today.add(const Duration(days: 60));
    for (final t in rows) {
      final b = t.begin, e = t.due;
      if (b != null && dateOnly(b).isBefore(first)) first = dateOnly(b).subtract(const Duration(days: 7));
      if (e != null && dateOnly(e).isAfter(last)) last = dateOnly(e).add(const Duration(days: 14));
    }
    final days = last.difference(first).inDays + 1;
    double xOf(DateTime d) => dateOnly(d).difference(first).inDays * _dw;
    if (!_jumped) {
      _jumped = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_h.hasClients) _h.jumpTo((xOf(today) - 3 * _dw).clamp(0, _h.position.maxScrollExtent));
      });
    }
    final index = {for (var i = 0; i < rows.length; i++) rows[i].id: i};

    final header = SizedBox(
      height: _headH,
      child: Row(children: [
        SizedBox(
          width: _leftW,
          child: Row(children: [
            const SizedBox(width: 12),
            Expanded(child: Text('${rows.length} tareas', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tq.muted, fontSize: 12))),
            IconButton(tooltip: 'Alejar', iconSize: 16, visualDensity: VisualDensity.compact, onPressed: _dw > 16 ? () => setState(() => _dw = (_dw * .75).clamp(16, 120)) : null, icon: const Icon(Ic.minus)),
            IconButton(tooltip: 'Acercar', iconSize: 16, visualDensity: VisualDensity.compact, onPressed: _dw < 120 ? () => setState(() => _dw = (_dw / .75).clamp(16, 120)) : null, icon: const Icon(Ic.plus)),
            IconButton(
              tooltip: 'Hoy',
              iconSize: 16,
              visualDensity: VisualDensity.compact,
              onPressed: () => _h.animateTo((xOf(today) - 3 * _dw).clamp(0, _h.position.maxScrollExtent), duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic),
              icon: const Icon(Ic.calendar),
            ),
          ]),
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _head,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: SizedBox(
              width: days * _dw,
              child: CustomPaint(painter: _HeadPainter(first, days, _dw, today, tq.muted, tq.text, C.amber)),
            ),
          ),
        ),
      ]),
    );

    if (rows.isEmpty) {
      return Column(children: [header, const Expanded(child: EmptyState(icon: Ic.timeline, title: 'Sin tareas', subtitle: 'Añade tareas con fecha para verlas aquí'))]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      header,
      Divider(height: 1, color: tq.line),
      Expanded(
        child: SingleChildScrollView(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: _leftW,
              child: Column(children: [
                for (final t in rows)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => openTask(context, t),
                    child: SizedBox(
                      height: _rowH,
                      child: Row(children: [
                        const SizedBox(width: 12),
                        Icon(t.isOpen ? Ic.circleDashed : Ic.circleCheck, size: 13, color: t.priority == Priority.none ? tq.muted : priorityColor(t.priority, tq.muted)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: Fs.sm, color: t.isOpen ? tq.text : tq.muted, decoration: t.isOpen ? null : TextDecoration.lineThrough)),
                        ),
                        const SizedBox(width: 8),
                      ]),
                    ),
                  ),
                  ),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _h,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: days * _dw,
                  height: rows.length * _rowH,
                  child: Stack(children: [
                    Positioned.fill(child: CustomPaint(painter: _GridPainter(first, days, _dw, today, rows.length, tq.line, C.amber))),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _DepPainter([
                          for (final t in rows)
                            for (final d in t.dependsOn)
                              if (index[d] != null && rows[index[d]!].due != null && t.begin != null)
                                (
                                  Offset(xOf(rows[index[d]!].due!) + _dw, index[d]! * _rowH + _rowH / 2),
                                  Offset(xOf(t.begin!), index[t.id]! * _rowH + _rowH / 2),
                                ),
                        ], tq.muted),
                      ),
                    ),
                    for (var i = 0; i < rows.length; i++)
                      if (rows[i].begin == null)
                        Positioned(
                          left: 0,
                          top: i * _rowH,
                          width: days * _dw,
                          height: _rowH,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) {
                              final day = first.add(Duration(days: (d.localPosition.dx / _dw).floor()));
                              AppState.instance.update(rows[i], (t) => t.due = day, label: 'Programar');
                            },
                            child: Center(child: Text('Toca un día para programarla', style: const TextStyle(color: C.faint, fontSize: Fs.xs))),
                          ),
                        )
                      else
                        _Bar(
                          key: ValueKey(rows[i].id),
                          task: rows[i],
                          top: i * _rowH,
                          left: xOf(rows[i].begin!),
                          width: ((rows[i].due ?? rows[i].begin!).difference(dateOnly(rows[i].begin!)).inDays + 1).clamp(1, 3650) * _dw,
                          dw: _dw,
                          color: AppState.instance.colorOf(rows[i]),
                        ),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _Bar extends StatefulWidget {
  const _Bar({super.key, required this.task, required this.top, required this.left, required this.width, required this.dw, required this.color});
  final Task task;
  final double top, left, width, dw;
  final Color color;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  double _dx = 0;
  double _dl = 0;
  double _dr = 0;

  void _commit({int move = 0, int startShift = 0, int endShift = 0}) {
    final s = AppState.instance;
    final t = widget.task;
    if (move == 0 && startShift == 0 && endShift == 0) return;
    s.update(t, (t) {
      final b = t.begin!;
      var start = DateTime(b.year, b.month, b.day + move + startShift, b.hour, b.minute);
      final e = t.due ?? b;
      var end = DateTime(e.year, e.month, e.day + move + endShift, e.hour, e.minute);
      if (dateOnly(end).isBefore(dateOnly(start))) end = DateTime(start.year, start.month, start.day, e.hour, e.minute);
      if (startShift != 0 && dateOnly(start).isAfter(dateOnly(end))) start = end;
      t.due = end;
      t.start = dateOnly(start) == dateOnly(end) ? null : dateOnly(start);
    }, label: 'Mover en la línea de tiempo');
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final left = widget.left + _dx + _dl;
    final width = (widget.width - _dl + _dr).clamp(widget.dw * .6, 1e6);
    const handle = 8.0;
    return Positioned(
      top: widget.top + 6,
      left: left,
      width: width,
      height: _rowH - 12,
      child: GestureDetector(
        onTap: () => openTask(context, t),
        onHorizontalDragUpdate: (d) => setState(() => _dx += d.delta.dx),
        onHorizontalDragEnd: (_) {
          final n = (_dx / widget.dw).round();
          setState(() => _dx = 0);
          _commit(move: n);
        },
        child: Tooltip(
          message: '${t.title}\n${t.begin == null ? '' : DateFormat('d MMM', 'es').format(t.begin!)} - ${t.due == null ? '' : DateFormat('d MMM', 'es').format(t.due!)}',
          waitDuration: const Duration(milliseconds: 600),
          child: Container(
            decoration: BoxDecoration(
              color: t.isOpen ? C.s4 : C.s2,
              borderRadius: BorderRadius.circular(R.xs),
              border: Border.all(color: C.line),
            ),
            child: Stack(children: [
              Positioned.fill(
                left: handle,
                right: handle,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Row(children: [
                    Container(width: 6, height: 6, decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: t.isOpen ? C.text : C.faint, decoration: t.isOpen ? null : TextDecoration.lineThrough, decorationColor: C.faint)),
                    ),
                  ]),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: handle,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => setState(() => _dl += d.delta.dx),
                    onHorizontalDragEnd: (_) {
                      final n = (_dl / widget.dw).round();
                      setState(() => _dl = 0);
                      _commit(startShift: n);
                    },
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: handle,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => setState(() => _dr += d.delta.dx),
                    onHorizontalDragEnd: (_) {
                      final n = (_dr / widget.dw).round();
                      setState(() => _dr = 0);
                      _commit(endShift: n);
                    },
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _HeadPainter extends CustomPainter {
  _HeadPainter(this.first, this.days, this.dw, this.today, this.muted, this.text, this.accent);
  final DateTime first;
  final int days;
  final double dw;
  final DateTime today;
  final Color muted, text, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final month = DateFormat('MMM y', 'es');
    final step = dw < 24 ? 7 : 1;
    for (var i = 0; i < days; i++) {
      final d = first.add(Duration(days: i));
      final x = i * dw;
      if (d.day == 1 || i == 0) {
        final tp = TextPainter(text: TextSpan(text: month.format(d), style: TextStyle(color: text, fontSize: Fs.xs, fontWeight: FontWeight.w500)), textDirection: TextDirection.ltr)
          ..layout();
        tp.paint(canvas, Offset(x + 4, 4));
      }
      if (i % step != 0 && d != today) continue;
      final isToday = d == today;
      final tp = TextPainter(
        text: TextSpan(
          text: '${d.day}',
          style: TextStyle(color: isToday ? accent : (d.weekday > 5 ? muted.withValues(alpha: .75) : muted), fontSize: Fs.xs, fontWeight: isToday ? FontWeight.w600 : FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + (dw - tp.width) / 2, 24));
    }
  }

  @override
  bool shouldRepaint(_HeadPainter o) => o.first != first || o.dw != dw || o.days != days;
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.first, this.days, this.dw, this.today, this.rows, this.line, this.accent);
  final DateTime first;
  final int days;
  final double dw;
  final DateTime today;
  final int rows;
  final Color line, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = line;
    final weekend = Paint()..color = line.withValues(alpha: line.a * .5);
    for (var i = 0; i < days; i++) {
      final d = first.add(Duration(days: i));
      if (d.weekday > 5) canvas.drawRect(Rect.fromLTWH(i * dw, 0, dw, size.height), weekend);
      if (d.weekday == 1 || dw >= 30) canvas.drawLine(Offset(i * dw, 0), Offset(i * dw, size.height), p);
    }
    for (var r = 1; r <= rows; r++) {
      canvas.drawLine(Offset(0, r * _rowH), Offset(size.width, r * _rowH), p);
    }
    final tx = today.difference(first).inDays * dw + dw / 2;
    canvas.drawLine(Offset(tx, 0), Offset(tx, size.height), Paint()
      ..color = accent
      ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_GridPainter o) => o.first != first || o.dw != dw || o.rows != rows || o.days != days;
}

class _DepPainter extends CustomPainter {
  _DepPainter(this.links, this.color);
  final List<(Offset, Offset)> links;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;
    for (final (a, b) in links) {
      final midX = a.dx + 10;
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(midX, a.dy)
        ..lineTo(midX, b.dy)
        ..lineTo(b.dx - 2, b.dy);
      canvas.drawPath(path, p);
      canvas.drawPath(
        Path()
          ..moveTo(b.dx - 2, b.dy)
          ..lineTo(b.dx - 8, b.dy - 4)
          ..lineTo(b.dx - 8, b.dy + 4)
          ..close(),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_DepPainter o) => true;
}
