import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/models.dart';
import '../kit.dart';

Future<bool?> askSubtasks(BuildContext context, Task t, List<Task> open) {
  final n = open.length;
  return showSqDialog<bool>(
    context,
    width: 420,
    scroll: true,
    builder: (ctx) => EnterAccepts(
      onAccept: () => Navigator.pop(ctx, true),
      child: SqAlert(
        title: n == 1 ? tr('1 subtask is still open', 'Queda 1 subtarea abierta') : tr('$n subtasks are still open', 'Quedan $n subtareas abiertas'),
        actions: dialogActions(
          ctx,
          ok: n == 1 ? tr('Complete both', 'Completar las dos') : tr('Complete all', 'Completar todas'),
          cancel: n == 1 ? tr('Keep it', 'Conservarla') : tr('Keep them', 'Conservarlas'),
          onOk: () => Navigator.pop(ctx, true),
          onCancel: () => Navigator.pop(ctx, false),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final x in open.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
            ),
          if (n > 4) Text(tr('and ${n - 4} more', 'y ${n - 4} más'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
          const SizedBox(height: Sp.sm),
          Text(tr('If you keep them, they stay as tasks of their own.', 'Si las conservas, se quedan como tareas sueltas.'), style: TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.45)),
        ]),
      ),
    ),
  );
}
