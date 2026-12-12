import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../app/icons.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart' show EdgeFade;
import '../ui/glyph.dart';
import '../ui/kit.dart' show Ring;
import '../ui/habits/habits_view.dart' show HabitNav;
import 'm_kit.dart';
import '../app/lang.dart';

const _fire = C.sand;

class MHabitStats extends StatefulWidget {
  const MHabitStats({super.key});

  @override
  State<MHabitStats> createState() => _MHabitStatsState();
}

class _MHabitStatsState extends State<MHabitStats> {
  String? _scope;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final habits = s.habits.values.where((h) => !h.archived).toList()..sort((a, b) => a.order.compareTo(b.order));
    final scoped = _scope == null ? habits : habits.where((h) => h.id == _scope).toList();
    final one = scoped.length == 1 && _scope != null ? scoped.first : null;
    final accent = one?.colorValue ?? _fire;
    final pad = MediaQuery.paddingOf(context);

    final st = _Stats(scoped, today);
    final current = st.current, best = st.best, rate = st.rate, perfect = st.perfect, perfectRun = st.perfectRun, total = st.total;
    final weekday = st.weekday, monthly = st.monthly;
    final dayFrac = st.dayFrac;
    final ranked = [...habits]..sort((a, b) => b.rate(today).compareTo(a.rate(today)));
    var k = 0;
    Widget reveal(Widget child) => _Reveal(index: k++, child: child);

    return Scaffold(
      backgroundColor: M.bg,
      body: Padding(
        padding: EdgeInsets.only(top: pad.top),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, 0),
              child: Row(
                children: [
                  MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: Sp.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          tr('Stats', 'Estadísticas'),
                          maxLines: 1,
                          style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.1, color: C.text),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          one?.name ?? tr('All your habits', 'Todos tus hábitos'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: Fs.sm, color: C.faint),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Sp.md),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: M.side),
                children: [
                  _Chip(label: tr('All', 'Todos'), on: _scope == null, onTap: () => setState(() => _scope = null)),
                  for (final h in habits) _Chip(label: h.name, emoji: h.emoji, color: h.colorValue, on: _scope == h.id, onTap: () => setState(() => _scope = h.id)),
                ],
              ),
            ),
            Expanded(
              child: EdgeFade(
                top: 28,
                bottom: 40,
                child: ListView(
                  key: ValueKey(_scope),
                  padding: EdgeInsets.fromLTRB(M.side, Sp.md, M.side, pad.bottom + Sp.x3),
                  children: [
                    reveal(_Hero(current: current, best: best, perfectRun: perfectRun, color: accent)),
                    const SizedBox(height: 10),
                    reveal(
                      Row(
                        children: [
                          Expanded(
                            child: _Mini(icon: Ic.circleCheck, color: accent, value: '$total', label: tr('Times this year', 'Veces este año')),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _Mini(icon: SolarIconsOutline.cupStar, color: C.amber, value: '$best', label: tr('Best streak', 'Mejor racha')),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    reveal(
                      Row(
                        children: [
                          Expanded(
                            child: _Mini(icon: Ic.target, color: C.blue, value: '$rate %', label: tr('Done in 30 days', 'Cumplido en 30 días')),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _Mini(icon: Ic.sparkle, color: C.violet, value: '$perfect', label: tr('Perfect days (30 d)', 'Días perfectos (30 d)')),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    reveal(
                      _Card(
                        title: tr('Last year', 'Último año'),
                        child: _Heat(today: today, frac: dayFrac, color: accent),
                      ),
                    ),
                    const SizedBox(height: 10),
                    reveal(
                      _Card(
                        title: tr('When you do it', 'Cuándo lo cumples'),
                        sub: tr('Last 12 weeks', 'Últimas 12 semanas'),
                        child: _Weekdays(values: weekday, color: accent),
                      ),
                    ),
                    const SizedBox(height: 10),
                    reveal(
                      _Card(
                        title: tr('By month', 'Por meses'),
                        child: _Months(values: monthly, today: today, color: accent),
                      ),
                    ),
                    if (_scope == null && ranked.isNotEmpty) ...[
                      MLabel(tr('By habit · 30 days', 'Por hábito · 30 días')),
                      reveal(
                        MGroup(
                          inset: 58,
                          children: [
                            for (final h in ranked)
                              MPress(
                                scale: 1,
                                onTap: () => setState(() => _scope = h.id),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 28,
                                        child: Center(
                                          child: h.emoji.isNotEmpty ? Glyph(h.emoji, size: 22, color: h.colorValue) : Icon(Ic.flame, size: 22, color: h.colorValue),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    h.name,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text),
                                                  ),
                                                ),
                                                Text(
                                                  '${(h.rate(today) * 100).round()} %',
                                                  style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()]),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            _Bar(value: h.rate(today), color: h.colorValue),
                                            const SizedBox(height: 6),
                                            Text(tr('Streak ${h.currentStreak(today)} · best ${h.bestStreak()}', 'Racha ${h.currentStreak(today)} · mejor ${h.bestStreak()}'), style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (one != null) ...[
                      const SizedBox(height: 14),
                      reveal(
                        MPress(
                          onTap: () {
                            Navigator.of(context).maybePop();
                            HabitNav.open.value = one.id;
                          },
                          radius: 999,
                          child: Container(
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(999)),
                            child: Text(
                              tr('Open the habit', 'Abrir el hábito'),
                              style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stats {
  _Stats(this.scoped, this.today) {
    for (var i = 0; i < 365; i++) {
      final d = addDays(today, -i);
      var c = 0;
      for (final h in scoped) {
        if (h.doneOn(d)) c++;
      }
      total += c;
      if (i < 84) {
        weekday[d.weekday - 1] += scoped.isEmpty ? 0 : c / scoped.length;
        weekdayN[d.weekday - 1]++;
      }
      final m = (today.year - d.year) * 12 + today.month - d.month;
      if (m < 12) monthly[11 - m] += c;
    }
    for (var i = 0; i < 7; i++) {
      weekday[i] = weekdayN[i] == 0 ? 0 : weekday[i] / weekdayN[i];
    }
    current = scoped.isEmpty ? 0 : scoped.map((h) => h.currentStreak(today)).reduce(math.max);
    best = scoped.isEmpty ? 0 : scoped.map((h) => h.bestStreak()).reduce(math.max);
    rate = scoped.isEmpty ? 0 : (scoped.fold<double>(0, (a, h) => a + h.rate(today)) / scoped.length * 100).round();
    for (var i = 0; i < 30; i++) {
      if (scoped.isNotEmpty && dayFrac(addDays(today, -i)) >= 1) perfect++;
    }
    for (var i = 0; i < 400; i++) {
      final d = addDays(today, -i);
      if (dayFrac(d) >= 1) {
        perfectRun++;
      } else if (i > 0) {
        break;
      }
    }
  }

  final List<Habit> scoped;
  final DateTime today;
  var total = 0;
  final weekday = List.filled(7, 0.0);
  final weekdayN = List.filled(7, 0);
  final monthly = List.filled(12, 0);
  var current = 0;
  var best = 0;
  var rate = 0;
  var perfect = 0;
  var perfectRun = 0;

  double dayFrac(DateTime d) {
    if (scoped.isEmpty) return 0;
    var n = 0;
    for (final h in scoped) {
      if (h.doneOn(d)) n++;
    }
    return n / scoped.length;
  }
}

class HabitStatsBody extends StatelessWidget {
  const HabitStatsBody({super.key, required this.habit});
  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final st = _Stats([habit], today);
    final accent = habit.colorValue;
    var k = 0;
    Widget reveal(Widget child) => _Reveal(index: k++, child: child);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      reveal(_Hero(current: st.current, best: st.best, perfectRun: 0, color: accent)),
      const SizedBox(height: 10),
      reveal(Row(children: [
        Expanded(child: _Mini(icon: Ic.circleCheck, color: accent, value: '${st.total}', label: tr('Times this year', 'Veces este año'))),
        const SizedBox(width: 10),
        Expanded(child: _Mini(icon: SolarIconsOutline.cupStar, color: C.amber, value: '${st.best}', label: tr('Best streak', 'Mejor racha'))),
      ])),
      const SizedBox(height: 10),
      reveal(Row(children: [
        Expanded(child: _Mini(icon: Ic.target, color: C.blue, value: '${st.rate} %', label: tr('Done in 30 days', 'Cumplido en 30 días'))),
        const SizedBox(width: 10),
        Expanded(child: _Mini(icon: Ic.sparkle, color: C.violet, value: '${st.perfect}', label: tr('Days done (30 d)', 'Días cumplidos (30 d)'))),
      ])),
      const SizedBox(height: 10),
      reveal(_Card(title: tr('Last year', 'Último año'), child: _Heat(today: today, frac: st.dayFrac, color: accent))),
      const SizedBox(height: 10),
      reveal(_Card(title: tr('When you do it', 'Cuándo lo cumples'), sub: tr('Last 12 weeks', 'Últimas 12 semanas'), child: _Weekdays(values: st.weekday, color: accent))),
      const SizedBox(height: 10),
      reveal(_Card(title: tr('By month', 'Por meses'), child: _Months(values: st.monthly, today: today, color: accent))),
    ]);
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 420 + index * 60),
    curve: Interval(math.min(.6, index * .08), 1, curve: Curves.easeOutCubic),
    builder: (_, v, c) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c),
    ),
    child: child,
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap, this.emoji = '', this.color});
  final String label;
  final String emoji;
  final Color? color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: MPress(
      onTap: onTap,
      radius: 999,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.only(left: emoji.isEmpty && color == null ? 16 : 10, right: 16),
        decoration: BoxDecoration(color: on ? C.s7 : M.card, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (emoji.isNotEmpty) ...[Glyph(emoji, size: 17, color: color), const SizedBox(width: 7)] else if (color != null) ...[Icon(Ic.flame, size: 16, color: color), const SizedBox(width: 7)],
            Text(
              label,
              style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: on ? C.text : C.muted),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.current, required this.best, required this.perfectRun, required this.color});
  final int current;
  final int best;
  final int perfectRun;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final goal = math.max(best, 7);
    final record = current >= best && current > 0;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
      child: Row(children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: goal == 0 ? 0 : (current / goal).clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => Ring(value: v, size: 84, stroke: 7, color: color, child: Icon(Ic.flame, size: 32, color: current > 0 ? color : C.faint)),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: current.toDouble()),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => Text('${v.round()}', style: const TextStyle(fontSize: 40, height: 1, fontWeight: FontWeight.w800, color: C.text, letterSpacing: -1.2, fontFeatures: [FontFeature.tabularFigures()])),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(current == 1 ? tr('day streak', 'día de racha') : tr('day streak', 'días de racha'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text2)),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Text(
              record
                  ? tr('It\'s your best streak! Keep it up.', '¡Es tu mejor racha! Sigue así.')
                  : best == 0
                  ? tr('Do all your habits in one day and start your first streak.', 'Cumple todos tus hábitos un día y empieza tu primera racha.')
                  : tr('Your record is $best days. ${math.max(0, best - current)} to go.', 'Tu récord son $best días. Te faltan ${math.max(0, best - current)}.'),
              style: const TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.35),
            ),
            if (perfectRun > 1) ...[const SizedBox(height: 4), Text(tr('$perfectRun days in a row doing it all', '$perfectRun días seguidos cumpliéndolo todo'), style: const TextStyle(fontSize: Fs.sm, color: C.muted))],
          ]),
        ),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.icon, required this.color, required this.value, required this.label});
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
    decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(height: 12),
        Text(
          value,
          maxLines: 1,
          style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w800, letterSpacing: -.6, color: C.text, fontFeatures: [FontFeature.tabularFigures()]),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: Fs.xs, color: C.faint),
        ),
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.sub});
  final String title;
  final String? sub;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
    decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, color: C.text),
              ),
            ),
            if (sub != null) Text(sub!, style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
          ],
        ),
        const SizedBox(height: 14),
        child,
      ],
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.color});
  final double value;
  final Color color;
  static const double height = 5;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: .06))),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => FractionallySizedBox(
              widthFactor: v,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height)),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Heat extends StatelessWidget {
  const _Heat({required this.today, required this.frac, required this.color});
  final DateTime today;
  final double Function(DateTime) frac;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const weeks = 53;
    const cell = 12.0, gap = 3.0;
    final end = addDays(today, 7 - today.weekday);
    final start = addDays(end, -7 * weeks + 1);
    final months = <(int, String)>[];
    for (var w = 0; w < weeks; w++) {
      final d = addDays(start, w * 7);
      if (w == 0 || d.day <= 7) months.add((w, DateFormat('MMM', Lang.code).format(d).replaceAll('.', '')));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 7 * (cell + gap) + 18,
          child: ListView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            children: [
              SizedBox(
                width: weeks * (cell + gap),
                child: Stack(
                  children: [
                    for (final (w, m) in months)
                      if (w < weeks - 1)
                        Positioned(
                          left: w * (cell + gap),
                          top: 0,
                          child: Text(m, style: const TextStyle(fontSize: Fs.xxs, color: C.faint)),
                        ),
                    Positioned(
                      top: 18,
                      left: 0,
                      child: Row(
                        children: [
                          for (var w = 0; w < weeks; w++)
                            Padding(
                              padding: const EdgeInsets.only(right: gap),
                              child: Column(
                                children: [
                                  for (var d = 0; d < 7; d++)
                                    Builder(
                                      builder: (_) {
                                        final day = addDays(start, w * 7 + d);
                                        final future = day.isAfter(today);
                                        final f = future ? 0.0 : frac(day);
                                        return Container(
                                          width: cell,
                                          height: cell,
                                          margin: const EdgeInsets.only(bottom: gap),
                                          decoration: BoxDecoration(
                                            color: future ? Colors.transparent : (f == 0 ? Colors.white.withValues(alpha: .06) : color.withValues(alpha: .3 + .7 * f)),
                                            borderRadius: BorderRadius.circular(3),
                                            border: day == today ? Border.all(color: C.text2, width: 1.2) : null,
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(tr('Less', 'Menos'), style: TextStyle(fontSize: Fs.xxs, color: C.faint)),
            const SizedBox(width: 6),
            for (final a in const [0.0, .35, .6, 1.0])
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  color: a == 0 ? Colors.white.withValues(alpha: .06) : color.withValues(alpha: .3 + .7 * a),
                  borderRadius: BorderRadius.circular(2.5),
                ),
              ),
            const SizedBox(width: 3),
            Text(tr('More', 'Más'), style: TextStyle(fontSize: Fs.xxs, color: C.faint)),
          ],
        ),
      ],
    );
  }
}

class _Weekdays extends StatelessWidget {
  const _Weekdays({required this.values, required this.color});
  final List<double> values;
  final Color color;

  static final _names = Lang.es ? ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'] : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  Widget build(BuildContext context) {
    final top = values.reduce(math.max);
    final bestI = values.indexOf(top);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 120,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '${(values[i] * 100).round()}%',
                          style: TextStyle(fontSize: Fs.xxs, color: i == bestI && top > 0 ? C.text : C.faint, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                        const SizedBox(height: 4),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: top > 0 ? values[i] / top : 0),
                          duration: Duration(milliseconds: 600 + i * 60),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, _) => Container(
                            height: math.max(6, 92 * v),
                            decoration: BoxDecoration(
                              color: values[i] == 0 ? Colors.white.withValues(alpha: .07) : (i == bestI ? color : color.withValues(alpha: .35)),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Text(
                  'LMXJVSD'[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: i == bestI && top > 0 ? C.text : C.faint),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(top > 0 ? tr('Your best day is ${_names[bestI]}.', 'Tu mejor día es el ${_names[bestI]}.') : tr('Once you do your habits you\'ll see here which days work best for you.', 'Cuando cumplas hábitos verás aquí qué días te van mejor.'), style: const TextStyle(fontSize: Fs.sm, color: C.muted)),
      ],
    );
  }
}

class _Months extends StatelessWidget {
  const _Months({required this.values, required this.today, required this.color});
  final List<int> values;
  final DateTime today;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final top = math.max(1, values.reduce(math.max));
    return SizedBox(
      height: 130,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 12; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (values[i] > 0)
                      Text(
                        '${values[i]}',
                        maxLines: 1,
                        style: const TextStyle(fontSize: Fs.micro, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]),
                      ),
                    const SizedBox(height: 4),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: values[i] / top),
                      duration: Duration(milliseconds: 600 + i * 40),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Container(
                        height: math.max(4, 86 * v),
                        decoration: BoxDecoration(
                          color: values[i] == 0 ? Colors.white.withValues(alpha: .07) : (i == 11 ? color : color.withValues(alpha: .4)),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      DateFormat('MMMMM', Lang.code).format(DateTime(today.year, today.month - 11 + i)).toUpperCase(),
                      style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w600, color: i == 11 ? C.text : C.faint),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
