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
import '../ui/today/day_sentence.dart' show SentenceFact, SentenceText;
import 'm_kit.dart';
import 'm_quick.dart';
import '../ui/motion/motion.dart' show PullAct;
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
      if (t.deletedAt != null || t.isNote || t.template || t.due == null || !t.shownOpen) continue;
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
        final mon = addDays(d, -((d.weekday - s.weekStart) % 7));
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
      child: EdgeFade(child: PullAct(
        side: M.side,
        label: tr('Pull to add for tomorrow', 'Tira para apuntar para mañana'),
        ready: tr('Let go to write it', 'Suelta y escribe'),
        onAct: () => showMQuickAdd(context, const Sel.smart(SmartList.tomorrow)),
        builder: (physics) => ListView(
        physics: physics,
        padding: EdgeInsets.fromLTRB(M.side, M.top, M.side, pad.bottom + Sp.xl),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, 
            children: [
              MenuDots(onTap: onMenu),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [const SizedBox(height: M.titleNudge), 
                    Text(
                      tr('Upcoming', 'Próximos'),
                      maxLines: 1,
                      style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text),
                    ),
                    const SizedBox(height: 2),
                    MCount(
                      weekCount == 0 ? tr('Free week', 'Semana libre') : (weekCount == 1 ? tr('1 task this week', '1 tarea esta semana') : tr('$weekCount tasks this week', '$weekCount tareas esta semana')),
                      style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              MRound(Ic.calendar, tip: tr('Calendar', 'Calendario'), onTap: () => Nav.instance.go(Dest.calendar)),
              FabClaim(onTap: () => showMQuickAdd(context, const Sel.smart(SmartList.tomorrow))),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, Sp.lg, Sp.xs, Sp.lg),
            child: _Talk(week: week, by: by),
          ),
          for (final (i, d) in week.indexed)
            KeyedSubtree(
              key: _dayKey(d),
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
      ))),
    );
  }
}

GlobalObjectKey _dayKey(DateTime d) => GlobalObjectKey('upcoming${d.toIso8601String()}');

class _Talk extends StatelessWidget {
  const _Talk({required this.week, required this.by});
  final List<DateTime> week;
  final Map<DateTime, List<Task>> by;

  void _see(DateTime d) {
    final c = _dayKey(d).currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: Mo.panel, curve: Mo.move, alignment: .12);
  }

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    void grey(String t) => spans.add(TextSpan(text: t, style: SentenceText.grey));
    var order = 0;
    void fact(IconData icon, String t, VoidCallback tap) => spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SentenceFact(icon: icon, text: t, tint: C.text2, order: order++, onTap: tap),
        ));
    String name(DateTime d) => DateFormat('EEEE', Lang.code).format(d);
    int n(DateTime d) => by[d]?.length ?? 0;
    final busy = week.reduce((a, b) => n(b) > n(a) ? b : a);
    final free = week.where((d) => n(d) == 0).toList();
    if (n(busy) == 0) {
      grey(tr('Nothing planned for the next seven days. All yours.', 'Nada apuntado en los próximos siete días. Todo tuyo.'));
    } else {
      if (n(busy) > 1) {
        grey(tr('The fullest day is ', 'El día más lleno es el '));
        fact(Ic.calendarDays, name(busy), () => _see(busy));
        grey(tr(', with ${n(busy)}. ', ', con ${n(busy)}. '));
      } else {
        grey(tr('A light week, one thing at a time. ', 'Semana tranquila, de una en una. '));
      }
      if (free.isEmpty) {
        grey(tr('No free day.', 'Ningún día libre.'));
      } else {
        grey(tr('Free on ', free.length == 1 ? 'Libre el ' : 'Libres, '));
        fact(Ic.circleDashed, name(free.first), () => _see(free.first));
        if (free.length == 2) {
          grey(tr(' and ', ' y '));
          fact(Ic.circleDashed, name(free.last), () => _see(free.last));
        } else if (free.length > 2) {
          grey(tr(' and ${free.length - 1} more', ' y ${free.length - 1} más'));
        }
        grey('.');
      }
    }
    return SentenceText(spans);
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

  static const _pull = 12.0;
  static const _head = M.tap;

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
            width: 12,
            height: 12,
            decoration: BoxDecoration(shape: BoxShape.circle, color: free ? M.bg : accent, border: free ? Border.all(color: accent, width: 1.5) : null),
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
            softWrap: false,
            style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, letterSpacing: -.2, color: free ? C.faint : C.text),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              date,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500),
            ),
          ),
          Semantics(label: tr('Add on $name', 'Añadir el $name'), child: MPress(
            onTap: () {
              HapticFeedback.selectionClick();
              add();
            },
            radius: 10,
            child: Container(
              constraints: const BoxConstraints(minWidth: M.tap, minHeight: M.tap),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (free)
                    Text(tr('Free', 'Libre'), maxLines: 1, style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500))
                  else
                    Semantics(
                      label: tr('${tasks.length} tasks', '${tasks.length} tareas'),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        for (var i = 0; i < tasks.length && i < 6; i++)
                          Container(width: 5, height: 5, margin: const EdgeInsets.only(left: 4), decoration: BoxDecoration(shape: BoxShape.circle, color: AppState.instance.listOf(tasks[i])?.colorValue ?? C.muted)),
                        if (tasks.length > 6) Padding(padding: const EdgeInsets.only(left: 5), child: Text('+${tasks.length - 6}', style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w600))),
                      ]),
                    ),
                  const SizedBox(width: 8),
                  Icon(Ic.plus, size: 16, color: C.faint),
                ],
              ),
            ),
          )),
        ],
      ),
    );

    return Stack(
      children: [
        Positioned(
          left: _rail / 2 - 1,
          top: first ? _head / 2 : 0,
          bottom: last ? null : 0,
          height: last ? _head / 2 : null,
          // Raíl de 2 px, el mismo grosor que la agenda de Hoy.
          child: Container(width: 2, color: C.light ? const Color(0x1F000000) : const Color(0x24FFFFFF)),
        ),
        Padding(
          padding: EdgeInsets.only(bottom: free ? 0 : Sp.sm),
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
                  padding: const EdgeInsets.only(left: _rail + _gap - _pull),
                  child: _Group(tasks: tasks, bare: true),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.tasks, this.bare = false});
  final List<Task> tasks;

  final bool bare;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(M.radius - 4),
    child: ColoredBox(
      color: bare ? Colors.transparent : M.card,
      child: Padding(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final t in tasks) TaskTile(key: ValueKey(t.id), task: t, showDate: !bare),
          ],
        ),
      ),
    ),
  );
}
