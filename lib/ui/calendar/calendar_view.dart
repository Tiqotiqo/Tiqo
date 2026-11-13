import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../kit.dart';
import '../tasks/quick_add.dart';
import '../tasks/task_detail.dart';
import '../tasks/task_tile.dart';
import '../../app/icons.dart';
import 'calendars_dialog.dart';

enum CalMode { month, week, threeDays, day, agenda, year }

class CalendarView extends StatefulWidget {
  const CalendarView({super.key, this.onMenu});

  static CalMode? debugMode;
  final VoidCallback? onMenu;

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  DateTime _focus = dateOnly(DateTime.now());
  DateTime _selected = dateOnly(DateTime.now());
  late CalMode _mode = CalendarView.debugMode ?? CalMode.month;
  bool _side = false;

  void _setMode(CalMode m) {
    _mode = m;
    AppState.instance.setSetting('calMode', m.index);
  }

  List<Task> _on(AppState s, DateTime d) {
    final r = s.tasks.values.where((t) {
      if (t.deletedAt != null || t.due == null || t.isNote || t.template) return false;
      final end = dateOnly(t.due!);
      if (end == d) return true;
      final b = t.start == null ? null : dateOnly(t.start!);
      return b != null && !d.isBefore(b) && d.isBefore(end);
    }).toList();
    r.sort(s.compareFor(SortBy.date));
    return r;
  }

  void _shift(int dir) {
    setState(() {
      switch (_mode) {
        case CalMode.month:
          _focus = DateTime(_focus.year, _focus.month + dir, 1);
        case CalMode.week:
          _focus = addDays(_focus, 7 * dir);
          _selected = addDays(_selected, 7 * dir);
        case CalMode.threeDays:
          _focus = addDays(_focus, 3 * dir);
          _selected = _focus;
        case CalMode.day:
          _focus = addDays(_focus, dir);
          _selected = _focus;
        case CalMode.agenda:
          _focus = addDays(_focus, 14 * dir);
        case CalMode.year:
          _focus = DateTime(_focus.year + dir, _focus.month, 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    final wide = Nav.instance.wide;
    final title = switch (_mode) {
      CalMode.month => toBeginningOfSentenceCase(DateFormat('MMMM y', 'es').format(_focus)),
      CalMode.day => fmtDay(_focus, DateTime.now()),
      CalMode.year => '${_focus.year}',
      _ => toBeginningOfSentenceCase(DateFormat('MMMM y', 'es').format(_focus)),
    };
    final views = SegTabs<CalMode>(
      dense: true,
      items: const [
        (CalMode.day, 'Día', null),
        (CalMode.threeDays, '3 días', null),
        (CalMode.week, 'Semana', null),
        (CalMode.month, 'Mes', null),
        (CalMode.agenda, 'Agenda', null),
        (CalMode.year, 'Año', null),
      ],
      value: _mode,
      onChanged: (v) => setState(() {
        _setMode(v);
        if (_mode == CalMode.day || _mode == CalMode.threeDays) _focus = _selected;
      }),
    );
    final nav = Row(mainAxisSize: MainAxisSize.min, children: [
      IconBtn(Ic.chevronLeft, tip: 'Anterior', size: 30, iconSize: 16, onTap: () => _shift(-1)),
      Btn('Hoy', dense: true, onTap: () => setState(() {
        _focus = dateOnly(DateTime.now());
        _selected = _focus;
      })),
      IconBtn(Ic.chevronRight, tip: 'Siguiente', size: 30, iconSize: 16, onTap: () => _shift(1)),
    ]);
    void plan() {
      final n = s.autoSchedule(_selected);
      toast(context, n == 0 ? 'Nada que colocar ese día' : '$n ${n == 1 ? 'tarea colocada' : 'tareas colocadas'}', undo: n > 0);
    }

    final phoneTools = Builder(
      builder: (bc) => IconBtn(Ic.ellipsis, tip: 'Más', onTap: () async {
        final box = bc.findRenderObject() as RenderBox;
        final v = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height)), const [
          MenuOpt('plan', 'Planificar el día en los huecos', icon: Ic.magic),
          MenuOpt('cals', 'Calendarios', icon: Ic.calendarStar),
        ]);
        if (!context.mounted) return;
        if (v == 'plan') plan();
        if (v == 'cals') showCalendars(context);
      }),
    );
    final tools = Row(mainAxisSize: MainAxisSize.min, children: [
      IconBtn(Ic.magic, tip: 'Planificar el día en los huecos libres', onTap: plan),
      IconBtn(Ic.calendarStar, tip: 'Calendarios', onTap: () => showCalendars(context)),
      if (wide && (_mode == CalMode.week || _mode == CalMode.day || _mode == CalMode.threeDays || _mode == CalMode.month))
        IconBtn(_side ? Ic.panelRightClose : Ic.panelRight, tip: _mode == CalMode.month ? 'Panel del día' : 'Pendientes sin hora', on: _side, onTap: () => setState(() => _side = !_side)),
    ]);
    return Column(children: [
      Padding(
        padding: EdgeInsets.fromLTRB(wide ? Sp.xl + 2 : Sp.md, Sp.xl, wide ? Sp.lg + 2 : Sp.sm, Sp.md),
        child: LayoutBuilder(builder: (context, c) {
          final one = c.maxWidth >= 920;
          final phone = c.maxWidth < 520;
          final shown = phone && (_mode != CalMode.day && _mode != CalMode.year)
              ? toBeginningOfSentenceCase(DateFormat(_focus.year == DateTime.now().year ? 'MMMM' : 'MMM y', 'es').format(_focus))
              : title;
          final head = Row(children: [
            if (widget.onMenu != null) ...[IconBtn(Ic.menu, onTap: widget.onMenu), const SizedBox(width: 6)],
            Expanded(
              child: Text(shown,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: phone ? Fs.xl : Fs.x2, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.5, height: 1.15)),
            ),
            nav,
            if (one) ...[const SizedBox(width: Sp.md), SizedBox(width: 444, child: views)],
            const SizedBox(width: Sp.sm),
            phone ? phoneTools : tools,
          ]);
          if (one) return head;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            head,
            const SizedBox(height: Sp.md),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: 444, child: views)),
          ]);
        }),
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: Mo.base,
          child: KeyedSubtree(
            key: ValueKey('$_mode-${_mode == CalMode.month ? _focus.month : _focus.day}'),
            child: switch (_mode) {
              CalMode.month => _month(context, s, tq, wide),
              CalMode.week => _withSide(s, wide, _TimeGrid(days: _weekDays(s), tasksOn: (d) => _on(s, d))),
              CalMode.threeDays => _withSide(s, wide, _TimeGrid(days: [for (var i = 0; i < 3; i++) addDays(_focus, i)], tasksOn: (d) => _on(s, d))),
              CalMode.day => _withSide(s, wide, _TimeGrid(days: [_focus], tasksOn: (d) => _on(s, d))),
              CalMode.agenda => _agenda(context, s, tq),
              CalMode.year => _year(context, s, tq),
            },
          ),
        ),
      ),
    ]);
  }

  Widget _withSide(AppState s, bool wide, Widget grid) {
    if (!wide || !_side) return grid;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: grid),
      SizedBox(width: 260, child: _Unscheduled(day: _selected)),
    ]);
  }

  Widget _year(BuildContext context, AppState s, Tq tq) {
    final today = dateOnly(DateTime.now());
    final counts = <DateTime, int>{};
    for (final t in s.tasks.values) {
      if (t.deletedAt != null || t.due == null || t.isNote || t.template) continue;
      final d = dateOnly(t.due!);
      if (d.year == _focus.year) counts[d] = (counts[d] ?? 0) + 1;
    }
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 1100 ? 4 : (c.maxWidth > 700 ? 3 : 2);
      return GridView.count(
        crossAxisCount: cols,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        childAspectRatio: 1.05,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        children: [
          for (var m = 1; m <= 12; m++)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() {
                _focus = DateTime(_focus.year, m, 1);
                _setMode(CalMode.month);
              }),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(toBeginningOfSentenceCase(DateFormat('MMMM', 'es').format(DateTime(_focus.year, m)))!, style: const TextStyle(fontWeight: FontWeight.w500)),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Builder(builder: (_) {
                      final first = DateTime(_focus.year, m, 1);
                      final offset = (first.weekday - s.weekStart) % 7;
                      final n = DateTime(_focus.year, m + 1, 0).day;
                      return GridView.count(
                        crossAxisCount: 7,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          for (var i = 0; i < offset; i++) const SizedBox(),
                          for (var d = 1; d <= n; d++)
                            Builder(builder: (_) {
                              final day = DateTime(_focus.year, m, d);
                              final k = counts[day] ?? 0;
                              return GestureDetector(
                                onTap: () => setState(() {
                                  _selected = day;
                                  _focus = day;
                                  _setMode(CalMode.day);
                                }),
                                child: Container(
                                  margin: const EdgeInsets.all(1),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: day == today ? tq.accent : (k > 0 ? tq.accent.withValues(alpha: (.12 + k * .08).clamp(.12, .5)) : null),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text('$d', style: TextStyle(fontSize: 10, color: day == today ? onAccent(tq.accent) : tq.text)),
                                ),
                              );
                            }),
                        ],
                      );
                    }),
                  ),
                ]),
              ),
            ),
        ],
      );
    });
  }

  List<DateTime> _weekDays(AppState s) {
    final ws = s.weekStart;
    final start = addDays(_selected, -((_selected.weekday - ws) % 7));
    return [for (var i = 0; i < 7; i++) DateTime(start.year, start.month, start.day + i)];
  }

  Widget _month(BuildContext context, AppState s, Tq tq, bool wide) {
    final ws = s.weekStart;
    final first = DateTime(_focus.year, _focus.month, 1);
    final start = addDays(first, -((first.weekday - ws) % 7));
    final today = dateOnly(DateTime.now());
    final grid = Container(
      decoration: sqBox(color: C.s3, r: R.lg, border: C.line),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
      SizedBox(
        height: 34,
        child: Row(children: [
          if (s.weekNumbers) const SizedBox(width: 26),
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Center(
                child: Text(weekdayShort[(ws - 1 + i) % 7], style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
              ),
            ),
        ]),
      ),
      const Divider(height: 1, thickness: 1, color: C.lineSoft),
      Expanded(
        child: Column(children: [
          for (var w = 0; w < 6; w++)
            Expanded(
              child: Row(children: [
                if (s.weekNumbers)
                  Container(
                    width: 26,
                    padding: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: w < 5 ? C.lineSoft : Colors.transparent))),
                    child: Text('${isoWeek(DateTime(start.year, start.month, start.day + w * 7 + (8 - ws) % 7))}',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
                  ),
                for (var i = 0; i < 7; i++)
                  Builder(builder: (_) {
                    final d = DateTime(start.year, start.month, start.day + w * 7 + i);
                    final items = _on(s, d);
                    final evs = s.eventsOn(d);
                    final inMonth = d.month == _focus.month;
                    final isSel = d == _selected;
                    final isToday = d == today;
                    return Expanded(
                      child: DragTarget<String>(
                        onAcceptWithDetails: (det) {
                          final t = s.tasks[det.data];
                          if (t == null) return;
                          haptic(true);
                          s.update(t, (t) {
                            final o = t.due;
                            t.due = o != null && t.hasTime ? DateTime(d.year, d.month, d.day, o.hour, o.minute) : d;
                          }, label: 'Cambiar fecha');
                        },
                        builder: (ctx, cand, _) => GestureDetector(
                          onTap: () => setState(() => _selected = d),
                          onDoubleTap: () => setState(() {
                            _selected = d;
                            _focus = d;
                            _mode = CalMode.day;
                          }),
                          child: AnimatedContainer(
                            duration: Mo.fast,
                            curve: Mo.ease,
                            padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
                            decoration: BoxDecoration(
                              color: cand.isNotEmpty
                                  ? C.active
                                  : isSel
                                      ? C.hover
                                      : (inMonth ? Colors.transparent : const Color(0x14000000)),
                              border: Border(
                                right: BorderSide(color: i < 6 ? C.lineSoft : Colors.transparent),
                                bottom: BorderSide(color: w < 5 ? C.lineSoft : Colors.transparent),
                              ),
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isToday ? C.primary : null,
                                  shape: BoxShape.circle,
                                  border: isSel && !isToday ? Border.all(color: C.lineStrong) : null,
                                ),
                                child: Text('${d.day}',
                                    style: TextStyle(
                                        fontSize: Fs.xs,
                                        fontWeight: isToday ? FontWeight.w600 : FontWeight.w500,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                        color: isToday ? C.onPrimary : (inMonth ? C.text2 : C.dim))),
                              ),
                              const SizedBox(height: 3),
                              if (wide)
                                Expanded(
                                  child: ClipRect(
                                    child: OverflowBox(
                                    alignment: Alignment.topCenter,
                                    maxHeight: double.infinity,
                                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                      for (final e in evs.take(2)) GestureDetector(onTap: () => showEvent(context, e), child: _EventChip(event: e)),
                                      for (final t in items.take(4 - evs.take(2).length))
                                        Draggable<String>(
                                          data: t.id,
                                          feedback: Material(
                                            color: Colors.transparent,
                                            child: _CalChip(task: t, width: 140),
                                          ),
                                          child: GestureDetector(onTap: () => openTask(context, t), child: _CalChip(task: t)),
                                        ),
                                      if (items.length + evs.take(2).length > 4)
                                        Padding(
                                          padding: const EdgeInsets.only(left: 4, top: 1),
                                          child: Text('+${items.length + evs.take(2).length - 4} más', style: const TextStyle(fontSize: 11, color: C.faint)),
                                        ),
                                    ]),
                                    ),
                                  ),
                                )
                              else
                                Wrap(spacing: 2, runSpacing: 2, children: [
                                  for (final t in items.take(4))
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                          color: t.isOpen ? s.colorOf(t) : C.ghost, shape: BoxShape.circle),
                                    ),
                                ]),
                            ]),
                          ),
                        ),
                      ),
                    );
                  }),
              ]),
            ),
        ]),
      ),
    ]),
    );
    final selEvents = s.eventsOn(_selected);
    final selTasks = _on(s, _selected);
    final dayList = Container(
      decoration: sqBox(color: C.s3, r: R.lg, border: C.line),
      padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.md, Sp.sm, Sp.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.xs),
          child: Row(children: [
            Expanded(
              child: Text(toBeginningOfSentenceCase(fmtDay(_selected, DateTime.now())),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text)),
            ),
            Text('${selTasks.length + selEvents.length}', style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
        Expanded(
          child: ListView(children: [
            for (final e in selEvents) _EventRow(event: e),
            for (final t in selTasks) TaskTile(key: ValueKey(t.id), task: t, draggable: true, showDate: false),
            if (selEvents.isEmpty && selTasks.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(Sp.sm, Sp.md, Sp.sm, Sp.md),
                child: Text('Día libre. Escribe abajo para añadir algo.', style: TextStyle(fontSize: Fs.sm, color: C.faint)),
              ),
            const SizedBox(height: 6),
            _DayQuickAdd(day: _selected),
          ]),
        ),
      ]),
    );
    if (wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(Sp.xl - 4, 0, Sp.xl - 4, Sp.lg),
        child: LayoutBuilder(builder: (context, c) {
          final side = _side && c.maxWidth - 300 - Sp.md >= 640;
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: 3, child: grid),
            if (side) ...[const SizedBox(width: Sp.md), SizedBox(width: 300, child: dayList)],
          ]);
        }),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, 90),
      child: Column(children: [
        SizedBox(height: 330, child: grid),
        const SizedBox(height: Sp.sm),
        Expanded(child: dayList),
      ]),
    );
  }

  Widget _agenda(BuildContext context, AppState s, Tq tq) {
    final days = [for (var i = 0; i < 30; i++) addDays(_focus, i)];
    final any = days.any((d) => _on(s, d).isNotEmpty || s.eventsOn(d).isNotEmpty);
    if (!any) return const EmptyState(icon: Ic.calendar, title: 'Nada en los próximos 30 días', subtitle: 'Las tareas con fecha y tus eventos aparecerán aquí.');
    return ListView(padding: const EdgeInsets.fromLTRB(Sp.xl - 4, 0, Sp.xl - 4, 100), children: [
      for (final d in days)
        if (_on(s, d).isNotEmpty || s.eventsOn(d).isNotEmpty) ...[
          SectionHeader(title: fmtDay(d, DateTime.now()), count: _on(s, d).length + s.eventsOn(d).length, color: d == dateOnly(DateTime.now()) ? C.amber : null),
          for (final e in s.eventsOn(d)) _EventRow(event: e),
          for (final t in _on(s, d)) TaskTile(key: ValueKey('${dayKey(d)}-${t.id}'), task: t, showDate: false),
        ],
    ]);
  }
}

List<(int, int)> layoutLanes(List<(DateTime, DateTime)> spans) {
  final out = List<(int, int)>.filled(spans.length, (0, 1));
  var group = <int>[];
  var laneEnds = <DateTime>[];
  var groupEnd = DateTime(0);
  void flush() {
    for (final i in group) {
      out[i] = (out[i].$1, laneEnds.length);
    }
    group = [];
    laneEnds = [];
  }

  for (var i = 0; i < spans.length; i++) {
    final (s, e0) = spans[i];
    final e = e0.isAfter(s) ? e0 : s.add(const Duration(minutes: 15));
    if (group.isNotEmpty && !s.isBefore(groupEnd)) flush();
    var lane = laneEnds.indexWhere((end) => !end.isAfter(s));
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(e);
    } else {
      laneEnds[lane] = e;
    }
    out[i] = (lane, 1);
    group.add(i);
    if (e.isAfter(groupEnd)) groupEnd = e;
  }
  flush();
  return out;
}

class _EventChip extends StatelessWidget {
  const _EventChip({required this.event});
  final CalEvent event;

  @override
  Widget build(BuildContext context) => _Pill(
        color: Color(event.color),
        text: event.allDay ? event.title : '${fmtTime(event.start)} ${event.title}',
      );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.color, required this.text, this.done = false, this.width});
  final Color color;
  final String text;
  final bool done;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: 20,
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: done ? Colors.transparent : color.withValues(alpha: .1), borderRadius: BorderRadius.circular(R.xs)),
        child: Row(children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: done ? C.ghost : color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.1,
                color: done ? C.faint : C.text2,
                decoration: done ? TextDecoration.lineThrough : null,
                decorationColor: C.faint,
              ),
            ),
          ),
        ]),
      );
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});
  final CalEvent event;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: () => showEvent(context, event),
        padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
        builder: (_) => Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(event.color), shape: BoxShape.circle)),
          const SizedBox(width: Sp.md),
          Expanded(child: Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text))),
          const SizedBox(width: Sp.sm),
          Text(event.allDay ? 'Todo el día' : '${fmtTime(event.start)} – ${fmtTime(event.end)}',
              style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
      );
}

class _EventBlock extends StatelessWidget {
  const _EventBlock({required this.event});
  final CalEvent event;

  @override
  Widget build(BuildContext context) {
    final c = Color(event.color);
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 5, 6, 5),
      decoration: BoxDecoration(color: Color.alphaBlend(c.withValues(alpha: .1), C.s4), borderRadius: BorderRadius.circular(R.sm), border: Border.all(color: C.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Expanded(child: Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: C.text))),
        ]),
        Flexible(
          child: Text('${fmtTime(event.start)} – ${fmtTime(event.end)}',
              maxLines: 1, overflow: TextOverflow.clip, style: const TextStyle(fontSize: 11, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      ]),
    );
  }
}

class _Unscheduled extends StatelessWidget {
  const _Unscheduled({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final d = dateOnly(day);
    final items = s.tasks.values
        .where((t) => t.isOpen && !t.isNote && !t.template && !t.hasTime && (t.due == null || !dateOnly(t.due!).isAfter(d)))
        .toList()
      ..sort(s.compareFor(SortBy.smart));
    final planned = s.plannedMinutes(d);
    final free = s.freeSlots(d).fold<int>(0, (a, x) => a + x.$2.difference(x.$1).inMinutes);
    return Container(
      margin: const EdgeInsets.only(left: Sp.sm, right: Sp.md, bottom: Sp.md),
      padding: const EdgeInsets.all(Sp.md),
      decoration: sqBox(color: C.s3, r: R.lg, border: C.line),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Sin programar', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
        const SizedBox(height: 2),
        const Text('Arrástralas a la rejilla para darles hora', style: TextStyle(fontSize: Fs.xs, color: C.faint)),
        if (planned > free && free > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Planificado ${planned ~/ 60} h ${planned % 60} min y quedan ${free ~/ 60} h ${free % 60} min libres',
                style: const TextStyle(fontSize: 12, color: C.amber)),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('Todo tiene hora', style: TextStyle(color: C.faint, fontSize: Fs.sm)))
              : ListView(children: [
                  for (final t in items.take(80))
                    Draggable<String>(
                      data: t.id,
                      feedback: Material(color: Colors.transparent, child: _CalChip(task: t, width: 200)),
                      childWhenDragging: Opacity(opacity: .4, child: _CalChip(task: t)),
                      child: GestureDetector(
                        onTap: () => openTask(context, t),
                        child: Padding(padding: const EdgeInsets.only(bottom: 3), child: _CalChip(task: t)),
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}

class _DayQuickAdd extends StatelessWidget {
  const _DayQuickAdd({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return QuickAdd(
      key: ValueKey(day),
      sel: const Sel.smart(SmartList.inbox),
      compact: true,
      onAdded: (t) {
        if (t.due == null) AppState.instance.update(t, (t) => t.due = day, label: 'Crear tarea');
      },
    );
  }
}

class _CalChip extends StatelessWidget {
  const _CalChip({required this.task, this.width});
  final Task task;
  final double? width;

  @override
  Widget build(BuildContext context) => _Pill(
        color: AppState.instance.colorOf(task),
        text: task.hasTime ? '${fmtTime(task.due!)} ${task.title}' : task.title,
        done: !task.isOpen,
        width: width,
      );
}

class _TimeGrid extends StatefulWidget {
  const _TimeGrid({required this.days, required this.tasksOn});
  final List<DateTime> days;
  final List<Task> Function(DateTime) tasksOn;

  @override
  State<_TimeGrid> createState() => _TimeGridState();
}

class _TimeGridState extends State<_TimeGrid> {
  static const hourH = 64.0;
  late final _scroll = ScrollController(initialScrollOffset: hourH * 7.5);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final tq = Tq.of(context);
    final now = DateTime.now();
    final today = dateOnly(now);
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(width: 48),
        for (final d in widget.days)
          Expanded(
            child: Builder(builder: (context) {
              final isToday = d == today;
              final allDay = [
                for (final e in s.eventsOn(d).where((e) => e.allDay)) Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: GestureDetector(onTap: () => showEvent(context, e), child: _EventChip(event: e)),
                ),
                for (final t in widget.tasksOn(d).where((t) => !t.hasTime)) Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Draggable<String>(
                    data: t.id,
                    feedback: Material(color: Colors.transparent, child: _CalChip(task: t, width: 140)),
                    child: GestureDetector(onTap: () => openTask(context, t), child: _CalChip(task: t)),
                  ),
                ),
              ];
              return Column(children: [
                SizedBox(
                  height: 40,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(
                      child: Text(weekdayShort[d.weekday - 1],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: isToday ? C.text : C.muted, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: isToday ? C.text : Colors.transparent, shape: BoxShape.circle),
                      child: Text('${d.day}',
                          style: TextStyle(
                            fontSize: Fs.md,
                            fontWeight: FontWeight.w600,
                            height: 1,
                            color: isToday ? C.onPrimary : C.text,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          )),
                    ),
                  ]),
                ),
                SizedBox(
                  height: 62,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    ...allDay.take(allDay.length > 2 ? 1 : 2),
                    if (allDay.length > 2)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('+${allDay.length - 1} más', style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
                      ),
                  ]),
                ),
              ]);
            }),
          ),
      ]),
      Divider(color: tq.line),
      Expanded(
        child: SingleChildScrollView(
          controller: _scroll,
          child: SizedBox(
            height: hourH * 24,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 48,
                child: Stack(children: [
                  for (var h = 1; h < 24; h++)
                    Positioned(
                      top: h * hourH - 7,
                      right: 6,
                      child: Text('${h.toString().padLeft(2, '0')}:00', style: const TextStyle(fontSize: 11, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                    ),
                ]),
              ),
              for (final d in widget.days)
                Expanded(
                  child: LayoutBuilder(builder: (ctx, c) {
                    final timed = widget.tasksOn(d).where((t) => t.hasTime && dateOnly(t.due!) == d).toList();
                    final evs = s.eventsOn(d).where((e) => !e.allDay).toList();
                    final spans = <(DateTime, DateTime, Object)>[
                      for (final t in timed) (t.due!, t.due!.add(Duration(minutes: t.duration ?? 30)), t),
                      for (final e in evs) (e.start.isBefore(d) ? d : e.start, e.end, e),
                    ]..sort((a, b) => a.$1.compareTo(b.$1));
                    final lanes = layoutLanes([for (final x in spans) (x.$1, x.$2)]);
                    return DragTarget<String>(
                      onAcceptWithDetails: (det) {
                        final box = ctx.findRenderObject() as RenderBox;
                        final local = box.globalToLocal(det.offset);
                        final mins = ((local.dy / hourH) * 60 / 15).round() * 15;
                        final t = s.tasks[det.data];
                        if (t == null) return;
                        haptic(true);
                        s.update(t, (t) {
                          t.due = DateTime(d.year, d.month, d.day).add(Duration(minutes: mins.clamp(0, 24 * 60 - 15)));
                          t.hasTime = true;
                          t.duration ??= 30;
                        }, label: 'Mover bloque');
                      },
                      builder: (_, cand, __) => GestureDetector(
                        onTapUp: (det) async {
                          final mins = ((det.localPosition.dy / hourH) * 60 / 30).floor() * 30;
                          final when = DateTime(d.year, d.month, d.day).add(Duration(minutes: mins));
                          await _newAt(context, when);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: cand.isNotEmpty ? tq.accent.withValues(alpha: .06) : Colors.transparent,
                            border: Border(left: BorderSide(color: tq.line)),
                          ),
                          child: Stack(children: [
                            for (var h = 1; h < 24; h++)
                              Positioned(top: h * hourH, left: 0, right: 0, child: Container(height: 1, color: tq.line.withValues(alpha: tq.line.a * .5))),
                            if (d == today)
                              Positioned(
                                top: (now.hour + now.minute / 60) * hourH,
                                left: 0,
                                right: 0,
                                child: Container(height: 2, color: C.red),
                              ),
                            for (var i = 0; i < spans.length; i++)
                              Builder(builder: (_) {
                                final (start, end, item) = spans[i];
                                final (lane, count) = lanes[i];
                                final w = (c.maxWidth - 4) / count;
                                final mins = end.difference(start).inMinutes.clamp(15, 24 * 60);
                                return Positioned(
                                  top: (start.hour + start.minute / 60) * hourH,
                                  left: 2 + lane * w,
                                  width: w - 2,
                                  height: min(max(26.0, mins / 60 * hourH), max(14.0, hourH * 24 - (start.hour + start.minute / 60) * hourH)),
                                  child: switch (item) {
                                    Task t => _Block(task: t, width: w),
                                    CalEvent e => GestureDetector(onTap: () => showEvent(context, e), child: _EventBlock(event: e)),
                                    _ => const SizedBox(),
                                  },
                                );
                              }),
                          ]),
                        ),
                      ),
                    );
                  }),
                ),
            ]),
          ),
        ),
      ),
    ]);
  }

  Future<void> _newAt(BuildContext context, DateTime when) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Nueva tarea · ${fmtTime(when)}'),
        content: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Crear'))],
      ),
    );
    if (r == null || r.trim().isEmpty) return;
    final now = DateTime.now();
    AppState.instance.addTask(Task(
      id: newId(),
      title: r.trim(),
      due: when,
      hasTime: true,
      duration: 30,
      createdAt: now,
      updatedAt: now,
    ));
  }
}

class _Block extends StatefulWidget {
  const _Block({required this.task, required this.width});
  final Task task;
  final double width;

  @override
  State<_Block> createState() => _BlockState();
}

class _BlockState extends State<_Block> {
  double? _dragH;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final tq = Tq.of(context);
    final t = widget.task;
    final c = s.colorOf(t);
    final body = Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 4, 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: t.isOpen ? .22 : .08),
        borderRadius: BorderRadius.circular(6),
        border: Border(left: BorderSide(color: c, width: 3)),
      ),
      child: LayoutBuilder(
        builder: (_, c) => Text.rich(
          TextSpan(children: [
            TextSpan(text: t.title, style: TextStyle(fontWeight: FontWeight.w600, color: t.isOpen ? tq.text : tq.muted, decoration: t.isOpen ? null : TextDecoration.lineThrough)),
            TextSpan(text: '  ${fmtTime(t.due!)}', style: TextStyle(color: tq.muted, fontWeight: FontWeight.w500)),
          ]),
          maxLines: max(1, (c.maxHeight / 14).floor()),
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, height: 1.2),
        ),
      ),
    );
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        bottom: _dragH == null ? 0 : null,
        child: Draggable<String>(
          data: t.id,
          feedback: Material(color: Colors.transparent, child: SizedBox(width: widget.width - 4, height: 40, child: body)),
          childWhenDragging: Opacity(opacity: .3, child: body),
          child: GestureDetector(onTap: () => openTask(context, t), child: body),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: -4,
        height: 10,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeUpDown,
          child: GestureDetector(
            onVerticalDragUpdate: (d) => setState(() => _dragH = (_dragH ?? 0) + d.delta.dy),
            onVerticalDragEnd: (_) {
              final add = ((_dragH ?? 0) / _TimeGridState.hourH * 60 / 15).round() * 15;
              _dragH = null;
              s.update(t, (t) => t.duration = ((t.duration ?? 30) + add).clamp(15, 12 * 60), label: 'Cambiar duración');
            },
          ),
        ),
      ),
    ]);
  }
}
