import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../common.dart';
import '../kit.dart';
import '../lists/filter_dialog.dart';
import '../tasks/task_detail.dart';
import '../../app/lang.dart';

class _ManagerPage extends StatelessWidget {
  const _ManagerPage({required this.title, required this.sub, required this.children});
  final String title;
  final String sub;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kContent,
      body: SafeArea(
        child: EdgeFade(
          top: 24,
          bottom: 40,
          child: ListView(padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.xl, Sp.x3 * 2), children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(alignment: Alignment.centerLeft, child: Btn(tr('Settings', 'Ajustes'), icon: Ic.chevronLeft, ghost: true, dense: true, onTap: () => Navigator.pop(context))),
                  const SizedBox(height: Sp.lg),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.5)),
                        const SizedBox(height: Sp.xs),
                        Text(sub, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: Sp.xl),
                  ...children,
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _MRow extends StatelessWidget {
  const _MRow({required this.lead, required this.title, this.sub, this.actions = const [], this.onTap, this.first = false});
  final Widget lead;
  final String title;
  final String? sub;
  final List<Widget> actions;
  final VoidCallback? onTap;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!first) const Divider(height: 1, thickness: 1, color: C.lineSoft),
      Hover(
        onTap: onTap,
        r: R.sm,
        padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.md - 2),
        builder: (h) => Row(children: [
          SizedBox(width: 20, child: Center(child: lead)),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
              if (sub != null) ...[
                const SizedBox(height: 2),
                Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
              ],
            ]),
          ),
          ...actions,
        ]),
      ),
    ]);
  }
}

Widget _group(String t, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.x2, Sp.xs, Sp.sm),
      child: Row(children: [
        Expanded(child: Text(t, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
        ?trailing,
      ]),
    );

Widget _hint(String t) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
      child: Text(t, style: const TextStyle(color: C.faint, fontSize: Fs.sm)),
    );

class TagsManager extends StatelessWidget {
  const TagsManager({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tags = s.allTags;
    return _ManagerPage(
      title: tr('Tags', 'Etiquetas'),
      sub: tags.isEmpty ? tr('You don\'t have any yet', 'Aún no tienes ninguna') : tr('${tags.length} tags · rename, colors, merge and delete', '${tags.length} etiquetas · renombrar, colores, unir y borrar'),
      children: [
        if (tags.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: Sp.x3),
            child: EmptyState(icon: Ic.hash, title: tr('No tags', 'Sin etiquetas'), subtitle: tr('Type #tag when creating a task and it\'ll show up here.', 'Escribe #etiqueta al crear una tarea y aparecerá aquí.')),
          ),
        for (final (i, t) in tags.indexed)
          _MRow(
            first: i == 0,
            lead: Builder(
              builder: (bc) => Tooltip(
                message: 'Color',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _pickColor(bc, s, t),
                    child: Container(width: 10, height: 10, decoration: BoxDecoration(color: tagColor(t), shape: BoxShape.circle)),
                  ),
                ),
              ),
            ),
            title: '#$t',
            sub: tr('${s.tasks.values.where((x) => x.deletedAt == null && x.tags.contains(t)).length} tasks', '${s.tasks.values.where((x) => x.deletedAt == null && x.tags.contains(t)).length} tareas'),
            actions: [
              IconBtn(Ic.pencil, tip: tr('Rename or merge', 'Renombrar o unir'), size: 30, iconSize: 15, onTap: () async {
                final v = await askText(context, tr('Rename tag', 'Renombrar etiqueta'), initial: t, hint: tr('If the name already exists, they merge', 'Si el nombre ya existe, se unen'));
                if (v != null) s.renameTag(t, v);
              }),
              IconBtn(Ic.trash2, tip: tr('Remove from all tasks', 'Quitar de todas las tareas'), size: 30, iconSize: 15, onTap: () {
                s.deleteTag(t);
                toast(context, tr('Tag removed', 'Etiqueta quitada'), undo: true);
              }),
            ],
          ),
      ],
    );
  }

  Future<void> _pickColor(BuildContext context, AppState s, String t) async {
    await showSqDialog<void>(
      context,
      width: 340,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Color of #$t', 'Color de #$t'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.lg),
          ColorDots(
            value: tagColor(t).toARGB32(),
            colors: tagPalette,
            onChanged: (c) {
              s.setSetting('tagColor:${t.split('/').first.toLowerCase()}', c);
              Navigator.pop(ctx);
            },
          ),
        ]),
      ),
    );
  }
}

class TemplatesManager extends StatelessWidget {
  const TemplatesManager({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return _ManagerPage(
      title: tr('Templates and filters', 'Plantillas y filtros'),
      sub: tr('${s.templates.length + s.listTemplates.length} templates · ${s.filters.length} filters', '${s.templates.length + s.listTemplates.length} plantillas · ${s.filters.length} filtros'),
      children: [
        _group(tr('Task templates', 'Plantillas de tarea')),
        if (s.templates.isEmpty) _hint(touchUI(context) ? tr('Save one from a task\'s three-dot menu.', 'Guarda una desde el menú de los tres puntos de una tarea.') : tr('Save one from a task\'s menu (right-click).', 'Guarda una desde el menú de una tarea (clic derecho).')),
        for (final (i, t) in s.templates.indexed)
          _MRow(
            first: i == 0,
            lead: const Icon(Ic.bookmark, size: 16, color: C.faint),
            title: t.title,
            sub: tr('${s.subtasksOf(t.id).length} subtasks · ${t.checklist.length} items', '${s.subtasksOf(t.id).length} subtareas · ${t.checklist.length} elementos'),
            onTap: () => openTask(context, t),
            actions: [IconBtn(Ic.trash2, tip: tr('Delete template', 'Borrar plantilla'), size: 30, iconSize: 15, onTap: () => s.deleteTemplate(t))],
          ),
        _group(tr('List templates', 'Plantillas de lista')),
        if (s.listTemplates.isEmpty) _hint(tr('Save one from a list\'s menu.', 'Guarda una desde el menú de una lista.')),
        for (final (i, l) in s.listTemplates.indexed)
          _MRow(
            first: i == 0,
            lead: Icon(Ic.list, size: 16, color: l.colorValue),
            title: l.name,
            sub: tr('${l.sections.length} sections · ${s.tasks.values.where((t) => t.listId == l.id && t.parentId == null).length} tasks', '${l.sections.length} secciones · ${s.tasks.values.where((t) => t.listId == l.id && t.parentId == null).length} tareas'),
            actions: [IconBtn(Ic.trash2, tip: tr('Delete template', 'Borrar plantilla'), size: 30, iconSize: 15, onTap: () => s.deleteListTemplate(l))],
          ),
        _group(tr('Filters', 'Filtros'), trailing: Btn(tr('New filter', 'Nuevo filtro'), icon: Ic.plus, dense: true, ghost: true, onTap: () => filterDialog(context))),
        if (s.filterList.isEmpty) _hint(tr('A filter saves some conditions as a view: "high priority this week", "#home without a date"…', 'Un filtro guarda unas condiciones como vista: "alta prioridad esta semana", "#casa sin fecha"…')),
        for (final (i, f) in s.filterList.indexed)
          _MRow(
            first: i == 0,
            lead: const Icon(Ic.funnel, size: 16, color: C.faint),
            title: f.name,
            sub: tr('${s.countFor(Sel.filter(f.id))} open tasks', '${s.countFor(Sel.filter(f.id))} tareas abiertas'),
            onTap: () => filterDialog(context, f),
            actions: const [Icon(Ic.chevronRight, size: 16, color: C.faint)],
          ),
      ],
    );
  }
}
