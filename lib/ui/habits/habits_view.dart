import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../../app/icons.dart';
import '../glyph.dart';
import '../kit.dart';

const habitPresets = [
  ('Beber agua', 'drop', 0xFF70A6F5, 8, 'vasos'),
  ('Leer', 'book', 0xFFA0ACBE, 20, 'páginas'),
  ('Meditar', 'leaf', 0xFF62C37A, 1, ''),
  ('Ejercicio', 'person', 0xFFED756E, 1, ''),
  ('Dormir 8 h', 'moon', 0xFF70A6F5, 1, ''),
  ('Sin redes', 'phoneOff', 0xFFED756E, 1, ''),
  ('Estudiar', 'student', 0xFFEBBD57, 2, 'horas'),
  ('Caminar', 'walk', 0xFF49C7C0, 10000, 'pasos'),
  ('Fruta', 'apple', 0xFFE68AAF, 3, 'piezas'),
  ('Diario', 'pen', 0xFFA0ACBE, 1, ''),
];

const _partNames = {
  HabitPart.any: 'Cualquier momento',
  HabitPart.morning: 'Mañana',
  HabitPart.afternoon: 'Tarde',
  HabitPart.evening: 'Noche',
};

abstract final class HabitNav {
  static final open = ValueNotifier<String?>(null);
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
            ? HabitDetailPage(key: ValueKey(id), id: id)
            : KeyedSubtree(key: const ValueKey('list'), child: _list(context)),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final habits = s.habits.values.where((h) => !h.archived).toList()..sort((a, b) => a.order.compareTo(b.order));
    final todays = habits.where((h) => h.scheduledOn(today)).toList();
    final resting = habits.where((h) => !h.scheduledOn(today)).toList();
    final done = todays.where((h) => h.doneOn(today)).length;
    final archived = s.habits.values.where((h) => h.archived).toList();

    Widget group(String t, {String? trailing}) => Padding(
          padding: const EdgeInsets.fromLTRB(Sp.sm + 2, Sp.xl, Sp.sm + 2, Sp.sm),
          child: Row(children: [
            Text(t, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            const Spacer(),
            if (trailing != null) Text(trailing, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        );

    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 620;
      final pad = narrow ? Sp.md : Sp.xl;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageHead(
          title: 'Hábitos',
          sub: habits.isEmpty ? 'Empieza con uno pequeño' : (todays.isEmpty ? 'Hoy todos descansan' : '$done de ${todays.length} hechos hoy'),
          onMenu: onMenu,
          maxWidth: narrow ? null : 760,
          actions: [Btn('Nuevo hábito', icon: Ic.plus, onTap: () => editHabit(context, null))],
        ),
        Expanded(
          child: habits.isEmpty
              ? const _Gallery()
              : ListView(padding: EdgeInsets.fromLTRB(pad, 0, pad, Sp.x3 + 12), children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (todays.isNotEmpty) ...[
                          group('Hoy', trailing: narrow ? null : 'Últimos 7 días'),
                          _Group(children: [for (final h in todays) _HabitRow(habit: h, narrow: narrow)]),
                        ],
                        if (resting.isNotEmpty) ...[
                          group('Descansan hoy'),
                          _Group(children: [for (final h in resting) _HabitRow(habit: h, narrow: narrow)]),
                        ],
                        const SizedBox(height: Sp.x2),
                        _Consistency(habits: habits),
                        if (archived.isNotEmpty) ...[
                          group('Archivados'),
                          for (final h in archived)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2, vertical: Sp.xs),
                              child: Row(children: [
                                Glyph(h.emoji, color: h.colorValue, size: 16),
                                const SizedBox(width: Sp.md),
                                Expanded(child: Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: Fs.md, fontWeight: FontWeight.w500))),
                                Btn('Recuperar', dense: true, onTap: () => s.saveHabit(h..archived = false)),
                              ]),
                            ),
                        ],
                      ]),
                    ),
                  ),
                ]),
        ),
      ]);
    });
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
    final streak = h.currentStreak(today);
    final scheduled = h.scheduledOn(today);
    final sub = !scheduled
        ? 'Descansa hoy'
        : h.goal > 1
            ? '$count de ${h.goal}${h.unit.isEmpty ? '' : ' ${h.unit}'}'
            : (done ? 'Hecho' : (h.part == HabitPart.any ? 'Pendiente' : _partNames[h.part]!));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => HabitNav.open.value = h.id,
        onSecondaryTap: () => editHabit(context, h),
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
                          fontWeight: FontWeight.w500,
                          fontSize: Fs.md,
                          color: done ? C.muted : C.text,
                          decoration: done ? TextDecoration.lineThrough : null,
                          decorationColor: C.dim,
                        )),
                  ),
                ]),
                const SizedBox(height: 3),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
            ),
            if (!widget.narrow) ...[const SizedBox(width: Sp.lg), _WeekStrip(habit: h)],
            const SizedBox(width: Sp.lg),
            Tooltip(
              message: streak > 0 ? 'Racha: $streak días' : 'Sin racha',
              child: SizedBox(
                width: 40,
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Icon(streak > 0 ? IcF.flame : Ic.flame, size: 14, color: streak > 0 ? C.amber : C.ghost),
                  const SizedBox(width: 4),
                  Text('$streak',
                      style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: streak > 0 ? C.text2 : C.dim, fontFeatures: const [FontFeature.tabularFigures()])),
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
    final start = today.subtract(Duration(days: today.weekday - 1 + (weeks - 1) * 7));
    double ratio(DateTime d) {
      final sch = habits.where((h) => h.scheduledOn(d) && !h.createdAt.isAfter(d.add(const Duration(days: 1)))).toList();
      if (sch.isEmpty) return -1;
      return sch.where((h) => h.doneOn(d)).length / sch.length;
    }

    var perfect = 0;
    for (var i = 0; i < weeks * 7; i++) {
      final d = start.add(Duration(days: i));
      if (!d.isAfter(today) && ratio(d) == 1) perfect++;
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(Sp.lg + 2, Sp.lg, Sp.lg + 2, Sp.lg + 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
              child: Text('Constancia',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
          const SizedBox(width: Sp.sm),
          Text(perfect == 1 ? '1 día completo' : '$perfect días completos',
              style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: Sp.md + 2),
        LayoutBuilder(builder: (context, c) {
          final cell = ((c.maxWidth - 26) / weeks - 4).clamp(8.0, 16.0);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              for (var r = 0; r < 7; r++)
                SizedBox(
                  height: cell + 4,
                  width: 20,
                  child: r.isEven
                      ? Align(alignment: Alignment.centerLeft, child: Text(weekdayShort[r], style: const TextStyle(fontSize: 11, color: C.dim, fontWeight: FontWeight.w500, height: 1)))
                      : null,
                ),
            ]),
            const SizedBox(width: 6),
            for (var w = 0; w < weeks; w++)
              Column(children: [
                for (var r = 0; r < 7; r++)
                  Builder(builder: (_) {
                    final d = start.add(Duration(days: w * 7 + r));
                    final future = d.isAfter(today);
                    final v = future ? -1.0 : ratio(d);
                    return Tooltip(
                      message: future ? '' : '${fmtShortDay(d, today)} · ${v < 0 ? 'sin hábitos' : '${(v * 100).round()} %'}',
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
          ]);
        }),
      ]),
    );
    });
  }
}
