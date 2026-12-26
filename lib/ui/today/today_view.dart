import 'dart:math';
import '../../mobile/m_kit.dart' show MenuDots, MRound, MPress, M;
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/native/glass.dart' show WindowGlass;
import '../../app/nav.dart';
import '../../app/shell.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../dust.dart' show Leave;
import '../calendar/calendar_view.dart' show DayHours;
import '../habits/habits_view.dart';
import '../home/start_card.dart';
import '../kit.dart';
import '../../app/theme.dart' show priorityColor;
import '../tasks/quick_add.dart';
import '../tasks/task_tile.dart';
import 'day_sentence.dart';
import 'day_strip.dart';
import '../../app/icons.dart';
import '../review/day_review.dart';
import '../review/week_review.dart';
import '../../app/lang.dart';
import '../motion/motion.dart' show StrikeText;
import 'day_empty.dart';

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
                  child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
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
        radius: M.tap / 2,
        scale: .95,
        child: Container(
          height: M.tap,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: on ? M.card2 : M.card, borderRadius: BorderRadius.circular(M.tap / 2)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 17, color: C.text2), const SizedBox(width: 6)],
            Text(label!, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2)),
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

class _TodayViewState extends State<TodayView> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: Mo.panel, value: 1);
  double _way = 1;
  DateTime _day = dateOnly(DateTime.now());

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
    _turn.dispose();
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
    _today = today;
  }

  void _setDay(DateTime d) {
    final to = dateOnly(d);
    if (to == _day) return;
    _way = to.isAfter(_day) ? 1 : -1;
    setState(() => _day = to);
    if (!reduceMotion) _turn.forward(from: 0);
  }

  void _dropped(String id, DateTime d) {
    final s = AppState.instance;
    final t = s.tasks[id];
    if (t == null) return;
    haptic(true);
    s.update(t, (t) {
      final o = t.due;
      t.due = o != null && t.hasTime ? DateTime(d.year, d.month, d.day, o.hour, o.minute) : d;
    }, label: tr('Change date', 'Cambiar fecha'));
  }

  static bool get _hoursOn => AppState.instance.setting('todayHours', true);

  bool _hoursFit(BuildContext context, double w) => Nav.instance.wide && w >= 960 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.6);

  void _toggleHours() {
    final s = AppState.instance;
    final on = _hoursOn;
    s.setSetting('todayHours', !on);
    if (on) toast(context, tr('Day by the hour hidden. The clock at the top brings it back', 'Día por horas oculto. Vuelve con el reloj de arriba'), onUndo: () => s.setSetting('todayHours', true));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) => _view(context, c, _hoursFit(context, c.maxWidth)));

  Widget _view(BuildContext context, BoxConstraints c, bool fit) {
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

    final title = isToday
        ? tr('Today', 'Hoy')
        : _day == addDays(today, 1)
            ? tr('Tomorrow', 'Mañana')
            : toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(_day));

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
              onTap: () => _options(bc, overdue, today, fit),
            ),
          ),
          if (fit) SoftButton(icon: Ic.clock, on: _hoursOn, tooltip: _hoursOn ? tr('Hide the day by the hour', 'Ocultar el día por horas') : tr('Show the day by the hour', 'Ver el día por horas'), onTap: _toggleHours),
          SoftButton(icon: Ic.listChecks, tooltip: tr('Daily review', 'Repaso del día'), onTap: () => showDayReview(context)),
          if (!isToday) SoftButton(label: tr('Today', 'Hoy'), onTap: () => _setDay(today)),
          SoftButton(icon: Ic.chevronLeft, tooltip: tr('Previous day', 'Día anterior'), onTap: () => _setDay(addDays(_day, -1))),
          SoftButton(icon: Ic.chevronRight, tooltip: tr('Next day', 'Día siguiente'), onTap: () => _setDay(addDays(_day, 1))),
        ],
      ),
      const SizedBox(height: Sp.sm),
      LayoutBuilder(builder: (context, c) {
        const disc = 48.0;
        final w = c.maxWidth - side * 2;
        final weeks = w >= 620 ? 2 : 1;
        final out = ((w - disc) / (7 * weeks - 1) - disc) / 2;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: max(0, side - out)),
          child: DayStrip(day: _day, today: today, load: DayLoad.all(s), weeks: weeks, disc: disc, roomy: true, onPick: _setDay, onDrop: _dropped),
        );
      }),
    ]);

    final group = s.setting<String>('todayGroup', 'none');
    final showHabits = s.setting('todayHabits', true);

    final listBlock = EdgeFade(
      child: ListView(shrinkWrap: nav.wide, padding: EdgeInsets.fromLTRB(side, Sp.lg, side, nav.wide ? Sp.xl : 120), children: [
        if (s.setting('todaySummary', true)) ...[
          HoldHeight(key: ValueKey(('frase', _day)), child: _Summary(day: _day, open: open.where((t) => t.isOpen).toList(), overdue: overdue.where((t) => t.isOpen).toList(), done: dayTasks.where((t) => !t.isOpen).toList(), habits: habits)),
          const SizedBox(height: Sp.md),
        ],
        if (isToday && s.setting('startCard', true) && (open.isNotEmpty || overdue.isNotEmpty || done.isEmpty)) ...[
          StartCard(pad: Sp.lg, onHide: () {
            s.setSetting('startCard', false);
            toast(context, tr('Hidden. It comes back from Today options', 'Oculta. Vuelve desde las opciones de Hoy'), onUndo: () => s.setSetting('startCard', true));
          }),
          const SizedBox(height: Sp.md),
        ],
        QuickAdd(sel: const Sel.smart(SmartList.inbox), day: _day, focusNode: nav.quickAddFocus),
        if (overdue.isNotEmpty) ...[
          Leave(ids: [for (final t in overdue) t.id], fades: true, child: Padding(
            padding: const EdgeInsets.only(top: Sp.sm),
            child: SectionHeader(
              title: tr('Overdue', 'Vencidas'),
              count: overdue.where((t) => t.isOpen).length,
              trailing: Btn(overdue.length > 3 ? tr('Spread over the week', 'Repartir en la semana') : tr('Move to today', 'Pasar a hoy'), ghost: true, dense: true, onTap: () => replanLate(context, overdue)),
            ),
          )),
          for (final t in overdue) TaskTile(key: ValueKey('o${t.id}'), task: t, calm: true, draggable: nav.wide),
        ],
        if (open.isNotEmpty)
          for (final (label, color, items) in _groups(open, group, s)) ...[
            Leave(ids: [for (final t in items) t.id], fades: true, child: Padding(
              padding: const EdgeInsets.only(top: Sp.sm),
              child: SectionHeader(title: label ?? (isToday ? tr('For today', 'Para hoy') : tr('This day', 'Este día')), count: items.where((t) => t.isOpen).length, color: color),
            )),
            for (var i = 0; i < items.length; i++)
              _Arrive(
                key: ValueKey(items[i].id),
                still: Task.kept.containsKey(items[i].id),
                delay: Duration(milliseconds: i.clamp(0, 8) * 18),
                child: TaskTile(task: items[i], showDate: false, showList: group != 'list', draggable: nav.wide),
              ),
          ],
        if (open.isEmpty && overdue.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Sp.xl),
            child: DayEmpty(day: _day, isToday: isToday, finished: done.isNotEmpty),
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        topBlock,
        Expanded(
          child: AnimatedBuilder(
            animation: _turn,
            child: listBlock,
            builder: (_, child) {
              final v = Mo.enter.transform(_turn.value);
              return Opacity(opacity: v, child: Transform.translate(offset: Offset(_way * Sp.xl * (1 - v), 0), child: child));
            },
          ),
        ),
      ]),
    );
    if (!fit) return Center(child: list);
    final w = (c.maxWidth * .36).clamp(340.0, 460.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: _hoursOn ? 1 : 0),
      duration: reduceMotion ? Duration.zero : Mo.panel,
      curve: Mo.move,
      child: list,
      builder: (_, v, list) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: Align(alignment: Alignment(-v, -1), child: list)),
        if (v > 0)
          SizedBox(
            width: w * v,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: w,
                maxWidth: w,
                child: Opacity(opacity: v.clamp(0, 1), child: _Hours(day: _day, onClose: _toggleHours)),
              ),
            ),
          ),
      ]),
    );
  }

  Future<void> _options(BuildContext bc, List<Task> overdue, DateTime today, bool fit) async {
    final s = AppState.instance;
    final box = bc.findRenderObject() as RenderBox;
    final g = s.setting<String>('todayGroup', 'none');
    String mark(bool on) => on ? '  ✓' : '';
    final v = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height + 4)), [
      MenuOpt('g:none', tr('No grouping${mark(g == 'none')}', 'Sin agrupar${mark(g == 'none')}'), icon: Ic.listChecks),
      MenuOpt('g:part', tr('By time of day${mark(g == 'part')}', 'Por momento del día${mark(g == 'part')}'), icon: Ic.sun),
      MenuOpt('g:list', tr('By list${mark(g == 'list')}', 'Por lista${mark(g == 'list')}'), icon: Ic.list),
      MenuOpt('g:priority', tr('By priority${mark(g == 'priority')}', 'Por prioridad${mark(g == 'priority')}'), icon: Ic.flag),
      MenuOpt('start', tr('${s.setting('startCard', true) ? 'Hide' : 'Show'} where to start', '${s.setting('startCard', true) ? 'Ocultar' : 'Mostrar'} por dónde empezar'), icon: Ic.play, divider: true),
      if (fit) MenuOpt('hours', _hoursOn ? tr('Hide the day by the hour', 'Ocultar el día por horas') : tr('Show the day by the hour', 'Mostrar el día por horas'), icon: Ic.clock),
      MenuOpt('habits', tr('${s.setting('todayHabits', true) ? 'Hide' : 'Show'} habits', '${s.setting('todayHabits', true) ? 'Ocultar' : 'Mostrar'} hábitos'), icon: Ic.flame),
      MenuOpt('done', s.showCompleted ? tr('Hide completed', 'Ocultar hechas') : tr('Show completed', 'Mostrar hechas'), icon: Ic.circleCheck),
      MenuOpt('plan', tr('Fit tasks into free slots', 'Colocar tareas en huecos libres'), icon: Ic.magic, divider: true),
      if (overdue.isNotEmpty) MenuOpt('overdue', tr('Move overdue to today', 'Pasar vencidas a hoy'), icon: Ic.rotateCcw),
      if (overdue.length > 1) MenuOpt('spread', tr('Spread overdue over the week', 'Repartir vencidas en la semana'), icon: Ic.calendarDays),
      MenuOpt('review', tr('Daily review', 'Repaso del día'), icon: Ic.listChecks),
      MenuOpt('week', tr('Weekly review', 'Repaso de la semana'), icon: Ic.calendarDays),
    ]);
    if (v == null || !mounted) return;
    if (v.startsWith('g:')) s.setSetting('todayGroup', v.substring(2));
    if (v == 'hours') _toggleHours();
    if (v == 'habits') s.setSetting('todayHabits', !s.setting('todayHabits', true));
    if (v == 'done') s.setSetting('showCompleted', !s.showCompleted);
    if (v == 'plan') {
      final n = s.autoSchedule(_day);
      toast(context, n == 0 ? tr('Nothing to fit that day', 'Nada que colocar ese día') : '$n ${n == 1 ? tr('task placed', 'tarea colocada') : tr('tasks placed', 'tareas colocadas')}', undo: n > 0);
    }
    if (v == 'overdue') replanLate(context, overdue, spread: false);
    if (v == 'spread') replanLate(context, overdue, spread: true);
    if (v == 'start') s.setSetting('startCard', !s.setting('startCard', true));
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

class _Arrive extends StatefulWidget {
  const _Arrive({super.key, required this.still, required this.delay, required this.child});
  final bool still;
  final Duration delay;
  final Widget child;

  @override
  State<_Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<_Arrive> {
  late final _still = widget.still;

  @override
  Widget build(BuildContext context) => _still ? widget.child : Entrance(delay: widget.delay, child: widget.child);
}

class _Hours extends StatelessWidget {
  const _Hours({required this.day, required this.onClose});
  final DateTime day;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final free = s.freeSlots(day).fold<int>(0, (a, x) => a + x.$2.difference(x.$1).inMinutes);
    final h = free ~/ 60;
    return Container(
      margin: const EdgeInsets.all(Sp.md),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: WindowGlass.on ? C.s1.withValues(alpha: .35) : C.s1, borderRadius: BorderRadius.circular(R.xl - Sp.md / 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h > 0 ? tr('Your day by the hour · $h h free', 'Tu día por horas · $h h libres') : tr('Your day by the hour', 'Tu día por horas'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
                const SizedBox(height: 2),
                Text(tr('Drop a task here to give it a time, or drag over a gap to book it.', 'Suelta aquí una tarea para ponerle hora o arrastra sobre un hueco para reservarlo.'),
                    maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ]),
            ),
            IconBtn(Ic.magic, tip: tr('Fit tasks into free slots', 'Colocar tareas en huecos libres'), iconSize: 16, onTap: () {
              final n = s.autoSchedule(day);
              toast(context, n == 0 ? tr('Nothing to fit that day', 'Nada que colocar ese día') : '$n ${n == 1 ? tr('task placed', 'tarea colocada') : tr('tasks placed', 'tareas colocadas')}', undo: n > 0);
            }),
            IconBtn(Ic.x, tip: tr('Hide', 'Ocultar'), iconSize: 16, onTap: onClose),
          ]),
        ),
        Expanded(child: DayHours(day: day)),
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
                style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
        if (streak > 0) ...[
          const SizedBox(width: Sp.sm),
          Icon(Ic.flame, size: 14, color: C.text2),
          const SizedBox(width: 3),
          Text('$streak', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ]),
    );
  }
}
