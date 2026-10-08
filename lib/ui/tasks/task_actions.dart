import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../dust.dart';
import 'due_picker.dart';
import '../../app/icons.dart';
import '../glyph.dart';
import '../focus/focus_view.dart' show FocusController;
import 'task_extras.dart';

Future<String?> pickList(BuildContext context, {String? current}) async {
  final s = AppState.instance;
  final r = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) {
      final t = Tq.of(ctx);
      return SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(
            leading: Icon(Ic.inbox, color: t.muted),
            title: const Text('Bandeja de entrada'),
            trailing: current == null ? Icon(Ic.mCheck, color: t.accent) : null,
            onTap: () => Navigator.pop(ctx, ''),
          ),
          for (final l in s.activeLists)
            ListTile(
              leading: Glyph(l.emoji.isEmpty ? 'dot' : l.emoji, color: l.colorValue),
              title: Text(l.name),
              trailing: current == l.id ? Icon(Ic.mCheck, color: t.accent) : null,
              onTap: () => Navigator.pop(ctx, l.id),
            ),
        ]),
      );
    },
  );
  return r;
}

Future<Task?> pickTask(BuildContext context, {String title = 'Elegir tarea', Set<String> exclude = const {}}) async {
  final s = AppState.instance;
  final q = ValueNotifier('');
  final all = s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && !exclude.contains(t.id)).toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  final id = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(children: [
          TextField(autofocus: true, decoration: const InputDecoration(hintText: 'Buscar', prefixIcon: Icon(Ic.search, size: 16)), onChanged: (v) => q.value = v),
          const SizedBox(height: 8),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: q,
              builder: (_, v, __) {
                final items = all.where((t) => t.title.toLowerCase().contains(v.toLowerCase())).take(100).toList();
                return ListView(children: [
                  for (final t in items)
                    ListTile(dense: true, title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis), subtitle: Text(s.listOf(t)?.name ?? 'Bandeja'), onTap: () => Navigator.pop(ctx, t.id)),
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
  final t = Tq.of(context);
  final size = MediaQuery.sizeOf(context);
  final p = at ?? Offset(size.width / 2, size.height / 2);
  return showMenu<Priority>(
    context: context,
    position: RelativeRect.fromLTRB(p.dx, p.dy, size.width - p.dx, size.height - p.dy),
    items: [
      for (final pr in Priority.values.reversed)
        PopupMenuItem(
          value: pr,
          child: Row(children: [
            Icon(Ic.flag, size: 16, color: priorityColor(pr, t.muted)),
            const SizedBox(width: 10),
            Text(priorityNames[pr]!),
            if (pr == current) ...[const Spacer(), Icon(Ic.mCheck, size: 16, color: t.accent)],
          ]),
        ),
    ],
  );
}

Future<void> showTaskMenu(BuildContext context, Task task, Offset at) async {
  final s = AppState.instance;
  final size = MediaQuery.sizeOf(context);
  final pos = RelativeRect.fromLTRB(at.dx, at.dy, size.width - at.dx, size.height - at.dy);
  PopupMenuItem<String> item(String v, IconData i, String label, {Color? color}) => PopupMenuItem(
        value: v,
        height: 40,
        child: Row(children: [Icon(i, size: 16, color: color), const SizedBox(width: 10), Text(label, style: TextStyle(color: color))]),
      );
  final r = await showMenu<String>(
    context: context,
    position: pos,
    items: task.inTrash
        ? [
            item('restore', Ic.rotateCcw, 'Restaurar'),
            item('purge', Ic.trash2, 'Borrar para siempre', color: C.red),
          ]
        : [
            item('toggle', Ic.mCheckCircleOutline, task.isOpen ? 'Completar' : 'Reabrir'),
            if (task.isOpen) item('stage', task.started ? Ic.rotateCcw : Ic.play, task.started ? 'Volver a Por hacer' : 'Empezar (en curso)'),
            if (!task.isNote && task.isOpen) item('focus', Ic.timer, 'Empezar Focus'),
            const PopupMenuDivider(height: 9),
            item('date', Ic.calendar, 'Fecha'),
            item('priority', Ic.flag, 'Prioridad'),
            item('move', Ic.folderInput, 'Mover a lista'),
            item('pin', Ic.pin, task.pinned ? 'Desfijar' : 'Fijar arriba'),
            item('parent', Ic.cornerLeftUp, task.parentId == null ? 'Hacer subtarea de…' : 'Sacar de la tarea padre'),
            const PopupMenuDivider(height: 9),
            item('dup', Ic.copy, 'Duplicar'),
            item('copy', Ic.clipboard, 'Copiar título'),
            item('link', Ic.link, 'Copiar enlace'),
            item('template', Ic.bookmark, 'Guardar como plantilla'),
            item('note', task.isNote ? Ic.squareCheck : Ic.stickyNote, task.isNote ? 'Convertir en tarea' : 'Convertir en nota'),
            const PopupMenuDivider(height: 9),
            if (task.recurrence != null) item('skip', Ic.skipForward, 'Saltar esta repetición'),
            if (task.isOpen) item('wont', Ic.ban, 'No la haré'),
            item('delete', Ic.trash2, 'Borrar', color: C.red),
          ],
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
