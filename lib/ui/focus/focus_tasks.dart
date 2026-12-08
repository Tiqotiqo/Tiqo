import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../kit.dart';
import '../tasks/quick_add.dart';
import '../tasks/task_tile.dart';
import 'focus_view.dart';
import '../../app/lang.dart';

bool focusTasksOpen(AppState s) => s.setting('focusTasksPanel', false);

class FocusTasksPanel extends StatelessWidget {
  const FocusTasksPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = context.watch<FocusController>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final top = s.tasks.values.where((t) => t.deletedAt == null && !t.isNote && t.isOpen && (t.parentId == null || !s.tasks.containsKey(t.parentId)));
    final linked = f.taskId == null ? null : s.tasks[f.taskId];
    final todayT = top.where((t) => t.id != linked?.id && t.due != null && !dateOnly(t.due!).isAfter(today)).toList()..sort(s.compareFor(SortBy.smart));
    final later = top.where((t) => t.id != linked?.id && (t.due == null || dateOnly(t.due!).isAfter(today))).toList()..sort(s.compareFor(SortBy.smart));
    Widget label(String t, int n) => Padding(
          padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.lg, Sp.sm, Sp.xs),
          child: Row(children: [
            Expanded(child: Text(t, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted))),
            Text('$n', style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Sp.lg + 2, Sp.lg, Sp.md, Sp.sm),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Your tasks', 'Tus tareas'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
              const SizedBox(height: 2),
              Text(touchUI(context) ? tr('Tap a task\'s clock to focus on it.', 'Pulsa el reloj de una para concentrarte en ella.') : tr('Hover over a task and click its clock to focus on it.', 'Pasa el ratón por una y pulsa el reloj para concentrarte en ella.'), style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
            ]),
          ),
          IconBtn(Ic.panelRightClose, tip: tr('Hide tasks', 'Ocultar tareas'), size: 28, iconSize: 16, onTap: () => s.setSetting('focusTasksPanel', false)),
        ]),
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: Sp.md),
        child: QuickAdd(sel: Sel.smart(SmartList.today), compact: true, hint: tr('Add task for today', 'Añadir tarea para hoy')),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.lg), children: [
          if (linked != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.lg, Sp.sm, Sp.xs),
              child: Row(children: [
                const Icon(Ic.target, size: 14, color: C.amber),
                const SizedBox(width: 6),
                Expanded(child: Text(tr('In focus now', 'En foco ahora'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2))),
                Hover(
                  onTap: () => f.setTask(null),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  builder: (h) => Text(tr('Remove', 'Quitar'), style: TextStyle(fontSize: Fs.xs, color: h ? C.text : C.faint)),
                ),
              ]),
            ),
            TaskTile(key: ValueKey('l-${linked.id}'), task: linked, card: true),
          ],
          label(tr('Today', 'Hoy'), todayT.length),
          for (final t in todayT) TaskTile(key: ValueKey(t.id), task: t, card: true, todayLabel: false),
          if (todayT.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
              child: Text(tr('Nothing for today. Write above what you\'re going to do.', 'Nada para hoy. Apunta arriba lo que vas a hacer.'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
            ),
          if (later.isNotEmpty) ...[
            label(tr('Later', 'Más adelante'), later.length),
            for (final t in later.take(12)) TaskTile(key: ValueKey(t.id), task: t, card: true),
          ],
        ]),
      ),
    ]);
  }
}
