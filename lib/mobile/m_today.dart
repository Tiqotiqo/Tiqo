import '../ui/ai/ask_tiqo.dart' show askTiqo;
import '../ui/mascot.dart' show Mascot, TiqoMood, mascotOn;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../app/dock.dart' show DockGlass;
import '../app/icons.dart';
import '../app/back_layer.dart';
import '../app/nav.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart';
import '../ui/glyph.dart';
import '../ui/habits/habits_view.dart' show HabitNav;
import '../ui/kit.dart';
import '../ui/review/day_review.dart';
import '../ui/review/week_review.dart';
import '../ui/search/command_palette.dart';
import '../ui/tasks/task_tile.dart';
import 'm_kit.dart';
import '../app/lang.dart';

class MToday extends StatefulWidget {
  const MToday({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<MToday> createState() => _MTodayState();
}

class _MTodayState extends State<MToday> {
  DateTime _day = dateOnly(DateTime.now());
  DateTime _today = dateOnly(DateTime.now());
  Timer? _midnight;
  bool _doneOpen = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _arm() {
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(DateTime(now.year, now.month, now.day + 1).difference(now) + const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {});
      _arm();
    });
  }

  void _setDay(DateTime d) {
    HapticFeedback.selectionClick();
    setState(() => _day = dateOnly(d));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    if (today != _today) {
      if (_day == _today) _day = today;
      _today = today;
    }
    final isToday = _day == today;
    final all = s.tasks.values.where((t) => t.deletedAt == null && !t.isNote && !t.template && (t.parentId == null || !s.tasks.containsKey(t.parentId)));
    final dayTasks = all.where((t) => t.due != null && dateOnly(t.due!) == _day).toList()..sort(s.compareFor(SortBy.smart));
    final overdue = isToday ? (all.where((t) => t.shownOpen && (t.isOverdue(now) || !t.isOpen && dateOnly(t.due!).isBefore(today)) && dateOnly(t.due!) != today).toList()..sort(s.compareFor(SortBy.date))) : <Task>[];
    final open = dayTasks.where((t) => t.shownOpen).toList();
    final done = dayTasks.where((t) => !t.shownOpen).toList();
    final habits = destOn(Dest.habits) && s.setting('todayHabits', true)
        ? (s.habits.values.where((h) => !h.archived && h.scheduledOn(_day)).toList()..sort((a, b) => a.order.compareTo(b.order)))
        : <Habit>[];
    final busy = <DateTime>{
      for (final t in s.tasks.values)
        if (t.isOpen && !t.isNote && t.due != null && t.deletedAt == null) dateOnly(t.due!),
    };

    final title = isToday
        ? tr('Today', 'Hoy')
        : _day == addDays(today, 1)
            ? tr('Tomorrow', 'Mañana')
            : _day == addDays(today, -1)
                ? tr('Yesterday', 'Ayer')
                : toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(_day));
    final pad = MediaQuery.paddingOf(context);

    final timed = open.where((t) => t.hasTime).toList()..sort((a, b) => a.due!.compareTo(b.due!));
    final loose = open.where((t) => !t.hasTime).toList();
    final hDone = habits.where((h) => h.doneOn(_day)).length;
    final total = open.length + done.length + habits.length;
    final got = done.length + hDone;
    const barH = 60.0;

    return ColoredBox(
      color: M.bg,
      child: Stack(children: [
        if (!isToday) BackLayer(hideDock: false, onBack: () => _setDay(today), child: const SizedBox.shrink()),
        ListView(
          key: const ValueKey('today-list'),
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(M.side, barH + 6 + Sp.xl, M.side, pad.bottom + Sp.xl),
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(child: _DayHead(day: _day, isToday: isToday, title: title)),
              if (!isToday) ...[const SizedBox(width: Sp.sm), MLink(tr('Today', 'Hoy'), onTap: () => _setDay(today))],
              const SizedBox(width: Sp.sm),
              Semantics(
                button: true,
                label: tr('Ask Tiqo', 'Pídeselo a Tiqo'),
                child: MPress(
                  radius: 999,
                  haptic: true,
                  onTap: () => askTiqo(context),
                  onLongPress: () => askTiqo(context, voice: true),
                  child: mascotOn
                      ? const SizedBox(width: 42, height: 38, child: Center(child: Mascot(mood: TiqoMood.idle, size: 38)))
                      : const IgnorePointer(child: MRound(Ic.sparkle, size: 38)),
                ),
              ),
              const SizedBox(width: 4),
              MRound(Ic.search, tip: tr('Search', 'Buscar'), size: 38, onTap: () => showCommandPalette(context)),
              const SizedBox(width: 6),
              Builder(builder: (bc) => MRound(Ic.ellipsis, tip: tr('Today options', 'Opciones de Hoy'), size: 38, onTap: () => _options(bc, overdue, today))),
            ]),
            ListenableBuilder(
              listenable: _scroll,
              builder: (_, child) {
                final k = _scroll.hasClients ? (1 - _scroll.offset / 160).clamp(0.0, 1.0) : 1.0;
                return Opacity(opacity: k, child: Transform.translate(offset: Offset(0, (1 - k) * -12), child: child));
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.lg, Sp.xs, Sp.xs),
                child: _DaySentence(
                  day: _day,
                  today: today,
                  now: now,
                  label: title,
                  open: open,
                  done: done.length,
                  overdue: overdue,
                  habits: habits,
                  habitsDone: hDone,
                  onOverdue: () => Nav.instance.select(const Sel.smart(SmartList.all)),
                  onHabits: () => Nav.instance.go(Dest.habits),
                ),
              ),
            ),
            if (overdue.isNotEmpty) ...[
              MLabel(tr('Overdue', 'Vencidas'), count: overdue.length, trailing: MLink(tr('Move to today', 'Pasar a hoy'), onTap: () => _moveOverdue(overdue, today))),
              _TaskCard(tasks: overdue, showDate: true, limit: 3, onMore: () => Nav.instance.select(const Sel.smart(SmartList.all))),
            ],
            if (timed.isNotEmpty) ...[
              MLabel('Agenda', count: timed.length),
              _Agenda(tasks: timed.take(6).toList(), now: isToday ? now : null),
              if (timed.length > 6) Padding(padding: const EdgeInsets.only(left: 78), child: MLink(tr('See all ${timed.length} in the calendar', 'Ver las ${timed.length} en el calendario'), onTap: () => Nav.instance.go(Dest.calendar))),
            ],
            if (loose.isNotEmpty) ...[
              MLabel(timed.isEmpty ? (isToday ? tr('For today', 'Para hoy') : tr('This day', 'Este día')) : tr('Whenever you want', 'Cuando quieras'), count: loose.length),
              _TaskCard(tasks: loose, onMore: () => Nav.instance.select(const Sel.smart(SmartList.all))),
            ],
            if (habits.isNotEmpty) ...[
              MLabel(tr('Habits', 'Hábitos'), count: habits.length, trailing: MLink(tr('See all', 'Ver todos'), onTap: () => Nav.instance.go(Dest.habits))),
              _HabitRing(habits: habits, day: _day),
            ],
            if (done.isNotEmpty) ...[
              const SizedBox(height: Sp.sm),
              MPress(
                onTap: () => setState(() => _doneOpen = !_doneOpen),
                scale: 1,
                wash: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.lg, Sp.xs, Sp.sm),
                  child: Row(children: [
                    Text(tr('Done', 'Hechas'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.muted)),
                    const SizedBox(width: 6),
                    Text('${done.length}', style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.dim)),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _doneOpen ? .25 : 0,
                      duration: MMo.base,
                      curve: MMo.ease,
                      child: const Icon(SolarIconsOutline.altArrowRight, size: 15, color: C.dim),
                    ),
                  ]),
                ),
              ),
              AnimatedSize(
                duration: MMo.enter,
                curve: MMo.ease,
                alignment: Alignment.topCenter,
                child: _doneOpen ? _TaskCard(tasks: done) : const SizedBox(width: double.infinity),
              ),
            ],
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: pad.top + barH + Sp.xl,
          child: const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [M.bg, Color(0xE60E0E0E), Color(0x000E0E0E)], stops: [0, .6, 1]),
              ),
            ),
          ),
        ),
        Positioned(
          left: 10,
          right: 10,
          top: 6,
          height: barH,
          child: DockGlass(
            height: barH,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(children: [
                MenuDots(size: 44, fill: Colors.white.withValues(alpha: .07), onTap: widget.onMenu),
                const SizedBox(width: 4),
                Expanded(child: _Week(day: _day, today: today, busy: busy, onPick: _setDay)),
                const SizedBox(width: 4),
                _DayRing(got: got, total: total, onTap: () => showDayReview(context)),
              ]),
            ),
          ),
        ),
      ]),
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
    final v = await menuAt<String>(bc, box.localToGlobal(Offset(box.size.width, box.size.height + 6)), [
      MenuOpt('habits', tr('${s.setting('todayHabits', true) ? 'Hide' : 'Show'} habits', '${s.setting('todayHabits', true) ? 'Ocultar' : 'Mostrar'} hábitos'), icon: Ic.flame),
      if (overdue.isNotEmpty) MenuOpt('overdue', tr('Move overdue to today', 'Pasar vencidas a hoy'), icon: Ic.rotateCcw),
      MenuOpt('review', tr('Daily review', 'Repaso del día'), icon: Ic.listChecks, divider: true),
      MenuOpt('week', tr('Weekly review', 'Repaso de la semana'), icon: Ic.calendarDays),
    ]);
    if (v == null || !mounted) return;
    switch (v) {
      case 'habits':
        s.setSetting('todayHabits', !s.setting('todayHabits', true));
      case 'overdue':
        _moveOverdue(overdue, today);
      case 'review':
        if (mounted) showDayReview(context);
      case 'week':
        if (mounted) showWeekReview(context);
    }
  }
}

class _Week extends StatefulWidget {
  const _Week({required this.day, required this.today, required this.busy, required this.onPick});
  final DateTime day;
  final DateTime today;
  final Set<DateTime> busy;
  final ValueChanged<DateTime> onPick;

  @override
  State<_Week> createState() => _WeekState();
}

class _WeekState extends State<_Week> {
  static const _mid = 500;
  late final _page = PageController(initialPage: _mid);
  late final DateTime _base = _monday(widget.today);

  static DateTime _monday(DateTime d) => addDays(d, -(d.weekday - 1));

  @override
  void didUpdateWidget(covariant _Week old) {
    super.didUpdateWidget(old);
    final want = _monday(widget.day);
    final shown = _page.hasClients ? addDays(_base, ((_page.page ?? _mid.toDouble()).round() - _mid) * 7) : _base;
    if (want != shown && _page.hasClients) {
      final diff = want.difference(_base).inDays ~/ 7;
      _page.animateToPage(_mid + diff, duration: MMo.draw, curve: MMo.ease);
    }
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: PageView.builder(
        controller: _page,
        onPageChanged: (p) {
          HapticFeedback.selectionClick();
          final start = addDays(_base, (p - _mid) * 7);
          widget.onPick(addDays(start, widget.day.weekday - 1));
        },
        itemBuilder: (_, p) {
          final start = addDays(_base, (p - _mid) * 7);
          return Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: _DayCell(day: addDays(start, i), today: widget.today, selected: widget.day, has: widget.busy.contains(addDays(start, i)), onTap: widget.onPick),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.today, required this.selected, required this.has, required this.onTap});
  final DateTime day;
  final DateTime today;
  final DateTime selected;
  final bool has;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final sel = day == selected;
    final isToday = day == today;
    final letter = DateFormat('EEEEE', Lang.code).format(day).toUpperCase();
    final strong = sel || isToday;
    return MPress(
      onTap: () => onTap(day),
      radius: 14,
      scale: .9,
      wash: false,
      child: AnimatedContainer(
        duration: MMo.base,
        curve: MMo.ease,
        decoration: BoxDecoration(
          color: sel ? Colors.white.withValues(alpha: .10) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(letter, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w600, color: strong ? C.text2 : C.dim)),
          const SizedBox(height: 2),
          Text('${day.day}',
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: Fs.base, fontWeight: strong ? FontWeight.w700 : FontWeight.w400, color: strong ? C.text : C.muted, fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(height: 2),
          Container(width: 3, height: 3, decoration: BoxDecoration(shape: BoxShape.circle, color: has && !sel ? C.dim : Colors.transparent)),
        ]),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.v, this.color, {this.width = 4.5});
  final double v;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final w = width;
    final r = (Offset.zero & size).deflate(w / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = Colors.white.withValues(alpha: .08));
    if (v <= 0) return;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v.clamp(0, 1), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = color);
  }

  @override
  bool shouldRepaint(_Ring o) => o.v != v || o.color != color;
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.tasks, this.showDate = false, this.limit = 5, this.onMore});
  final List<Task> tasks;
  final bool showDate;

  final int limit;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final cut = onMore != null && tasks.length > limit;
    final shown = cut ? tasks.take(limit).toList() : tasks;
    return ClipRRect(
      borderRadius: BorderRadius.circular(M.radius),
      child: ColoredBox(
        color: M.card,
        child: Padding(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (var i = 0; i < shown.length; i++)
              Entrance(
                key: ValueKey(shown[i].id),
                delay: MMo.stagger(i),
                child: cut && i == shown.length - 1
                    ? IgnorePointer(
                        child: ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0x00FFFFFF)]).createShader(r),
                          child: TaskTile(task: shown[i], showDate: showDate),
                        ),
                      )
                    : TaskTile(task: shown[i], showDate: showDate),
              ),
            if (cut) _MoreRow(label: tr('See all', 'Ver todas'), count: tasks.length, onTap: onMore!),
          ]),
        ),
      ),
    );
  }
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({required this.label, required this.count, required this.onTap});
  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: onTap,
        scale: 1,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: M.sep))),
          child: Row(children: [
            Text(label, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2)),
            const SizedBox(width: 6),
            Text('$count', style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
            const Spacer(),
            const Icon(SolarIconsOutline.altArrowRight, size: 17, color: C.dim),
          ]),
        ),
      );
}

class _HabitRing extends StatelessWidget {
  const _HabitRing({required this.habits, required this.day});
  final List<Habit> habits;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 96,
      child: EdgeFade(
        horizontal: true,
        top: 20,
        bottom: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: habits.length > 6 ? 6 : habits.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => i == 5 && habits.length > 6 ? _MoreDot(n: habits.length - 5) : _HabitDot(habit: habits[i], day: day),
        ),
      ),
    );
  }
}

class _HabitDot extends StatelessWidget {
  const _HabitDot({required this.habit, required this.day});
  final Habit habit;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final h = habit;
    final count = h.countOn(day);
    final done = h.doneOn(day);
    final goal = math.max(1, h.goal);
    final ratio = done ? 1.0 : (count / goal).clamp(0.0, 1.0);
    final c = h.colorValue;
    return MPress(
      scale: .9,
      wash: false,
      onTap: () {
        HapticFeedback.lightImpact();
        AppState.instance.habitTap(h, day);
      },
      onLongPress: () {
        HabitNav.open.value = h.id;
        Nav.instance.go(Dest.habits);
      },
      child: SizedBox(
        width: 70,
        child: Column(children: [
          SizedBox(
            width: 62,
            height: 62,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: ratio),
              duration: MMo.draw,
              curve: MMo.ease,
              builder: (_, v, __) => CustomPaint(
                painter: _Ring(v, c, width: 5),
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: const Cubic(0.23, 1, 0.32, 1),
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: MIconSwap(
                      child: done
                          ? MTick(key: const ValueKey('done'), size: 26, color: c)
                          : KeyedSubtree(key: const ValueKey('todo'), child: h.emoji.isNotEmpty ? Glyph(h.emoji, size: 22, color: c) : Icon(Ic.flame, size: 22, color: c)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          FitText(h.name, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: done ? C.faint : C.text2), minScale: .8, align: Alignment.center),
        ]),
      ),
    );
  }
}

class _DayRing extends StatelessWidget {
  const _DayRing({required this.got, required this.total, required this.onTap});
  final int got;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : got / total;
    final all = total > 0 && got == total;
    final left = total - got;
    return MPress(
      onTap: onTap,
      scale: .9,
      wash: false,
      child: Semantics(
        label: total == 0 ? tr('Nothing for this day', 'Nada para este día') : tr('$got of $total done', '$got de $total hechas'),
        child: SizedBox(
          width: 44,
          height: 44,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: ratio),
            duration: MMo.draw,
            curve: MMo.ease,
            builder: (_, v, __) => CustomPaint(
              painter: _Ring(v, all ? M.green : C.text, width: 3.5),
              child: Center(
                child: MIconSwap(
                  child: all
                      ? const MTick(key: ValueKey('ok'), size: 18, color: M.green)
                      : Text(total == 0 ? '–' : '$got/$total', key: ValueKey(left * 1000 + total), textScaler: TextScaler.noScaling, style: TextStyle(fontSize: total >= 10 ? Fs.micro : Fs.xs, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.3, fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Agenda extends StatelessWidget {
  const _Agenda({required this.tasks, required this.now});
  final List<Task> tasks;

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final rows = <Widget>[];
    var marked = now == null;
    String hm(DateTime d) => fmtTime(d);
    for (var i = 0; i < tasks.length; i++) {
      final t = tasks[i];
      if (!marked && t.due!.isAfter(now!)) {
        marked = true;
        rows.add(_NowMark(label: hm(now!)));
      }
      final past = now != null && t.due!.isBefore(now!);
      rows.add(Entrance(
        key: ValueKey('a${t.id}'),
        delay: MMo.stagger(i),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 50,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Align(alignment: Alignment.topRight, child: Text(hm(t.due!), textAlign: TextAlign.right, maxLines: 1, textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: past ? C.dim : C.text2, fontFeatures: const [FontFeature.tabularFigures()]))),
              ),
            ),
            SizedBox(
              width: 28,
              child: Stack(alignment: Alignment.topCenter, children: [
                Positioned(top: i == 0 ? 18 : 0, bottom: i == tasks.length - 1 ? null : 0, height: i == tasks.length - 1 ? 18 : null, child: Container(width: 1.5, color: Colors.white.withValues(alpha: .08))),
                Padding(
                  padding: const EdgeInsets.only(top: 15),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: past ? C.ghost : s.colorOf(t), border: Border.all(color: M.bg, width: 2)),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: ColoredBox(color: M.card, child: TaskTile(task: t, showDate: false)),
                ),
              ),
            ),
          ]),
        ),
      ));
    }
    if (!marked) rows.add(_NowMark(label: hm(now!)));
    return Column(children: rows);
  }
}

class _NowMark extends StatelessWidget {
  const _NowMark({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          SizedBox(
            width: 50,
            child: Text(label, textAlign: TextAlign.right, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
          ),
          SizedBox(width: 28, child: Center(child: Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: C.text)))),
          Expanded(child: Container(height: 1, color: Colors.white.withValues(alpha: .35))),
        ]),
      );
}

class _MoreDot extends StatelessWidget {
  const _MoreDot({required this.n});
  final int n;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: () => Nav.instance.go(Dest.habits),
        scale: .9,
        wash: false,
        child: SizedBox(
          width: 70,
          child: Column(children: [
            Container(
              width: 62,
              height: 62,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: .12), width: 5)),
              child: Text('+$n', style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text2)),
            ),
            const SizedBox(height: 6),
            Text(tr('More', 'Más'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
          ]),
        ),
      );
}

/// Cabecera del día: el nombre grande y, si es hoy, un punto que lo marca (diseño.md 1.37).
class _DayHead extends StatelessWidget {
  const _DayHead({required this.day, required this.isToday, required this.title});
  final DateTime day;
  final bool isToday;
  final String title;

  @override
  Widget build(BuildContext context) {
    final big = isToday ? toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(day)) : title;
    final named = isToday || big == toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(day));
    final sub = DateFormat(named ? (Lang.es ? "d 'de' MMMM" : 'MMMM d') : (Lang.es ? "EEEE, d 'de' MMMM" : 'EEEE, MMMM d'), Lang.code).format(day);
    return Semantics(
      header: true,
      label: isToday ? '${tr('Today', 'Hoy')}, $big, $sub' : '$big, $sub',
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(big, maxLines: 1, softWrap: false, style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
              if (isToday)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(left: 5, bottom: 8),
                  decoration: const BoxDecoration(color: C.red, shape: BoxShape.circle),
                ),
            ]),
          ),
          const SizedBox(height: 4),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, color: C.faint, height: 1.3)),
        ]),
      ),
    );
  }
}

/// El día contado en una frase (diseño.md 1.37): relleno en gris, datos en blanco con su icono.
class _DaySentence extends StatelessWidget {
  const _DaySentence({
    required this.day,
    required this.today,
    required this.now,
    required this.label,
    required this.open,
    required this.done,
    required this.overdue,
    required this.habits,
    required this.habitsDone,
    required this.onOverdue,
    required this.onHabits,
  });
  final DateTime day;
  final DateTime today;
  final DateTime now;
  final String label;
  final List<Task> open;
  final int done;
  final List<Task> overdue;
  final List<Habit> habits;
  final int habitsDone;
  final VoidCallback onOverdue;
  final VoidCallback onHabits;

  static const _grey = TextStyle(color: C.faint, fontWeight: FontWeight.w500);
  static const _white = TextStyle(color: C.text, fontSize: Fs.xl, fontWeight: FontWeight.w600, letterSpacing: -.3, height: 1.2);

  String _hm(DateTime d) => DateFormat.Hm(Lang.code).format(d);

  String get _hello {
    final h = now.hour;
    if (h >= 6 && h < 13) return tr('Good morning.', 'Buenos días.');
    if (h >= 13 && h < 21) return tr('Good afternoon.', 'Buenas tardes.');
    return tr('Good evening.', 'Buenas noches.');
  }

  @override
  Widget build(BuildContext context) {
    final isToday = day == today;
    final past = day.isBefore(today);
    final n = open.length;
    final hLeft = habits.length - habitsDone;
    final spans = <InlineSpan>[];
    void grey(String t) => spans.add(TextSpan(text: t, style: _grey));
    void chip(IconData icon, String t, {Color tint = C.text2, VoidCallback? onTap}) => spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _Fact(icon: icon, text: t, tint: tint, onTap: onTap),
        ));
    String and(int i, int len) => i == 0 ? '' : (i == len - 1 ? tr(' and ', ' y ') : ', ');

    if (isToday) grey('$_hello ');
    final facts = <void Function()>[
      if (n > 0) () => chip(Ic.circleCheck, Lang.es ? '$n ${n == 1 ? 'tarea' : 'tareas'}' : '$n ${n == 1 ? 'task' : 'tasks'}'),
      if (hLeft > 0) () => chip(Ic.flame, Lang.es ? '$hLeft ${hLeft == 1 ? 'hábito' : 'hábitos'}' : '$hLeft ${hLeft == 1 ? 'habit' : 'habits'}', onTap: onHabits),
    ];
    if (facts.isEmpty) {
      if (past) {
        grey(done > 0 ? tr('You got through ', 'Ese día cerraste ') : tr('Nothing was planned that day.', 'Ese día no había nada apuntado.'));
        if (done > 0) {
          chip(Ic.circleCheck, Lang.es ? '$done ${done == 1 ? 'tarea' : 'tareas'}' : '$done ${done == 1 ? 'task' : 'tasks'}');
          grey('.');
        }
      } else if (done > 0 || habitsDone > 0) {
        grey(isToday ? tr('Everything is done. Enjoy the rest of the day.', 'Lo tienes todo hecho. Disfruta del resto del día.') : tr('Everything is done for that day.', 'Ese día ya está hecho.'));
      } else {
        grey(isToday ? tr('Your day is clear. Jot something down with + or take a break.', 'Tienes el día libre. Apunta algo con + o descansa.') : tr('Nothing planned yet. Tap + to add something.', 'Aún no hay nada. Toca + para apuntar algo.'));
      }
    } else {
      final weekday = DateFormat('EEEE', Lang.code).format(day);
      final when = label.toLowerCase() == weekday.toLowerCase() ? tr('On $weekday', 'El $weekday') : label;
      grey(isToday ? tr('You have ', 'Tienes ') : (past ? tr('$when you had ', '$when tenías ') : tr('$when you have ', '$when tienes ')));
      for (final (i, f) in facts.indexed) {
        grey(and(i, facts.length));
        f();
      }
      grey('. ');
      final timed = open.where((t) => t.hasTime && t.due != null).toList()..sort((a, b) => a.due!.compareTo(b.due!));
      final next = isToday ? timed.where((t) => t.due!.isAfter(now)).firstOrNull : timed.firstOrNull;
      if (next != null) {
        grey(tr('Next up at ', 'Lo siguiente, a las '));
        chip(Ic.clock, _hm(next.due!));
        grey('. ');
        final end = timed.map((t) => t.due!.add(Duration(minutes: t.duration ?? 60))).reduce((a, b) => a.isAfter(b) ? a : b);
        if (dateOnly(end) == day && end.hour < 22) grey(tr('Free from ${_hm(end)}.', 'Libre a partir de las ${_hm(end)}.'));
      } else if (done > 0 && !past) {
        grey(tr('$done already done.', 'Ya llevas $done.'));
      }
    }
    if (overdue.isNotEmpty) {
      final o = overdue.length;
      grey(tr(' Plus ', ' Arrastras '));
      chip(Ic.clockAlert, Lang.es ? '$o ${o == 1 ? 'vencida' : 'vencidas'}' : '$o overdue', tint: C.amber, onTap: onOverdue);
      grey(tr(' from before.', '.'));
    }

    return Text.rich(
      TextSpan(children: spans),
      style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, height: 1.45, letterSpacing: -.3),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, required this.tint, this.onTap});
  final IconData icon;
  final String text;
  final Color tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 22,
        height: 22,
        margin: const EdgeInsets.only(right: 5),
        decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.xs)),
        child: Icon(icon, size: 14, color: tint),
      ),
      Text(text, style: _DaySentence._white),
    ]);
    if (onTap == null) return body;
    return MPress(onTap: onTap!, radius: R.sm, child: body);
  }
}
