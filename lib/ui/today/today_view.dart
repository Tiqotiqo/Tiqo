import 'dart:math';
import '../../mobile/m_kit.dart' show MenuDots, MRound, MPress, M;
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/shell.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../calendar/calendar_view.dart' show DayHours;
import '../habits/habits_view.dart';
import '../kit.dart';
import '../../app/theme.dart' show priorityColor;
import '../tasks/quick_add.dart';
import '../tasks/task_tile.dart';
import 'day_sentence.dart';
import '../../app/icons.dart';
import '../review/day_review.dart';
import '../review/week_review.dart';
import '../../app/lang.dart';
import '../motion/motion.dart' show StrikeText;

class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const [], this.onMenu, this.titleColor});
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final VoidCallback? onMenu;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final wide = Nav.instance.wide;
    if (MediaQuery.sizeOf(context).width < 600) return PageHead(title: title, sub: subtitle, actions: actions, onMenu: onMenu);
    return DragArea(
      child: Padding(
        // Mismo margen a los dos lados que la lista de debajo, para que los botones acaben donde acaba el contenido.
        padding: EdgeInsets.fromLTRB(wide ? Sp.x2 - 2 : Sp.md, wide ? Sp.xl : Sp.md, wide ? Sp.x2 - 2 : Sp.md, Sp.sm),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (onMenu != null) ...[MenuDots(onTap: onMenu), const SizedBox(width: Sp.xs)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              AnimatedSwitcher(
                duration: Mo.base,
                switchInCurve: Mo.ease,
                layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
                child: Text(title,
                    key: ValueKey(title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.15, color: titleColor ?? C.text)),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
                ),
            ]),
          ),
          // Los botones (32 px) se centran con la línea del título, no con título y fecha juntos.
          if (actions.isNotEmpty) ...[const SizedBox(width: Sp.md), Padding(padding: const EdgeInsets.only(top: (Fs.x3 * 1.15 - 32) / 2), child: Row(mainAxisSize: MainAxisSize.min, children: actions))],
        ]),
      ),
    );
  }
}

class SoftButton extends StatelessWidget {
  const SoftButton({super.key, this.icon, this.label, required this.onTap, this.on = false, this.tooltip});
  final IconData? icon;
  final String? label;
  final VoidCallback? onTap;
  final bool on;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 600) {
      if (label == null && icon != null) return MRound(icon!, tip: tooltip, onTap: onTap, fill: on ? M.card2 : null);
      return MPress(
        onTap: onTap,
        radius: 20,
        scale: .95,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: on ? M.card2 : M.card, borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 17, color: C.text2), const SizedBox(width: 6)],
            Text(label!, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2)),
          ]),
        ),
      );
    }
    final w = Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Hover(
        onTap: onTap,
        r: R.pill,
        color: on ? C.picked : C.s4,
        padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : Sp.md),
        builder: (h) => SizedBox(
          height: 32,
          width: label == null ? 32 : null,
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) Icon(icon, size: 16, color: on || h ? C.text : C.muted),
            if (icon != null && label != null) const SizedBox(width: 6),
            if (label != null) Text(label!, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: on || h ? C.text : C.text2)),
          ]),
        ),
      ),
    );
    return tooltip == null ? w : Tooltip(message: tooltip!, child: w);
  }
}

class TodayView extends StatefulWidget {
  const TodayView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<TodayView> createState() => _TodayViewState();
}

class _TodayViewState extends State<TodayView> {
  DateTime _day = dateOnly(DateTime.now());
  DateTime _stripStart = dateOnly(DateTime.now());
  final _strip = ScrollController();

  DateTime _today = dateOnly(DateTime.now());
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    _armMidnight();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _strip.dispose();
    super.dispose();
  }

  void _armMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {});
      _armMidnight();
    });
  }

  void _rollDay(DateTime today) {
    if (today == _today) return;
    if (_day == _today) _day = today;
    if (_stripStart == _today) _stripStart = today;
    _today = today;
  }

  void _setDay(DateTime d) {
    var reset = false;
    setState(() {
      _day = dateOnly(d);
      if (_day.isBefore(_stripStart) || _day.isAfter(addDays(_stripStart, 20))) {
        _stripStart = _day;
        reset = true;
      }
    });
    if (reset && _strip.hasClients) _strip.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final nav = Nav.instance;
    final now = DateTime.now();
    final today = dateOnly(now);
    _rollDay(today);
    final isToday = _day == today;
    final all = s.tasks.values.where((t) => t.deletedAt == null && !t.isNote && (t.parentId == null || !s.tasks.containsKey(t.parentId)));
    final dayTasks = all.where((t) => t.deletedAt == null && t.due != null && dateOnly(t.due!) == _day).toList()..sort(s.compareFor(SortBy.smart));
    final overdue = isToday ? (all.where((t) => t.shownOpen && (t.isOverdue(now) || !t.isOpen && dateOnly(t.due!).isBefore(today)) && dateOnly(t.due!) != today).toList()..sort(s.compareFor(SortBy.date))) : <Task>[];
    final open = dayTasks.where((t) => t.shownOpen).toList();
    final done = dayTasks.where((t) => !t.shownOpen).toList();
    final habits = s.habits.values.where((h) => !h.archived && h.scheduledOn(_day)).toList()..sort((a, b) => a.order.compareTo(b.order));
    final side = nav.wide ? Sp.x2 - 2 : Sp.md;
    final busy = <DateTime>{
      for (final t in s.tasks.values)
        if (t.isOpen && !t.isNote && t.due != null) dateOnly(t.due!),
    };

    final title = isToday
        ? tr('Today', 'Hoy')
        : _day == addDays(today, 1)
            ? tr('Tomorrow', 'Mañana')
            : toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(_day));

    final studio = nav.wide && s.setting('layout', 'studio') == 'studio';
    final topBlock = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHeader(
        title: title,
        subtitle: toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE, d 'de' MMMM" : "EEEE, MMMM d", Lang.code).format(_day)),
        onMenu: widget.onMenu,
        actions: [
          Builder(
            builder: (bc) => SoftButton(
              icon: Ic.slidersHorizontal,
              tooltip: tr('Today options', 'Opciones de Hoy'),
              onTap: () => _options(bc, overdue, today),
            ),
          ),
          SoftButton(icon: Ic.listChecks, tooltip: tr('Daily review', 'Repaso del día'), onTap: () => showDayReview(context)),
          if (!isToday) SoftButton(label: tr('Today', 'Hoy'), onTap: () => _setDay(today)),
          SoftButton(icon: Ic.chevronLeft, tooltip: tr('Previous day', 'Día anterior'), onTap: () => _setDay(addDays(_day, -1))),
          SoftButton(icon: Ic.chevronRight, tooltip: tr('Next day', 'Día siguiente'), onTap: () => _setDay(addDays(_day, 1))),
        ],
      ),
      const SizedBox(height: Sp.xs),
      SizedBox(
        height: 64,
        child: EdgeFade(
          horizontal: true,
          top: 40,
          bottom: 132,
          child: ListView.builder(
            controller: _strip,
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: side - 3),
            itemCount: 60,
            itemBuilder: (_, i) => _DayCell(
              day: addDays(_stripStart, i),
              today: today,
              selected: _day,
              has: busy.contains(addDays(_stripStart, i)),
              onTap: _setDay,
            ),
          ),
        ),
      ),
    ]);

    final group = s.setting<String>('todayGroup', 'none');
    final showHabits = s.setting('todayHabits', true);

    final listBlock = EdgeFade(
      child: ListView(shrinkWrap: studio, padding: EdgeInsets.fromLTRB(side, Sp.lg, side, studio ? Sp.xl : 120), children: [
        if (s.setting('todaySummary', true)) ...[
          _Summary(day: _day, open: open, overdue: overdue, done: done, habits: habits),
          const SizedBox(height: Sp.md),
        ],
        QuickAdd(sel: const Sel.smart(SmartList.inbox), day: _day, focusNode: nav.quickAddFocus),
        if (overdue.isNotEmpty) ...[
          const SizedBox(height: Sp.sm),
          SectionHeader(
            title: tr('Overdue', 'Vencidas'),
            count: overdue.length,
            trailing: Btn(tr('Move to today', 'Pasar a hoy'), ghost: true, dense: true, onTap: () => _moveOverdue(overdue, today)),
          ),
          for (final t in overdue) TaskTile(key: ValueKey('o${t.id}'), task: t, calm: true, draggable: nav.wide),
        ],
        if (open.isNotEmpty)
          for (final (label, color, items) in _groups(open, group, s)) ...[
            const SizedBox(height: Sp.sm),
            SectionHeader(title: label ?? (isToday ? tr('For today', 'Para hoy') : tr('This day', 'Este día')), count: items.length, color: color),
            for (var i = 0; i < items.length; i++)
              Entrance(
                key: ValueKey(items[i].id),
                delay: Duration(milliseconds: i.clamp(0, 8) * 18),
                child: TaskTile(task: items[i], showDate: false, showList: group != 'list', draggable: nav.wide),
              ),
          ],
        if (open.isEmpty && overdue.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Sp.xl),
            child: EmptyState(
              icon: Ic.sun,
              title: isToday ? tr('Clear day', 'Día despejado') : tr('Nothing for this day', 'Nada para este día'),
              subtitle: touchUI(context) ? tr('Tap + to add a task to this day.', 'Pulsa + para añadir una tarea a este día.') : tr('Type a task above or drag one onto this date in the day strip.', 'Escribe arriba una tarea o arrastra una a esta fecha en la tira de días.'),
            ),
          ),
        if (habits.isNotEmpty && showHabits && destOn(Dest.habits)) ...[
          const SizedBox(height: Sp.md),
          SectionHeader(title: tr('Habits', 'Hábitos'), count: habits.length, trailing: Btn(tr('See all', 'Ver todos'), ghost: true, dense: true, onTap: () => nav.go(Dest.habits))),
          for (final h in habits) HabitRow(key: ValueKey('h${h.id}'), habit: h, day: _day),
        ],
        if (done.isNotEmpty && s.showCompleted) ...[
          const SizedBox(height: Sp.md),
          SectionHeader(title: tr('Done', 'Hechas'), count: done.length),
          for (final t in done) TaskTile(key: ValueKey(t.id), task: t, showDate: false),
        ],
      ]),
    );

    final list = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 820),
      child: Padding(
        padding: EdgeInsets.only(top: studio && !nav.wide ? Sp.md : 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          topBlock,
          Expanded(child: listBlock),
        ]),
      ),
    );
    return LayoutBuilder(builder: (context, c) {
      if (!nav.wide || c.maxWidth < 960 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.6)) return Center(child: list);
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: Align(alignment: Alignment.topLeft, child: list)),
        SizedBox(width: (c.maxWidth * .36).clamp(340, 460), child: _Hours(day: _day)),
      ]);
    });
  }

  void _moveOverdue(List<Task> overdue, DateTime today) {
    final s = AppState.instance;
    s.batch(tr('Move to today', 'Pasar a hoy'), overdue, (t) {
      final d = t.due!;
      t.due = DateTime(today.year, today.month, today.day, d.hour, d.minute);
    });
    toast(context, tr('${overdue.length} moved to today', '${overdue.length} pasadas a hoy'), undo: true);
  }

  Future<void> _options(BuildContext bc, List<Task> overdue, DateTime today) async {
    final s = AppState.instance;
    final box = bc.findRenderObject() as RenderBox;
    final g = s.setting<String>('todayGroup', 'none');
    String mark(bool on) => on ? '  ✓' : '';
    final v = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height + 4)), [
      MenuOpt('g:none', tr('No grouping${mark(g == 'none')}', 'Sin agrupar${mark(g == 'none')}'), icon: Ic.listChecks),
      MenuOpt('g:part', tr('By time of day${mark(g == 'part')}', 'Por momento del día${mark(g == 'part')}'), icon: Ic.sun),
      MenuOpt('g:list', tr('By list${mark(g == 'list')}', 'Por lista${mark(g == 'list')}'), icon: Ic.list),
      MenuOpt('g:priority', tr('By priority${mark(g == 'priority')}', 'Por prioridad${mark(g == 'priority')}'), icon: Ic.flag),
      MenuOpt('habits', tr('${s.setting('todayHabits', true) ? 'Hide' : 'Show'} habits', '${s.setting('todayHabits', true) ? 'Ocultar' : 'Mostrar'} hábitos'), icon: Ic.flame, divider: true),
      MenuOpt('done', tr('${s.showCompleted ? 'Hide' : 'Show'} completed', '${s.showCompleted ? tr('Hide', 'Ocultar') : tr('Show', 'Mostrar')} hechas'), icon: Ic.circleCheck),
      MenuOpt('plan', tr('Fit tasks into free slots', 'Colocar tareas en huecos libres'), icon: Ic.magic, divider: true),
      if (overdue.isNotEmpty) MenuOpt('overdue', tr('Move overdue to today', 'Pasar vencidas a hoy'), icon: Ic.rotateCcw),
      MenuOpt('review', tr('Daily review', 'Repaso del día'), icon: Ic.listChecks),
      MenuOpt('week', tr('Weekly review', 'Repaso de la semana'), icon: Ic.calendarDays),
    ]);
    if (v == null || !mounted) return;
    if (v.startsWith('g:')) s.setSetting('todayGroup', v.substring(2));
    if (v == 'habits') s.setSetting('todayHabits', !s.setting('todayHabits', true));
    if (v == 'done') s.setSetting('showCompleted', !s.showCompleted);
    if (v == 'plan') {
      final n = s.autoSchedule(_day);
      toast(context, n == 0 ? tr('Nothing to fit that day', 'Nada que colocar ese día') : '$n ${n == 1 ? tr('task placed', 'tarea colocada') : tr('tasks placed', 'tareas colocadas')}', undo: n > 0);
    }
    if (v == 'overdue') _moveOverdue(overdue, today);
    if (v == 'review') showDayReview(context);
    if (v == 'week') showWeekReview(context);
  }

  List<(String?, Color?, List<Task>)> _groups(List<Task> open, String mode, AppState s) {
    switch (mode) {
      case 'part':
        final parts = <(String, Color, bool Function(Task))>[
          (tr('Morning', 'Mañana'), C.amber, (t) => t.hasTime && t.due!.hour < 12),
          (tr('Afternoon', 'Tarde'), C.sand, (t) => t.hasTime && t.due!.hour >= 12 && t.due!.hour < 20),
          (tr('Evening', 'Noche'), C.violet, (t) => t.hasTime && t.due!.hour >= 20),
          (tr('Anytime', 'Cuando sea'), C.slate, (t) => !t.hasTime),
        ];
        return [
          for (final (n, c, f) in parts)
            if (open.any(f)) (n, c, open.where(f).toList()),
        ];
      case 'list':
        final by = <String, List<Task>>{};
        for (final t in open) {
          by.putIfAbsent(t.listId ?? '', () => []).add(t);
        }
        return [
          for (final e in by.entries) (s.lists[e.key]?.name ?? tr('Inbox', 'Bandeja de entrada'), s.lists[e.key] == null ? null : Color(s.lists[e.key]!.color), e.value),
        ];
      case 'priority':
        return [
          for (final p in [Priority.high, Priority.medium, Priority.low, Priority.none])
            if (open.any((t) => t.priority == p))
              (
                switch (p) {
                  Priority.high => tr('High', 'Alta'),
                  Priority.medium => tr('Medium', 'Media'),
                  Priority.low => tr('Low', 'Baja'),
                  Priority.none => tr('No priority', 'Sin prioridad'),
                },
                p == Priority.none ? null : priorityColor(p, C.faint),
                open.where((t) => t.priority == p).toList(),
              ),
        ];
    }
    return [(null, null, open)];
  }
}

/// El día por horas, al lado de la lista. Arrastrar una tarea hasta aquí le pone hora.
class _Hours extends StatelessWidget {
  const _Hours({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final free = s.freeSlots(day).fold<int>(0, (a, x) => a + x.$2.difference(x.$1).inMinutes);
    final h = free ~/ 60;
    return Container(
      margin: const EdgeInsets.all(Sp.md),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: C.s1, borderRadius: BorderRadius.circular(R.xl - Sp.md / 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('By the hour', 'Por horas'), style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
                const SizedBox(height: 1),
                Text(h > 0 ? tr('$h h free. Drag a task here to give it a time', '$h h libres. Arrastra una tarea y le pones hora') : tr('Drag a task here to give it a time', 'Arrastra una tarea y le pones hora'),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ]),
            ),
            IconBtn(Ic.magic, tip: tr('Fit tasks into free slots', 'Colocar tareas en huecos libres'), iconSize: 16, onTap: () {
              final n = s.autoSchedule(day);
              toast(context, n == 0 ? tr('Nothing to fit that day', 'Nada que colocar ese día') : '$n ${n == 1 ? tr('task placed', 'tarea colocada') : tr('tasks placed', 'tareas colocadas')}', undo: n > 0);
            }),
          ]),
        ),
        Expanded(child: EdgeFade(child: DayHours(day: day))),
      ]),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.day, required this.open, required this.overdue, required this.done, required this.habits});
  final DateTime day;
  final List<Task> open, overdue, done;
  final List<Habit> habits;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final label = day == today
        ? tr('Today', 'Hoy')
        : day == addDays(today, 1)
            ? tr('Tomorrow', 'Mañana')
            : day == addDays(today, -1)
                ? tr('Yesterday', 'Ayer')
                : toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(day));
    final focus = s.sessions.values.where((x) => dateOnly(x.start) == day).fold<int>(0, (a, x) => a + x.minutes);
    return Padding(
      padding: EdgeInsets.zero,
      child: DaySentence(
        day: day,
        today: today,
        now: now,
        label: label,
        open: open,
        done: done.length,
        overdue: day == today ? overdue : const [],
        habits: habits,
        habitsDone: habits.where((h) => h.doneOn(day)).length,
        focus: focus,
        onOverdue: () => Nav.instance.select(const Sel.smart(SmartList.all)),
        onHabits: () => Nav.instance.go(Dest.habits),
      ),
    );
  }
}

class _DayCell extends StatefulWidget {
  const _DayCell({required this.day, required this.today, required this.selected, required this.onTap, this.has = false});
  final DateTime day;
  final bool has;
  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onTap;

  @override
  State<_DayCell> createState() => _DayCellState();
}

class _DayCellState extends State<_DayCell> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final d = widget.day;
    final on = d == widget.selected;
    final isToday = d == widget.today;
    final has = widget.has;
    final weekend = d.weekday >= 6;
    return DragTarget<String>(
      onAcceptWithDetails: (det) {
        final t = s.tasks[det.data];
        if (t == null) return;
        haptic(true);
        s.update(t, (t) {
          final o = t.due;
          t.due = o != null && t.hasTime ? DateTime(d.year, d.month, d.day, o.hour, o.minute) : d;
        }, label: tr('Change date', 'Cambiar fecha'));
      },
      builder: (ctx, cand, _) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: Pressable(
          onTap: () => widget.onTap(d),
          child: AnimatedContainer(
            duration: Mo.fast,
            curve: Mo.ease,
            width: 46,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: on ? C.s7 : (cand.isNotEmpty ? C.active : (_h ? C.hover : Colors.transparent)),
              borderRadius: BorderRadius.circular(R.md),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(
                toBeginningOfSentenceCase(DateFormat('E', Lang.code).format(d).replaceAll('.', '')),
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: TextStyle(fontSize: Fs.xs - 1, fontWeight: FontWeight.w500, color: on ? C.muted : (weekend ? C.dim : C.faint)),
              ),
              const SizedBox(height: 2),
              Text('${d.day}',
                  style: TextStyle(
                      fontSize: Fs.lg + 1,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w600,
                      height: 1.1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: on || isToday ? C.text : C.text2)),
              const SizedBox(height: 4),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(color: isToday ? C.red : (has ? (on ? C.text2 : C.dim) : Colors.transparent), shape: BoxShape.circle),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class HabitRow extends StatelessWidget {
  const HabitRow({super.key, required this.habit, required this.day});
  final Habit habit;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final h = habit;
    final count = h.countOn(day);
    final done = h.doneOn(day);
    final streak = h.currentStreak(dateOnly(DateTime.now()));
    final meta = <String>[
      h.weekdays.isEmpty ? tr('Daily', 'Diario') : tr('${h.weekdays.length} days/wk', '${h.weekdays.length} días/sem'),
      if (h.goal > 1) '$count/${h.goal}${h.unit.isEmpty ? '' : ' ${h.unit}'}',
      '${(h.rate(DateTime.now()) * 100).round()} %',
    ];
    return Hover(
      onTap: () {
        HabitNav.open.value = h.id;
        Nav.instance.go(Dest.habits);
      },
      r: R.sm,
      padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.md, Sp.sm),
      builder: (_) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        CheckBurst(
          checked: done,
          color: h.colorValue,
          fill: h.colorValue,
          half: count > 0 && !done,
          size: 21,
          onTap: () => s.habitTap(h, day),
        ),
        const SizedBox(width: Sp.xs),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            DefaultTextStyle.merge(style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: done ? C.faint : C.text), child: StrikeText(h.name, struck: done, maxLines: 1, color: C.faint)),
            const SizedBox(height: 2),
            Text(meta.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
        if (streak > 0) ...[
          const SizedBox(width: Sp.sm),
          const Icon(Ic.flame, size: 14, color: C.text2),
          const SizedBox(width: 3),
          Text('$streak', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ]),
    );
  }
}
