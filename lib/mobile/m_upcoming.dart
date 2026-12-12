import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app/back_layer.dart';
import '../app/icons.dart';
import '../app/theme.dart';
import '../app/nav.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart';
import '../ui/tasks/task_tile.dart';
import 'm_kit.dart';
import 'm_quick.dart';
import '../app/lang.dart';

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
        key = tr('Week of ${DateFormat('MMM d', 'en').format(mon)}', 'Semana del ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(mon)}');
      } else {
        key = toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(d));
      }
      if (!later.containsKey(key)) laterKeys.add(key);
      later.putIfAbsent(key, () => []).addAll(by[d]!);
    }

    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: M.bg,
      child: EdgeFade(child: ListView(
        padding: EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, pad.bottom + Sp.xl),
        children: [
          Row(
            children: [
              MenuDots(onTap: onMenu),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr('Upcoming', 'Próximos'),
                      maxLines: 1,
                      style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.1, color: C.text),
                    ),
                    const SizedBox(height: 2),
                    MCount(
                      weekCount == 0 ? tr('Free week', 'Semana libre') : (weekCount == 1 ? tr('1 task this week', '1 tarea esta semana') : tr('$weekCount tasks this week', '$weekCount tareas esta semana')),
                      style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w400),
                    ),
                  ],
                ),
              ),
              MRound(Ic.calendar, tip: tr('Calendar', 'Calendario'), onTap: () => Nav.instance.go(Dest.calendar)),
              FabClaim(onTap: () => showMQuickAdd(context, const Sel.smart(SmartList.tomorrow))),
            ],
          ),
          const SizedBox(height: Sp.lg),
          for (final (i, d) in week.indexed)
            Entrance(
              key: ValueKey('d$d'),
              delay: MMo.stagger(i),
              child: _Day(day: d, today: today, tasks: by[d] ?? const [], first: i == 0, last: i == week.length - 1),
            ),
          for (final k in laterKeys) ...[MLabel(k, count: later[k]!.length), _Group(tasks: later[k]!)],
          if (laterKeys.isEmpty && weekCount == 0) ...[
            const SizedBox(height: Sp.xl),
            Center(
              child: Text(
                tr('Nothing in the next three months.\nTap a day to add something.', 'Nada en los próximos tres meses.\nToca un día para apuntar algo.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: Fs.md, color: C.faint, height: 1.4),
              ),
            ),
          ],
        ],
      )),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.today, required this.tasks, this.first = false, this.last = false});
  final DateTime day;
  final DateTime today;
  final List<Task> tasks;
  final bool first;
  final bool last;

  static const _rail = 22.0;
  static const _gap = 12.0;
  static const _head = 30.0;

  @override
  Widget build(BuildContext context) {
    final accent = Tq.of(context).accent;
    final tomorrow = day == addDays(today, 1);
    final free = tasks.isEmpty;
    final name = tomorrow ? tr('Tomorrow', 'Mañana') : toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(day));
    final date = tomorrow ? DateFormat(Lang.es ? 'EEE d MMM' : 'EEE, MMM d', Lang.code).format(day).replaceAll('.', '') : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(day).replaceAll('.', '');
    void add() => showMQuickAdd(context, const Sel.smart(SmartList.inbox), day: day);

    final Widget node = tomorrow
        ? Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent,
              border: Border.all(color: M.bg, width: 3),
              boxShadow: [BoxShadow(color: accent.withValues(alpha: .45), blurRadius: 10)],
            ),
          )
        : Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: free ? M.bg : C.text2,
              border: Border.all(color: free ? C.ghost : C.text2, width: 1.5),
            ),
          );

    final head = SizedBox(
      height: _head,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            name,
            maxLines: 1,
            style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, letterSpacing: -.2, color: free ? C.faint : C.text),
          ),
          const SizedBox(width: 8),
          Text(
            date,
            maxLines: 1,
            style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w400),
          ),
          const Spacer(),
          if (free)
            MPress(
              onTap: add,
              radius: 10,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tr('Free', 'Libre'), style: TextStyle(fontSize: Fs.sm, color: C.dim)),
                    SizedBox(width: 6),
                    Icon(Ic.plus, size: 15, color: C.dim),
                  ],
                ),
              ),
            )
          else
            Text(
              '${tasks.length}',
              style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
            ),
        ],
      ),
    );

    return Stack(
      children: [
        Positioned(
          left: _rail / 2 - .75,
          top: first ? _head / 2 : 0,
          bottom: last ? null : 0,
          height: last ? _head / 2 : null,
          child: Container(width: 1.5, color: const Color(0x24FFFFFF)),
        ),
        Padding(
          padding: EdgeInsets.only(bottom: free ? 6 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: _rail,
                    height: _head,
                    child: Center(child: node),
                  ),
                  const SizedBox(width: _gap),
                  Expanded(child: head),
                ],
              ),
              if (!free)
                Padding(
                  padding: const EdgeInsets.only(left: _rail + _gap, top: 6),
                  child: _Group(tasks: tasks, onAdd: add),
                ),
            ],
          ),
        ),
      ],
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
        padding: EdgeInsets.zero,
        child: Column(
          children: [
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
                  child: Row(
                    children: [
                      Icon(Ic.plus, size: 15, color: C.dim),
                      SizedBox(width: 8),
                      Text(
                        tr('Add', 'Añadir'),
                        style: TextStyle(fontSize: Fs.sm, color: C.dim, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
