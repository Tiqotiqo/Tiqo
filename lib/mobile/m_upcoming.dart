import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app/icons.dart';
import '../app/nav.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart';
import '../ui/tasks/task_tile.dart';
import 'm_kit.dart';
import 'm_quick.dart';

class MUpcoming extends StatelessWidget {
  const MUpcoming({super.key, this.onMenu});
  final VoidCallback? onMenu;

  static const _horizon = 90;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final last = addDays(today, _horizon);
    final by = <DateTime, List<Task>>{};
    for (final t in s.tasks.values) {
      if (t.deletedAt != null || t.isNote || t.template || t.due == null || !t.isOpen) continue;
      final d = dateOnly(t.due!);
      if (!d.isAfter(today) || d.isAfter(last)) continue;
      by.putIfAbsent(d, () => []).add(t);
    }
    final cmp = s.compareFor(SortBy.smart);
    for (final l in by.values) {
      l.sort(cmp);
    }

    final week = [for (var i = 1; i <= 7; i++) addDays(today, i)];
    final weekCount = week.fold<int>(0, (n, d) => n + (by[d]?.length ?? 0));

    final later = <String, List<Task>>{};
    final laterKeys = <String>[];
    final monthStart = addDays(today, 29);
    final days = by.keys.where((d) => d.isAfter(week.last)).toList()..sort();
    for (final d in days) {
      final String key;
      if (d.isBefore(monthStart)) {
        final mon = addDays(d, -(d.weekday - 1));
        key = 'Semana del ${DateFormat('d MMM', 'es').format(mon)}';
      } else {
        key = toBeginningOfSentenceCase(DateFormat('MMMM', 'es').format(d));
      }
      if (!later.containsKey(key)) laterKeys.add(key);
      later.putIfAbsent(key, () => []).addAll(by[d]!);
    }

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
                const Text('Próximos', maxLines: 1, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.1, color: C.text)),
                const SizedBox(height: 2),
                MCount(
                  weekCount == 0 ? 'Semana libre' : (weekCount == 1 ? '1 tarea esta semana' : '$weekCount tareas esta semana'),
                  style: const TextStyle(fontSize: 13.5, color: C.faint, fontWeight: FontWeight.w500),
                ),
              ]),
            ),
            MRound(Ic.calendar, tip: 'Calendario', onTap: () => Nav.instance.go(Dest.calendar)),
            const SizedBox(width: 6),
            MRound(Ic.plus, tip: 'Nueva tarea', onTap: () => showMQuickAdd(context, const Sel.smart(SmartList.tomorrow))),
          ]),
          const SizedBox(height: Sp.lg),
          for (final (i, d) in week.indexed)
            Entrance(
              key: ValueKey('d$d'),
              delay: MMo.stagger(i),
              child: _Day(day: d, today: today, tasks: by[d] ?? const []),
            ),
          for (final k in laterKeys) ...[
            MLabel(k, count: later[k]!.length),
            _Group(tasks: later[k]!),
          ],
          if (laterKeys.isEmpty && weekCount == 0) ...[
            const SizedBox(height: Sp.xl),
            const Center(
              child: Text('Nada en los próximos tres meses.\nToca un día para apuntar algo.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: C.faint, height: 1.4)),
            ),
          ],
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.today, required this.tasks});
  final DateTime day;
  final DateTime today;
  final List<Task> tasks;

  @override
  Widget build(BuildContext context) {
    final tomorrow = day == addDays(today, 1);
    final weekend = day.weekday >= 6;
    final name = tomorrow ? 'Mañana' : toBeginningOfSentenceCase(DateFormat('EEE', 'es').format(day).replaceAll('.', ''));
    final date = Column(crossAxisAlignment: CrossAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
      Text('${day.day}',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -.8,
            height: 1.05,
            color: tasks.isEmpty ? C.faint : C.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          )),
      Text(name,
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: tomorrow ? C.text2 : (weekend ? C.dim : C.faint))),
    ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 54,
          child: Padding(padding: EdgeInsets.only(top: tasks.isEmpty ? 4 : 10), child: date),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: tasks.isEmpty
              ? MPress(
                  onTap: () => showMQuickAdd(context, const Sel.smart(SmartList.inbox), day: day),
                  radius: 18,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: M.sep, width: 1.2)),
                    child: const Row(children: [
                      Expanded(child: Text('Libre', style: TextStyle(fontSize: 14.5, color: C.dim, fontWeight: FontWeight.w500))),
                      Icon(Ic.plus, size: 17, color: C.dim),
                    ]),
                  ),
                )
              : _Group(tasks: tasks, onAdd: () => showMQuickAdd(context, const Sel.smart(SmartList.inbox), day: day)),
        ),
      ]),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.tasks, this.onAdd});
  final List<Task> tasks;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(M.radius - 4),
        child: ColoredBox(
          color: M.card,
          child: Padding(
            padding: EdgeInsets.only(top: 4, bottom: onAdd == null ? 4 : 0),
            child: Column(children: [
              for (final t in tasks) TaskTile(key: ValueKey(t.id), task: t, showDate: onAdd == null),
              if (onAdd != null)
                MPress(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onAdd!();
                  },
                  scale: 1,
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
                    alignment: Alignment.centerLeft,
                    child: const Row(children: [
                      Icon(Ic.plus, size: 15, color: C.dim),
                      SizedBox(width: 8),
                      Text('Añadir', style: TextStyle(fontSize: 13.5, color: C.dim, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      );
}
