import 'package:flutter/material.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';

const filterWhen = {
  'any': 'Cualquier fecha',
  'overdue': 'Vencidas',
  'today': 'Hoy y vencidas',
  'tomorrow': 'Mañana',
  'week': 'Próximos 7 días',
  'month': 'Próximo mes',
  'dated': 'Con fecha',
  'nodate': 'Sin fecha',
};

Future<void> filterDialog(BuildContext context, [SavedFilter? editing]) async {
  final s = AppState.instance;
  final f = editing == null ? SavedFilter(id: newId(), name: '') : SavedFilter.fromJson(editing.toJson());
  final name = TextEditingController(text: f.name);
  final query = TextEditingController(text: f.query);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final tq = Tq.of(ctx);
        Widget chip(String label, bool on, VoidCallback tap, {Color? color}) => FilterChip(
              label: Text(label),
              selected: on,
              onSelected: (_) => set(tap),
              avatar: color == null ? null : CircleAvatar(backgroundColor: color, radius: 5),
            );
        Widget title(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(t, style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500)));
        return AlertDialog(
          title: Text(editing == null ? 'Nuevo filtro' : 'Editar filtro'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: name, autofocus: editing == null, decoration: const InputDecoration(hintText: 'Nombre del filtro')),
                title('Listas'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  chip('Bandeja', f.lists.contains(''), () => f.lists.contains('') ? f.lists.remove('') : f.lists.add('')),
                  for (final l in s.activeLists) chip(l.name, f.lists.contains(l.id), () => f.lists.contains(l.id) ? f.lists.remove(l.id) : f.lists.add(l.id), color: l.colorValue),
                ]),
                if (s.allTags.isNotEmpty) ...[
                  title('Etiquetas'),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in s.allTags) chip('#$t', f.tags.contains(t), () => f.tags.contains(t) ? f.tags.remove(t) : f.tags.add(t), color: tagColor(t)),
                  ]),
                ],
                title('Prioridad'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final p in Priority.values.reversed)
                    chip(priorityNames[p]!, f.priorities.contains(p.index), () => f.priorities.contains(p.index) ? f.priorities.remove(p.index) : f.priorities.add(p.index),
                        color: priorityColor(p, tq.muted)),
                ]),
                title('Fecha'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in filterWhen.entries) ChoiceChip(label: Text(e.value), selected: f.when == e.key, onSelected: (_) => set(() => f.when = e.key)),
                ]),
                title('Tipo'),
                Wrap(spacing: 6, children: [
                  for (final k in const [('tasks', 'Tareas'), ('notes', 'Notas'), ('all', 'Todo')]) ChoiceChip(label: Text(k.$2), selected: f.kind == k.$1, onSelected: (_) => set(() => f.kind = k.$1)),
                ]),
                title('Texto'),
                TextField(controller: query, decoration: const InputDecoration(hintText: 'Contiene… (opcional)')),
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: f.includeDone,
                  onChanged: (v) => set(() => f.includeDone = v ?? false),
                  title: const Text('Incluir completadas'),
                ),
              ]),
            ),
          ),
          actions: [
            if (editing != null)
              TextButton(
                onPressed: () {
                  s.deleteFilter(editing);
                  Navigator.pop(ctx, false);
                  if (Nav.instance.sel == Sel.filter(editing.id)) Nav.instance.select(const Sel.smart(SmartList.today));
                },
                child: const Text('Borrar'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
          ],
        );
      },
    ),
  );
  if (ok != true) return;
  f.name = name.text.trim().isEmpty ? 'Filtro' : name.text.trim();
  f.query = query.text;
  s.saveFilter(f);
  if (editing == null) Nav.instance.select(Sel.filter(f.id));
}

Future<Task?> insertTemplate(BuildContext context, Sel sel, {DateTime? day}) async {
  final s = AppState.instance;
  final tpls = s.templates;
  if (tpls.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aún no hay plantillas. Guarda una desde el menú de una tarea.')));
    return null;
  }
  final id = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Usar plantilla'),
      children: [
        for (final t in tpls)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, t.id),
            child: Text('${t.title}${s.subtasksOf(t.id).isEmpty ? '' : '  (${s.subtasksOf(t.id).length} subtareas)'}'),
          ),
      ],
    ),
  );
  final tpl = id == null ? null : s.tasks[id];
  if (tpl == null) return null;
  final today = dateOnly(DateTime.now());
  return s.fromTemplate(
    tpl,
    listId: sel.listId ?? tpl.listId,
    due: day ?? (sel.smart == SmartList.today ? today : (sel.smart == SmartList.tomorrow ? today.add(const Duration(days: 1)) : null)),
  );
}
