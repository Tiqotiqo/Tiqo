import 'dart:math';
import '../../mobile/m_kit.dart' show MenuDots, MRound, MPress, M;
import 'dart:async';

import 'package:flutter/material.dart';

import '../motion/motion.dart' show FlowText;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/shell.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../habits/habits_view.dart';
import '../kit.dart';
import '../../app/theme.dart' show priorityColor;
import '../tasks/quick_add.dart';
import '../tasks/task_tile.dart';
import '../../app/icons.dart';
import '../review/day_review.dart';
import '../review/week_review.dart';
import '../../app/lang.dart';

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
        padding: EdgeInsets.fromLTRB(wide ? Sp.x2 - 2 : Sp.md, wide ? Sp.xl : Sp.md, wide ? Sp.xl - 4 : Sp.md, Sp.sm),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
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
                    style: TextStyle(fontSize: wide ? Fs.x2 + 4 : Fs.x2, fontWeight: FontWeight.w600, letterSpacing: -.6, height: 1.15, color: titleColor ?? C.text)),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: Fs.sm, fontWeight: FontWeight.w400)),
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
        r: R.sm,
        color: on ? C.s7 : C.s4,
        padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : Sp.md),
        builder: (h) => SizedBox(
          height: 32,
          width: label == null ? 32 : null,
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) Icon(icon, size: 16, color: on || h ? C.text : C.muted),
            if (icon != null && label != null) const SizedBox(width: 6),
            if (label != null) Text(label!, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w400, color: on || h ? C.text : C.text2)),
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
          top: 12,
          bottom: 56,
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
          _Summary(day: _day, open: [...overdue, ...open], done: done, habits: habits, isToday: isToday),
          const SizedBox(height: Sp.md),
        ],
        QuickAdd(sel: const Sel.smart(SmartList.inbox), day: _day, focusNode: nav.quickAddFocus),
        if (overdue.isNotEmpty) ...[
          const SizedBox(height: Sp.sm),
          SectionHeader(
            title: tr('Overdue', 'Vencidas'),
            count: overdue.length,
            color: C.red,
            trailing: Btn(tr('Move to today', 'Pasar a hoy'), ghost: true, dense: true, onTap: () => _moveOverdue(overdue, today)),
          ),
          for (final t in overdue) TaskTile(key: ValueKey('o${t.id}'), task: t, draggable: nav.wide),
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

class _Summary extends StatelessWidget {
  const _Summary({required this.day, required this.open, required this.done, required this.habits, required this.isToday});
  final DateTime day;
  final List<Task> open, done;
  final List<Habit> habits;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final total = open.length + done.length;
    final next = (open.where((t) => t.hasTime && (!isToday || t.due!.isAfter(now))).toList()..sort((a, b) => a.due!.compareTo(b.due!))).firstOrNull;
    final hDone = habits.where((h) => h.doneOn(day)).length;
    final focus = s.sessions.values.where((x) => dateOnly(x.start) == day).fold<int>(0, (a, x) => a + x.minutes);
    final cards = [
      _Stat(color: C.green, icon: Ic.circleCheck, label: tr('Done', 'Hechas'), value: '${done.length}/$total', progress: total == 0 ? 0 : done.length / total),
      _Stat(
        color: C.blue,
        icon: Ic.clock,
        label: tr('Next', 'Siguiente'),
        value: next == null ? tr('Free', 'Libre') : DateFormat('HH:mm').format(next.due!),
        sub: next?.title ?? tr('No more events today', 'Sin más citas hoy'),
        onTap: next == null ? null : () => Nav.instance.open(next.id),
      ),
      _Stat(color: C.sand, icon: Ic.flame, label: tr('Habits', 'Hábitos'), value: '$hDone/${habits.length}', progress: habits.isEmpty ? 0 : hDone / habits.length),
      _Stat(color: C.amber, icon: Ic.timer, label: 'Focus', value: focus < 60 ? '$focus min' : (focus % 60 == 0 ? '${focus ~/ 60} h' : '${focus ~/ 60} h ${focus % 60} min'), progress: focus / max(1, s.setting('focusGoal', 120)), onTap: () => Nav.instance.go(Dest.focus)),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 460 ? 4 : 2;
      final w = (c.maxWidth - Sp.sm * (cols - 1)) / cols;
      return Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [for (final x in cards) SizedBox(width: w, child: x)]);
    });
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.color, required this.icon, required this.label, required this.value, this.sub, this.progress, this.onTap});
  final Color color;
  final IconData icon;
  final String label, value;
  final String? sub;
  final double? progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.md,
        color: C.s3,
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md - 2, Sp.md, Sp.md - 2),
        builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: Sp.sm),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w400))),
          ]),
          const SizedBox(height: Sp.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: FlowText(value, style: const TextStyle(fontSize: Fs.lg + 2, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4, height: 1.1)),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 14,
            child: progress != null
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        height: 4,
                        width: double.infinity,
                        child: Stack(children: [
                          const Positioned.fill(child: ColoredBox(color: C.active)),
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: progress!.clamp(0, 1)),
                            duration: const Duration(milliseconds: 600),
                            curve: Mo.settle,
                            builder: (_, v, _) => FractionallySizedBox(widthFactor: v, heightFactor: 1, alignment: Alignment.centerLeft, child: ColoredBox(color: color)),
                          ),
                        ]),
                      ),
                    ),
                  )
                : Text(sub ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
          ),
        ]),
      );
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
                style: TextStyle(fontSize: Fs.xs - 1, fontWeight: FontWeight.w400, color: on ? C.muted : (weekend ? C.dim : C.faint)),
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
            Text(h.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: Fs.md,
                    fontWeight: FontWeight.w400,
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
