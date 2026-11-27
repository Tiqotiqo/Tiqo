import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app/icons.dart';
import '../app/nav.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/glyph.dart';
import '../ui/habits/habits_view.dart' show HabitNav, editHabit;
import 'm_kit.dart';

class MHabits extends StatelessWidget {
  const MHabits({super.key, required this.habits, this.onMenu});
  final List<Habit> habits;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final todays = habits.where((h) => h.scheduledOn(today)).toList();
    final resting = habits.where((h) => !h.scheduledOn(today)).toList();
    final done = todays.where((h) => h.doneOn(today)).length;
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: M.bg,
      child: ListView(
        padding: EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, pad.bottom + Sp.xl),
        children: [
          Row(children: [
            MenuDots(onTap: onMenu),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                const Text('Hábitos', maxLines: 1, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.1, color: C.text)),
                const SizedBox(height: 2),
                MCount(todays.isEmpty ? 'Hoy todos descansan' : '$done de ${todays.length} hoy', style: const TextStyle(fontSize: 13.5, color: C.faint, fontWeight: FontWeight.w500)),
              ]),
            ),
            MRound(Ic.plus, tip: 'Nuevo hábito', onTap: () => editHabit(context, null)),
          ]),
          const SizedBox(height: Sp.lg),
          for (final (i, h) in todays.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            _HabitCard(key: ValueKey(h.id), habit: h, today: today),
          ],
          if (resting.isNotEmpty) ...[
            const MLabel('Hoy descansan'),
            for (final (i, h) in resting.indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              _HabitCard(key: ValueKey(h.id), habit: h, today: today, resting: true),
            ],
          ],
          const SizedBox(height: Sp.lg),
          _Consistency(habits: habits, today: today),
        ],
      ),
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({super.key, required this.habit, required this.today, this.resting = false});
  final Habit habit;
  final DateTime today;
  final bool resting;

  @override
  Widget build(BuildContext context) {
    final h = habit;
    final c = h.colorValue;
    final done = h.doneOn(today);
    final streak = h.currentStreak(today);
    final count = h.countOn(today);
    final meta = <String>[
      if (h.goal > 1) '$count/${h.goal}${h.unit.isEmpty ? '' : ' ${h.unit}'}',
      h.weekdays.isEmpty ? (h.timesPerWeek > 0 ? '${h.timesPerWeek} por semana' : 'Diario') : '${h.weekdays.length} días/sem',
      if (h.area.isNotEmpty) h.area,
    ];
    void open() {
      HapticFeedback.selectionClick();
      HabitNav.open.value = h.id;
    }

    return MPress(
      onTap: open,
      radius: M.radius,
      scale: .98,
      child: AnimatedContainer(
        duration: MMo.enter,
        curve: MMo.ease,
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: BoxDecoration(
          color: done ? Color.alphaBlend(c.withValues(alpha: .07), M.card) : M.card,
          borderRadius: BorderRadius.circular(M.radius),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            SizedBox(width: 28, child: Center(child: h.emoji.isNotEmpty ? Glyph(h.emoji, size: 24, color: c) : Icon(Ic.flame, size: 24, color: c))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, letterSpacing: -.2, color: resting ? C.muted : C.text)),
                const SizedBox(height: 3),
                Row(children: [
                  if (streak > 0) ...[
                    Icon(IcF.flame, size: 13, color: c),
                    const SizedBox(width: 3),
                    Text('$streak', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c, fontFeatures: const [FontFeature.tabularFigures()])),
                    const SizedBox(width: 8),
                  ],
                  Flexible(child: Text(meta.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: C.faint))),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            if (!resting) _Check(habit: h, today: today),
          ]),
          const SizedBox(height: 12),
          _WeekFlow(habit: h, today: today),
        ]),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.habit, required this.today});
  final Habit habit;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final h = habit;
    final c = h.colorValue;
    final done = h.doneOn(today);
    final count = h.countOn(today);
    final ratio = done ? 1.0 : (count / math.max(1, h.goal)).clamp(0.0, 1.0);
    return MPress(
      onTap: () {
        HapticFeedback.lightImpact();
        AppState.instance.habitTap(h, today);
      },
      scale: .88,
      wash: false,
      child: SizedBox(
        width: 46,
        height: 46,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: ratio),
          duration: MMo.draw,
          curve: MMo.ease,
          builder: (_, v, __) => CustomPaint(
            painter: _Arc(v, c),
            child: Center(
              child: AnimatedContainer(
                duration: MMo.enter,
                curve: MMo.ease,
                width: done ? 46 : 34,
                height: done ? 46 : 34,
                decoration: BoxDecoration(shape: BoxShape.circle, color: done ? c : Colors.transparent),
                child: MIconSwap(
                  child: done
                      ? MTick(key: const ValueKey('d'), size: 24, color: onAccent(c))
                      : (h.goal > 1
                          ? Text('$count', key: ValueKey('n$count'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c, fontFeatures: const [FontFeature.tabularFigures()]))
                          : const MTick(key: ValueKey('o'), size: 20, color: C.muted)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Arc extends CustomPainter {
  _Arc(this.v, this.color);
  final double v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 3.5;
    final r = (Offset.zero & size).deflate(w / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = Colors.white.withValues(alpha: .12));
    if (v <= 0) return;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v.clamp(0, 1), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = color);
  }

  @override
  bool shouldRepaint(_Arc o) => o.v != v || o.color != color;
}

class _WeekFlow extends StatelessWidget {
  const _WeekFlow({required this.habit, required this.today});
  final Habit habit;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final h = habit;
    final c = h.colorValue;
    final ws = AppState.instance.weekStart;
    final start = addDays(today, -((today.weekday - ws) % 7));
    final days = [for (var i = 0; i < 7; i++) addDays(start, i)];
    final done = [for (final d in days) !d.isAfter(today) && h.doneOn(d)];
    return SizedBox(
      height: 30,
      child: Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(builder: (_) {
              final d = days[i];
              final on = done[i];
              final joinL = on && i > 0 && done[i - 1];
              final joinR = on && i < 6 && done[i + 1];
              final isToday = d == today;
              final future = d.isAfter(today);
              final off = !h.scheduledOn(d);
              const r = Radius.circular(10);
              return Padding(
                padding: EdgeInsets.only(left: joinL ? 0 : 2, right: joinR ? 0 : 2),
                child: AnimatedContainer(
                  duration: MMo.enter,
                  curve: MMo.ease,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? c : (future || off ? Colors.transparent : Colors.white.withValues(alpha: .05)),
                    borderRadius: BorderRadius.horizontal(left: joinL ? Radius.zero : r, right: joinR ? Radius.zero : r),
                    border: isToday && !on ? Border.all(color: Colors.white.withValues(alpha: .28)) : null,
                  ),
                  child: Text(DateFormat('EEEEE', 'es').format(d).toUpperCase(),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: on ? onAccent(c).withValues(alpha: .85) : (future || off ? C.ghost : C.dim))),
                ),
              );
            }),
          ),
      ]),
    );
  }
}

class _Consistency extends StatelessWidget {
  const _Consistency({required this.habits, required this.today});
  final List<Habit> habits;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    const weeks = 18;
    final ws = AppState.instance.weekStart;
    final thisWeek = addDays(today, -((today.weekday - ws) % 7));
    final first = addDays(thisWeek, -7 * (weeks - 1));
    var sum = 0.0;
    var n = 0;
    double ratio(DateTime d) {
      final due = habits.where((h) => h.scheduledOn(d) && !d.isBefore(dateOnly(h.start ?? h.createdAt))).toList();
      if (due.isEmpty) return -1;
      final r = due.where((h) => h.doneOn(d)).length / due.length;
      sum += r;
      n++;
      return r;
    }

    final cells = [
      for (var w = 0; w < weeks; w++) [for (var i = 0; i < 7; i++) addDays(first, w * 7 + i)],
    ];
    final values = [for (final col in cells) [for (final d in col) d.isAfter(today) ? -2.0 : ratio(d)]];
    return MCard(
      onTap: () => Nav.instance.go(Dest.stats),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('Constancia', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: C.text))),
          Text(n == 0 ? 'Aún sin datos' : '${(sum / n * 100).round()} % de constancia', style: const TextStyle(fontSize: 13, color: C.faint)),
          const SizedBox(width: 4),
          const Icon(Ic.chevronRight, size: 16, color: C.dim),
        ]),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          const gap = 3.0;
          final cell = (c.maxWidth - gap * (weeks - 1)) / weeks;
          return SizedBox(
            height: cell * 7 + gap * 6,
            child: Row(children: [
              for (var w = 0; w < weeks; w++) ...[
                if (w > 0) const SizedBox(width: gap),
                Column(children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(height: gap),
                    Container(
                      width: cell,
                      height: cell,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(cell * .28),
                        color: switch (values[w][i]) {
                          -2.0 => Colors.transparent,
                          < 0 => Colors.white.withValues(alpha: .03),
                          0.0 => Colors.white.withValues(alpha: .06),
                          final r => M.green.withValues(alpha: .25 + .75 * r),
                        },
                      ),
                    ),
                  ],
                ]),
              ],
            ]),
          );
        }),
      ]),
    );
  }
}
