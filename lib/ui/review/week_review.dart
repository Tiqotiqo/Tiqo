import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../kit.dart';
import '../../app/lang.dart';

Future<void> showWeekReview(BuildContext context) => showSqDialog(context, width: 540, scroll: true, builder: (_) => const _WeekReview());

class _WeekReview extends StatefulWidget {
  const _WeekReview();

  @override
  State<_WeekReview> createState() => _WeekReviewState();
}

class _WeekReviewState extends State<_WeekReview> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final from = addDays(today, -((today.weekday - s.weekStart) % 7));
    final nextStart = addDays(from, 7);
    final done = s.tasks.values.where((t) => t.completedAt != null && t.status == TaskStatus.done && !t.completedAt!.isBefore(from)).length;
    var focus = 0;
    for (var d = from; !d.isAfter(today); d = addDays(d, 1)) {
      focus += s.focusMinutesOn(d);
    }
    var hDue = 0, hDone = 0;
    for (final h in s.habits.values.where((h) => !h.archived)) {
      for (var d = from; !d.isAfter(today); d = addDays(d, 1)) {
        if (!h.scheduledOn(d)) continue;
        hDue++;
        if (h.doneOn(d)) hDone++;
      }
    }
    final behind = s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && !t.inTrash && t.due != null && dateOnly(t.due!).isBefore(today)).toList()
      ..sort(s.compareFor(SortBy.date));
    final next = [for (var i = 0; i < 7; i++) addDays(nextStart, i)];
    final perDay = {for (final d in next) d: s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.inTrash && t.due != null && dateOnly(t.due!) == d).length};
    final maxN = perDay.values.fold<int>(1, (a, b) => b > a ? b : a);

    Widget stat(String v, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: Sp.md),
            decoration: sqBox(color: C.s4, r: R.md, border: C.lineSoft),
            child: Column(children: [
              FitText(v, align: Alignment.center, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
              const SizedBox(height: 2),
              FitText(label, align: Alignment.center, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w400)),
            ]),
          ),
        );

    void moveTo(Task t, DateTime d) => s.update(t, (x) => x.due = x.hasTime ? DateTime(d.year, d.month, d.day, x.due!.hour, x.due!.minute) : d, label: tr('Review', 'Repaso'));

    final Widget body;
    switch (_step) {
      case 0:
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            stat('$done', done == 1 ? tr('task done', 'tarea hecha') : tr('tasks done', 'tareas hechas')),
            const SizedBox(width: Sp.sm),
            stat(focus >= 60 ? '${focus ~/ 60} h ${focus % 60}' : '$focus min', tr('of focus', 'de enfoque')),
            const SizedBox(width: Sp.sm),
            stat(hDue == 0 ? '–' : '${(hDone * 100 / hDue).round()} %', tr('of habits', 'de hábitos')),
          ]),
          const SizedBox(height: Sp.lg),
          Btn(tr('Next: what\'s dragging on', 'Seguir: lo que se arrastra'), pill: true, primary: true, onTap: () => setState(() => _step = 1)),
        ]);
      case 1:
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(behind.isEmpty ? tr('Nothing behind. Well done.', 'Nada atrasado. Bien hecho.') : '${behind.length} ${behind.length == 1 ? tr('overdue task', 'tarea atrasada') : tr('overdue tasks', 'tareas atrasadas')}',
              style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2)),
          const SizedBox(height: Sp.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: ListView(shrinkWrap: true, children: [
              for (final t in behind.take(30))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w400, color: C.text2)),
                        Text(fmtDue(t, now), style: const TextStyle(fontSize: Fs.xs, color: C.red)),
                      ]),
                    ),
                    Btn(tr('Monday', 'Lunes'), dense: true, ghost: true, onTap: () => moveTo(t, nextStart)),
                    Btn(tr('No date', 'Sin fecha'), dense: true, ghost: true, onTap: () => s.update(t, (x) => x.due = null, label: tr('Review', 'Repaso'))),
                    IconBtn(Ic.check, tip: tr('Done', 'Hecha'), size: 28, iconSize: 14, onTap: () => s.complete(t)),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: Sp.lg),
          Btn(tr('Next: the coming week', 'Seguir: la semana que viene'), pill: true, primary: true, onTap: () => setState(() => _step = 2)),
        ]);
      default:
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('How the week looks', 'Cómo viene la semana'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2)),
          const SizedBox(height: Sp.md),
          SizedBox(
            height: 110,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final d in next)
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Text('${perDay[d]}', style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                    const SizedBox(height: 3),
                    Container(
                      height: 6 + 66 * (perDay[d]! / maxN),
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(color: perDay[d]! > 6 ? C.red.withValues(alpha: .7) : C.s7, borderRadius: BorderRadius.circular(5)),
                    ),
                    const SizedBox(height: 4),
                    Text(weekdayShort[d.weekday - 1], style: const TextStyle(fontSize: Fs.xs, color: C.muted, fontWeight: FontWeight.w600)),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: Sp.sm),
          Text(perDay.values.any((n) => n > 6) ? tr('Some days are packed (in red): move something to another day.', 'Hay días cargados (en rojo): mueve algo a otro día.') : tr('The week is balanced.', 'La semana está equilibrada.'),
              style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
        ]);
    }
    return SqAlert(
      title: [tr('Weekly review', 'Repaso de la semana'), tr('What\'s dragging on', 'Lo que se arrastra'), tr('The coming week', 'La semana que viene')][_step.clamp(0, 2)],
      actions: Btn(_step == 2 ? tr('Done', 'Listo') : tr('Close', 'Cerrar'), pill: true, onTap: () => Navigator.pop(context)),
      child: body,
    );
  }
}
