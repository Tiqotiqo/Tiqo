import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../kit.dart';
import '../common.dart';
import '../postits/postits.dart';
import '../dust.dart';
import 'due_picker.dart';
import '../../app/icons.dart';
import '../focus/focus_view.dart' show FocusController;
import '../../logic/task_event.dart';
import '../../mobile/m_sheet.dart' show mSheets;
import 'priority_mark.dart';
import 'task_extras.dart';
import 'task_fx.dart';
import '../../app/lang.dart';
import '../ai/ask_tiqo.dart';

Future<String?> pickList(BuildContext context, {String? current}) async {
  final s = AppState.instance;
  return pickOneSq<String>(context, tr('Move to', 'Mover a'), [
    PickOpt('', tr('Inbox', 'Bandeja de entrada'), icon: Ic.inbox, selected: current == null),
    for (final l in s.activeLists) PickOpt(l.id, l.name, glyph: l.emoji.isEmpty ? 'dot' : l.emoji, color: l.colorValue, selected: current == l.id),
  ]);
}

Future<Task?> pickTask(BuildContext context, {String? title, Set<String> exclude = const {}}) async {
  final s = AppState.instance;
  final q = ValueNotifier('');
  final all = s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && !exclude.contains(t.id)).toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  final id = await showSqDialog<String>(
    context,
    width: 460,
    builder: (ctx) => SqAlert(
      title: title ?? tr('Choose task', 'Elegir tarea'),
      child: SizedBox(
        height: 380,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(autofocus: true, hint: tr('Search', 'Buscar'), icon: Ic.search, onChanged: (v) => q.value = v),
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
                        Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.text2)),
                        Text(s.listOf(t)?.name ?? tr('Inbox', 'Bandeja'), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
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
    [for (final pr in Priority.values.reversed) MenuOpt(pr, priorityNames[pr]!, icon: Ic.flag, mark: PriorityMark(pr, size: mSheets(context) ? 16 : 13), selected: pr == current)],
    title: tr('Priority', 'Prioridad'),
  );
}

Future<void> editDue(BuildContext context, List<Task> tasks) async {
  if (tasks.isEmpty) return;
  final t = tasks.first;
  final one = tasks.length == 1;
  final d = await pickDue(context, due: t.due, hasTime: t.hasTime, recurrence: one ? t.recurrence : null, duration: one ? t.duration : null, reminders: one ? t.reminders : null);
  if (d == null) return;
  void set(Task x) {
    x.due = d.due;
    x.hasTime = d.hasTime;
    if (one || d.recurrence != null) x.recurrence = d.recurrence;
    if (one || d.duration != null) x.duration = d.duration;
    if (d.reminders != null) x.reminders = d.reminders!;
    if (x.start != null && (x.due == null || x.start!.isAfter(x.due!))) x.start = null;
  }

  one ? AppState.instance.update(t, set, label: tr('Change date', 'Cambiar fecha')) : AppState.instance.batch(tr('Change date', 'Cambiar fecha'), tasks, set);
}

Future<void> showTaskMenu(BuildContext context, Task task, Offset at, {bool fromDetail = false}) async {
  final s = AppState.instance;
  final lean = fromDetail && !Nav.instance.wide;
  final r = await menuAt<String>(
    context,
    at,
    task.inTrash
        ? [
            MenuOpt('restore', tr('Restore', 'Restaurar'), icon: Ic.rotateCcw),
            MenuOpt('purge', tr('Delete forever', 'Borrar para siempre'), icon: Ic.trash2, danger: true),
          ]
        : [
            MenuOpt('toggle', task.isOpen ? tr('Complete', 'Completar') : tr('Reopen', 'Reabrir'), icon: Ic.mCheckCircleOutline),
            if (task.isOpen) MenuOpt('stage', s.inProgress(task) ? tr('Back to To do', 'Volver a Por hacer') : tr('Start (in progress)', 'Empezar (en curso)'), icon: s.inProgress(task) ? Ic.rotateCcw : Ic.play),
            if (!task.isNote && task.isOpen) MenuOpt('focus', tr('Start Focus', 'Empezar Focus'), icon: Ic.timer),
            MenuOpt('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi),
            if (!lean) ...[
              MenuOpt('date', tr('Date', 'Fecha'), icon: Ic.calendar, divider: true),
              MenuOpt('priority', tr('Priority', 'Prioridad'), icon: Ic.flag, mark: task.priority == Priority.none ? null : PriorityMark(task.priority)),
              MenuOpt('move', tr('Move to list', 'Mover a lista'), icon: Ic.folderInput),
            ],
            MenuOpt('pin', task.pinned ? tr('Unpin', 'Desfijar') : tr('Pin to top', 'Fijar arriba'), icon: Ic.pin),
            MenuOpt('postit', tr('Add a sticky note', 'Pegar un post-it'), icon: Ic.stickyNote),
            MenuOpt('parent', task.parentId == null ? tr('Make subtask of…', 'Hacer subtarea de…') : tr('Remove from parent task', 'Sacar de la tarea padre'), icon: Ic.cornerLeftUp),
            MenuOpt('dup', tr('Duplicate', 'Duplicar'), icon: Ic.copy, divider: true),
            if (!lean) ...[
              MenuOpt('copy', tr('Copy title', 'Copiar título'), icon: Ic.clipboard),
              MenuOpt('link', tr('Copy link', 'Copiar enlace'), icon: Ic.link),
              MenuOpt('template', tr('Save as template', 'Guardar como plantilla'), icon: Ic.bookmark),
            ],
            MenuOpt('note', task.isNote ? tr('Convert to task', 'Convertir en tarea') : tr('Convert to note', 'Convertir en nota'), icon: task.isNote ? Ic.squareCheck : Ic.stickyNote),
            if (s.canBeEvent(task)) MenuOpt('event', tr('Turn into event', 'Pasar a evento'), icon: Ic.calendarPlus),
            if (task.recurrence != null) MenuOpt('skip', tr('Skip this repeat', 'Saltar esta repetición'), icon: Ic.skipForward, divider: true),
            if (task.isOpen) MenuOpt('wont', tr('Won\'t do', 'No la haré'), icon: Ic.ban, divider: task.recurrence == null),
            MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: task.recurrence == null && !task.isOpen),
          ],
    title: task.title.isEmpty ? tr('Untitled', 'Sin título') : task.title,
    sub: s.listOf(task)?.name ?? tr('Inbox', 'Bandeja de entrada'),
  );
  if (r == null || !context.mounted) return;
  switch (r) {
    case 'restore':
      s.restore(task);
    case 'purge':
      s.purge(task);
      toast(context, tr('Deleted forever', 'Borrada para siempre'), undo: true, many: (n) => n == 1 ? tr('Deleted forever', 'Borrada para siempre') : tr('$n deleted forever', '$n borradas para siempre'));
    case 'toggle':
      finishTask(context, task);
    case 'ask':
      await askTiqo(context, task: task);
    case 'stage':
      s.setStage(task, s.inProgress(task) ? 0 : 1);
    case 'date':
      await editDue(context, [task]);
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
    case 'postit':
      await newPostIt(context, on: 't:${task.id}');
    case 'dup':
      s.duplicate(task);
    case 'copy':
      await Clipboard.setData(ClipboardData(text: task.title));
      if (context.mounted) toast(context, tr('Copied', 'Copiado'));
    case 'skip':
      s.skipOccurrence(task);
    case 'wont':
      s.wontDo(task);
      toast(context, tr('Marked as "won\'t do"', 'Marcada como "no la haré"'), undo: true);
    case 'note':
      s.convertNote(task);
    case 'event':
      s.taskToEvent(task);
      if (Nav.instance.openTask == task.id) Nav.instance.open(null);
      toast(context, tr('Now it\'s an event', 'Ahora es un evento'), undo: true);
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
        final p = await pickTask(context, title: tr('Make subtask of…', 'Hacer subtarea de…'), exclude: {task.id});
        if (p != null) s.setParent(task, p);
      }
    case 'template':
      s.saveAsTemplate(task);
      toast(context, tr('Template saved', 'Plantilla guardada'));
    case 'delete':
      deleteTasks(context, [task]);
  }
}
