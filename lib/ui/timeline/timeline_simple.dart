import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../kit.dart' show kSide, Btn, IconBtn;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../tasks/priority_mark.dart';
import '../tasks/task_detail.dart';
import '../tasks/task_fx.dart' show TaskSpot;
import '../../app/lang.dart';
import '../calendar/blocks.dart' show Paint2;
import '../motion/motion.dart' show StrikeText;
import '../../app/nav.dart';
import '../tasks/quick_add.dart';

List<Task> timelineOrder(List<Task> tasks) => tasks.where((t) => t.shownOpen && t.due != null).toList()..sort((a, b) => (a.start ?? a.due!).compareTo(b.start ?? b.due!));

class TimelineSimple extends StatefulWidget {
  const TimelineSimple({super.key, required this.tasks});
  final List<Task> tasks;

  @override
  State<TimelineSimple> createState() => _TimelineSimpleState();
}

const _rowH = 38.0;
const _headH = 46.0;
const _leftW = 244.0;

class _TimelineSimpleState extends State<TimelineSimple> {
  final _h = ScrollController();
  final _head = ScrollController();
  final _v = ScrollController();
  double _dw = 40;
  bool _jumped = false;

  @override
  void initState() {
    super.initState();
    _h.addListener(() {
      if (_head.hasClients && _head.offset != _h.offset) _head.jumpTo(_h.offset);
    });
  }

  @override
  void dispose() {
    _h.dispose();
    _head.dispose();
    _v.dispose();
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
    var first = _plus(today, -14);
    var last = _plus(today, 60);
    for (final t in rows) {
      final b = t.begin, e = t.due;
      if (b != null && dateOnly(b).isBefore(first)) first = _plus(dateOnly(b), -7);
      if (e != null && dateOnly(e).isAfter(last)) last = _plus(dateOnly(e), 14);
    }
    final days = _days(first, last) + 1;
    double xOf(DateTime d) => _days(first, dateOnly(d)) * _dw;
    if (!_jumped) {
      _jumped = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_h.hasClients) _h.jumpTo((xOf(today) - 3 * _dw).clamp(0, _h.position.maxScrollExtent));
        final i = rows.indexWhere((t) => t.isOpen);
        if (i > 2 && _v.hasClients) _v.jumpTo(((i - 1) * _rowH).clamp(0, _v.position.maxScrollExtent));
      });
    }
    final index = {for (var i = 0; i < rows.length; i++) rows[i].id: i};

    final header = SizedBox(
      height: _headH,
      child: Row(children: [
        SizedBox(
          width: _leftW,
          child: Row(children: [
            const SizedBox(width: kSide),
            Expanded(child: Text(tr('${rows.length} tasks', '${rows.length} tareas'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tq.muted, fontSize: Fs.xs))),
            IconBtn(Ic.minus, tip: tr('Zoom out', 'Alejar'), size: 30, iconSize: 15, onTap: _dw > 16 ? () => setState(() => _dw = (_dw * .75).clamp(16, 120)) : null),
            IconBtn(Ic.plus, tip: tr('Zoom in', 'Acercar'), size: 30, iconSize: 15, onTap: _dw < 120 ? () => setState(() => _dw = (_dw / .75).clamp(16, 120)) : null),
            IconBtn(Ic.layers, tip: tr('Detailed view (phases, dependencies, conflicts)', 'Vista detallada (fases, dependencias, conflictos)'), size: 30, iconSize: 15, onTap: () => AppState.instance.setSetting('timelineStyle', 'full')),
            IconBtn(Ic.calendar, tip: tr('Today', 'Hoy'), size: 30, iconSize: 15, onTap: () {
              if (_h.hasClients) _h.animateTo((xOf(today) - 3 * _dw).clamp(0, _h.position.maxScrollExtent), duration: const Duration(milliseconds: 320), curve: Mo.enter);
            }),
          ]),
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _head,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: SizedBox(
              width: days * _dw,
              height: _headH,
              child: CustomPaint(painter: _HeadPainter(first, days, _dw, today, tq.muted, tq.text, C.text)),
            ),
          ),
        ),
      ]),
    );

    if (rows.isEmpty) {
      return Column(children: [header, Expanded(child: EmptyState(icon: Ic.timeline, title: tr('Your tasks along time', 'Tus tareas, a lo largo del tiempo'), subtitle: tr('Each task with a date shows up here on its day.', 'Cada tarea con fecha aparece aquí en su día.'), action: Btn(tr('Add a task for today', 'Añadir una tarea para hoy'), icon: Ic.plus, onTap: () => showQuickAddSheet(context, Nav.instance.sel, day: dateOnly(DateTime.now())))))]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      header,
      Divider(height: 1, color: tq.line),
      Expanded(
        child: SingleChildScrollView(
          controller: _v,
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
                        const SizedBox(width: kSide),
                        Icon(t.isOpen ? Ic.circleDashed : Ic.circleCheck, size: 13, color: t.priority == Priority.none ? tq.muted : priorityColor(t.priority, tq.muted)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DefaultTextStyle.merge(style: TextStyle(fontSize: Fs.sm, color: t.isOpen ? tq.text : tq.muted), child: StrikeText(t.title, struck: !(t.isOpen), maxLines: 1, color: C.faint)),
                        ),
                        if (t.priority != Priority.none) ...[const SizedBox(width: 6), PriorityMark(t.priority, size: 12, off: !t.isOpen)],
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
                    Positioned.fill(child: CustomPaint(painter: _GridPainter(first, days, _dw, today, rows.length, tq.line, C.text))),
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
                              final day = _plus(first, (d.localPosition.dx / _dw).floor());
                              AppState.instance.update(rows[i], (t) => t.due = day, label: tr('Schedule', 'Programar'));
                            },
                            child: AnimatedBuilder(
                              animation: _h,
                              builder: (_, child) => Padding(padding: EdgeInsets.only(left: (_h.hasClients ? _h.offset : 0.0).clamp(0.0, days * _dw) + Sp.md), child: child),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(tr('Tap a day to schedule it', 'Toca un día para programarla'), maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: TextStyle(color: C.faint, fontSize: Fs.xs)),
                              ),
                            ),
                          ),
                        )
                      else
                        _Bar(
                          key: ValueKey(rows[i].id),
                          task: rows[i],
                          top: i * _rowH,
                          left: xOf(rows[i].begin!),
                          width: (_days(rows[i].begin!, rows[i].due ?? rows[i].begin!) + 1).clamp(1, 3650) * _dw,
                          dw: _dw,
                          color: AppState.instance.colorOf(rows[i]),
                          scroll: _h,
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

int _days(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
DateTime _plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

class _Bar extends StatefulWidget {
  const _Bar({super.key, required this.task, required this.top, required this.left, required this.width, required this.dw, required this.color, required this.scroll});
  final Task task;
  final double top, left, width, dw;
  final Color color;
  final ScrollController scroll;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  double _dx = 0;
  double _dl = 0;
  double _dr = 0;

  late double _nameW = _measure();
  static const _barText = TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600);

  double _measure() => (TextPainter(text: TextSpan(text: widget.task.title, style: _barText.copyWith(fontFamily: appFont)), maxLines: 1, textDirection: TextDirection.ltr)..layout()).width;

  @override
  void didUpdateWidget(_Bar old) {
    super.didUpdateWidget(old);
    _nameW = _measure();
  }

  bool _fits(double left, double width) {
    final hidden = widget.scroll.hasClients ? math.max(0.0, widget.scroll.offset - left) : 0.0;
    return width - hidden - 30 >= math.min(_nameW, 260);
  }

  void _commit({int move = 0, int startShift = 0, int endShift = 0}) {
    final s = AppState.instance;
    final t = widget.task;
    if (move == 0 && startShift == 0 && endShift == 0) return;
    s.update(t, (t) {
      final b = t.begin!;
      var start = DateTime(b.year, b.month, b.day + move + startShift, b.hour, b.minute);
      final e = t.due ?? b;
      var end = DateTime(e.year, e.month, e.day + move + endShift, e.hour, e.minute);
      if (startShift != 0 && dateOnly(start).isAfter(dateOnly(end))) start = end;
      if (dateOnly(end).isBefore(dateOnly(start))) end = DateTime(start.year, start.month, start.day, e.hour, e.minute);
      t.due = end;
      t.start = dateOnly(start) == dateOnly(end) ? null : dateOnly(start);
    }, label: tr('Move in the timeline', 'Mover en la línea de tiempo'));
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final left = widget.left + _dx + _dl;
    final width = (widget.width - _dl + _dr).clamp(widget.dw * .6, 1e6);
    const handle = 8.0;
    final paint = Paint2.of(widget.color);
    return Positioned(
      top: widget.top + 6,
      left: left,
      width: width,
      height: _rowH - 12,
      child: Stack(clipBehavior: Clip.none, children: [
        AnimatedBuilder(
          animation: widget.scroll,
          builder: (_, child) => Positioned(left: width + Sp.lg, top: 0, bottom: 0, child: Visibility(visible: !_fits(left, width) && (!widget.scroll.hasClients || left + width + Sp.lg >= widget.scroll.offset), child: child!)),
          child: IgnorePointer(
            child: Center(child: Text(t.title, maxLines: 1, softWrap: false, style: _barText.copyWith(color: t.isOpen ? C.text2 : C.faint, decoration: t.isOpen ? null : TextDecoration.lineThrough))),
          ),
        ),
        Positioned.fill(child: GestureDetector(
        onTap: () => openTask(context, t),
        onHorizontalDragUpdate: (d) => setState(() => _dx += d.delta.dx),
        onHorizontalDragEnd: (_) {
          final n = (_dx / widget.dw).round();
          setState(() => _dx = 0);
          _commit(move: n);
        },
        child: Tooltip(
          message: '${t.title}\n${t.begin == null ? '' : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.begin!)} - ${t.due == null ? '' : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!)}',
          waitDuration: const Duration(milliseconds: 600),
          child: TaskSpot(id: t.id, child: Container(
            decoration: BoxDecoration(
              color: t.isOpen ? paint.fill : (C.light ? C.s3 : C.s4),
              borderRadius: BorderRadius.circular(R.sm),
            ),
            child: Stack(children: [
              Positioned.fill(
                left: handle,
                right: handle,
                child: AnimatedBuilder(
                  animation: widget.scroll,
                  builder: (_, child) {
                    final hidden = widget.scroll.hasClients ? widget.scroll.offset - left : 0.0;
                    if (!_fits(left, width)) return const SizedBox.shrink();
                    return Padding(padding: EdgeInsets.only(left: hidden.clamp(0.0, math.max(0.0, width - handle * 2))), child: child);
                  },
                  child: Row(children: [
                    Container(width: 6, height: 6, decoration: BoxDecoration(color: t.isOpen ? paint.ink : C.ghost, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: DefaultTextStyle.merge(style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: t.isOpen ? paint.ink : C.faint), child: StrikeText(t.title, struck: !(t.isOpen), maxLines: 1, color: C.faint)),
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
                    onHorizontalDragUpdate: (d) => setState(() => _dl = math.min(_dl + d.delta.dx, math.max(0, widget.width - widget.dw * .6))),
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
          )),
        ),
        )),
      ]),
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
    final month = DateFormat('MMM y', Lang.code);
    final step = dw < 24 ? 7 : 1;
    for (var i = 0; i < days; i++) {
      final d = _plus(first, i);
      final x = i * dw;
      if (d.day == 1 || i == 0) {
        final tp = TextPainter(text: TextSpan(text: month.format(d), style: TextStyle(fontFamily: appFont, color: text, fontSize: Fs.xs, fontWeight: FontWeight.w500)), textDirection: TextDirection.ltr)
          ..layout();
        tp.paint(canvas, Offset(x + 4, 4));
      }
      if (i % step != 0 && d != today) continue;
      final isToday = d == today;
      final tp = TextPainter(
        text: TextSpan(
          text: '${d.day}',
          style: TextStyle(fontFamily: appFont, color: isToday ? accent : (d.weekday > 5 ? muted.withValues(alpha: .75) : muted), fontSize: Fs.xs, fontWeight: isToday ? FontWeight.w600 : FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + (dw - tp.width) / 2, 24));
    }
  }

  @override
  bool shouldRepaint(_HeadPainter o) => o.first != first || o.dw != dw || o.days != days || o.today != today || o.text != text;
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
      final d = _plus(first, i);
      if (d.weekday > 5) canvas.drawRect(Rect.fromLTWH(i * dw, 0, dw, size.height), weekend);
      if (d.weekday == 1 || dw >= 30) canvas.drawLine(Offset(i * dw, 0), Offset(i * dw, size.height), p);
    }
    for (var r = 1; r <= rows; r++) {
      canvas.drawLine(Offset(0, r * _rowH), Offset(size.width, r * _rowH), p);
    }
    final tx = _days(first, today) * dw + dw / 2;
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
