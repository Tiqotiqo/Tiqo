import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../kit.dart';
import '../common.dart';
import '../dust.dart';
import 'due_picker.dart';
import '../../app/icons.dart';
import '../focus/focus_view.dart' show FocusController;
import 'task_extras.dart';

Future<String?> pickList(BuildContext context, {String? current}) async {
  final s = AppState.instance;
  return pickOneSq<String>(context, 'Mover a', [
    PickOpt('', 'Bandeja de entrada', icon: Ic.inbox, selected: current == null),
    for (final l in s.activeLists) PickOpt(l.id, l.name, glyph: l.emoji.isEmpty ? 'dot' : l.emoji, color: l.colorValue, selected: current == l.id),
  ]);
}

Future<Task?> pickTask(BuildContext context, {String title = 'Elegir tarea', Set<String> exclude = const {}}) async {
  final s = AppState.instance;
  final q = ValueNotifier('');
  final all = s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && !exclude.contains(t.id)).toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  final id = await showSqDialog<String>(
    context,
    width: 460,
    builder: (ctx) => SqAlert(
      title: title,
      child: SizedBox(
        height: 380,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(autofocus: true, hint: 'Buscar', icon: Ic.search, onChanged: (v) => q.value = v),
          const SizedBox(height: Sp.sm),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: q,
              builder: (_, v, __) {
                final items = all.where((t) => t.title.toLowerCase().contains(v.toLowerCase())).take(100).toList();
                return ListView(children: [
                  for (final t in items)
                    Hover(
                      onTap: () => Navigator.pop(ctx, t.id),
                      r: R.sm,
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2, vertical: Sp.sm),
                      builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w400, color: h ? C.text : C.text2)),
                        Text(s.listOf(t)?.name ?? 'Bandeja', style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
                      ]),
                    ),
                ]);
              },
            ),
          ),
        ]),
      ),
    ),
  );
  q.dispose();
  return id == null ? null : s.tasks[id];
}

Future<Priority?> pickPriority(BuildContext context, Offset? at, Priority current) {
  final size = MediaQuery.sizeOf(context);
  final p = at ?? Offset(size.width / 2, size.height / 2);
  return menuAt<Priority>(
    context,
    p,
    [for (final pr in Priority.values.reversed) MenuOpt(pr, priorityNames[pr]!, icon: Ic.flag, color: priorityColor(pr, C.muted), selected: pr == current)],
    title: 'Prioridad',
  );
}

Future<void> showTaskMenu(BuildContext context, Task task, Offset at, {bool fromDetail = false}) async {
  final s = AppState.instance;
  final lean = fromDetail && !Nav.instance.wide;
  final r = await menuAt<String>(
    context,
    at,
    task.inTrash
        ? const [
            MenuOpt('restore', 'Restaurar', icon: Ic.rotateCcw),
            MenuOpt('purge', 'Borrar para siempre', icon: Ic.trash2, danger: true),
          ]
        : [
            MenuOpt('toggle', task.isOpen ? 'Completar' : 'Reabrir', icon: Ic.mCheckCircleOutline),
            if (task.isOpen) MenuOpt('stage', task.started ? 'Volver a Por hacer' : 'Empezar (en curso)', icon: task.started ? Ic.rotateCcw : Ic.play),
            if (!task.isNote && task.isOpen) const MenuOpt('focus', 'Empezar Focus', icon: Ic.timer),
            if (!lean) ...const [
              MenuOpt('date', 'Fecha', icon: Ic.calendar, divider: true),
              MenuOpt('priority', 'Prioridad', icon: Ic.flag),
              MenuOpt('move', 'Mover a lista', icon: Ic.folderInput),
            ],
            MenuOpt('pin', task.pinned ? 'Desfijar' : 'Fijar arriba', icon: Ic.pin),
            MenuOpt('parent', task.parentId == null ? 'Hacer subtarea de…' : 'Sacar de la tarea padre', icon: Ic.cornerLeftUp),
            const MenuOpt('dup', 'Duplicar', icon: Ic.copy, divider: true),
            if (!lean) ...const [
              MenuOpt('copy', 'Copiar título', icon: Ic.clipboard),
              MenuOpt('link', 'Copiar enlace', icon: Ic.link),
              MenuOpt('template', 'Guardar como plantilla', icon: Ic.bookmark),
            ],
            MenuOpt('note', task.isNote ? 'Convertir en tarea' : 'Convertir en nota', icon: task.isNote ? Ic.squareCheck : Ic.stickyNote),
            if (task.recurrence != null) const MenuOpt('skip', 'Saltar esta repetición', icon: Ic.skipForward, divider: true),
            if (task.isOpen) MenuOpt('wont', 'No la haré', icon: Ic.ban, divider: task.recurrence == null),
            MenuOpt('delete', 'Borrar', icon: Ic.trash2, danger: true, divider: task.recurrence == null && !task.isOpen),
          ],
    title: task.title.isEmpty ? 'Sin título' : task.title,
    sub: s.listOf(task)?.name ?? 'Bandeja de entrada',
  );
  if (r == null || !context.mounted) return;
  switch (r) {
    case 'restore':
      s.restore(task);
    case 'purge':
      s.purge(task);
      toast(context, 'Borrada', undo: true);
    case 'toggle':
      s.toggle(task);
    case 'stage':
      s.setStage(task, task.started ? 0 : 1);
    case 'date':
      final d = await pickDue(context, due: task.due, hasTime: task.hasTime, recurrence: task.recurrence, duration: task.duration);
      if (d != null) {
        s.update(task, (t) {
          t.due = d.due;
          t.hasTime = d.hasTime;
          t.recurrence = d.recurrence;
          t.duration = d.duration;
        });
      }
    case 'priority':
      if (!context.mounted) return;
      final p = await pickPriority(context, at, task.priority);
      if (p != null) s.update(task, (t) => t.priority = p);
    case 'move':
      final l = await pickList(context, current: task.listId);
      if (l != null) {
        s.update(task, (t) {
          t.listId = l.isEmpty ? null : l;
          t.sectionId = null;
        });
      }
    case 'pin':
      s.update(task, (t) => t.pinned = !t.pinned);
    case 'dup':
      s.duplicate(task);
    case 'copy':
      await Clipboard.setData(ClipboardData(text: task.title));
      if (context.mounted) toast(context, 'Copiado');
    case 'skip':
      s.skipOccurrence(task);
    case 'wont':
      s.wontDo(task);
      toast(context, 'Marcada como "no la haré"', undo: true);
    case 'note':
      s.convertNote(task);
    case 'link':
      copyTaskLink(context, task);
    case 'focus':
      FocusController.instance.setTask(task.id);
      Nav.instance.go(Dest.focus);
      FocusController.instance.start();
    case 'parent':
      if (task.parentId != null) {
        s.setParent(task, null);
      } else {
        final p = await pickTask(context, title: 'Hacer subtarea de…', exclude: {task.id});
        if (p != null) s.setParent(task, p);
      }
    case 'template':
      s.saveAsTemplate(task);
      toast(context, 'Plantilla guardada');
    case 'delete':
      await dissolve(context, [task]);
      if (!context.mounted) return;
      if (Nav.instance.openTask == task.id) Nav.instance.open(null);
      toast(context, 'Movida a la papelera', undo: true);
  }
}
