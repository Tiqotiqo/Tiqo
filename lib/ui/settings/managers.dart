import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../mobile/m_kit.dart' show M;
import '../common.dart';
import '../dots.dart';
import '../kit.dart';
import '../lists/filter_dialog.dart';
import '../tasks/task_detail.dart';
import '../../app/lang.dart';

class _MRow extends StatelessWidget {
  const _MRow({required this.lead, required this.title, this.sub, this.actions = const [], this.onTap, this.first = false, this.tail});
  final Widget lead;
  final String title;
  final String? sub;
  final List<Widget> actions;
  final VoidCallback? onTap;
  final bool first;
  final Widget? tail;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!first) const Padding(padding: EdgeInsets.symmetric(horizontal: Sp.lg), child: SizedBox(height: 1, child: ColoredBox(color: C.lineSoft))),
      Hover(
        onTap: onTap,
        r: 0,
        padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md - 2),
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
          if (tail != null) ...[const SizedBox(width: Sp.md), tail!, const SizedBox(width: Sp.md)],
          ...actions,
        ]),
      ),
    ]);
  }
}

Widget _group(String t, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.xl, 0, Sp.sm),
      child: SizedBox(
        height: 28,
        child: Row(children: [
          Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted))),
          ?trailing,
        ]),
      ),
    );

Widget _hint(String t) => Padding(
      padding: const EdgeInsets.all(Sp.lg),
      child: Text(t, style: const TextStyle(color: C.faint, fontSize: Fs.sm, height: 1.45)),
    );

class _Box extends StatelessWidget {
  const _Box(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    return ClipRRect(
      borderRadius: BorderRadius.circular(phone ? M.radius : R.lg),
      child: ColoredBox(color: phone ? M.card : C.s3, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
    );
  }
}

class TagsManager extends StatelessWidget {
  const TagsManager({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tags = s.allTags;
    if (tags.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: Sp.x3),
        child: EmptyState(icon: Ic.hash, title: tr('No tags', 'Sin etiquetas'), subtitle: tr('Type #tag when creating a task and it\'ll show up here.', 'Escribe #etiqueta al crear una tarea y aparecerá aquí.')),
      );
    }
    final uses = <String, int>{};
    for (final t in s.tasks.values) {
      if (t.deletedAt != null) continue;
      for (final g in t.tags) {
        uses[g] = (uses[g] ?? 0) + 1;
      }
    }
    final most = uses.values.fold(1, max);
    return LayoutBuilder(
      builder: (context, c) => _Box([
        for (final (i, t) in tags.indexed)
          _MRow(
            first: i == 0,
            onTap: () => _rename(context, s, t),
            lead: Builder(
              builder: (bc) => Tooltip(
                message: 'Color',
                child: Hover(
                  onTap: () => _pickColor(bc, s, t),
                  r: R.pill,
                  builder: (h) => SizedBox.square(
                    dimension: 24,
                    child: Center(
                      child: AnimatedContainer(duration: Mo.fast, width: h ? 14 : 10, height: h ? 14 : 10, decoration: BoxDecoration(color: tagColor(t), shape: BoxShape.circle)),
                    ),
                  ),
                ),
              ),
            ),
            title: '#$t',
            sub: (uses[t] ?? 0) == 1 ? tr('1 task', '1 tarea') : tr('${uses[t] ?? 0} tasks', '${uses[t] ?? 0} tareas'),
            tail: c.maxWidth < 520 ? null : SizedBox(width: 140, child: DotTrack((uses[t] ?? 0) / most, color: tagColor(t))),
            actions: [
              IconBtn(Ic.pencil, tip: tr('Rename or merge', 'Renombrar o unir'), size: 30, iconSize: 15, onTap: () => _rename(context, s, t)),
              IconBtn(Ic.trash2, tip: tr('Remove from all tasks', 'Quitar de todas las tareas'), size: 30, iconSize: 15, onTap: () {
                s.deleteTag(t);
                toast(context, tr('Tag removed', 'Etiqueta quitada'), undo: true);
              }),
            ],
          ),
      ]),
    );
  }

  Future<void> _rename(BuildContext context, AppState s, String t) async {
    final v = await askText(context, tr('Rename tag', 'Renombrar etiqueta'), initial: t, hint: tr('If the name already exists, they merge', 'Si el nombre ya existe, se unen'));
    if (v != null) s.renameTag(t, v);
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
    int steps(String id) => s.subtasksOf(id).length;
    int inside(String id) => s.tasks.values.where((t) => t.listId == id && t.parentId == null).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _group(tr('Task templates', 'Plantillas de tarea')),
      _Box([
        if (s.templates.isEmpty) _hint(touchUI(context) ? tr('Save one from a task\'s three-dot menu.', 'Guarda una desde el menú de los tres puntos de una tarea.') : tr('Save one from a task\'s menu (right-click).', 'Guarda una desde el menú de una tarea (clic derecho).')),
        for (final (i, t) in s.templates.indexed)
          _MRow(
            first: i == 0,
            lead: const Icon(Ic.bookmark, size: 16, color: C.faint),
            title: t.title,
            sub: tr('${steps(t.id)} subtasks · ${t.checklist.length} items', '${steps(t.id)} subtareas · ${t.checklist.length} elementos'),
            onTap: () => openTask(context, t),
            actions: [IconBtn(Ic.trash2, tip: tr('Delete template', 'Borrar plantilla'), size: 30, iconSize: 15, onTap: () => _drop(context, () => s.deleteTemplate(t)))],
          ),
      ]),
      _group(tr('List templates', 'Plantillas de lista')),
      _Box([
        if (s.listTemplates.isEmpty) _hint(tr('Save one from a list\'s menu.', 'Guarda una desde el menú de una lista.')),
        for (final (i, l) in s.listTemplates.indexed)
          _MRow(
            first: i == 0,
            lead: Icon(Ic.list, size: 16, color: l.colorValue),
            title: l.name,
            sub: tr('${l.sections.length} sections · ${inside(l.id)} tasks', '${l.sections.length} secciones · ${inside(l.id)} tareas'),
            actions: [IconBtn(Ic.trash2, tip: tr('Delete template', 'Borrar plantilla'), size: 30, iconSize: 15, onTap: () => _drop(context, () => s.deleteListTemplate(l)))],
          ),
      ]),
      _group(tr('Filters', 'Filtros'), trailing: Btn(tr('New filter', 'Nuevo filtro'), icon: Ic.plus, dense: true, ghost: true, onTap: () => filterDialog(context))),
      _Box([
        if (s.filterList.isEmpty) _hint(tr('A filter saves some conditions as a view: "high priority this week", "#home without a date"…', 'Un filtro guarda unas condiciones como vista: «alta prioridad esta semana», «#casa sin fecha»…')),
        for (final (i, f) in s.filterList.indexed)
          _MRow(
            first: i == 0,
            lead: const Icon(Ic.funnel, size: 16, color: C.faint),
            title: f.name,
            sub: tr('${s.countFor(Sel.filter(f.id))} open tasks', '${s.countFor(Sel.filter(f.id))} tareas abiertas'),
            onTap: () => filterDialog(context, f),
            actions: const [Icon(Ic.chevronRight, size: 16, color: C.faint)],
          ),
      ]),
    ]);
  }

  void _drop(BuildContext context, VoidCallback go) {
    go();
    toast(context, tr('Template deleted', 'Plantilla borrada'), undo: true);
  }
}
