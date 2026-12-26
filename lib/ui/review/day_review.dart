import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../tasks/priority_mark.dart';
import '../dots.dart';
import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/study_now.dart' show moveKeepingTime;
import '../common.dart';
import '../home/start_card.dart';
import '../kit.dart';
import '../tasks/due_picker.dart';
import '../today/day_sentence.dart' show SentenceFact, SentenceText;
import '../../app/lang.dart';

Future<void> showDayReview(BuildContext context) => showSqDialog(context, width: 520, scroll: true, builder: (_) => const _DayReview());

class _DayReview extends StatefulWidget {
  const _DayReview();
  @override
  State<_DayReview> createState() => _DayReviewState();
}

class _DayReviewState extends State<_DayReview> {
  int _step = 0;

  int _seen = 0;

  void _next(VoidCallback f) {
    f();
    setState(() => _seen++);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    final now = DateTime.now();
    final today = dateOnly(now);
    final overdue = s.tasks.values
        .where((t) => t.isOpen && !t.isNote && !t.template && t.due != null && dateOnly(t.due!).isBefore(today))
        .toList()
      ..sort(s.compareFor(SortBy.date));
    final todays = s.tasksFor(const Sel.smart(SmartList.today)).where((t) => t.isOpen).toList();
    final doneToday = s.tasks.values.where((t) => t.completedAt != null && t.status == TaskStatus.done && dateOnly(t.completedAt!) == today).length;
    final planned = s.plannedMinutes(today);
    final free = s.freeSlots(today).fold<int>(0, (a, x) => a + x.$2.difference(x.$1).inMinutes);
    String hm(int m) => m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min';

    Widget row(List<Widget> xs) => Padding(
          padding: const EdgeInsets.only(bottom: Sp.sm),
          child: Row(children: [
            for (var i = 0; i < xs.length; i++) ...[if (i > 0) const SizedBox(width: Sp.sm), Expanded(child: xs[i])],
          ]),
        );
    final first = startPicksNow().where((p) => p.task != null).firstOrNull;
    String short(String x) => x.characters.length > 28 ? '${x.characters.take(27)}…' : x;
    Widget body;
    if (_step == 0 && overdue.isNotEmpty) {
      final t = overdue.first;
      final total = overdue.length + _seen;
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (total > 1) ...[
          Row(children: [
            Text(tr('${_seen + 1} of $total', '${_seen + 1} de $total'), style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
            const SizedBox(width: Sp.md),
            Expanded(child: DotTrack.count(_seen, total)),
          ]),
          const SizedBox(height: Sp.lg),
        ],
        AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : Mo.base,
          layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, ?cur]),
          child: Column(key: ValueKey(t.id), crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.2, color: C.text)),
            const SizedBox(height: Sp.xs),
            Text(fmtDue(t, now), style: TextStyle(color: C.late, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(height: Sp.lg),
        row([
          Btn(tr('Today', 'Hoy'), pill: true, primary: true, onTap: () => _next(() => _move(t, today))),
          Btn(tr('Tomorrow', 'Mañana'), pill: true, onTap: () => _next(() => _move(t, addDays(today, 1)))),
          Btn(tr('Monday', 'Lunes'), pill: true, onTap: () => _next(() => _move(t, addDays(today, 8 - today.weekday)))),
        ]),
        Wrap(alignment: WrapAlignment.center, spacing: Sp.xs, runSpacing: Sp.xs, children: [
          Btn(tr('Another date', 'Otra fecha'), ghost: true, onTap: () async {
            final d = await pickDue(context, due: t.due, hasTime: t.hasTime, recurrence: t.recurrence, duration: t.duration);
            if (d != null) {
              _next(() => s.update(t, (x) {
                    x.due = d.due;
                    x.hasTime = d.hasTime;
                    x.recurrence = d.recurrence;
                    x.duration = d.duration;
                  }, label: tr('Review', 'Repaso')));
            }
          }),
          Btn(tr('No date', 'Sin fecha'), ghost: true, onTap: () => _next(() => s.update(t, (x) => x.due = null, label: tr('Review', 'Repaso')))),
          Btn(tr('Already done', 'Ya está hecha'), ghost: true, onTap: () => _next(() => s.complete(t))),
          Btn(tr('Won\'t do', 'No la haré'), ghost: true, onTap: () => _next(() => s.wontDo(t))),
          if (overdue.length > 1)
            Btn(tr('Spread the rest', 'Repartir el resto'), ghost: true, onTap: () {
              replanLate(context, overdue, spread: true);
              setState(() => _step = 1);
            }),
          if (total > 1) Btn(tr('Skip the rest', 'Saltar el resto'), ghost: true, onTap: () => setState(() => _step = 1)),
        ]),
      ]);
    } else if (_step <= 1) {
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SentenceText([
          TextSpan(text: tr('You have ', 'Tienes '), style: SentenceText.grey),
          WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: Ic.circleCheck, text: '${todays.length} ${todays.length == 1 ? tr('task', 'tarea') : tr('tasks', 'tareas')}', tint: C.text2)),
          TextSpan(text: doneToday > 0 ? tr(' left and $doneToday done.', ' por hacer y $doneToday ${doneToday == 1 ? 'hecha' : 'hechas'}.') : tr(' left today.', ' por hacer hoy.'), style: SentenceText.grey),
        ]),
        const SizedBox(height: 4),
        Text(
          planned == 0 ? tr('No estimated durations.', 'Sin duraciones estimadas.') : tr('They need ${hm(planned)} and you have ${hm(free)} free.', 'Piden ${hm(planned)} y te quedan ${hm(free)} libres.'),
          style: TextStyle(fontSize: Fs.sm, color: planned > free && planned > 0 ? C.late : tq.muted),
        ),
        if (planned > free && planned > 0) Text(tr('That\'s more than fits: move something to tomorrow.', 'Es más de lo que cabe: mueve algo a mañana.'), style: TextStyle(color: C.faint, fontSize: Fs.xs)),
        const SizedBox(height: Sp.md),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: ListView(shrinkWrap: true, children: [
            for (final t in todays)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  PriorityMark(t.priority, size: 15),
                  const SizedBox(width: Sp.sm + 2),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text2)),
                      if (t.hasTime) Text(fmtDue(t, now), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
                    ]),
                  ),
                  Btn(tr('Tomorrow', 'Mañana'), dense: true, ghost: true, onTap: () => _move(t, addDays(today, 1))),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: Sp.md),
        if (first != null) ...[
          Text(tr('That is enough planning. The rest falls into place once you begin.', 'Con esto ya está planeado. Lo demás se coloca al empezar.'), style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: C.muted)),
          const SizedBox(height: Sp.sm),
          row([
            Btn(tr('Start with "${short(first.title)}"', 'Empezar con «${short(first.title)}»'), icon: IcF.play, pill: true, primary: true, onTap: () {
              Navigator.pop(context);
              StartRun.go(first);
            }),
          ]),
        ],
        row([
          Btn(tr('Fit into free slots', 'Colocar en huecos libres'), icon: Ic.magic, pill: true, onTap: () {
            final n = s.autoSchedule(today);
            toast(context, n == 0 ? tr('Nothing to fit', 'Nada que colocar') : tr('$n fitted into your free slots', '$n colocadas en tus huecos libres'), undo: n > 0);
          }),
        ]),
        if (now.hour >= 17 && todays.isNotEmpty)
          row([
            Btn(tr('Move what\'s pending to tomorrow', 'Pasar lo pendiente a mañana'), pill: true, onTap: () {
              s.batch(tr('Move to tomorrow', 'Pasar a mañana'), todays.where((t) => t.recurrence == null), (t) {
                final d = t.due ?? today;
                t.due = DateTime(today.year, today.month, today.day + 1, d.hour, d.minute);
              });
              toast(context, tr('What\'s pending moves to tomorrow', 'Lo pendiente pasa a mañana'), undo: true);
            }),
          ]),
      ]);
    } else {
      body = const SizedBox();
    }
    return SqAlert(
      title: _step == 0 && overdue.isNotEmpty ? tr('Review: overdue', 'Repaso: lo vencido') : tr('Review: your day', 'Repaso: tu día'),
      actions: Btn(tr('Close', 'Cerrar'), pill: true, onTap: () => Navigator.pop(context)),
      child: body,
    );
  }

  void _move(Task t, DateTime day) => AppState.instance.update(t, (x) => moveKeepingTime(x, day, DateTime.now()), label: tr('Review', 'Repaso'));
}
