import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/shell.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../habits/habits_view.dart';
import '../kit.dart';
import '../tasks/quick_add.dart';
import '../tasks/task_tile.dart';
import '../../app/icons.dart';
import '../review/day_review.dart';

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
    return DragArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(wide ? Sp.x2 - 2 : Sp.md, wide ? Sp.xl : Sp.md, wide ? Sp.xl - 4 : Sp.md, Sp.sm),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (onMenu != null) ...[IconBtn(Ic.menu, onTap: onMenu), const SizedBox(width: Sp.xs)],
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
                    style: TextStyle(fontSize: wide ? Fs.x2 + 4 : Fs.x2, fontWeight: FontWeight.w600, letterSpacing: -.6, height: 1.15, color: titleColor ?? C.text)),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
                ),
            ]),
          ),
          if (actions.isNotEmpty) ...[const SizedBox(width: Sp.md), Row(mainAxisSize: MainAxisSize.min, children: actions)],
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
    final w = Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Hover(
        onTap: onTap,
        r: R.sm,
        color: on ? C.s7 : C.s4,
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

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
  }

  void _setDay(DateTime d) {
    setState(() {
      _day = dateOnly(d);
      if (_day.isBefore(_stripStart) || _day.isAfter(_stripStart.add(const Duration(days: 20)))) _stripStart = _day;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final nav = Nav.instance;
    final now = DateTime.now();
    final today = dateOnly(now);
    final isToday = _day == today;
    final all = s.tasks.values.where((t) => t.deletedAt == null && !t.isNote && t.parentId == null || (t.parentId != null && !s.tasks.containsKey(t.parentId)));
    final dayTasks = all.where((t) => t.deletedAt == null && t.due != null && dateOnly(t.due!) == _day).toList()..sort(s.compareFor(SortBy.smart));
    final overdue = isToday ? (all.where((t) => t.isOpen && t.isOverdue(now) && dateOnly(t.due!) != today).toList()..sort(s.compareFor(SortBy.date))) : <Task>[];
    final open = dayTasks.where((t) => t.isOpen).toList();
    final done = dayTasks.where((t) => !t.isOpen).toList();
    final habits = s.habits.values.where((h) => !h.archived && h.scheduledOn(_day)).toList()..sort((a, b) => a.order.compareTo(b.order));
    final habitsLeft = habits.where((h) => !h.doneOn(_day)).length;
    final timed = open.where((t) => t.hasTime).length;
    final side = nav.wide ? Sp.x2 - 2 : Sp.md;

    final parts = <String>[
      if (open.isNotEmpty) '${open.length} ${open.length == 1 ? 'tarea' : 'tareas'}${timed > 0 ? ' ($timed con hora)' : ''}',
      if (habitsLeft > 0) '$habitsLeft ${habitsLeft == 1 ? 'hábito' : 'hábitos'}',
    ];

    final title = isToday
        ? 'Hoy'
        : _day == today.add(const Duration(days: 1))
            ? 'Mañana'
            : toBeginningOfSentenceCase(DateFormat('EEEE', 'es').format(_day));

    final studio = nav.wide && s.setting('layout', 'studio') == 'studio';
    final topBlock = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHeader(
        title: title,
        subtitle: toBeginningOfSentenceCase(DateFormat("EEEE, d 'de' MMMM", 'es').format(_day)),
        onMenu: widget.onMenu,
        actions: [
          SoftButton(icon: Ic.listChecks, tooltip: 'Repaso del día', onTap: () => showDayReview(context)),
          if (!isToday) SoftButton(label: 'Hoy', onTap: () => _setDay(today)),
          SoftButton(icon: Ic.chevronLeft, tooltip: 'Día anterior', onTap: () => _setDay(_day.subtract(const Duration(days: 1)))),
          SoftButton(icon: Ic.chevronRight, tooltip: 'Día siguiente', onTap: () => _setDay(_day.add(const Duration(days: 1)))),
        ],
      ),
      const SizedBox(height: Sp.xs),
      SizedBox(
        height: 64,
        child: EdgeFade(
          top: 0,
          bottom: 0,
          child: ListView.builder(
            controller: _strip,
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: side - 3),
            itemCount: 60,
            itemBuilder: (_, i) => _DayCell(
              day: _stripStart.add(Duration(days: i)),
              today: today,
              selected: _day,
              onTap: _setDay,
            ),
          ),
        ),
      ),
    ]);

    final listBlock = EdgeFade(
      child: ListView(shrinkWrap: studio, padding: EdgeInsets.fromLTRB(side, Sp.lg, side, studio ? Sp.xl : 120), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.md),
          child: Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, height: 1.45),
              children: [
                TextSpan(text: isToday ? '${greeting(now)}. ' : ''),
                if (parts.isEmpty && overdue.isEmpty) TextSpan(text: isToday ? 'Día despejado, disfrútalo.' : 'Nada planeado para este día.'),
                if (parts.isNotEmpty) ...[
                  TextSpan(text: isToday ? 'Tienes ' : 'Ese día tienes '),
                  TextSpan(text: parts.join(' y '), style: const TextStyle(color: C.text)),
                  const TextSpan(text: '.'),
                ],
                if (overdue.isNotEmpty) ...[
                  const TextSpan(text: ' '),
                  TextSpan(text: '${overdue.length} ${overdue.length == 1 ? 'vencida' : 'vencidas'}', style: const TextStyle(color: C.red)),
                  const TextSpan(text: ' de otros días.'),
                ],
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        QuickAdd(sel: const Sel.smart(SmartList.inbox), day: _day, focusNode: nav.quickAddFocus),
        if (overdue.isNotEmpty) ...[
          const SizedBox(height: Sp.sm),
          SectionHeader(
            title: 'Vencidas',
            count: overdue.length,
            color: C.red,
            trailing: Btn('Pasar a hoy', ghost: true, dense: true, onTap: () {
              s.batch('Pasar a hoy', overdue, (t) {
                final d = t.due!;
                t.due = DateTime(today.year, today.month, today.day, d.hour, d.minute);
              });
              toast(context, '${overdue.length} pasadas a hoy', undo: true);
            }),
          ),
          for (final t in overdue) TaskTile(key: ValueKey('o${t.id}'), task: t, draggable: nav.wide),
        ],
        if (open.isNotEmpty) ...[
          const SizedBox(height: Sp.sm),
          SectionHeader(title: isToday ? 'Para hoy' : 'Este día', count: open.length),
          for (var i = 0; i < open.length; i++)
            Entrance(
              key: ValueKey(open[i].id),
              delay: Duration(milliseconds: i.clamp(0, 8) * 18),
              child: TaskTile(task: open[i], showDate: false, draggable: nav.wide),
            ),
        ],
        if (open.isEmpty && overdue.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Sp.x2),
            child: EmptyState(icon: Ic.sun, title: 'Nada para este día', subtitle: 'Escribe arriba una tarea o arrastra una a esta fecha en la tira de días.'),
          ),
        if (habits.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          SectionHeader(title: 'Hábitos', count: habits.length, trailing: Btn('Ver todos', ghost: true, dense: true, onTap: () => nav.go(Dest.habits))),
          for (final h in habits) HabitRow(key: ValueKey('h${h.id}'), habit: h, day: _day),
        ],
        if (done.isNotEmpty && s.showCompleted) ...[
          const SizedBox(height: Sp.md),
          SectionHeader(title: 'Hechas', count: done.length),
          for (final t in done) TaskTile(key: ValueKey(t.id), task: t, showDate: false),
        ],
      ]),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: EdgeInsets.only(top: studio ? Sp.md : 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            topBlock,
            Expanded(child: listBlock),
          ]),
        ),
      ),
    );
  }
}

class _DayCell extends StatefulWidget {
  const _DayCell({required this.day, required this.today, required this.selected, required this.onTap});
  final DateTime day;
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
    final has = s.tasks.values.any((t) => t.isOpen && t.due != null && dateOnly(t.due!) == d && !t.isNote);
    final weekend = d.weekday >= 6;
    return DragTarget<String>(
      onAcceptWithDetails: (det) {
        final t = s.tasks[det.data];
        if (t == null) return;
        haptic(true);
        s.update(t, (t) {
          final o = t.due;
          t.due = o != null && t.hasTime ? DateTime(d.year, d.month, d.day, o.hour, o.minute) : d;
        }, label: 'Cambiar fecha');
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
                toBeginningOfSentenceCase(DateFormat('E', 'es').format(d).replaceAll('.', '')),
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: TextStyle(fontSize: Fs.xs - 1, fontWeight: FontWeight.w500, color: on ? C.muted : (weekend ? C.dim : C.faint)),
              ),
              const SizedBox(height: 2),
              Text('${d.day}',
                  style: TextStyle(
                      fontSize: Fs.lg + 1,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: isToday ? C.amber : (on ? C.text : C.text2))),
              const SizedBox(height: 4),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(color: has ? (on ? C.text2 : C.dim) : Colors.transparent, shape: BoxShape.circle),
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
      h.weekdays.isEmpty ? 'Diario' : '${h.weekdays.length} días/sem',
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
            Text(h.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: Fs.md,
                    fontWeight: FontWeight.w500,
                    color: done ? C.faint : C.text,
                    decoration: done ? TextDecoration.lineThrough : null,
                    decorationColor: C.faint)),
            const SizedBox(height: 2),
            Text(meta.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
        if (streak > 0) ...[
          const SizedBox(width: Sp.sm),
          const Icon(Ic.flame, size: 14, color: C.amber),
          const SizedBox(width: 3),
          Text('$streak', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.amber, fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ]),
    );
  }
}
