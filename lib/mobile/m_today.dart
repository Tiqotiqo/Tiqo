import '../ui/ai/ask_tiqo.dart' show askTiqo;
import '../ui/mascot.dart' show LiveMascot, mascotOn;
import '../ui/tiqo/tiqo_nudge.dart';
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
import '../data/vault.dart';
import '../ui/common.dart';
import '../ui/glyph.dart';
import '../ui/habits/habits_view.dart' show HabitNav;
import '../ui/kit.dart';
import '../ui/library/book_links.dart' show ReadingCard, readingNow;
import '../ui/review/day_review.dart';
import '../ui/review/week_review.dart';
import '../ui/search/command_palette.dart';
import '../ui/tasks/task_tile.dart';
import '../ui/today/day_sentence.dart';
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

  /// Cada bloque del día entra un poco después que el anterior, subiendo con un muelle.
  Widget _rise(int k, List<Widget> children) => Entrance(
        delay: Duration(milliseconds: 140 + 60 * k),
        offset: 22,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Vault>();
    final reading = destOn(Dest.library) && s.setting('homeReading', true) ? readingNow().firstOrNull : null;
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
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Entrance(offset: 14, child: _DayHead(day: _day, isToday: isToday, title: title))),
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
                      ? const SizedBox(width: 48, height: 44, child: OverflowBox(maxWidth: 56, maxHeight: 56, child: LiveMascot(size: 52)))
                      : const IgnorePointer(child: MRound(Ic.sparkle)),
                ),
              ),
              const SizedBox(width: 4),
              MRound(Ic.search, tip: tr('Search', 'Buscar'), onTap: () => showCommandPalette(context)),
              const SizedBox(width: 6),
              Builder(builder: (bc) => MRound(Ic.ellipsis, tip: tr('Today options', 'Opciones de Hoy'), onTap: () => _options(bc, overdue, today))),
            ]),
            ListenableBuilder(
              listenable: _scroll,
              builder: (_, child) {
                // Al bajar, la frase se queda atrás y se pliega mientras la lista le pasa por encima.
                final y = _scroll.hasClients ? _scroll.offset.clamp(0.0, 180.0) : 0.0;
                final k = 1 - y / 180;
                // Se apaga antes de que el rótulo de debajo le llegue, para no pisar texto con texto.
                final fade = (1 - y / 80).clamp(0.0, 1.0);
                return Opacity(
                  opacity: fade * fade,
                  child: Transform.translate(
                    offset: Offset(0, y * .4),
                    child: Transform.scale(scale: .92 + .08 * k, alignment: Alignment.topLeft, child: child),
                  ),
                );
              },
              child: Padding(
                // La frase empieza en el mismo borde que el título de encima.
                padding: const EdgeInsets.fromLTRB(0, Sp.lg, Sp.xs, Sp.xs),
                child: DaySentence(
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
            if (isToday) const TiqoNudge(),
            if (overdue.isNotEmpty)
              _rise(0, [
                MLabel(tr('Overdue', 'Vencidas'), count: overdue.length, trailing: MLink(tr('Move to today', 'Pasar a hoy'), onTap: () => _moveOverdue(overdue, today))),
                _TaskCard(tasks: overdue, showDate: true, calm: true, limit: 3, onMore: () => Nav.instance.select(const Sel.smart(SmartList.all))),
              ]),
            if (timed.isNotEmpty)
              _rise(1, [
                MLabel('Agenda', count: timed.length),
                _Agenda(tasks: timed.take(6).toList(), now: isToday ? now : null),
                if (timed.length > 6) Padding(padding: const EdgeInsets.only(left: 78), child: MLink(tr('See all ${timed.length} in the calendar', 'Ver las ${timed.length} en el calendario'), onTap: () => Nav.instance.go(Dest.calendar))),
              ]),
            if (loose.isNotEmpty)
              _rise(2, [
                MLabel(timed.isEmpty ? (isToday ? tr('For today', 'Para hoy') : tr('This day', 'Este día')) : tr('Whenever you want', 'Cuando quieras'), count: loose.length),
                _TaskCard(tasks: loose, onMore: () => Nav.instance.select(const Sel.smart(SmartList.all))),
              ]),
            if (isToday && reading != null)
              _rise(3, [
                MLabel(tr('Reading', 'Leyendo'), trailing: MLink(tr('Library', 'Biblioteca'), onTap: () => Nav.instance.go(Dest.library))),
                ReadingCard(book: reading, color: M.card),
              ]),
            if (habits.isNotEmpty)
              _rise(3, [
                MLabel(tr('Habits', 'Hábitos'), count: habits.length, trailing: MLink(tr('See all', 'Ver todos'), onTap: () => Nav.instance.go(Dest.habits))),
                _HabitRing(habits: habits, day: _day),
              ]),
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
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE60E0E0E), Color(0x990E0E0E), Color(0x000E0E0E)], stops: [0, .55, 1]),
              ),
            ),
          ),
        ),
        // La tira de la semana usa el mismo margen que la barra de abajo y el contenido.
        Positioned(
          left: M.side,
          right: M.side,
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
              style: TextStyle(fontSize: Fs.base, fontWeight: strong ? FontWeight.w700 : FontWeight.w500, color: strong ? C.text : C.muted, fontFeatures: const [FontFeature.tabularFigures()])),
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
  const _TaskCard({required this.tasks, this.showDate = false, this.limit = 5, this.onMore, this.calm = false});
  final List<Task> tasks;
  final bool showDate;
  final bool calm;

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
                          child: TaskTile(task: shown[i], showDate: showDate, calm: calm),
                        ),
                      )
                    : TaskTile(task: shown[i], showDate: showDate, calm: calm),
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

/// Agenda del día como línea de tiempo: un raíl continuo une las citas; el tramo ya vivido es más claro
/// que el que queda, el nodo de cada cita cae a la altura de su hora y de su título, y «ahora» se
/// marca encima del mismo raíl.
class _Agenda extends StatelessWidget {
  const _Agenda({required this.tasks, required this.now});
  final List<Task> tasks;

  final DateTime? now;

  static double get _timeW => AppState.instance.use24h ? 46 : (Lang.es ? 80 : 68);
  static const _railW = 26.0;

  /// Altura, desde arriba de la fila, de la primera línea del título de la tarjeta.
  static const _y = 23.0;

  static const _lived = Color(0x47FFFFFF);
  static const _ahead = Color(0x1AFFFFFF);

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    final n = tasks.length + (now == null ? 0 : 1);
    var k = 0;
    var marked = now == null;
    final next = now == null ? null : tasks.where((t) => t.due!.isAfter(now!)).firstOrNull;
    String hm(DateTime d) => fmtTime(d);
    void addNow() {
      rows.add(_NowMark(label: hm(now!), first: k == 0, last: k == n - 1));
      k++;
      marked = true;
    }

    for (var i = 0; i < tasks.length; i++) {
      final t = tasks[i];
      if (!marked && t.due!.isAfter(now!)) addNow();
      final past = now != null && !t.due!.isAfter(now!);
      final first = k == 0, last = k == n - 1;
      k++;
      final node = past
          ? Container(width: 8, height: 8, decoration: const BoxDecoration(shape: BoxShape.circle, color: C.dim))
          : t == next
              ? Container(width: 10, height: 10, decoration: const BoxDecoration(shape: BoxShape.circle, color: C.text))
              : Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: M.bg, border: Border.all(color: C.muted, width: 1.5)));
      rows.add(Entrance(
        key: ValueKey('a${t.id}'),
        delay: MMo.stagger(i),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: _timeW,
              child: Padding(
                padding: const EdgeInsets.only(top: _y - 9),
                child: Align(
                  alignment: Alignment.topRight,
                  child: Text(hm(t.due!), textAlign: TextAlign.right, maxLines: 1, textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: Fs.sm, height: 18 / Fs.sm, fontWeight: FontWeight.w600, color: past ? C.dim : (t == next ? C.text : C.text2), fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ),
            ),
            _Rail(y: _y, first: first, last: last, above: past ? _lived : _ahead, below: past && !last ? _lived : _ahead, node: node),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: Sp.sm),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: ColoredBox(color: M.card, child: TaskTile(task: t, showDate: false, showTime: false)),
                ),
              ),
            ),
          ]),
        ),
      ));
    }
    if (!marked) addNow();
    return Column(children: rows);
  }
}

/// Tramo del raíl de la agenda con su nodo a la altura [y]. Arriba y abajo del nodo el raíl puede
/// tener tono distinto (vivido o por vivir); en la primera fila no sube y en la última no baja.
class _Rail extends StatelessWidget {
  const _Rail({required this.y, required this.first, required this.last, required this.above, required this.below, required this.node});
  final double y;
  final bool first, last;
  final Color above, below;
  final Widget node;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: _Agenda._railW,
        child: Stack(alignment: Alignment.topCenter, children: [
          if (!first) Positioned(top: 0, height: y, child: Container(width: 2, color: above)),
          if (!last) Positioned(top: y, bottom: 0, child: Container(width: 2, color: below)),
          Positioned(top: y - 7, child: SizedBox(width: 14, height: 14, child: Center(child: node))),
        ]),
      );
}

class _NowMark extends StatelessWidget {
  const _NowMark({required this.label, required this.first, required this.last});
  final String label;
  final bool first, last;

  static const _h = 36.0;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _h,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: _Agenda._timeW,
            child: Center(
              child: SizedBox(
                width: double.infinity,
                child: Text(label, textAlign: TextAlign.right, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ),
          ),
          _Rail(
            y: _h / 2,
            first: first,
            last: last,
            above: _Agenda._lived,
            below: _Agenda._ahead,
            node: Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: C.text, border: Border.all(color: M.bg, width: 2))),
          ),
          Expanded(child: Center(child: Container(height: 1.5, decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(1))))),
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const SizedBox(height: M.titleNudge), 
          SizedBox(height: Fs.x3 * 1.1, child: FittedBox(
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
          )),
          const SizedBox(height: 4),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, color: C.faint, height: 1.3)),
        ]),
      ),
    );
  }
}
