import 'package:flutter/material.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../app/icons.dart';
import '../common.dart' show toast;
import '../kit.dart';
import '../tasks/priority_mark.dart';
import '../../app/lang.dart';

final filterWhen = {
  'any': tr('Any date', 'Cualquier fecha'),
  'overdue': tr('Overdue', 'Vencidas'),
  'today': tr('Today and overdue', 'Hoy y vencidas'),
  'tomorrow': tr('Tomorrow', 'Mañana'),
  'week': tr('Next 7 days', 'Próximos 7 días'),
  'month': tr('Next month', 'Próximo mes'),
  'dated': tr('With a date', 'Con fecha'),
  'nodate': tr('No date', 'Sin fecha'),
};

Future<void> filterDialog(BuildContext context, [SavedFilter? editing]) async {
  final s = AppState.instance;
  final f = editing == null ? SavedFilter(id: newId(), name: '') : SavedFilter.fromJson(editing.toJson());
  final name = TextEditingController(text: f.name);
  final query = TextEditingController(text: f.query);
  final ok = await showSqDialog<bool>(
    context,
    width: 520,
    scroll: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final tq = Tq.of(ctx);
        Widget chip(String label, bool on, VoidCallback tap, {Color? color, Widget? mark}) => Chip2(label, on: on, color: color, mark: mark, raised: true, onTap: () => set(tap));
        return SqAlert(
          title: editing == null ? tr('New filter', 'Nuevo filtro') : tr('Edit filter', 'Editar filtro'),
          extra: [
            if (editing != null)
              Btn(tr('Delete filter', 'Borrar filtro'), icon: Ic.trash2, ghost: true, dense: true, danger: true, onTap: () {
                s.deleteFilter(editing);
                Navigator.pop(ctx, false);
                if (Nav.instance.sel == Sel.filter(editing.id)) Nav.instance.select(const Sel.smart(SmartList.today));
              }),
          ],
          actions: dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Field(controller: name, autofocus: editing == null, hint: tr('Filter name', 'Nombre del filtro')),
            dialogLabel(tr('Lists', 'Listas')),
            Wrap(spacing: 6, runSpacing: 6, children: [
              chip(tr('Inbox', 'Bandeja'), f.lists.contains(''), () => f.lists.contains('') ? f.lists.remove('') : f.lists.add('')),
              for (final l in s.activeLists) chip(l.name, f.lists.contains(l.id), () => f.lists.contains(l.id) ? f.lists.remove(l.id) : f.lists.add(l.id), color: l.colorValue),
            ]),
            if (s.allTags.isNotEmpty) ...[
              dialogLabel(tr('Tags', 'Etiquetas')),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in s.allTags) chip('#$t', f.tags.contains(t), () => f.tags.contains(t) ? f.tags.remove(t) : f.tags.add(t), color: tagColor(t)),
              ]),
            ],
            dialogLabel(tr('Priority', 'Prioridad')),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in Priority.values.reversed)
                chip(priorityNames[p]!, f.priorities.contains(p.index), () => f.priorities.contains(p.index) ? f.priorities.remove(p.index) : f.priorities.add(p.index),
                    color: priorityColor(p, tq.muted), mark: PriorityMark(p)),
            ]),
            dialogLabel(tr('Date', 'Fecha')),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in filterWhen.entries) Chip2(e.value, on: f.when == e.key, raised: true, onTap: () => set(() => f.when = e.key)),
            ]),
            dialogLabel(tr('Type', 'Tipo')),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in [('tasks', tr('Tasks', 'Tareas')), ('notes', tr('Notes', 'Notas')), ('all', tr('All', 'Todo'))]) Chip2(k.$2, on: f.kind == k.$1, raised: true, onTap: () => set(() => f.kind = k.$1)),
            ]),
            dialogLabel(tr('Text', 'Texto')),
            Field(controller: query, hint: tr('Contains… (optional)', 'Contiene… (opcional)'), icon: Ic.search),
            const SizedBox(height: Sp.md),
            Row(children: [
              Expanded(child: Text(tr('Include completed', 'Incluir completadas'), style: TextStyle(fontSize: Fs.sm, color: C.text2, fontWeight: FontWeight.w500))),
              Toggle(f.includeDone, (v) => set(() => f.includeDone = v)),
            ]),
          ]),
        );
      },
    ),
  );
  if (ok != true) return;
  f.name = name.text.trim().isEmpty ? tr('Filter', 'Filtro') : name.text.trim();
  f.query = query.text;
  s.saveFilter(f);
  if (editing == null) Nav.instance.select(Sel.filter(f.id));
}

Future<Task?> insertTemplate(BuildContext context, Sel sel, {DateTime? day}) async {
  final s = AppState.instance;
  final tpls = s.templates;
  if (tpls.isEmpty) {
    toast(context, tr('No templates yet', 'Aún no hay plantillas'), bad: true);
    return null;
  }
  final id = await pickSq<String>(context, tr('Use template', 'Usar plantilla'), [
    for (final t in tpls) (t.id, '${t.title}${s.subtasksOf(t.id).isEmpty ? '' : tr('  (${s.subtasksOf(t.id).length} subtasks)', '  (${s.subtasksOf(t.id).length} subtareas)')}'),
  ], icon: Ic.copy);
  final tpl = id == null ? null : s.tasks[id];
  if (tpl == null) return null;
  final today = dateOnly(DateTime.now());
  return s.fromTemplate(
    tpl,
    listId: sel.listId ?? tpl.listId,
    due: day ?? (sel.smart == SmartList.today ? today : (sel.smart == SmartList.tomorrow ? addDays(today, 1) : null)),
  );
}
