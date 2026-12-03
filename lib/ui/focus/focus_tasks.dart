import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../kit.dart';
import '../tasks/quick_add.dart';
import '../tasks/task_tile.dart';
import 'focus_view.dart';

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
              const Text('Tus tareas', style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
              const SizedBox(height: 2),
              Text(touchUI(context) ? 'Pulsa el reloj de una para concentrarte en ella.' : 'Pasa el ratón por una y pulsa el reloj para concentrarte en ella.', style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
            ]),
          ),
          IconBtn(Ic.panelRightClose, tip: 'Ocultar tareas', size: 28, iconSize: 16, onTap: () => s.setSetting('focusTasksPanel', false)),
        ]),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: Sp.md),
        child: QuickAdd(sel: Sel.smart(SmartList.today), compact: true, hint: 'Añadir tarea para hoy'),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.lg), children: [
          if (linked != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.lg, Sp.sm, Sp.xs),
              child: Row(children: [
                const Icon(Ic.target, size: 14, color: C.amber),
                const SizedBox(width: 6),
                const Expanded(child: Text('En foco ahora', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2))),
                Hover(
                  onTap: () => f.setTask(null),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  builder: (h) => Text('Quitar', style: TextStyle(fontSize: Fs.xs, color: h ? C.text : C.faint)),
                ),
              ]),
            ),
            TaskTile(key: ValueKey('l-${linked.id}'), task: linked, card: true),
          ],
          label('Hoy', todayT.length),
          for (final t in todayT) TaskTile(key: ValueKey(t.id), task: t, card: true, todayLabel: false),
          if (todayT.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
              child: Text('Nada para hoy. Apunta arriba lo que vas a hacer.', style: TextStyle(fontSize: Fs.sm, color: C.faint)),
            ),
          if (later.isNotEmpty) ...[
            label('Más adelante', later.length),
            for (final t in later.take(12)) TaskTile(key: ValueKey(t.id), task: t, card: true),
          ],
        ]),
      ),
    ]);
  }
}
