import 'dart:math';

import '../../mobile/m_habits.dart';
import '../../mobile/m_kit.dart' show M, MRound;
import '../../mobile/m_habit_stats.dart' show HabitStatsBody;
import 'package:flutter/material.dart';

import '../motion/motion.dart' show FlowText, NumberFlow;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../../app/icons.dart';
import '../glyph.dart';
import '../empty.dart';
import '../kit.dart';
import '../pickers.dart';
import '../../logic/recurrence.dart' show weekdayLong;
import '../../app/lang.dart';

part 'habit_editor.dart';

final habitPresets = [
  (tr('Drink water', 'Beber agua'), 'drop', 0xFF3D8BFF, 8, 'vasos'),
  (tr('Read', 'Leer'), 'book', 0xFFFF9F0A, 20, tr('pages', 'páginas')),
  (tr('Meditate', 'Meditar'), 'leaf', 0xFF30D158, 1, ''),
  (tr('Exercise', 'Ejercicio'), 'person', 0xFFFF5A4E, 1, ''),
  (tr('Sleep 8 h', 'Dormir 8 h'), 'moon', 0xFF5E5CE6, 1, ''),
  (tr('No social media', 'Sin redes'), 'phoneOff', 0xFFFF5A4E, 1, ''),
  (tr('Study', 'Estudiar'), 'student', 0xFFFFCF33, 2, 'horas'),
  (tr('Walk', 'Caminar'), 'walk', 0xFF2ED3C6, 10000, 'pasos'),
  (tr('Fruit', 'Fruta'), 'apple', 0xFFFF5E8E, 3, 'piezas'),
  (tr('Daily', 'Diario'), 'pen', 0xFFBF5AF2, 1, ''),
];

final _partNames = {
  HabitPart.any: tr('Any', 'Cualquiera'),
  HabitPart.morning: tr('Tomorrow', 'Mañana'),
  HabitPart.afternoon: tr('Afternoon', 'Tarde'),
  HabitPart.evening: tr('Evening', 'Noche'),
};

abstract final class _Memo {
  static int ver = 0;
  static bool _hooked = false;
  static final _cur = <String, (int, String, int)>{};
  static final _best = <String, (int, String, int)>{};

  static void _hook() {
    if (_hooked) return;
    _hooked = true;
    AppState.instance.addListener(() => ver++);
  }

  static int _get(Map<String, (int, String, int)> m, Habit h, DateTime today, int Function() f) {
    _hook();
    final k = dayKey(today);
    final c = m[h.id];
    if (c != null && c.$1 == ver && c.$2 == k) return c.$3;
    final n = f();
    m[h.id] = (ver, k, n);
    return n;
  }

  static int streak(Habit h, DateTime today) => _get(_cur, h, today, () => h.currentStreak(today));
  static int best(Habit h, DateTime today) => _get(_best, h, today, h.bestStreak);
}

DateTime _firstOf(Habit h) => dateOnly(h.start ?? h.createdAt);

abstract final class HabitNav {
  static final open = ValueNotifier<String?>(null);

  static bool debugNew = false;
}

class HabitsView extends StatelessWidget {
  const HabitsView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: HabitNav.open,
      builder: (context, id, _) => AnimatedSwitcher(
        duration: Mo.page,
        switchInCurve: Mo.ease,
        child: id != null && AppState.instance.habits[id] != null
            ? BackLayer(key: ValueKey(id), hideDock: false, onBack: () => HabitNav.open.value = null, child: HabitDetailPage(id: id))
            : KeyedSubtree(key: const ValueKey('list'), child: _list(context)),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final s = context.watch<AppState>();
    if (HabitNav.debugNew) {
      HabitNav.debugNew = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => editHabit(context, null));
    }
    final today = dateOnly(DateTime.now());
    final habits = s.habits.values.where((h) => !h.archived).toList()..sort((a, b) => a.order.compareTo(b.order));
    final todays = habits.where((h) => h.scheduledOn(today)).toList();
    final resting = habits.where((h) => !h.scheduledOn(today)).toList();
    final done = todays.where((h) => h.doneOn(today)).length;
    final archived = s.habits.values.where((h) => h.archived).toList();

    Widget group(String t, {String? trailing}) => Padding(
          padding: const EdgeInsets.fromLTRB(Sp.sm + 2, Sp.xl, Sp.sm + 2, Sp.sm),
          child: Row(children: [
            Text(t, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w400, color: C.faint)),
            const Spacer(),
            if (trailing != null) Text(trailing, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w400, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        );

    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 620;
      if (narrow && habits.isNotEmpty && MediaQuery.sizeOf(context).width < 600) return MHabits(habits: habits, onMenu: onMenu);
      final side = c.maxWidth >= 1180 && habits.isNotEmpty;
      final pad = narrow ? Sp.md : Sp.xl;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageHead(
          title: tr('Habits', 'Hábitos'),
          sub: habits.isEmpty ? tr('Start with a small one', 'Empieza con uno pequeño') : (todays.isEmpty ? tr('All resting today', 'Hoy todos descansan') : tr('$done of ${todays.length} done today', '$done de ${todays.length} hechos hoy')),
          onMenu: onMenu,
          maxWidth: narrow ? null : (side ? 1120 : 760),
          actions: [
            if (habits.isNotEmpty) Btn(tr('Stats', 'Estadísticas'), icon: Ic.chartPie, ghost: true, onTap: () => showHabitStats(context)),
            Btn(tr('New habit', 'Nuevo hábito'), icon: Ic.plus, onTap: () => editHabit(context, null)),
          ],
        ),
        Expanded(
          child: habits.isEmpty
              ? const _Gallery()
              : ListView(padding: EdgeInsets.fromLTRB(pad, 0, pad, Sp.x3 + 12), children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: side ? 1120 : 760),
                      child: _withSide(side, habits, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (todays.isNotEmpty && todays.every((h) => h.part == HabitPart.any)) ...[
                          group(tr('Today', 'Hoy'), trailing: narrow ? null : tr('Last 7 days', 'Últimos 7 días')),
                          _Group(children: [for (final h in todays) _HabitRow(habit: h, narrow: narrow)]),
                        ] else
                          for (final p in const [HabitPart.morning, HabitPart.afternoon, HabitPart.evening, HabitPart.any])
                            if (todays.any((h) => h.part == p)) ...[
                              group(p == HabitPart.any ? tr('Whenever you want', 'Cuando quieras') : _partNames[p]!,
                                  trailing: narrow || p != _firstPart(todays) ? null : tr('Last 7 days', 'Últimos 7 días')),
                              _Group(children: [for (final h in todays.where((h) => h.part == p)) _HabitRow(habit: h, narrow: narrow)]),
                            ],
                        if (resting.isNotEmpty) ...[
                          group(tr('Resting today', 'Descansan hoy')),
                          _Group(children: [for (final h in resting) _HabitRow(habit: h, narrow: narrow)]),
                        ],
                        const SizedBox(height: Sp.x2),
                        _Consistency(habits: habits),
                        group(tr('Ideas for the next one', 'Ideas para el siguiente')),
                        (MediaQuery.sizeOf(context).width < 600
                            ? (List<Widget> c) => SizedBox(
                                  height: 42,
                                  child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                                    for (final (i, w) in c.indexed) Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : Sp.sm), child: w),
                                  ]),
                                )
                            : (List<Widget> c) => Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: c))([
                          for (var i = 0; i < _templates.length; i++)
                            if (!habits.any((h) => h.name == _templates[i].$1))
                              Hover(
                                onTap: () => editHabit(context, null, preset: i),
                                r: R.md,
                                color: C.s3,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                builder: (hv) => Row(mainAxisSize: MainAxisSize.min, children: [
                                  Glyph(_templates[i].$2, size: 15, color: Color(_templates[i].$3)),
                                  const SizedBox(width: Sp.sm),
                                  Text(_templates[i].$1, style: TextStyle(color: hv ? C.text : C.text2, fontSize: Fs.sm, fontWeight: FontWeight.w400)),
                                  if (_templates[i].$6) ...[const SizedBox(width: 6), const Text('dejar', style: TextStyle(color: C.faint, fontSize: Fs.xxs))],
                                ]),
                              ),
                        ]),
                        if (archived.isNotEmpty) ...[
                          group(tr('Archived', 'Archivados')),
                          for (final h in archived)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2, vertical: Sp.xs),
                              child: Row(children: [
                                Glyph(h.emoji, color: h.colorValue, size: 16),
                                const SizedBox(width: Sp.md),
                                Expanded(child: Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: Fs.md, fontWeight: FontWeight.w400))),
                                Btn(tr('Restore', 'Recuperar'), dense: true, onTap: () => s.saveHabit(h..archived = false)),
                              ]),
                            ),
                        ],
                      ])),
                    ),
                  ),
                ]),
        ),
      ]);
    });
  }

  Widget _withSide(bool side, List<Habit> habits, Widget list) {
    if (!side) return list;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: list),
      const SizedBox(width: Sp.xl),
      SizedBox(width: 300, child: Padding(padding: const EdgeInsets.only(top: Sp.xl), child: _HabitSide(habits: habits))),
    ]);
  }
}

class _HabitSide extends StatelessWidget {
  const _HabitSide({required this.habits});
  final List<Habit> habits;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final todays = habits.where((h) => h.scheduledOn(today)).toList();
    final done = todays.where((h) => h.doneOn(today)).length;
    final ratio = todays.isEmpty ? 0.0 : done / todays.length;
    final streaks = [for (final h in habits) (h, _Memo.streak(h, today))]..sort((a, b) => b.$2.compareTo(a.$2));
    final top = streaks.where((x) => x.$2 > 0).take(5).toList();
    final days = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
    double rateOn(DateTime d) {
      final sch = habits.where((h) => h.scheduledOn(d)).toList();
      return sch.isEmpty ? 0 : sch.where((h) => h.doneOn(d)).length / sch.length;
    }

    Widget card(String title, Widget child) => Container(
          margin: const EdgeInsets.only(bottom: Sp.md),
          padding: const EdgeInsets.all(Sp.lg),
          decoration: sqBox(color: C.s3, r: R.lg, border: C.line, shadow: kDepth),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text)),
            const SizedBox(height: Sp.md),
            child,
          ]),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      card(
        tr('Today', 'Hoy'),
        Row(children: [
          SizedBox(
            width: 76,
            height: 76,
            child: RepaintBoundary(child: TweenAnimationBuilder<double>(
              tween: Tween(end: ratio),
              duration: const Duration(milliseconds: 700),
              curve: Mo.settle,
              builder: (_, v, _) => Stack(alignment: Alignment.center, children: [
                SizedBox.expand(child: CircularProgressIndicator(value: v, strokeWidth: 7, strokeCap: StrokeCap.round, color: C.sand, backgroundColor: C.active)),
                Text('${(v * 100).round()} %', style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
            )),
          ),
          const SizedBox(width: Sp.lg),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FlowText('$done de ${todays.length}', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
              const SizedBox(height: 2),
              Text(todays.isEmpty ? tr('All resting today', 'Hoy todos descansan') : (done == todays.length ? tr('Full day!', '¡Día completo!') : tr('${todays.length - done} to go', 'Te quedan ${todays.length - done}')),
                  style: TextStyle(fontSize: Fs.sm, color: done == todays.length && todays.isNotEmpty ? C.green : C.faint)),
            ]),
          ),
        ]),
      ),
      card(
        tr('Best streaks', 'Mejores rachas'),
        top.isEmpty
            ? Text(tr('Check off a habit today to start a streak.', 'Marca un hábito hoy para empezar una racha.'), style: TextStyle(fontSize: Fs.sm, color: C.faint))
            : Column(children: [
                for (final (h, n) in top)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Sp.sm),
                    child: Row(children: [
                      Glyph(h.emoji, size: 15, color: h.colorValue),
                      const SizedBox(width: Sp.sm),
                      Expanded(child: Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.text2, fontWeight: FontWeight.w400))),
                      const Icon(IcF.flame, size: 13, color: C.sand),
                      const SizedBox(width: 3),
                      Text('$n', style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
                    ]),
                  ),
              ]),
      ),
      card(
        tr('Last 7 days', 'Últimos 7 días'),
        SizedBox(
          height: 96,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in days)
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: rateOn(d)),
                    duration: const Duration(milliseconds: 600),
                    curve: Mo.settle,
                    builder: (_, v, _) => Container(
                      height: max(4, 64 * v),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: d == today ? C.sand : C.sand.withValues(alpha: .35),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(weekdayShort[d.weekday - 1].substring(0, 1), style: TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w600, color: d == today ? C.text : C.dim)),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }
}

HabitPart _firstPart(List<Habit> hs) =>
    const [HabitPart.morning, HabitPart.afternoon, HabitPart.evening, HabitPart.any].firstWhere((p) => hs.any((h) => h.part == p), orElse: () => HabitPart.any);

Future<void> habitMenu(BuildContext context, Habit h, Offset at) async {
  final s = AppState.instance;
  final today = dateOnly(DateTime.now());
  final skipped = h.skips.contains(dayKey(today));
  final v = await menuAt<String>(context, at, [
    MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.chartColumn),
    MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil),
    MenuOpt('skip', skipped ? tr('Count today again', 'Volver a contar hoy') : tr('Skip today', 'Saltar hoy'), icon: Ic.skipForward, divider: true),
    MenuOpt('pause', tr('Pause for a few days…', 'Pausar unos días…'), icon: Ic.pause),
    MenuOpt('archive', h.archived ? tr('Restore', 'Recuperar') : tr('Archive', 'Archivar'), icon: Ic.archive, divider: true),
  ]);
  if (!context.mounted || v == null) return;
  switch (v) {
    case 'open':
      HabitNav.open.value = h.id;
    case 'edit':
      editHabit(context, h);
    case 'skip':
      s.habitSkip(h, today);
      toast(context, skipped ? tr('Today counts again', 'Hoy vuelve a contar') : tr('Today skipped: it doesn\'t break the streak', 'Hoy saltado: no rompe la racha'), undo: true);
    case 'pause':
      final r = await showDateRangePicker(context: context, firstDate: today, lastDate: DateTime(today.year + 2), initialDateRange: DateTimeRange(start: today, end: addDays(today, 6)));
      if (r == null || !context.mounted) return;
      s.habitPause(h, r.start, r.end);
      toast(context, tr('Paused from ${DateFormat('MMM d', 'en').format(r.start)} to ${DateFormat('MMM d', 'en').format(r.end)}', tr('Paused from ${DateFormat('MMM d', 'en').format(r.start)} to ${DateFormat('MMM d', 'en').format(r.end)}', 'En pausa del ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(r.start)} al ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(r.end)}')), undo: true);
    case 'archive':
      s.saveHabit(h..archived = !h.archived, label: h.archived ? tr('Archive habit', 'Archivar hábito') : tr('Restore habit', 'Recuperar hábito'));
  }
}

class _HabitRow extends StatefulWidget {
  const _HabitRow({required this.habit, required this.narrow});
  final Habit habit;
  final bool narrow;
  @override
  State<_HabitRow> createState() => _HabitRowState();
}

class _HabitRowState extends State<_HabitRow> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final h = widget.habit;
    final today = dateOnly(DateTime.now());
    final count = h.countOn(today);
    final done = h.doneOn(today);
    final streak = _Memo.streak(h, today);
    final scheduled = h.scheduledOn(today);
    final g = h.goalOn(today);
    final sub = h.restOn(today)
        ? tr('Skipped today · doesn\'t break the streak', 'Saltado hoy · no rompe la racha')
        : !scheduled
            ? tr('Rests today', 'Descansa hoy')
            : h.quit
                ? (done ? (streak <= 1 ? tr('Clean day', 'Día limpio') : tr('$streak clean days', '$streak días limpios')) : tr('Slip logged today${count > 1 ? ' ($count)' : ''}', tr('Slip logged today${count > 1 ? ' ($count)' : ''}', 'Recaída apuntada hoy${count > 1 ? ' ($count)' : ''}')))
                : g > 1
                    ? tr('$count of $g${h.unit.isEmpty ? '' : ' ${h.unit}'}', '$count de $g${h.unit.isEmpty ? '' : ' ${h.unit}'}')
                    : (done ? tr('Done', 'Hecho') : tr('Pending', 'Pendiente'));
    final tail = [if (h.area.isNotEmpty) h.area].join();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => HabitNav.open.value = h.id,
        onSecondaryTapUp: (d) => habitMenu(context, h, d.globalPosition),
        onLongPressStart: (d) => habitMenu(context, h, d.globalPosition),
        child: AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2),
          decoration: BoxDecoration(color: _h ? C.hover : Colors.transparent, borderRadius: BorderRadius.circular(R.md)),
          child: Row(children: [
            Opacity(
              opacity: scheduled ? 1 : .45,
              child: _HabitButton(habit: h, count: count, done: done, color: h.colorValue, onTap: () => s.habitTap(h, today)),
            ),
            const SizedBox(width: Sp.md + 2),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Glyph(h.emoji, color: h.colorValue, size: 14),
                  const SizedBox(width: Sp.sm),
                  Flexible(
                    child: Text(h.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w400,
                          fontSize: Fs.md,
                          color: done && !h.quit ? C.muted : C.text,
                          decoration: done && !h.quit ? TextDecoration.lineThrough : null,
                          decorationColor: C.dim,
                        )),
                  ),
                ]),
                const SizedBox(height: 3),
                if (g > 1 && !h.quit && scheduled && !h.restOn(today))
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: FlowText(tail.isEmpty ? sub : '$sub · $tail', style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w400)),
                  )
                else
                  Text(tail.isEmpty ? sub : '$sub · $tail', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: h.quit && !done && scheduled ? C.red : C.faint, fontWeight: FontWeight.w400, fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
            if (!widget.narrow) ...[const SizedBox(width: Sp.lg), _WeekStrip(habit: h)],
            const SizedBox(width: Sp.lg),
            Tooltip(
              message: streak > 0 ? tr('Streak: $streak days', 'Racha: $streak días') : tr('No streak', 'Sin racha'),
              child: SizedBox(
                width: 48,
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Icon(streak > 0 ? IcF.flame : Ic.flame, size: 14, color: streak > 0 ? C.amber : C.ghost),
                  const SizedBox(width: 4),
                  NumberFlow(streak, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w400, color: streak > 0 ? C.text2 : C.dim)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Consistency extends StatelessWidget {
  const _Consistency({required this.habits});
  final List<Habit> habits;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    return LayoutBuilder(builder: (context, box) {
    final weeks = ((box.maxWidth - 2 * (Sp.lg + 2) - 26) / 18).floor().clamp(10, 53);
    final ws = AppState.instance.weekStart;
    final start = addDays(today, -((today.weekday - ws) % 7 + (weeks - 1) * 7));
    final (cells, perfect) = _ratios(start, weeks * 7, today);
    return Panel(
      padding: const EdgeInsets.fromLTRB(Sp.lg + 2, Sp.lg, Sp.lg + 2, Sp.lg + 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(tr('Consistency', 'Constancia'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
          const SizedBox(width: Sp.sm),
          Text(perfect == 1 ? tr('1 full day', '1 día completo') : tr('$perfect full days', '$perfect días completos'),
              style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w400, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: Sp.md + 2),
        LayoutBuilder(builder: (context, c) {
          final cell = ((c.maxWidth - 26) / weeks - 4).clamp(8.0, 16.0);
          return RepaintBoundary(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              for (var r = 0; r < 7; r++)
                SizedBox(
                  height: cell + 4,
                  width: 20,
                  child: r.isEven
                      ? Align(alignment: Alignment.centerLeft, child: Text(weekdayShort[(ws - 1 + r) % 7], style: const TextStyle(fontSize: Fs.xxs, color: C.dim, fontWeight: FontWeight.w400, height: 1)))
                      : null,
                ),
            ]),
            const SizedBox(width: 6),
            for (var w = 0; w < weeks; w++)
              Column(children: [
                for (var r = 0; r < 7; r++)
                  Builder(builder: (_) {
                    final d = addDays(start, w * 7 + r);
                    final future = d.isAfter(today);
                    final v = cells[w * 7 + r];
                    return Tooltip(
                      message: future ? '' : '${fmtShortDay(d, today)} · ${v < 0 ? tr('no habits', 'sin hábitos') : '${(v * 100).round()} %'}',
                      child: Container(
                        width: cell,
                        height: cell,
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: future ? Colors.transparent : (v <= 0 ? C.s4 : C.text.withValues(alpha: .18 + v * .6)),
                          borderRadius: BorderRadius.circular(3),
                          border: d == today ? Border.all(color: C.amber, width: 1.2) : (future ? Border.all(color: C.lineSoft) : null),
                        ),
                      ),
                    );
                  }),
              ]),
          ]));
        }),
      ]),
    );
    });
  }

  static String? _key;
  static (List<double>, int)? _val;

  (List<double>, int) _ratios(DateTime start, int n, DateTime today) {
    _Memo._hook();
    final key = '${_Memo.ver}|${dayKey(start)}|$n|${dayKey(today)}|${habits.map((h) => h.id).join(',')}';
    if (key == _key && _val != null) return _val!;
    final out = List<double>.filled(n, -1);
    var perfect = 0;
    for (var i = 0; i < n; i++) {
      final d = addDays(start, i);
      if (d.isAfter(today)) continue;
      final sch = habits.where((h) => !d.isBefore(_firstOf(h)) && h.scheduledOn(d)).toList();
      if (sch.isEmpty) continue;
      out[i] = sch.where((h) => h.doneOn(d)).length / sch.length;
      if (out[i] == 1) perfect++;
    }
    _key = key;
    return _val = (out, perfect);
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.habit});
  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final c = habit.colorValue;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 6; i >= 0; i--)
        Builder(builder: (_) {
          final d = addDays(today, -i);
          final done = habit.doneOn(d);
          final relapse = habit.relapseOn(d);
          final partial = habit.countOn(d) > 0 && !done && !relapse;
          final before = d.isBefore(_firstOf(habit));
          final sched = !before && habit.scheduledOn(d);
          final what = done
              ? (habit.quit ? tr('clean day', 'día limpio') : 'hecho')
              : relapse
                  ? tr('slip', 'recaída')
                  : partial
                      ? tr('partly done', 'a medias')
                      : before
                          ? tr('not started yet', 'aún no empezado')
                          : habit.restOn(d)
                              ? 'saltado'
                              : (sched ? tr('not done', 'sin hacer') : 'descanso');
          return Tooltip(
            message: '${toBeginningOfSentenceCase(DateFormat('EEEE d', Lang.code).format(d))} · $what',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => habit.quit ? AppState.instance.habitTap(habit, d) : AppState.instance.habitTap(habit, d, set: done ? 0 : habit.goalOn(d)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 8),
                  child: AnimatedContainer(
                    duration: Mo.fast,
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: done ? c : (relapse ? C.red.withValues(alpha: .55) : (partial ? c.withValues(alpha: .3) : (sched ? C.s4 : Colors.transparent))),
                      borderRadius: BorderRadius.circular(R.xs - 1),
                      border: d == today ? Border.all(color: C.text2, width: 1.2) : (sched || done || relapse ? null : Border.all(color: C.line)),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
    ]);
  }
}

class _HabitButton extends StatefulWidget {
  const _HabitButton({required this.habit, required this.count, required this.done, required this.color, required this.onTap});
  final Habit habit;
  final int count;
  final bool done;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_HabitButton> createState() => _HabitButtonState();
}

class _HabitButtonState extends State<_HabitButton> {
  bool _h = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.habit.goalOn(DateTime.now());
    final v = g <= 0 ? 0.0 : (widget.count / g).clamp(0.0, 1.0);
    final c = widget.color;
    return Tooltip(
      message: widget.done ? tr('Uncheck', 'Desmarcar') : (g > 1 ? tr('Add one · long-press to type', 'Sumar uno · mantén pulsado para escribir') : tr('Mark as done', 'Marcar como hecho')),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: () {
            haptic(!widget.done);
            widget.onTap();
          },
          onLongPress: g > 1
              ? () async {
                  final r = await askText(context, widget.habit.name, initial: '${widget.count}', hint: widget.habit.unit.isEmpty ? tr('Amount', 'Cantidad') : tr('Amount in ${widget.habit.unit}', 'Cantidad en ${widget.habit.unit}'));
                  final n = int.tryParse(r ?? '');
                  if (n != null) AppState.instance.habitTap(widget.habit, DateTime.now(), set: n);
                }
              : null,
          child: AnimatedOpacity(
            opacity: _down ? .8 : 1,
            duration: const Duration(milliseconds: 90),
            child: SizedBox(
              width: 34,
              height: 34,
              child: Stack(alignment: Alignment.center, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.done ? 0 : v),
                  duration: Mo.slow,
                  curve: Mo.ease,
                  builder: (_, x, __) => CustomPaint(size: const Size(34, 34), painter: _RingPainter(x, c, _h ? C.faint : C.dim)),
                ),
                AnimatedContainer(
                  duration: Mo.base,
                  curve: Mo.ease,
                  width: widget.done ? 34 : 0,
                  height: widget.done ? 34 : 0,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                ),
                AnimatedSwitcher(
                  duration: Mo.fast,
                  child: widget.done
                      ? CustomPaint(key: const ValueKey('d'), size: const Size(18, 18), painter: _BoldCheck(onAccent(c), 2.8))
                      : g > 1
                          ? Text('${widget.count}',
                              key: const ValueKey('n'),
                              style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w600, color: widget.count > 0 ? C.text : C.faint, fontFeatures: const [FontFeature.tabularFigures()]))
                          : CustomPaint(key: const ValueKey('o'), size: const Size(15, 15), painter: _BoldCheck(_h ? C.muted : Colors.transparent, 2.4)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.track);
  final double v;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);
    canvas.drawArc(r, 0, pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = track);
    if (v > 0) {
      canvas.drawArc(r, -pi / 2, pi * 2 * v.clamp(0, 1), false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.track != track;
}

class _Gallery extends StatelessWidget {
  const _Gallery();

  @override
  Widget build(BuildContext context) {
    return EmptyHero(
      icon: Ic.flame,
      title: tr('Small and every day', 'Pequeño y cada día'),
      body: tr('One to build or one to break. Tiqotiqo keeps the streak.', 'Uno para hacer o uno para dejar. Tiqotiqo lleva la racha.'),
      action: tr('New habit', 'Nuevo hábito'),
      onAction: () => editHabit(context, null),
      examplesLabel: tr('Ideas to start', 'Ideas para empezar'),
      examples: [for (var i = 0; i < _templates.length; i++) EmptyExample(_templates[i].$1, () => editHabit(context, null, preset: i), icon: glyphs[_templates[i].$2])],
    );
  }
}

const _habitFirst = ['star', 'drop', 'book', 'leaf', 'person', 'moon', 'phoneOff', 'student', 'walk', 'apple', 'pen', 'barbell', 'music', 'brain', 'sun', 'coffee', 'money', 'heart', 'fire', 'target'];

final habitGlyphs = [..._habitFirst, for (final k in glyphs.keys) if (k != 'dot' && !_habitFirst.contains(k)) k];

class HabitDetailPage extends StatefulWidget {
  const HabitDetailPage({super.key, required this.id});
  final String id;

  @override
  State<HabitDetailPage> createState() => _HabitDetailPageState();
}

const _moodIcons = [Ic.cloudRain, Ic.cloud, Ic.cloudSun, Ic.sun, Ic.sparkle];
final _moodNames = [tr('Very bad', 'Muy mal'), tr('Bad', 'Mal'), tr('Okay', 'Normal'), tr('Good', 'Bien'), tr('Great', 'Genial')];

class _HabitDetailPageState extends State<HabitDetailPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  String _freq(Habit h) {
    if (h.timesPerWeek > 0) return tr('${h.timesPerWeek} times per week', '${h.timesPerWeek} veces por semana');
    if (h.everyDays > 1) return tr('Every ${h.everyDays} days', 'Cada ${h.everyDays} días');
    if (h.weekdays.isNotEmpty && h.weekdays.length < 7) return [for (final d in h.weekdays) weekdayShort[d - 1]].join(' · ');
    return tr('Every day', 'Todos los días');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final h = s.habits[widget.id];
    if (h == null) return const SizedBox();
    final today = dateOnly(DateTime.now());
    final first = _month;
    final lead = (first.weekday - s.weekStart) % 7;
    final daysIn = DateTime(first.year, first.month + 1, 0).day;
    final total = h.log.values.fold<int>(0, (a, b) => a + b);
    final doneDays = h.quit
        ? [for (var d = dateOnly(h.start ?? h.createdAt); !d.isAfter(today); d = addDays(d, 1)) d].where(h.doneOn).length
        : h.log.keys.where((k) => h.doneOn(DateTime.parse(k))).length;
    final mood = h.mood[dayKey(today)];
    final color = h.colorValue;
    final doneToday = h.doneOn(today);

    final phone = MediaQuery.sizeOf(context).width < 600;
    Widget card({required Widget child, EdgeInsets padding = const EdgeInsets.all(Sp.lg)}) => Container(
          padding: padding,
          decoration: phone
              ? BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius))
              : BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line), boxShadow: kDepth),
          child: child,
        );
    Widget title(String t, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: Row(children: [
            Expanded(child: Text(t, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text))),
            ?trailing,
          ]),
        );

    final calendar = card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        title(
          toBeginningOfSentenceCase(DateFormat('MMMM y', Lang.code).format(_month)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconBtn(Ic.chevronLeft, size: 28, iconSize: 14, tip: tr('Previous month', 'Mes anterior'), onTap: () => setState(() => _month = DateTime(_month.year, _month.month - 1))),
            IconBtn(Ic.chevronRight, size: 28, iconSize: 14, tip: tr('Next month', 'Mes siguiente'), onTap: () => setState(() => _month = DateTime(_month.year, _month.month + 1))),
          ]),
        ),
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(child: Text(weekdayShort[(s.weekStart - 1 + i) % 7], textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w400, color: C.dim))),
        ]),
        const SizedBox(height: Sp.sm),
        for (var w = 0; w * 7 < lead + daysIn; w++)
          Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Builder(builder: (_) {
                  final n = w * 7 + i - lead + 1;
                  if (n < 1 || n > daysIn) return const SizedBox(height: 40);
                  final d = DateTime(first.year, first.month, n);
                  final done = h.doneOn(d);
                  final rest = h.restOn(d);
                  final part = h.countOn(d) > 0 && !done;
                  final future = d.isAfter(today);
                  final off = !done && !part && !rest && (d.isBefore(_firstOf(h)) || !h.scheduledOn(d));
                  final hasNote = h.notes.containsKey(dayKey(d));
                  return MouseRegion(
                    cursor: future ? MouseCursor.defer : SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: future ? null : (h.goalOn(d) > 1 || h.quit ? () => _editDay(context, h, d) : () => s.habitTap(h, d, set: done ? 0 : h.goalOn(d))),
                      onSecondaryTap: future ? null : () => _editDay(context, h, d),
                      onLongPress: future ? null : () => _editDay(context, h, d),
                      child: Center(
                        child: AnimatedContainer(
                          duration: Mo.fast,
                          width: 34,
                          height: 34,
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: done ? color.withValues(alpha: .9) : (part ? (h.quit ? C.red.withValues(alpha: .22) : color.withValues(alpha: .25)) : (rest ? C.hover : Colors.transparent)),
                            borderRadius: BorderRadius.circular(R.sm),
                            border: d == today ? Border.all(color: C.text2, width: 1.2) : null,
                          ),
                          child: Stack(alignment: Alignment.center, children: [
                            Text(rest ? '–' : '$n',
                                style: TextStyle(
                                  fontSize: Fs.xs,
                                  fontWeight: FontWeight.w600,
                                  color: done ? onAccent(color) : (future || rest || off ? C.dim : C.text2),
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                )),
                            if (hasNote) Positioned(bottom: 3, child: Container(width: 3, height: 3, decoration: BoxDecoration(shape: BoxShape.circle, color: done ? onAccent(color) : C.muted))),
                          ]),
                        ),
                      ),
                    ),
                  );
                }),
              ),
          ]),
        const SizedBox(height: Sp.sm),
        Text(
            MediaQuery.sizeOf(context).width < 600
                ? (h.goalOn(today) > 1 || h.quit ? tr('Tap a day to add an amount, note or mood', 'Toca un día para poner cantidad, nota o ánimo') : tr('Tap to check or uncheck · long-press for note, mood or amount', 'Toca para marcar o desmarcar · mantén para nota, ánimo o cantidad'))
                : (h.goalOn(today) > 1 || h.quit ? tr('Click a day to add an amount, note or mood', 'Clic en un día para poner cantidad, nota o ánimo') : tr('Click to check or uncheck · right-click for note, mood or amount', 'Clic marca o desmarca · clic derecho para nota, ánimo o cantidad')),
            style: const TextStyle(fontSize: Fs.xxs, color: C.dim)),
        if (h.targetDays > 0) ...[
          const SizedBox(height: Sp.md),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(minHeight: 4, value: (doneDays / h.targetDays).clamp(0, 1), color: color, backgroundColor: C.s5),
              ),
            ),
            const SizedBox(width: Sp.md),
            Text(tr('$doneDays of ${h.targetDays} days', '$doneDays de ${h.targetDays} días'), style: const TextStyle(fontSize: Fs.xs, color: C.muted, fontWeight: FontWeight.w400, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ],
      ]),
    );

    final stats = GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: Sp.sm + 2,
      crossAxisSpacing: Sp.sm + 2,
      childAspectRatio: 1.7,
      children: [
        _Stat(label: h.quit ? tr('Clean days in a row', 'Días limpios seguidos') : tr('Streak', 'Racha'), value: '${_Memo.streak(h, today)}', icon: IcF.flame, color: C.amber),
        _Stat(label: tr('Best streak', 'Mejor racha'), value: '${max(_Memo.best(h, today), _Memo.streak(h, today))}', icon: Ic.trophy),
        _Stat(label: tr('Last 30 days', 'Últimos 30 días'), value: '${(h.rate(today) * 100).round()} %', icon: Ic.chartPie),
        _Stat(label: h.quit ? tr('Total slips', 'Recaídas en total') : (h.unit.isEmpty || h.goal <= 1 ? tr('Total times', 'Veces en total') : tr('Total ${h.unit}', 'Total de ${h.unit}')), value: '$total', icon: Ic.sigma),
      ],
    );

    final todayCard = card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        title(tr('Today', 'Hoy')),
        if (h.quit)
          Btn(doneToday ? tr('Log a slip', 'Apuntar una recaída') : tr('Remove the slip (clean day)', tr('Remove the slip (clean day)', 'Quitar la recaída (día limpio)')), icon: doneToday ? Ic.plus : Ic.rotateCcw, onTap: () => s.habitTap(h, today))
        else if (h.goalOn(today) > 1)
          Row(children: [
            Expanded(
              child: Btn(doneToday ? tr('Done today · ${h.countOn(today)}/${h.goalOn(today)}', tr('Done today · ${h.countOn(today)}/${h.goalOn(today)}', 'Hecho hoy · ${h.countOn(today)}/${h.goalOn(today)}')) : '+${habitStep(h.goalOn(today))}${h.unit.isEmpty ? '' : ' ${h.unit.length > 3 && h.unit.endsWith('s') && habitStep(h.goalOn(today)) == 1 ? h.unit.substring(0, h.unit.length - 1) : h.unit}'} · ${h.countOn(today)}/${h.goalOn(today)}',
                  icon: doneToday ? IcF.circleCheck : Ic.plus, primary: !doneToday, onTap: () => s.habitTap(h, today, set: doneToday ? 0 : (h.countOn(today) + habitStep(h.goalOn(today))).clamp(0, h.goalOn(today)))),
            ),
            if (h.countOn(today) > 0 && !doneToday) ...[
              const SizedBox(width: Sp.sm),
              Btn('', icon: Ic.minus, onTap: () => s.habitTap(h, today, set: (h.countOn(today) - habitStep(h.goalOn(today))).clamp(0, h.goalOn(today)))),
            ],
          ])
        else
          Btn(doneToday ? tr('Done today', 'Hecho hoy') : tr('Mark done', 'Marcar hecho'), icon: doneToday ? IcF.circleCheck : Ic.circleCheck, primary: !doneToday, onTap: () => s.habitTap(h, today, set: doneToday ? 0 : h.goalOn(today))),
        const SizedBox(height: Sp.lg),
        Text(tr('How did it go?', '¿Cómo te ha ido?'), style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w400)),
        const SizedBox(height: Sp.xs),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var m = 1; m <= 5; m++)
            IconBtn(_moodIcons[m - 1], tip: _moodNames[m - 1], on: mood == m, color: mood == m ? C.text : null, onTap: () => s.habitMood(h, today, mood == m ? null : m)),
        ]),
        const SizedBox(height: Sp.sm),
        _NoteField(habit: h),
      ]),
    );

    final history = h.notes.isEmpty
        ? null
        : card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              title(tr('Notes', 'Notas'), trailing: Text('${h.notes.length}', style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
              for (final k in (h.notes.keys.toList()..sort((a, b) => b.compareTo(a))).take(30))
                Padding(
                  padding: const EdgeInsets.only(bottom: Sp.md),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : "EEEE, MMMM d", Lang.code).format(DateTime.parse(k))), style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w400)),
                        const SizedBox(height: 3),
                        Text(h.notes[k]!, style: const TextStyle(fontSize: Fs.md, color: C.text2, height: 1.45)),
                      ]),
                    ),
                    if (h.mood[k] != null) ...[
                      const SizedBox(width: Sp.md),
                      Tooltip(message: _moodNames[h.mood[k]! - 1], child: Icon(_moodIcons[h.mood[k]! - 1], size: 16, color: C.faint)),
                    ],
                  ]),
                ),
            ]),
          );

    final why = h.why.isEmpty
        ? null
        : card(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Ic.target, size: 16, color: color),
              const SizedBox(width: Sp.md),
              Expanded(child: Text(h.why, style: const TextStyle(color: C.text2, fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w400))),
            ]),
          );

    final byWd = List.filled(7, 0), schedWd = List.filled(7, 0);
    final weeks = List.filled(12, 0);
    final monday = addDays(today, -(today.weekday - 1));
    for (var i = 0; i < 84; i++) {
      final d = addDays(today, -i);
      if (d.isBefore(_firstOf(h))) break;
      final done = h.doneOn(d);
      if (i == 0 && !done && !h.relapseOn(d)) continue;
      if (h.scheduledOn(d) || done) {
        schedWd[d.weekday - 1]++;
        if (done) byWd[d.weekday - 1]++;
      }
      final w = calDays(addDays(d, -(d.weekday - 1)), monday) ~/ 7;
      if (done && w >= 0 && w < 12) weeks[11 - w]++;
    }
    Widget bars(List<double> v, List<String> labels, {String Function(int)? tip, int? hi}) => SizedBox(
          height: 110,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < v.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Tooltip(
                  message: tip?.call(i) ?? '',
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: v[i].clamp(0, 1)),
                      duration: const Duration(milliseconds: 520),
                      curve: Mo.settle,
                      builder: (_, x, _) => Container(
                        height: max(3, 80 * x),
                        decoration: BoxDecoration(color: i == hi ? color : color.withValues(alpha: .35), borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(labels[i], maxLines: 1, style: TextStyle(fontSize: Fs.micro, color: i == hi ? C.text : C.dim, fontWeight: FontWeight.w600))),
                  ]),
                ),
              ),
            ],
          ]),
        );
    final bestWd = () {
      var b = -1;
      var bv = -1.0;
      for (var i = 0; i < 7; i++) {
        if (schedWd[i] == 0) continue;
        final r = byWd[i] / schedWd[i];
        if (r > bv) {
          bv = r;
          b = i;
        }
      }
      return b;
    }();
    final topWeek = max(1, weeks.fold<int>(0, max));
    final charts = card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        title(tr('By day of the week', 'Por día de la semana'), trailing: bestWd < 0 ? null : Text(tr('best: ${weekdayLong[bestWd]}', 'mejor: ${weekdayLong[bestWd].toLowerCase()}'), style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
        bars([for (var i = 0; i < 7; i++) schedWd[i] == 0 ? 0 : byWd[i] / schedWd[i]], [for (final w in weekdayShort) w.substring(0, 1)],
            tip: (i) => schedWd[i] == 0 ? tr('No data', 'Sin datos') : tr('${(byWd[i] / schedWd[i] * 100).round()}% (${byWd[i]} of ${schedWd[i]})', tr('${(byWd[i] / schedWd[i] * 100).round()}% (${byWd[i]} of ${schedWd[i]})', '${(byWd[i] / schedWd[i] * 100).round()} % (${byWd[i]} de ${schedWd[i]})')), hi: bestWd),
        const SizedBox(height: Sp.xl),
        title(tr('Last 12 weeks', 'Últimas 12 semanas'), trailing: Text(tr('${weeks.fold<int>(0, (a, b) => a + b)} days', tr('${weeks.fold<int>(0, (a, b) => a + b)} days', '${weeks.fold<int>(0, (a, b) => a + b)} días')), style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
        bars([for (final w in weeks) w / topWeek], [for (var i = 0; i < 12; i++) i == 11 ? tr('This', 'Esta') : (i % 3 == 2 ? '−${11 - i}' : '')],
            tip: (i) => '${weeks[i]} ${weeks[i] == 1 ? tr('day', 'día') : tr('days', 'días')}', hi: 11),
      ]),
    );

    final pauses = card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        title(tr('Pauses', 'Pausas'), trailing: Btn(tr('Pause', 'Pausar'), icon: Ic.pause, dense: true, ghost: true, onTap: () async {
          final r = await showDateRangePicker(context: context, firstDate: addDays(today, -365), lastDate: DateTime(today.year + 2), initialDateRange: DateTimeRange(start: today, end: addDays(today, 6)));
          if (r != null) s.habitPause(h, r.start, r.end);
        })),
        if (h.pauses.isEmpty)
          Text(tr('Holidays, illness, a trip… Paused days don\'t count and don\'t break the streak.', 'Vacaciones, enfermedad, un viaje… Los días en pausa no cuentan ni rompen la racha.'), style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.45))
        else
          for (final p in h.pauses)
            SizedBox(
              height: 34,
              child: Row(children: [
                const Icon(Ic.pause, size: 13, color: C.faint),
                const SizedBox(width: Sp.sm),
                Expanded(
                  child: Text('${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(DateTime.parse(p[0]))} – ${DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(DateTime.parse(p[1]))}',
                      style: const TextStyle(fontSize: Fs.sm, color: C.text2)),
                ),
                IconBtn(Ic.x, size: 26, iconSize: 13, tip: tr('Remove pause', 'Quitar pausa'), onTap: () => s.habitUnpause(h, p)),
              ]),
            ),
        if (h.skips.isNotEmpty) ...[
          const SizedBox(height: Sp.xs),
          Text('${h.skips.length} ${h.skips.length == 1 ? tr('day skipped', 'día saltado') : tr('days skipped', 'días saltados')}', style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
        ],
      ]),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: h.name,
        sub: [
          if (h.quit) h.limit == 0 ? tr('Quit completely', 'Dejar del todo') : tr('At most ${h.limit}${h.unit.isEmpty ? '' : ' ${h.unit}'} per day', 'Como mucho ${h.limit}${h.unit.isEmpty ? '' : ' ${h.unit}'} al día'),
          _freq(h),
          if (!h.quit && h.goal > 1) tr('${h.goal} ${h.unit.isEmpty ? 'times' : h.unit} per day', '${h.goal} ${h.unit.isEmpty ? 'veces' : h.unit} al día'),
          if (h.area.isNotEmpty) h.area,
        ].join(' · '),
        leading: phone
            ? MRound(Ic.chevronLeft, tip: tr('Habits', 'Hábitos'), onTap: () => HabitNav.open.value = null)
            : IconBtn(Ic.chevronLeft, tip: tr('Habits', 'Hábitos'), onTap: () => HabitNav.open.value = null),
        actions: [
          if (!phone) ...[Glyph(h.emoji, color: color, size: 16, boxed: true), const SizedBox(width: Sp.sm)],
          Btn(tr('Edit', 'Editar'), icon: Ic.pencil, dense: true, onTap: () => editHabit(context, h)),
          Builder(
            builder: (bc) {
              void open() {
                final box = bc.findRenderObject() as RenderBox;
                habitMenu(bc, h, box.localToGlobal(Offset(0, box.size.height)));
              }

              return phone ? MRound(Ic.ellipsis, tip: tr('More', 'Más'), onTap: open) : IconBtn(Ic.ellipsis, tip: tr('More', 'Más'), onTap: open);
            },
          ),
        ],
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 860;
          return EdgeFade(
            bottom: 0,
            child: ListView(padding: phone ? EdgeInsets.fromLTRB(M.side, Sp.xs, M.side, MediaQuery.paddingOf(context).bottom + Sp.xl) : const EdgeInsets.fromLTRB(Sp.xl, Sp.xs, Sp.xl, Sp.x3), children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: wide
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [calendar, const SizedBox(height: Sp.lg), charts])),
                        const SizedBox(width: Sp.lg),
                        SizedBox(
                          width: 320,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            if (why != null) ...[why, const SizedBox(height: Sp.lg)],
                            stats,
                            const SizedBox(height: Sp.lg),
                            todayCard,
                            const SizedBox(height: Sp.lg),
                            pauses,
                            if (history != null) ...[const SizedBox(height: Sp.lg), history],
                          ]),
                        ),
                      ])
                    : phone
                    ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        todayCard,
                        const SizedBox(height: 10),
                        HabitStatsBody(habit: h),
                        const SizedBox(height: 10),
                        calendar,
                        if (why != null) ...[const SizedBox(height: 10), why],
                        const SizedBox(height: 10),
                        pauses,
                        if (history != null) ...[const SizedBox(height: 10), history],
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (why != null) ...[why, const SizedBox(height: Sp.lg)],
                        stats,
                        const SizedBox(height: Sp.lg),
                        todayCard,
                        const SizedBox(height: Sp.lg),
                        calendar,
                        const SizedBox(height: Sp.lg),
                        charts,
                        const SizedBox(height: Sp.lg),
                        pauses,
                        if (history != null) ...[const SizedBox(height: Sp.lg), history],
                      ]),
              ),
            ),
          ]),
          );
        }),
      ),
    ]);
  }
}

Future<void> _editDay(BuildContext context, Habit h, DateTime d) async {
  final s = AppState.instance;
  var count = h.countOn(d);
  int? mood = h.mood[dayKey(d)];
  final note = TextEditingController(text: h.notes[dayKey(d)] ?? '');
  final g = h.goalOn(d);
  final ok = await showSqDialog<bool>(
    context,
    width: 420,
    scroll: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : "EEEE, MMMM d", Lang.code).format(d)), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.xs),
          Text(h.name, style: const TextStyle(color: C.muted, fontSize: Fs.sm)),
          const SizedBox(height: Sp.xl),
          _Num(
            label: h.quit ? tr('slips${h.unit.isEmpty ? '' : ' (${h.unit})'}', tr('slips${h.unit.isEmpty ? '' : ' (${h.unit})'}', 'recaídas${h.unit.isEmpty ? '' : ' (${h.unit})'}')) : tr('of $g${h.unit.isEmpty ? '' : ' ${h.unit}'}', 'de $g${h.unit.isEmpty ? '' : ' ${h.unit}'}'),
            value: count,
            min: 0,
            max: 99999,
            step: g >= 100 ? 10 : 1,
            onChanged: (v) => set(() => count = v),
          ),
          if (!h.quit && g > 1) ...[
            const SizedBox(height: Sp.sm),
            Align(alignment: Alignment.centerLeft, child: Btn(tr('Complete ($g)', tr('Complete ($g)', 'Completo ($g)')), dense: true, ghost: true, onTap: () => set(() => count = g))),
          ],
          const SizedBox(height: Sp.lg),
          Text(tr('Mood', 'Ánimo'), style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w400)),
          const SizedBox(height: Sp.xs),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var m = 1; m <= 5; m++)
              IconBtn(_moodIcons[m - 1], tip: _moodNames[m - 1], on: mood == m, color: mood == m ? C.text : null, onTap: () => set(() => mood = mood == m ? null : m)),
          ]),
          const SizedBox(height: Sp.md),
          Field(controller: note, hint: h.quit ? tr('What happened? (helps you spot patterns)', tr('What happened? (helps you spot patterns)', '¿Qué pasó? (te ayuda a ver patrones)')) : tr('Note of the day', 'Nota del día'), maxLines: 3),
          const SizedBox(height: Sp.xl),
          dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
        ]),
      ),
    ),
  );
  if (ok == true) {
    s.habitSet(h, d, count);
    if (mood != h.mood[dayKey(d)]) s.habitMood(h, d, mood);
    if (note.text.trim() != (h.notes[dayKey(d)] ?? '')) s.habitNote(h, d, note.text.trim());
  }
  Future.delayed(const Duration(milliseconds: 600), note.dispose);
}

class _NoteField extends StatefulWidget {
  const _NoteField({required this.habit});
  final Habit habit;

  @override
  State<_NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<_NoteField> {
  late final _c = TextEditingController(text: widget.habit.notes[dayKey(DateTime.now())] ?? '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Field(
      controller: _c,
      maxLines: null,
      hint: tr('Add a note for the day…', 'Añade una nota del día…'),
      onChanged: (v) {
        final h = widget.habit;
        final k = dayKey(DateTime.now());
        if (v.trim().isEmpty) {
          h.notes.remove(k);
        } else {
          h.notes[k] = v;
        }
        AppState.instance.saveHabit(h, label: tr('Habit note', 'Nota del hábito'));
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon, this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.md, Sp.md, Sp.md),
        decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line), boxShadow: kDepth),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            Icon(icon, size: 14, color: color ?? C.faint),
            const SizedBox(width: 6),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w400))),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.x2, color: C.text, height: 1.1, letterSpacing: -.5, fontFeatures: [FontFeature.tabularFigures()])),
          ),
        ]),
      );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Sp.xs + 2),
        decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line), boxShadow: kDepth),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

class _BoldCheck extends CustomPainter {
  _BoldCheck(this.color, this.stroke);
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w * .18, h * .52)
      ..lineTo(w * .42, h * .74)
      ..lineTo(w * .84, h * .28);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_BoldCheck o) => o.color != color || o.stroke != stroke;
}

Future<void> showHabitStats(BuildContext context) => showSqDialog<void>(
      context,
      width: 720,
      builder: (ctx) {
        final s = ctx.watch<AppState>();
        final today = dateOnly(DateTime.now());
        final habits = s.activeHabits;
        const weeks = 16;
        final start = addDays(today, -(weeks * 7 - 1) - (today.weekday - 1));
        final days = [for (var d = start; !d.isAfter(today); d = addDays(d, 1)) d];
        double dayShare(DateTime d) {
          var sched = 0, done = 0;
          for (final h in habits) {
            if (!h.scheduledOn(d)) continue;
            sched++;
            if (h.doneOn(d)) done++;
          }
          return sched == 0 ? -1 : done / sched;
        }

        final shares = {for (final d in days) d: dayShare(d)};
        int doneIn(int n) {
          var c = 0;
          for (var i = 0; i < n; i++) {
            final d = addDays(today, -i);
            for (final h in habits) {
              if (h.doneOn(d)) c++;
            }
          }
          return c;
        }

        final week = doneIn(7);
        final month = doneIn(30);
        final perfect = [for (var i = 0; i < 30; i++) shares[addDays(today, -i)] ?? dayShare(addDays(today, -i))].where((x) => x >= 1).length;
        final rate30 = habits.isEmpty ? 0 : (habits.fold<double>(0, (a, h) => a + h.rate(today)) / habits.length * 100).round();
        final ranked = [...habits]..sort((a, b) => b.rate(today).compareTo(a.rate(today)));
        final topStreak = habits.isEmpty ? 0 : habits.map((h) => _Memo.streak(h, today)).reduce(max);
        Widget tile(String label, String value, IconData icon, [Color? color]) => Expanded(
              child: Container(
                padding: const EdgeInsets.all(Sp.md),
                decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon, size: 16, color: color ?? C.faint),
                  const SizedBox(height: Sp.sm),
                  Text(value, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
                  const SizedBox(height: 2),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
                ]),
              ),
            );
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Sp.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('Stats', 'Estadísticas'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
                    SizedBox(height: 2),
                    Text(tr('All your habits together. Tap one to see its own.', 'Todos tus hábitos juntos. Pulsa uno para ver el suyo.'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                  ]),
                ),
                IconBtn(Ic.x, tip: tr('Close', 'Cerrar'), onTap: () => Navigator.pop(ctx)),
              ]),
              const SizedBox(height: Sp.lg),
              Row(children: [
                tile(tr('This week', 'Esta semana'), '$week', Ic.circleCheck, C.green),
                const SizedBox(width: Sp.sm),
                tile(tr('In 30 days', 'En 30 días'), '$month', Ic.calendar),
                const SizedBox(width: Sp.sm),
                tile(tr('Completion', 'Cumplimiento'), '$rate30 %', Ic.chartPie),
                const SizedBox(width: Sp.sm),
                tile(tr('Perfect days', 'Días perfectos'), '$perfect', Ic.trophy, C.amber),
                const SizedBox(width: Sp.sm),
                tile(tr('Best streak', 'Mejor racha'), '$topStreak', IcF.flame, C.amber),
              ]),
              const SizedBox(height: Sp.xl),
              Text(tr('Last 16 weeks', 'Últimas 16 semanas'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
              const SizedBox(height: Sp.sm),
              Container(
                padding: const EdgeInsets.all(Sp.md),
                decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
                child: LayoutBuilder(builder: (context, c) {
                  final cols = (days.length / 7).ceil();
                  final cell = ((c.maxWidth - 28 - (cols - 1) * 3) / cols).clamp(6.0, 30.0);
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Column(children: [
                      for (var r = 0; r < 7; r++)
                        SizedBox(
                          width: 28,
                          height: cell + 3,
                          child: Text(r % 2 == 0 ? weekdayShort[r] : '', style: const TextStyle(fontSize: 9, color: C.faint)),
                        ),
                    ]),
                    for (var col = 0; col < cols; col++) ...[
                      if (col > 0) const SizedBox(width: 3),
                      Column(children: [
                        for (var r = 0; r < 7; r++)
                          Builder(builder: (_) {
                            final i = col * 7 + r;
                            if (i >= days.length) return SizedBox(width: cell, height: cell + 3);
                            final v = shares[days[i]]!;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Tooltip(
                                message: '${DateFormat(Lang.es ? 'EEE d MMM' : 'EEE, MMM d', Lang.code).format(days[i])} · ${v < 0 ? tr('nothing scheduled', 'nada programado') : '${(v * 100).round()} %'}',
                                child: Container(
                                  width: cell,
                                  height: cell,
                                  decoration: BoxDecoration(
                                    color: v <= 0 ? C.s6 : Color.lerp(C.green.withValues(alpha: .25), C.green, v),
                                    borderRadius: BorderRadius.circular(3),
                                    border: days[i] == today ? Border.all(color: C.text2) : null,
                                  ),
                                ),
                              ),
                            );
                          }),
                      ]),
                    ],
                  ]);
                }),
              ),
              const SizedBox(height: Sp.xl),
              Text(tr('By habit · last 30 days', 'Por hábito · últimos 30 días'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
              const SizedBox(height: Sp.sm),
              for (final h in ranked)
                Hover(
                  onTap: () {
                    Navigator.pop(ctx);
                    HabitNav.open.value = h.id;
                  },
                  r: R.sm,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
                  builder: (hv) => Row(children: [
                    Glyph(h.emoji, color: h.colorValue, size: 16, boxed: true),
                    const SizedBox(width: Sp.md),
                    SizedBox(
                      width: 170,
                      child: Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w400, color: hv ? C.text : C.text2)),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(minHeight: 6, value: h.rate(today).clamp(0, 1), color: h.colorValue, backgroundColor: C.s6),
                      ),
                    ),
                    const SizedBox(width: Sp.md),
                    SizedBox(
                      width: 44,
                      child: Text('${(h.rate(today) * 100).round()} %', textAlign: TextAlign.right, style: const TextStyle(fontSize: Fs.sm, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
                    ),
                    const SizedBox(width: Sp.md),
                    Icon(IcF.flame, size: 13, color: _Memo.streak(h, today) > 0 ? C.amber : C.faint),
                    const SizedBox(width: 3),
                    SizedBox(
                      width: 26,
                      child: Align(alignment: Alignment.centerLeft, child: NumberFlow(_Memo.streak(h, today), style: const TextStyle(fontSize: Fs.sm, color: C.text2))),
                    ),
                  ]),
                ),
              if (habits.isEmpty)
                Padding(padding: EdgeInsets.symmetric(vertical: Sp.lg), child: Text(tr('Create a habit and you\'ll see how it\'s going here.', 'Crea un hábito y aquí verás cómo te va.'), style: TextStyle(fontSize: Fs.sm, color: C.faint))),
            ]),
          ),
        );
      },
    );
