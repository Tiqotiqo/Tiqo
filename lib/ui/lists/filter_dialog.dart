import 'package:flutter/material.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../app/icons.dart';
import '../common.dart' show toast;
import '../kit.dart';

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
  final ok = await showSqDialog<bool>(
    context,
    width: 520,
    scroll: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final tq = Tq.of(ctx);
        Widget chip(String label, bool on, VoidCallback tap, {Color? color}) => Chip2(label, on: on, color: color, raised: true, onTap: () => set(tap));
        return SqAlert(
          title: editing == null ? 'Nuevo filtro' : 'Editar filtro',
          extra: [
            if (editing != null)
              Btn('Borrar filtro', icon: Ic.trash2, ghost: true, dense: true, danger: true, onTap: () {
                s.deleteFilter(editing);
                Navigator.pop(ctx, false);
                if (Nav.instance.sel == Sel.filter(editing.id)) Nav.instance.select(const Sel.smart(SmartList.today));
              }),
          ],
          actions: dialogActions(ctx, ok: 'Guardar', onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Field(controller: name, autofocus: editing == null, hint: 'Nombre del filtro'),
            dialogLabel('Listas'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              chip('Bandeja', f.lists.contains(''), () => f.lists.contains('') ? f.lists.remove('') : f.lists.add('')),
              for (final l in s.activeLists) chip(l.name, f.lists.contains(l.id), () => f.lists.contains(l.id) ? f.lists.remove(l.id) : f.lists.add(l.id), color: l.colorValue),
            ]),
            if (s.allTags.isNotEmpty) ...[
              dialogLabel('Etiquetas'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in s.allTags) chip('#$t', f.tags.contains(t), () => f.tags.contains(t) ? f.tags.remove(t) : f.tags.add(t), color: tagColor(t)),
              ]),
            ],
            dialogLabel('Prioridad'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in Priority.values.reversed)
                chip(priorityNames[p]!, f.priorities.contains(p.index), () => f.priorities.contains(p.index) ? f.priorities.remove(p.index) : f.priorities.add(p.index),
                    color: priorityColor(p, tq.muted)),
            ]),
            dialogLabel('Fecha'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in filterWhen.entries) Chip2(e.value, on: f.when == e.key, raised: true, onTap: () => set(() => f.when = e.key)),
            ]),
            dialogLabel('Tipo'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in const [('tasks', 'Tareas'), ('notes', 'Notas'), ('all', 'Todo')]) Chip2(k.$2, on: f.kind == k.$1, raised: true, onTap: () => set(() => f.kind = k.$1)),
            ]),
            dialogLabel('Texto'),
            Field(controller: query, hint: 'Contiene… (opcional)', icon: Ic.search),
            const SizedBox(height: Sp.md),
            Row(children: [
              const Expanded(child: Text('Incluir completadas', style: TextStyle(fontSize: Fs.sm, color: C.text2, fontWeight: FontWeight.w500))),
              Toggle(f.includeDone, (v) => set(() => f.includeDone = v)),
            ]),
          ]),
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
    toast(context, 'Aún no hay plantillas');
    return null;
  }
  final id = await pickSq<String>(context, 'Usar plantilla', [
    for (final t in tpls) (t.id, '${t.title}${s.subtasksOf(t.id).isEmpty ? '' : '  (${s.subtasksOf(t.id).length} subtareas)'}'),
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
