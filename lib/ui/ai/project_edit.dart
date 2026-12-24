import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/projects.dart';
import '../common.dart';
import '../glyph.dart';
import '../kit.dart';
import 'project_folder.dart';
import 'project_know.dart';
import 'project_settings.dart';

export 'project_settings.dart' show ProjectPart, projectSettings;

const _icons = ['sol:folder2', 'book', 'student', 'brain', 'pen', 'code', 'rocket', 'target', 'briefcase', 'flag', 'music', 'heart'];

Future<Project?> editProject(BuildContext context, {Subject? from}) => showSqDialog<Project>(context, width: 500, scroll: true, builder: (_) => _Edit(from));

Project projectFromSubject(BuildContext context, Subject s) {
  final v = Vault.instance, p = projectFrom(v, s)..icon = subjectGlyph(s);
  v.saveProject(p);
  if (subjectFiles(v, s).isNotEmpty) unawaited(addSubject(context, p, s));
  return p;
}

class _Edit extends StatefulWidget {
  const _Edit(this.from);
  final Subject? from;

  @override
  State<_Edit> createState() => _EditState();
}

class _EditState extends State<_Edit> {
  late final _name = TextEditingController(text: widget.from?.name ?? '');
  late final _about = TextEditingController();
  late final _cat = TextEditingController(text: widget.from?.name ?? '');
  late int _color = widget.from?.color ?? C.palette[Vault.instance.projects.length % C.palette.length];
  late String _icon = subjectGlyph(widget.from);
  late String _subject = widget.from?.id ?? '';
  bool _bring = true;

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    _cat.dispose();
    super.dispose();
  }

  void _save() {
    final v = Vault.instance, name = _name.text.trim();
    if (name.isEmpty) return;
    final p = Project(id: v.newId(), name: name);
    p
      ..name = name
      ..about = _about.text.trim()
      ..category = _cat.text.trim()
      ..color = _color
      ..icon = _icon
      ..subjectId = _subject;
    v.saveProject(p);
    final s = v.subjects[_subject];
    if (_bring && s != null) unawaited(addSubject(context, p, s));
    Navigator.pop(context, p);
  }

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance, linked = v.subjects[_subject];
    final cats = projectCategories(v).take(12).toList();
    final has = linked == null ? 0 : subjectNotes(v, linked).length + subjectFiles(v, linked).length;
    return CallbackShortcuts(
      bindings: const {},
      child: SqAlert(
        title: tr('New project', 'Proyecto nuevo'),
        actions: ListenableBuilder(
          listenable: _name,
          builder: (ctx, _) => Row(children: [
            Expanded(child: Btn(tr('Cancel', 'Cancelar'), pill: true, onTap: () => Navigator.pop(context))),
            const SizedBox(width: Sp.sm + 2),
            Expanded(child: Btn(tr('Create', 'Crear'), pill: true, primary: true, onTap: _name.text.trim().isEmpty ? null : _save)),
          ]),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(controller: _name, autofocus: true, hint: tr('Name: Biology final, thesis, driving test…', 'Nombre: final de Biología, TFG, carnet…'), onSubmit: (_) => _save()),
          const SizedBox(height: Sp.sm),
          Field(controller: _about, hint: tr('What it is about (optional)', 'De qué va (opcional)'), onSubmit: (_) => _save()),
          dialogLabel(tr('Category', 'Categoría')),
          Field(
            controller: _cat,
            hint: tr('Pick one or write your own', 'Elige una o escribe la tuya'),
            onChanged: (t) => setState(() => _subject = v.subjects.values.where((s) => foldEq(s.name, t)).firstOrNull?.id ?? ''),
          ),
          if (cats.isNotEmpty) ...[
            const SizedBox(height: Sp.sm),
            Wrap(spacing: Sp.xs + 2, runSpacing: Sp.xs + 2, children: [
              for (final c in cats)
                Builder(builder: (_) {
                  final s = v.subjects.values.where((s) => s.name == c).firstOrNull;
                  return Pill(
                    label: c,
                    icon: s == null ? Ic.folder : null,
                    glyph: s == null ? null : subjectGlyph(s),
                    color: s == null ? null : Color(s.color),
                    selected: foldEq(_cat.text, c),
                    onTap: () => setState(() {
                      final off = foldEq(_cat.text, c);
                      _cat.text = off ? '' : c;
                      _subject = off ? '' : s?.id ?? '';
                      if (!off && s != null) {
                        _color = s.color;
                        _icon = subjectGlyph(s);
                        if (_name.text.trim().isEmpty) _name.text = s.name;
                      }
                    }),
                  );
                }),
            ]),
          ],
          if (linked != null)
            Padding(
              padding: const EdgeInsets.only(top: Sp.md),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('Linked to ${linked.name}: Tiqo knows its topics and exams', 'Enlazado con ${linked.name}: Tiqo sabe sus temas y exámenes'), style: TextStyle(fontSize: Fs.sm, height: 1.4, color: C.muted, fontWeight: FontWeight.w500)),
                    if (has > 0) Text(countOf(has, 'note or file goes in', 'notes and files go in', 'apunte entra ya puesto', 'apuntes entran ya puestos'), style: TextStyle(fontSize: Fs.sm, height: 1.4, color: C.faint, fontWeight: FontWeight.w500)),
                  ]),
                ),
                if (has > 0) ...[const SizedBox(width: Sp.md), Toggle(_bring, (x) => setState(() => _bring = x))],
              ]),
            ),
          dialogLabel(tr('Color and icon', 'Color e icono')),
          ColorDots(value: _color, onChanged: (c) => setState(() => _color = c)),
          const SizedBox(height: Sp.md),
          ProjectIcons(value: _icon, color: _color, onChanged: (k) => setState(() => _icon = k)),
        ]),
      ),
    );
  }
}

class ProjectIcons extends StatelessWidget {
  const ProjectIcons({super.key, required this.value, required this.color, required this.onChanged});
  final String value;
  final int color;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => IconGrid(
        value: value.startsWith('sol:') ? value : glyphKey(value),
        color: C.ink(Color(color)),
        onChanged: onChanged,
        resolve: glyphIcon,
        items: [
          for (final k in _icons) if (glyphIcon(k) case final IconData i) (k, i),
          for (final e in glyphs.entries) if (!_icons.contains(e.key) && e.key != 'dot') (e.key, e.value),
        ],
      );
}

Future<void> editRules(BuildContext context, Project p) async {
  final t = await longText(
    context,
    tr('Instructions', 'Instrucciones'),
    initial: p.rules,
    sub: tr('How you want Tiqo to answer in every chat of ${p.name}.', 'Cómo quieres que conteste Tiqo en todos los chats de ${p.name}.'),
    hint: tr('Explain step by step, use my notes\' notation, and finish with a question…', 'Explícame paso a paso, usa la notación de mis apuntes y acaba con una pregunta…'),
    ok: tr('Save', 'Guardar'),
  );
  if (t == null || t.trim() == p.rules) return;
  final old = p.rules;
  p.rules = t.trim().length > maxRules ? t.trim().substring(0, maxRules) : t.trim();
  Vault.instance.saveProject(p);
  if (context.mounted) toast(context, tr('Instructions saved', 'Instrucciones guardadas'), onUndo: () => Vault.instance.saveProject(p..rules = old));
}

Future<void> editMemory(BuildContext context, Project p) async {
  var on = p.remembers;
  final t = await longText(
    context,
    tr('Memory', 'Memoria'),
    initial: p.memories.join('\n'),
    sub: tr('What Tiqo keeps in mind between chats. One thing per line.', 'Lo que Tiqo tiene presente de un chat a otro. Una cosa por línea.'),
    hint: tr('The exam is on units 1 to 4\nI mix up mitosis and meiosis', 'El examen es de los temas 1 a 4\nMe lío con mitosis y meiosis'),
    ok: tr('Save', 'Guardar'),
    extra: (set) => Padding(
      padding: const EdgeInsets.only(top: Sp.lg),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Chats share what they know', 'Los chats comparten lo que saben'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
            Text(tr('Tiqo saves what is useful and knows what the other chats are about. You can undo it', 'Tiqo guarda lo útil y sabe de qué van los otros chats. Lo puedes deshacer'), style: TextStyle(fontSize: Fs.sm, height: 1.4, color: C.faint, fontWeight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(width: Sp.md),
        Toggle(on, (x) => set(() => on = x)),
      ]),
    ),
  );
  if (t == null) return;
  p
    ..memory = t.trim().length > maxMemory ? t.trim().substring(0, maxMemory) : t.trim()
    ..remembers = on;
  Vault.instance.saveProject(p);
}

Future<bool> projectMenu(BuildContext context, Project p, Offset at, {VoidCallback? onNew}) async {
  final v = Vault.instance;
  final r = await menuAt<String>(context, at, [
    if (onNew != null) MenuOpt('chat', tr('New chat here', 'Nuevo chat aquí'), icon: Ic.squarePen),
    MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil, divider: onNew != null),
    MenuOpt('pin', p.pinned ? tr('Unpin', 'Dejar de fijar') : tr('Pin', 'Fijar'), icon: Ic.pin),
    MenuOpt('archive', p.archived ? tr('Take out of the archive', 'Sacar del archivo') : tr('Archive', 'Archivar'), icon: Ic.archive),
    MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
  ], title: p.name);
  if (r == null || !context.mounted) return false;
  switch (r) {
    case 'chat':
      onNew!();
      return false;
    case 'edit':
      return projectSettings(context, p);
    case 'pin':
      v.saveProject(p..pinned = !p.pinned, touch: false);
      return false;
    case 'archive':
      return archiveProject(context, p);
    default:
      return deleteProject(context, p);
  }
}

bool archiveProject(BuildContext context, Project p) {
  final v = Vault.instance;
  v.saveProject(p..archived = !p.archived, touch: false);
  toast(context, p.archived ? tr('Archived. Its chats stay inside', 'Archivado. Sus chats siguen dentro') : tr('Back with the others', 'De vuelta con los demás'), onUndo: () => v.saveProject(p..archived = !p.archived, touch: false));
  return p.archived;
}

bool deleteProject(BuildContext context, Project p) {
  final v = Vault.instance, n = projectChats(v, p).length;
  v.deleteProject(p);
  toast(context, n == 0 ? tr('Project deleted', 'Proyecto borrado') : tr('Project deleted. Its chats are still in your list', 'Proyecto borrado. Sus chats siguen en tu lista'), onUndo: () => v.saveProject(p, touch: false));
  return true;
}
