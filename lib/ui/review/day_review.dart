import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../tasks/due_picker.dart';

Future<void> showDayReview(BuildContext context) => showDialog(context: context, builder: (_) => const _DayReview());

class _DayReview extends StatefulWidget {
  const _DayReview();
  @override
  State<_DayReview> createState() => _DayReviewState();
}

class _DayReviewState extends State<_DayReview> {
  int _step = 0;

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

    Widget body;
    if (_step == 0 && overdue.isNotEmpty) {
      final t = overdue.first;
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${overdue.length} ${overdue.length == 1 ? 'tarea vencida' : 'tareas vencidas'}', style: TextStyle(color: tq.muted)),
        const SizedBox(height: 12),
        Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, letterSpacing: -.3)),
        Text(fmtDue(t, now), style: const TextStyle(color: C.red)),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(onPressed: () => _move(t, today), child: const Text('Hoy')),
          OutlinedButton(onPressed: () => _move(t, today.add(const Duration(days: 1))), child: const Text('Mañana')),
          OutlinedButton(onPressed: () => _move(t, today.add(Duration(days: 8 - today.weekday))), child: const Text('Lunes')),
          OutlinedButton(
            onPressed: () async {
              final d = await pickDue(context, due: t.due, hasTime: t.hasTime, recurrence: t.recurrence, duration: t.duration);
              if (d != null) {
                s.update(t, (x) {
                  x.due = d.due;
                  x.hasTime = d.hasTime;
                  x.recurrence = d.recurrence;
                  x.duration = d.duration;
                }, label: 'Repaso');
              }
            },
            child: const Text('Otra fecha'),
          ),
          OutlinedButton(onPressed: () => s.complete(t), child: const Text('Ya está hecha')),
          OutlinedButton(onPressed: () => s.update(t, (x) => x.due = null, label: 'Repaso'), child: const Text('Sin fecha')),
          TextButton(onPressed: () => s.wontDo(t), child: const Text('No la haré')),
        ]),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => setState(() => _step = 1), child: const Text('Saltar el resto'))),
      ]);
    } else if (_step <= 1) {
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Hoy: ${todays.length} ${todays.length == 1 ? 'tarea' : 'tareas'}${doneToday > 0 ? ' · $doneToday hechas' : ''}', style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(
          planned == 0 ? 'Sin duraciones estimadas.' : 'Piden ${hm(planned)} y te quedan ${hm(free)} libres.',
          style: TextStyle(color: planned > free && planned > 0 ? C.amber : tq.muted),
        ),
        if (planned > free && planned > 0)
          Text('Es más de lo que cabe: mueve algo a mañana.', style: const TextStyle(color: C.faint, fontSize: Fs.xs)),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: ListView(shrinkWrap: true, children: [
            for (final t in todays)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Ic.flag, size: 16, color: priorityColor(t.priority, tq.muted)),
                title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: t.hasTime ? Text(fmtDue(t, now)) : null,
                trailing: IconButton(tooltip: 'A mañana', icon: const Icon(Ic.chevronRight, size: 16), onPressed: () => _move(t, today.add(const Duration(days: 1)))),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: () {
              final n = s.autoSchedule(today);
              toast(context, n == 0 ? 'Nada que colocar' : '$n colocadas en tus huecos libres', undo: n > 0);
            },
            icon: const Icon(Ic.magic, size: 16),
            label: const Text('Colocar en huecos libres'),
          ),
          if (now.hour >= 17 && todays.isNotEmpty)
            OutlinedButton(
              onPressed: () {
                s.batch('Pasar a mañana', todays.where((t) => t.recurrence == null), (t) {
                  final d = t.due ?? today;
                  t.due = DateTime(today.year, today.month, today.day + 1, d.hour, d.minute);
                });
                toast(context, 'Lo pendiente pasa a mañana', undo: true);
              },
              child: const Text('Pasar lo pendiente a mañana'),
            ),
        ]),
      ]);
    } else {
      body = const SizedBox();
    }
    return AlertDialog(
      title: Text(_step == 0 && overdue.isNotEmpty ? 'Repaso: lo vencido' : 'Repaso: tu día'),
      content: SizedBox(width: 460, child: body),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
    );
  }

  void _move(Task t, DateTime day) {
    AppState.instance.update(t, (x) {
      final d = x.due;
      x.due = d != null && x.hasTime ? DateTime(day.year, day.month, day.day, d.hour, d.minute) : day;
    }, label: 'Repaso');
  }
}
