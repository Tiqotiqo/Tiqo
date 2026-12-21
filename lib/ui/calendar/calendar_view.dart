import 'dart:math';
import 'dart:ui' show ImageFilter;

import '../../mobile/m_kit.dart';
import '../../mobile/m_quick.dart' show showMQuickAdd;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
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
import '../../app/lang.dart';
import '../motion/motion.dart' show StrikeText;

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
    final by = s.compareFor(SortBy.date);
    r.sort((a, b) => a.shownOpen != b.shownOpen ? (a.shownOpen ? -1 : 1) : by(a, b));
    return r;
  }

  List<Task> _agendaOn(AppState s, DateTime d, DateTime first) => [
        for (final t in _on(s, d))
          if (t.start == null || dateOnly(t.start!) == dateOnly(t.due!) || d == (dateOnly(t.start!).isBefore(first) ? first : dateOnly(t.start!))) t,
      ];

  bool _spans(Task t) => t.start != null && dateOnly(t.start!) != dateOnly(t.due!);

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
      CalMode.month => toBeginningOfSentenceCase(DateFormat('MMMM y', Lang.code).format(_focus)),
      CalMode.day => fmtDay(_focus, DateTime.now()),
      CalMode.year => '${_focus.year}',
      _ => toBeginningOfSentenceCase(DateFormat('MMMM y', Lang.code).format(_focus)),
    };
    final views = PillTabs<CalMode>(
      items: [
        PillTab(CalMode.day, tr('Day', 'Día'), Ic.sun),
        PillTab(CalMode.threeDays, tr('3 days', '3 días'), Ic.daysCols),
        PillTab(CalMode.week, tr('Week', 'Semana'), Ic.calendarRange),
        PillTab(CalMode.month, tr('Month', 'Mes'), Ic.calendarDays),
        PillTab(CalMode.agenda, 'Agenda', Ic.listTodo),
        PillTab(CalMode.year, tr('Year', 'Año'), Ic.calendarStar),
      ],
      value: _mode,
      onChanged: (v) => setState(() {
        _setMode(v);
        if (_mode == CalMode.day || _mode == CalMode.threeDays) _focus = _selected;
      }),
    );
    final nav = Row(mainAxisSize: MainAxisSize.min, children: [
      IconBtn(Ic.chevronLeft, tip: tr('Previous', 'Anterior'), size: 30, iconSize: 16, onTap: () => _shift(-1)),
      Btn(tr('Today', 'Hoy'), dense: true, onTap: () => setState(() {
        _focus = dateOnly(DateTime.now());
        _selected = _focus;
      })),
      IconBtn(Ic.chevronRight, tip: tr('Next', 'Siguiente'), size: 30, iconSize: 16, onTap: () => _shift(1)),
    ]);
    void plan() {
      final n = s.autoSchedule(_selected);
      toast(context, n == 0 ? tr('Nothing to fit that day', 'Nada que colocar ese día') : '$n ${n == 1 ? tr('task placed', 'tarea colocada') : tr('tasks placed', 'tareas colocadas')}', undo: n > 0);
    }

    void newEvent() {
      final now = DateTime.now();
      final d = _selected;
      final h = d == dateOnly(now) ? min(23, now.hour + 1) : 9;
      editEvent(context, start: DateTime(d.year, d.month, d.day, h));
    }

    final phoneTools = Builder(
      builder: (bc) => IconBtn(Ic.ellipsis, tip: tr('More', 'Más'), onTap: () async {
        final box = bc.findRenderObject() as RenderBox;
        final v = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height)), [
          MenuOpt('event', tr('New event', 'Nuevo evento'), icon: Ic.plus),
          MenuOpt('plan', tr('Plan the day in free slots', 'Planificar el día en los huecos'), icon: Ic.magic),
          MenuOpt('cals', tr('Calendars', 'Calendarios'), icon: Ic.calendarStar),
        ]);
        if (!context.mounted) return;
        if (v == 'event') newEvent();
        if (v == 'plan') plan();
        if (v == 'cals') showCalendars(context);
      }),
    );
    final tools = Row(mainAxisSize: MainAxisSize.min, children: [
      IconBtn(Ic.plus, tip: tr('New event', 'Nuevo evento'), onTap: newEvent),
      IconBtn(Ic.magic, tip: tr('Plan the day in free slots', 'Planificar el día en los huecos libres'), onTap: plan),
      IconBtn(Ic.calendarStar, tip: tr('Calendars', 'Calendarios'), onTap: () => showCalendars(context)),
      if (wide && (_mode == CalMode.week || _mode == CalMode.day || _mode == CalMode.threeDays || _mode == CalMode.month))
        IconBtn(_side ? Ic.panelRightClose : Ic.panelRight, tip: _mode == CalMode.month ? tr('Day panel', 'Panel del día') : tr('Pending without a time', 'Pendientes sin hora'), on: _side, onTap: () => setState(() => _side = !_side)),
    ]);
    return Column(children: [
      Padding(
        padding: wide ? const EdgeInsets.fromLTRB(Sp.xl + 2, Sp.xl, Sp.lg + 2, Sp.md) : const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, Sp.md),
        child: LayoutBuilder(builder: (context, c) {
          final one = c.maxWidth >= 1000 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
          final phone = c.maxWidth < 520;
          final shown = phone && (_mode != CalMode.day && _mode != CalMode.year)
              ? toBeginningOfSentenceCase(DateFormat(_focus.year == DateTime.now().year ? 'MMMM' : 'MMM y', Lang.code).format(_focus))
              : title;
          if (phone) {
            final today = dateOnly(DateTime.now());
            final away = _selected != today || _focus.year != today.year || _focus.month != today.month;
            final sub = switch (_mode) {
              CalMode.day => toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(_focus)),
              CalMode.week || CalMode.threeDays => tr('Week ${isoWeek(_selected)}', 'Semana ${isoWeek(_selected)}'),
              CalMode.year => tr('Tap a month to open it', 'Toca un mes para abrirlo'),
              _ => '${_focus.year}',
            };
            final big = _mode == CalMode.day ? DateFormat(Lang.es ? "d 'de' MMMM" : "MMMM d", Lang.code).format(_focus) : shown;
            final views4 = PillTabs<CalMode>(
              items: [
                PillTab(CalMode.day, tr('Day', 'Día'), Ic.sun),
                PillTab(CalMode.week, tr('Week', 'Semana'), Ic.calendarRange),
                PillTab(CalMode.month, tr('Month', 'Mes'), Ic.calendarDays),
                PillTab(CalMode.agenda, 'Agenda', Ic.listTodo),
              ],
              value: switch (_mode) { CalMode.threeDays => CalMode.week, CalMode.year => CalMode.month, final m => m },
              onChanged: (v) => setState(() {
                _setMode(v);
                if (_mode == CalMode.day) _focus = _selected;
              }),
            );
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (widget.onMenu != null) ...[MenuDots(onTap: widget.onMenu), const SizedBox(width: Sp.md)],
                Expanded(
                  child: MPress(
                    wash: false,
                    scale: .98,
                    onTap: () => setState(() => _setMode(_mode == CalMode.year ? CalMode.month : CalMode.year)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(height: M.titleNudge),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(
                          child: SizedBox(height: Fs.x3 * 1.1, child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(big, maxLines: 1, style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                          )),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: _mode == CalMode.year ? .5 : 0,
                          duration: MMo.base,
                          curve: MMo.ease,
                          child: const Icon(Ic.mExpandMoreRounded, size: 22, color: C.muted),
                        ),
                      ]),
                      const SizedBox(height: 2),
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
                    ]),
                  ),
                ),
                AnimatedSwitcher(
                  duration: MMo.base,
                  child: away
                      ? Padding(
                          key: const ValueKey('hoy'),
                          padding: const EdgeInsets.only(right: 6),
                          child: MLink(tr('Today', 'Hoy'), onTap: () => setState(() {
                                _focus = today;
                                _selected = today;
                                if (_mode == CalMode.year) _setMode(CalMode.month);
                              })),
                        )
                      : const SizedBox(key: ValueKey('no')),
                ),
                FabClaim(onTap: () => showMQuickAdd(context, const Sel.smart(SmartList.inbox), day: _selected)),
                Builder(builder: (bc) => MRound(Ic.ellipsis, tip: tr('More', 'Más'), onTap: () async {
                      final box = bc.findRenderObject() as RenderBox;
                      final v = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height + 6)), [
                        MenuOpt('event', tr('New event', 'Nuevo evento'), icon: Ic.calendar),
                        MenuOpt('plan', tr('Plan the day in free slots', 'Planificar el día en los huecos'), icon: Ic.magic),
                        MenuOpt('three', _mode == CalMode.threeDays ? tr('View week', 'Ver la semana') : tr('View 3 days', 'Ver 3 días'), icon: Ic.columns3, divider: true),
                        MenuOpt('year', _mode == CalMode.year ? tr('View month', 'Ver el mes') : tr('View year', 'Ver el año'), icon: Ic.calendarStar),
                        MenuOpt('cals', tr('Calendars', 'Calendarios'), icon: Ic.calendarStar, divider: true),
                      ]);
                      if (!context.mounted) return;
                      if (v == 'event') newEvent();
                      if (v == 'plan') plan();
                      if (v == 'cals') showCalendars(context);
                      if (v == 'three') {
                        setState(() {
                          _setMode(_mode == CalMode.threeDays ? CalMode.week : CalMode.threeDays);
                          if (_mode == CalMode.threeDays) _focus = _selected;
                        });
                      }
                      if (v == 'year') setState(() => _setMode(_mode == CalMode.year ? CalMode.month : CalMode.year));
                    })),
              ]),
              const SizedBox(height: Sp.lg),
              Align(alignment: Alignment.centerLeft, child: views4),
            ]);
          }
          final head = Row(children: [
            if (widget.onMenu != null) ...[MenuDots(onTap: widget.onMenu), const SizedBox(width: 6)],
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(shown,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.15)),
              ),
            ),
            nav,
            if (one) ...[const SizedBox(width: Sp.md), views],
            const SizedBox(width: Sp.sm),
            phone ? phoneTools : tools,
          ]);
          if (one) return head;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            head,
            const SizedBox(height: Sp.md),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: views),
          ]);
        }),
      ),
      Expanded(
        child: _swipe(wide, wide ? _body(context, s, tq, wide) : EdgeFade(child: _body(context, s, tq, wide))),
      ),
    ]);
  }

  Widget _body(BuildContext context, AppState s, dynamic tq, bool wide) {
    return AnimatedSwitcher(
          duration: Mo.base,
          child: KeyedSubtree(
            key: ValueKey('$_mode-${_mode == CalMode.month ? _focus.month : _focus.day}'),
            child: switch (_mode) {
              CalMode.month => _month(context, s, tq, wide),
              CalMode.week => _withSide(s, wide, _TimeGrid(days: _weekDays(s), tasksOn: (d) => _on(s, d))),
              CalMode.threeDays => _withSide(s, wide, _TimeGrid(days: [for (var i = 0; i < 3; i++) addDays(_focus, i)], tasksOn: (d) => _on(s, d))),
              CalMode.day => _withSide(s, wide, _TimeGrid(days: [_focus], tasksOn: (d) => _on(s, d))),
              CalMode.agenda => wide ? _agenda(context, s, tq) : _mAgenda(context, s),
              CalMode.year => _year(context, s, tq),
            },
          ),
        );
  }

  Widget _swipe(bool wide, Widget child) {
    if (wide || _mode == CalMode.agenda) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (e) {
        final v = e.primaryVelocity ?? 0;
        if (v.abs() < 250) return;
        HapticFeedback.selectionClick();
        _shift(v < 0 ? 1 : -1);
      },
      child: child,
    );
  }

  Widget _mAgenda(BuildContext context, AppState s) {
    final today = dateOnly(DateTime.now());
    final start = _focus.isBefore(today) ? _focus : today;
    final days = [for (var i = 0; i < 45; i++) addDays(start, i)];
    final shown = days.where((d) => d == today || _agendaOn(s, d, start).isNotEmpty || s.eventsOn(d).isNotEmpty).toList();
    final pad = MediaQuery.paddingOf(context);
    if (shown.length == 1 && _agendaOn(s, today, start).isEmpty && s.eventsOn(today).isEmpty) {
      return EmptyState(icon: Ic.calendar, title: tr('Nothing in the coming weeks', 'Nada en las próximas semanas'), subtitle: tr('Tasks with a date and your events will show up here.', 'Las tareas con fecha y tus eventos aparecerán aquí.'));
    }
    String? lastMonth;
    final rows = <Widget>[];
    for (final (i, d) in shown.indexed) {
      final m = toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(d));
      if (m != lastMonth && i > 0) rows.add(MLabel(m));
      lastMonth = m;
      final evs = s.eventsOn(d);
      final ts = _agendaOn(s, d, start);
      final isToday = d == today;
      rows.add(Entrance(
        key: ValueKey('ag$d'),
        delay: MMo.stagger(i),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 54,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(children: [
                  Text('${d.day}',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.8, height: 1.05, color: isToday ? C.text : C.text2, fontFeatures: const [FontFeature.tabularFigures()])),
                  Text(isToday ? tr('Today', 'Hoy') : toBeginningOfSentenceCase(DateFormat('EEE', Lang.code).format(d).replaceAll('.', '')),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w600, color: isToday ? C.text2 : C.faint)),
                ]),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: evs.isEmpty && ts.isEmpty
                  ? _MFree(onTap: () => showMQuickAdd(context, const Sel.smart(SmartList.inbox), day: d))
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(M.radius - 4),
                      child: ColoredBox(
                        color: M.card,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(children: [
                            for (final e in evs) _MEventRow(event: e),
                            for (final t in ts) TaskTile(key: ValueKey(t.id), task: t, showDate: _spans(t)),
                          ]),
                        ),
                      ),
                    ),
            ),
          ]),
        ),
      ));
    }
    return ListView(padding: EdgeInsets.fromLTRB(M.side, 0, M.side, pad.bottom + 100), children: rows);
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
            Pressable(
              onTap: () => setState(() {
                _focus = DateTime(_focus.year, m, 1);
                _setMode(CalMode.month);
              }),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Nav.instance.wide ? Colors.transparent : M.card, borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(DateTime(_focus.year, m)))!,
                      style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: today.year == _focus.year && today.month == m ? C.text : C.text2)),
                  const SizedBox(height: 6),
                  Row(children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Text(weekdayShort[(s.weekStart - 1 + i) % 7],
                            textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, color: C.dim, fontWeight: FontWeight.w600)),
                      ),
                  ]),
                  const SizedBox(height: 2),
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
                                    color: day == today ? C.primary : (k > 0 ? Colors.white.withValues(alpha: (.06 + k * .05).clamp(.06, .28)) : null),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text('$d',
                                      style: TextStyle(
                                          fontSize: Fs.micro,
                                          fontWeight: day == today ? FontWeight.w700 : FontWeight.w500,
                                          color: day == today ? C.onPrimary : (k > 0 ? C.text : C.faint))),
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
      decoration: wide ? sqBox(color: C.s3, r: R.lg) : BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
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
      if (wide) const Divider(height: 1, thickness: 1, color: C.lineSoft),
      Expanded(
        child: Column(children: [
          for (var w = 0; w < 6; w++)
            Expanded(
              child: Stack(fit: StackFit.expand, children: [Row(children: [
                if (s.weekNumbers)
                  Container(
                    width: 26,
                    padding: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: w < 5 ? C.lineSoft : Colors.transparent))),
                    child: Text('${isoWeek(DateTime(start.year, start.month, start.day + w * 7 + (8 - ws) % 7))}',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.xxs, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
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
                          }, label: tr('Change date', 'Cambiar fecha'));
                        },
                        builder: (ctx, cand, _) => GestureDetector(
                          onTap: wide ? () => setState(() => _selected = d) : null,
                          // En el móvil, tocar un día abre su carta desde la propia casilla.
                          onTapUp: wide
                              ? null
                              : (det) {
                                  setState(() => _selected = d);
                                  showDayCard(context, day: d, from: det.globalPosition, tasks: () => _on(AppState.instance, d), onOpenDay: () => setState(() {
                                    _focus = d;
                                    _mode = CalMode.day;
                                  }));
                                },
                          onDoubleTap: () => setState(() {
                            _selected = d;
                            _focus = d;
                            _mode = CalMode.day;
                          }),
                          child: Container(
                            decoration: !wide ? null : BoxDecoration(
                              color: !inMonth ? const Color(0x38000000) : (d.weekday >= 6 ? const Color(0x12000000) : Colors.transparent),
                              border: Border(
                                right: BorderSide(color: i < 6 ? C.lineSoft : Colors.transparent),
                                bottom: BorderSide(color: w < 5 ? C.lineSoft : Colors.transparent),
                              ),
                            ),
                            child: AnimatedContainer(
                            duration: Mo.fast,
                            curve: Mo.ease,
                            margin: EdgeInsets.all(wide ? 2 : 1),
                            padding: EdgeInsets.fromLTRB(wide ? 2 : 0, wide ? 2 : 0, wide ? 2 : 0, 0),
                            decoration: BoxDecoration(
                              color: cand.isNotEmpty ? C.active : (isSel && wide ? const Color(0x0BFFFFFF) : Colors.transparent),
                              borderRadius: BorderRadius.circular(wide ? 10 : 8),
                              border: Border.all(color: (isSel && wide) || cand.isNotEmpty ? const Color(0x1FFFFFFF) : Colors.transparent),
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: LayoutBuilder(builder: (context, box) {
                              final dot = wide ? 24.0 : (box.maxHeight - 10).clamp(18.0, 32.0);
                              final top = wide ? 0.0 : (box.maxHeight - dot - 10).clamp(0.0, 6.0);
                              return Column(crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
                              AnimatedContainer(
                                duration: Mo.fast,
                                height: dot,
                                width: dot,
                                margin: EdgeInsets.only(top: top, left: wide ? 2 : 0),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isToday ? tq.accent : (!wide && isSel ? const Color(0xFF2E2E2E) : Colors.transparent),
                                  borderRadius: BorderRadius.circular(dot / 2),
                                ),
                                child: Text('${d.day}',
                                    style: TextStyle(
                                        fontSize: wide ? Fs.xs : 15,
                                        fontWeight: isToday || isSel ? FontWeight.w700 : FontWeight.w500,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                        color: isToday ? onAccent(tq.accent) : (isSel ? C.text : (inMonth ? C.muted : C.dim)))),
                              ),
                              SizedBox(height: wide ? 3 : 2),
                              if (!wide)
                                Builder(builder: (_) {
                                  final colors = [
                                    for (final e in evs) Color(e.color),
                                    // Las tareas en gris: a 5 px el color de la lista no se distingue; los eventos sí guardan el suyo.
                                    for (final t in items) t.isOpen ? C.muted : C.ghost,
                                  ];
                                  return Flexible(child: ClipRect(child: SizedBox(
                                    height: 8,
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      for (final (j, c) in colors.take(3).indexed) ...[
                                        if (j > 0) const SizedBox(width: 3),
                                        Container(width: 5, height: 5, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                                      ],
                                    ]),
                                  )));
                                }),
                            ]);
                            }),
                          ),
                          ),
                        ),
                      ),
                    );
                  }),
              ]),
              if (wide)
                Padding(
                  padding: EdgeInsets.only(left: s.weekNumbers ? 26 : 0),
                  child: _WeekBars(
                    days: [for (var i = 0; i < 7; i++) DateTime(start.year, start.month, start.day + w * 7 + i)],
                    month: _focus.month,
                    tasksOn: (d) => _on(s, d),
                    onMore: (d) => setState(() {
                      _selected = d;
                      _focus = d;
                      _mode = CalMode.day;
                    }),
                  ),
                ),
              ]),
            ),
        ]),
      ),
    ]),
    );
    final selEvents = s.eventsOn(_selected);
    final selTasks = _on(s, _selected);
    final dayList = Container(
      decoration: wide ? sqBox(color: C.s3, r: R.lg, border: C.line) : BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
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
              Padding(
                padding: EdgeInsets.fromLTRB(Sp.sm, Sp.md, Sp.sm, Sp.md),
                child: Text(tr('Free day. Type below to add something.', 'Día libre. Escribe abajo para añadir algo.'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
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
    final n = selTasks.length + selEvents.length;
    void add() => showMQuickAdd(context, const Sel.smart(SmartList.inbox), day: _selected);
    final mDay = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MLabel(toBeginningOfSentenceCase(fmtDay(_selected, DateTime.now())), count: n == 0 ? null : n),
      if (n == 0)
        _MFree(label: tr('Free day. Tap to add something.', 'Día libre. Toca para apuntar algo.'), onTap: add)
      else
        ClipRRect(
          borderRadius: BorderRadius.circular(M.radius),
          child: ColoredBox(
            color: M.card,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final e in selEvents) _MEventRow(event: e),
                for (final t in [...selTasks.where((t) => t.shownOpen), ...selTasks.where((t) => !t.shownOpen)]) TaskTile(key: ValueKey(t.id), task: t, showDate: false),
              ]),
            ),
          ),
        ),
    ]);
    final pad = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, c) => ListView(
        padding: EdgeInsets.fromLTRB(M.side, 0, M.side, pad.bottom + 100),
        children: [
          SizedBox(height: min(340.0, max(280.0, c.maxHeight * .52)), child: grid),
          mDay,
        ],
      ),
    );
  }

  Widget _agenda(BuildContext context, AppState s, Tq tq) {
    final days = [for (var i = 0; i < 30; i++) addDays(_focus, i)];
    final any = days.any((d) => _agendaOn(s, d, _focus).isNotEmpty || s.eventsOn(d).isNotEmpty);
    if (!any) return EmptyState(icon: Ic.calendar, title: tr('Nothing in the next 30 days', 'Nada en los próximos 30 días'), subtitle: tr('Tasks with a date and your events will show up here.', 'Las tareas con fecha y tus eventos aparecerán aquí.'));
    return ListView(padding: const EdgeInsets.fromLTRB(Sp.xl - 4, 0, Sp.xl - 4, 100), children: [
      for (final d in days)
        if (_agendaOn(s, d, _focus).isNotEmpty || s.eventsOn(d).isNotEmpty) ...[
          SectionHeader(title: fmtDay(d, DateTime.now()), count: _agendaOn(s, d, _focus).length + s.eventsOn(d).length, color: d == dateOnly(DateTime.now()) ? C.text : null),
          for (final e in s.eventsOn(d)) _EventRow(event: e),
          for (final t in _agendaOn(s, d, _focus)) TaskTile(key: ValueKey(t.id), task: t, showDate: _spans(t)),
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

/// Lo de una semana del mes, colocado de una vez: lo que dura varios días es una sola barra que los cruza,
/// y lo que no cabe se cuenta en su día.
class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.days, this.month, required this.tasksOn, required this.onMore, this.untimed = false, this.top = 31});
  final List<DateTime> days;
  final int? month;

  /// Solo lo que no tiene hora: la fila de arriba de la semana.
  final bool untimed;
  final double top;
  final List<Task> Function(DateTime) tasksOn;
  final ValueChanged<DateTime> onMore;

  static const pitch = 23.0;

  /// Coloca cada cosa en su fila y devuelve también lo ocupado en cada día. Las barras largas solo se
  /// quedan con las [long] primeras filas: el resto cede el sitio a lo que toca ese día.
  static (List<_WeekBar>, List<Set<int>>) place(List<DateTime> days, List<Task> Function(DateTime) tasksOn, {bool untimed = false, int long = 2}) {
    final s = AppState.instance;
    final n = days.length;
    final first = days.first, last = days.last;
    final bars = <_WeekBar>[];
    final seen = <String>{};
    for (final (i, d) in days.indexed) {
      for (final e in s.eventsOn(d)) {
        if (untimed && !e.allDay) continue;
        if (!seen.add('e${e.id}')) continue;
        var to = i;
        while (to < n - 1 && s.eventsOn(days[to + 1]).any((x) => x.id == e.id)) {
          to++;
        }
        bars.add(_WeekBar(i, to, event: e));
      }
      for (final t in tasksOn(d)) {
        if (untimed && t.hasTime) continue;
        if (!seen.add('t${t.id}')) continue;
        final due = dateOnly(t.due!);
        final from = t.start == null ? due : dateOnly(t.start!);
        if (!t.isOpen || !from.isBefore(due)) {
          // Hecha, ya no ocupa todos sus días: se queda en el que vencía.
          if (due.isBefore(first) || due.isAfter(last)) continue;
          final at = calDays(first, due);
          bars.add(_WeekBar(at, at, task: t));
        } else {
          bars.add(_WeekBar(i, min(n - 1, calDays(first, due)), task: t, before: from.isBefore(first), after: due.isAfter(last)));
        }
      }
    }
    int rank(_WeekBar b) => b.to > b.from || b.before || b.after ? 0 : (b.event != null ? 1 : (b.task!.isOpen ? 2 : 3));
    final order = [for (var i = 0; i < bars.length; i++) i]
      ..sort((a, b) {
        final r = rank(bars[a]).compareTo(rank(bars[b]));
        if (r != 0) return r;
        final f = bars[a].from.compareTo(bars[b].from);
        if (f != 0) return f;
        final l = (bars[b].to - bars[b].from).compareTo(bars[a].to - bars[a].from);
        return l != 0 ? l : a.compareTo(b);
      });
    final taken = [for (var i = 0; i < n; i++) <int>{}];
    final longs = [for (final k in order) if (rank(bars[k]) == 0) k];
    final queue = [...longs.take(long), for (final k in order) if (rank(bars[k]) > 0) k, ...longs.skip(long)];
    for (final k in queue) {
      final b = bars[k];
      var lane = 0;
      while ([for (var c = b.from; c <= b.to; c++) c].any((c) => taken[c].contains(lane))) {
        lane++;
      }
      b.lane = lane;
      for (var c = b.from; c <= b.to; c++) {
        taken[c].add(lane);
      }
    }
    return (bars, taken);
  }

  @override
  Widget build(BuildContext context) {
    final n = days.length;
    return LayoutBuilder(builder: (context, box) {
      final cell = box.maxWidth / n;
      final cap = max(0, ((box.maxHeight - top) / pitch).floor());
      final (bars, taken) = place(days, tasksOn, untimed: untimed, long: max(1, (cap - 1) ~/ 2));
      final room = [for (final t in taken) t.isNotEmpty && t.reduce(max) >= cap ? cap - 1 : cap];
      final hidden = [for (var c = 0; c < n; c++) bars.where((b) => b.from <= c && b.to >= c && b.lane >= room[c]).length];
      // Una barra que no cabe en algún día se parte y sigue al otro lado.
      final pieces = [
        for (final b in bars)
          for (var c = b.from; c <= b.to; c++)
            if (b.lane < room[c] && (c == b.from || b.lane >= room[c - 1]))
              b.piece(c, () {
                var z = c;
                while (z < b.to && b.lane < room[z + 1]) {
                  z++;
                }
                return z;
              }()),
      ];
      return Stack(children: [
        for (final b in pieces)
          Positioned(
            left: b.from * cell + (b.before ? 0 : 5),
            width: (b.to - b.from + 1) * cell - (b.before ? 0 : 5) - (b.after ? 0 : 5),
            top: top + b.lane * pitch,
            height: 20,
            child: b.build(context, dim: month != null && days.sublist(b.from, b.to + 1).every((d) => d.month != month)),
          ),
        for (var c = 0; c < n; c++)
          if (hidden[c] > 0 && cap > 0)
            Positioned(
              left: c * cell + 5,
              width: cell - 10,
              top: top + (cap - 1) * pitch,
              height: 20,
              child: Hover(
                onTap: () => onMore(days[c]),
                r: R.xs,
                scale: 1,
                color: Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                builder: (h) => Align(
                  alignment: Alignment.centerLeft,
                  child: Text(tr('+${hidden[c]} more', '+${hidden[c]} más'), maxLines: 1, style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, color: h ? C.text : C.faint)),
                ),
              ),
            ),
      ]);
    });
  }
}

class _WeekBar {
  _WeekBar(this.from, this.to, {this.task, this.event, this.before = false, this.after = false});
  final int from;
  final int to;
  final Task? task;
  final CalEvent? event;

  /// Viene de la semana anterior o sigue en la siguiente: ese extremo va recto.
  final bool before;
  final bool after;
  int lane = 0;

  _WeekBar piece(int a, int z) => _WeekBar(a, z, task: task, event: event, before: before || a > from, after: after || z < to)..lane = lane;

  Widget build(BuildContext context, {required bool dim}) {
    final radius = BorderRadius.horizontal(left: Radius.circular(before ? 0 : R.xs), right: Radius.circular(after ? 0 : R.xs));
    final t = task;
    final e = event;
    Widget pill = Hover(
      onTap: () => e != null ? showEvent(context, e) : openTask(context, t!),
      r: R.xs,
      scale: 1,
      color: Colors.transparent,
      hoverColor: Colors.transparent,
      builder: (h) => e != null
          ? _Pill(color: Color(e.color), text: e.allDay ? e.title : '${fmtTime(e.start)} ${e.title}', tinted: true, hot: h, radius: radius)
          : _Pill(color: AppState.instance.colorOf(t!), text: t.hasTime ? '${fmtTime(t.due!)} ${t.title}' : t.title, done: !t.isOpen, hot: h, radius: radius),
    );
    if (dim) pill = Opacity(opacity: .5, child: pill);
    if (t == null) return pill;
    return Draggable<String>(
      data: t.id,
      feedback: Material(color: Colors.transparent, child: _CalChip(task: t, width: 160)),
      childWhenDragging: Opacity(opacity: .3, child: pill),
      child: pill,
    );
  }
}

/// Una línea del calendario. Las tareas van en gris con el punto de su lista; el tinte es de los eventos,
/// que son los compromisos.
class _Pill extends StatelessWidget {
  const _Pill({required this.color, required this.text, this.done = false, this.width, this.tinted = false, this.hot = false, this.radius});
  final Color color;
  final String text;
  final bool done;
  final double? width;
  final bool tinted;
  final bool hot;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Mo.fast,
        width: width,
        height: 20,
        margin: radius == null ? const EdgeInsets.only(bottom: 3) : EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: done ? (hot ? C.hover : Colors.transparent) : (tinted ? Color.alphaBlend(color.withValues(alpha: hot ? .32 : .22), C.s3) : (hot ? C.picked : C.s7)),
          borderRadius: radius ?? BorderRadius.circular(R.xs),
        ),
        child: Row(children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: done ? C.ghost : color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Expanded(
            child: DefaultTextStyle.merge(style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, height: 1.1, color: done ? C.faint : C.text2), child: StrikeText(text, struck: done, maxLines: 1, color: C.faint)),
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
          Text(event.allDay ? tr('All day', 'Todo el día') : '${fmtTime(event.start)} – ${fmtTime(event.end)}',
              style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
      );
}

class _MEventRow extends StatelessWidget {
  const _MEventRow({required this.event});
  final CalEvent event;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: () => showEvent(context, event),
        scale: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Sp.lg, 8, Sp.lg, 8),
            child: Row(children: [
              Container(width: 4, height: 30, decoration: BoxDecoration(color: Color(event.color), borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
                  Text(event.allDay ? tr('All day', 'Todo el día') : '${fmtTime(event.start)} – ${fmtTime(event.end)}',
                      maxLines: 1, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _MFree extends StatelessWidget {
  const _MFree({required this.onTap, this.label});
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: onTap,
        radius: 18,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: C.active, width: 1.2)),
          child: Row(children: [
            Expanded(child: Text(label ?? tr('Free', 'Libre'), style: const TextStyle(fontSize: Fs.md, color: C.dim, fontWeight: FontWeight.w500))),
            const Icon(Ic.plus, size: 17, color: C.dim),
          ]),
        ),
      );
}

class _EventBlock extends StatelessWidget {
  const _EventBlock({required this.event});
  final CalEvent event;

  @override
  Widget build(BuildContext context) {
    return _BlockFace(title: event.title, time: '${fmtTime(event.start)} – ${fmtTime(event.end)}', color: Color(event.color), tinted: true);
  }
}

/// La cara de un bloque: círculo si es tarea, punto si es evento. Con sitio, la hora baja a su línea.
class _BlockFace extends StatelessWidget {
  const _BlockFace({required this.title, required this.time, required this.color, this.done = false, this.ring = false, this.tinted = false});
  final String title;
  final String time;
  final Color color;
  final bool done;
  final bool ring;
  final bool tinted;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: done ? C.s4 : (tinted ? Color.alphaBlend(color.withValues(alpha: .22), C.s3) : C.s7),
          borderRadius: BorderRadius.circular(R.sm),
        ),
        child: LayoutBuilder(builder: (context, c) {
          final tall = c.maxHeight >= 44;
          final lines = tall ? max(1, ((c.maxHeight - 28) / 15).floor()).clamp(1, 4) : 1;
          return Padding(
            padding: EdgeInsets.fromLTRB(8, tall ? 7 : 0, 6, 0),
            child: Row(crossAxisAlignment: tall ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
              Padding(
                padding: EdgeInsets.only(top: tall ? 3 : 0),
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: ring && !done ? null : (done ? C.ghost : color), border: ring && !done ? Border.all(color: color, width: 1.5) : null),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: title, style: TextStyle(fontWeight: FontWeight.w500, color: done ? C.faint : C.text, decoration: done ? TextDecoration.lineThrough : null, decorationColor: C.faint)),
                    TextSpan(text: tall ? '\n$time' : '  $time', style: const TextStyle(fontSize: Fs.xxs, color: C.muted, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                  maxLines: tall ? lines + 1 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: Fs.xs, height: 1.3),
                ),
              ),
            ]),
          );
        }),
      );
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
        Text(tr('Unscheduled', 'Sin programar'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
        const SizedBox(height: 2),
        Text(tr('Drag them onto the grid to give them a time', 'Arrástralas a la rejilla para darles hora'), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
        if (planned > free && free > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr('Planned ${planned ~/ 60} h ${planned % 60} min, with ${free ~/ 60} h ${free % 60} min still free', 'Planificado ${planned ~/ 60} h ${planned % 60} min y quedan ${free ~/ 60} h ${free % 60} min libres'),
                style: const TextStyle(fontSize: Fs.xs, color: C.amber)),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: items.isEmpty
              ? Center(child: Text(tr('Everything has a time', 'Todo tiene hora'), style: TextStyle(color: C.faint, fontSize: Fs.sm)))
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
        if (t.due == null) AppState.instance.update(t, (t) => t.due = day, label: tr('Create task', 'Crear tarea'));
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

/// Un día por horas para poner al lado de una lista: se sueltan tareas encima y cogen hora.
class DayHours extends StatelessWidget {
  const DayHours({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return _TimeGrid(
      key: ValueKey(day),
      days: [day],
      bare: true,
      tasksOn: (d) => [
        for (final t in s.tasks.values)
          if (t.deletedAt == null && !t.isNote && !t.template && t.due != null && t.hasTime && dateOnly(t.due!) == d) t,
      ],
    );
  }
}

class _TimeGrid extends StatefulWidget {
  const _TimeGrid({super.key, required this.days, required this.tasksOn, this.bare = false});

  /// Sin la fila de arriba: solo las horas.
  final bool bare;
  final List<DateTime> days;
  final List<Task> Function(DateTime) tasksOn;

  @override
  State<_TimeGrid> createState() => _TimeGridState();
}

class _TimeGridState extends State<_TimeGrid> {
  static const hourH = 64.0;
  late final _scroll = ScrollController(initialScrollOffset: hourH * _firstHour);

  double get _firstHour {
    final now = DateTime.now();
    if (!widget.bare || widget.days.first != dateOnly(now)) return 7.5;
    return (now.hour - 2.0).clamp(0, 14);
  }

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
    final most = widget.days.fold<int>(0, (a, d) => max(a, s.eventsOn(d).where((e) => e.allDay).length + widget.tasksOn(d).where((t) => !t.hasTime).length));
    final phone = MediaQuery.sizeOf(context).width < 600 && widget.days.length > 3;
    final rows = phone ? 0 : _WeekBars.place(widget.days, widget.tasksOn, untimed: true).$2.fold<int>(0, (a, t) => max(a, t.isEmpty ? 0 : t.reduce(max) + 1));
    final allDayH = phone ? (most == 0 ? 6.0 : min(most, 4) * 8.0 + 6) : (rows == 0 ? 6.0 : min(rows, 4) * _WeekBars.pitch + 6);
    return Padding(padding: EdgeInsets.only(right: widget.days.length == 1 || phone ? 12 : 0), child: Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(width: 48),
        for (final d in widget.days)
          Expanded(
            child: Builder(builder: (context) {
              final isToday = d == today;
              return Column(children: [
                if (widget.days.length > 1 && phone) SizedBox(
                  height: 56,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(weekdayShort[d.weekday - 1], maxLines: 1, style: TextStyle(color: isToday ? C.text : C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: isToday ? tq.accent : Colors.transparent),
                      child: Text('${d.day}', style: TextStyle(fontSize: Fs.base, height: 1, fontWeight: isToday ? FontWeight.w700 : FontWeight.w500, color: isToday ? onAccent(tq.accent) : C.text2, fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                  ]),
                )
                else if (widget.days.length > 1) SizedBox(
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
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: isToday ? tq.accent : Colors.transparent),
                      child: Text('${d.day}',
                          style: TextStyle(
                            fontSize: Fs.md,
                            fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                            height: 1,
                            color: isToday ? onAccent(tq.accent) : C.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          )),
                    ),
                  ]),
                ),
                if (phone)
                  SizedBox(
                    height: allDayH,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final (color, open) in <(Color, VoidCallback)>[
                        for (final e in s.eventsOn(d).where((e) => e.allDay)) (Color(e.color), () => showEvent(context, e)),
                        for (final t in widget.tasksOn(d).where((t) => !t.hasTime)) (t.isOpen ? s.colorOf(t) : C.ghost, () => openTask(context, t)),
                      ].take(4))
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: open,
                          child: Padding(padding: const EdgeInsets.fromLTRB(4, 3, 4, 0), child: Container(height: 5, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)))),
                        ),
                    ]),
                  )
              ]);
            }),
          ),
      ]),
      if (!phone && !widget.bare)
        Padding(
          padding: const EdgeInsets.only(left: 48),
          child: SizedBox(height: allDayH, child: _WeekBars(days: widget.days, tasksOn: widget.tasksOn, untimed: true, top: 0, onMore: (d) => showDayCard(context, day: d, from: Offset.zero, tasks: () => widget.tasksOn(d), onOpenDay: () {}))),
        ),
      if (!widget.bare) Divider(color: tq.line),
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
                      child: Text(fmtHour(h), style: const TextStyle(fontSize: Fs.xxs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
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
                          final m = mins.clamp(0, 24 * 60 - 15);
                          t.due = DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
                          t.hasTime = true;
                          t.duration ??= 30;
                        }, label: tr('Move block', 'Mover bloque'));
                      },
                      builder: (_, cand, __) => GestureDetector(
                        onTapUp: (det) async {
                          final mins = ((det.localPosition.dy / hourH) * 60 / 30).floor() * 30;
                          final when = DateTime(d.year, d.month, d.day, mins ~/ 60, mins % 60);
                          await _newAt(context, when);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: cand.isNotEmpty ? tq.accent.withValues(alpha: .06) : Colors.transparent,
                          ),
                          child: Stack(children: [
                            const Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _HourDots(hourH)))),
                            if (d == today)
                              Positioned(
                                top: (now.hour + now.minute / 60) * hourH - 4,
                                left: 0,
                                right: 0,
                                child: Row(children: [
                                  Container(width: 8, height: 8, decoration: const BoxDecoration(color: C.text, shape: BoxShape.circle)),
                                  const Expanded(child: SizedBox(height: 1.5, child: ColoredBox(color: C.text))),
                                ]),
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
    ]));
  }

  Future<void> _newAt(BuildContext context, DateTime when) async {
    final c = TextEditingController();
    final r = await showSqDialog<String>(
      context,
      width: 400,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('New at ${fmtTime(when)}', 'Nuevo a las ${fmtTime(when)}'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.lg),
          Field(controller: c, hint: tr('Title', 'Título'), autofocus: true, onSubmit: (_) => Navigator.pop(ctx, 'task')),
          const SizedBox(height: Sp.xl),
          dialogActions(ctx, cancel: tr('Event', 'Evento'), ok: tr('Task', 'Tarea'), onCancel: () => Navigator.pop(ctx, 'event'), onOk: () => Navigator.pop(ctx, 'task')),
        ]),
      ),
    );
    final title = c.text.trim();
    c.dispose();
    if (!context.mounted) return;
    if (r == 'event') {
      await editEvent(context, start: when, title: title);
      return;
    }
    if (r != 'task' || title.isEmpty) return;
    final now = DateTime.now();
    AppState.instance.addTask(Task(
      id: newId(),
      title: title,
      due: when,
      hasTime: true,
      duration: 30,
      createdAt: now,
      updatedAt: now,
    ));
  }
}

/// Las horas en filas de puntos, con uno suelto en cada media.
class _HourDots extends CustomPainter {
  const _HourDots(this.hourH);
  final double hourH;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    final n = (size.width / 9).floor();
    final gap = size.width / max(1, n);
    for (var h = 1; h < 48; h++) {
      final full = h.isEven;
      p.color = full ? C.dim.withValues(alpha: .5) : C.dim.withValues(alpha: .22);
      for (var i = 0; i < n; i += full ? 1 : 4) {
        canvas.drawCircle(Offset((i + .5) * gap, h * hourH / 2), .9, p);
      }
    }
  }

  @override
  bool shouldRepaint(_HourDots o) => false;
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
    final t = widget.task;
    final c = s.colorOf(t);
    final body = _BlockFace(title: t.title, time: fmtTime(t.due!), color: c, done: !t.isOpen, ring: true);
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
              s.update(t, (t) => t.duration = ((t.duration ?? 30) + add).clamp(15, 12 * 60), label: tr('Change duration', 'Cambiar duración'));
            },
          ),
        ),
      ),
    ]);
  }
}

/// Carta de un día: sale desde la casilla tocada con un pequeño rebote, sobre el calendario desenfocado,
/// con lo que hay ese día (eventos y tareas) y dos salidas: apuntar algo o abrir el día entero.
Future<void> showDayCard(BuildContext context, {required DateTime day, required Offset from, required List<Task> Function() tasks, required VoidCallback onOpenDay}) {
  final size = MediaQuery.sizeOf(context);
  final origin = Alignment((from.dx / size.width) * 2 - 1, (from.dy / size.height) * 2 - 1);
  final calm = AppState.instance.reduceMotion;
  haptic(false);
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Close', 'Cerrar'),
    barrierColor: Colors.transparent,
    transitionDuration: calm ? Duration.zero : const Duration(milliseconds: 420),
    pageBuilder: (ctx, _, _) => _DayCard(day: day, tasks: tasks, onOpenDay: onOpenDay),
    transitionBuilder: (ctx, a, _, child) {
      final grow = CurvedAnimation(parent: a, curve: Mo.pop, reverseCurve: Mo.exit);
      final fade = CurvedAnimation(parent: a, curve: const Interval(0, .45, curve: Mo.ease), reverseCurve: Mo.exit);
      return Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: fade,
              builder: (_, _) => BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10 * fade.value, sigmaY: 10 * fade.value),
                child: ColoredBox(color: Colors.black.withValues(alpha: .45 * fade.value)),
              ),
            ),
          ),
        ),
        FadeTransition(
          opacity: fade,
          child: ScaleTransition(scale: Tween(begin: .35, end: 1.0).animate(grow), alignment: origin, child: child),
        ),
      ]);
    },
  );
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.tasks, required this.onOpenDay});
  final DateTime day;
  final List<Task> Function() tasks;
  final VoidCallback onOpenDay;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final today = dateOnly(DateTime.now());
    final name = day == today
        ? tr('Today', 'Hoy')
        : day == addDays(today, 1)
            ? tr('Tomorrow', 'Mañana')
            : toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(day));
    final named = day == today || day == addDays(today, 1);
    // Si el título ya es el día de la semana, debajo solo la fecha; si es «Hoy» o «Mañana», también el día.
    final date = DateFormat(named ? (Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d') : (Lang.es ? "d 'de' MMMM" : 'MMMM d'), Lang.code).format(day);
    void add() {
      Navigator.of(context).pop();
      showMQuickAdd(context, const Sel.smart(SmartList.inbox), day: day);
    }

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 440, maxHeight: size.height * .74),
            child: Material(
              color: M.card,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: AnimatedBuilder(
                animation: AppState.instance,
                builder: (context, _) {
                  final s = AppState.instance;
                  final evs = s.eventsOn(day);
                  final ts = tasks();
                  final open = ts.where((t) => t.isOpen).length;
                  final parts = [
                    if (open > 0) open == 1 ? tr('1 task', '1 tarea') : tr('$open tasks', '$open tareas'),
                    if (ts.length > open) tr('${ts.length - open} done', '${ts.length - open} hechas'),
                    if (evs.isNotEmpty) evs.length == 1 ? tr('1 event', '1 evento') : tr('${evs.length} events', '${evs.length} eventos'),
                  ];
                  final rows = <Widget>[
                    for (final e in evs) _MEventRow(event: e),
                    for (final t in ts) TaskTile(key: ValueKey('dc${t.id}'), task: t, showDate: false),
                  ];
                  return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 22, 16, 6),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(name, style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                            const SizedBox(height: 2),
                            Text(date, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
                          ]),
                        ),
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(99)),
                          child: Text(parts.isEmpty ? tr('Free', 'Libre') : '${ts.length + evs.length}',
                              style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: C.text2, fontFeatures: [FontFeature.tabularFigures()])),
                        ),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                      child: Text(parts.isEmpty ? tr('Nothing planned. A good day to get ahead.', 'Nada apuntado. Un buen día para adelantar.') : parts.join(' · '),
                          style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
                    ),
                    if (rows.isNotEmpty)
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          children: [for (final (i, r) in rows.indexed) Entrance(delay: Duration(milliseconds: 120 + min(i, 8) * 45), offset: 16, child: r)],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Row(children: [
                        Expanded(
                          child: Btn(tr('Open day', 'Ver el día'), icon: Ic.calendarDays, onTap: () {
                            Navigator.of(context).pop();
                            onOpenDay();
                          }),
                        ),
                        const SizedBox(width: Sp.sm),
                        Expanded(child: Btn(tr('Add', 'Apuntar'), icon: Ic.plus, primary: true, onTap: add)),
                      ]),
                    ),
                  ]);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
