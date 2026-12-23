import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/epub.dart' show foldText;
import '../../logic/projects.dart';
import '../common.dart';
import '../glyph.dart';
import '../kit.dart';
import 'ai_parts.dart' show Bleed;
import 'project_edit.dart';
import 'project_folder.dart';

class ProjectsGrid extends StatefulWidget {
  const ProjectsGrid({super.key, required this.side, required this.onOpen, this.bottom = 0});
  final double side, bottom;
  final ValueChanged<Project> onOpen;

  @override
  State<ProjectsGrid> createState() => _ProjectsGridState();
}

class _ProjectsGridState extends State<ProjectsGrid> {
  final _find = TextEditingController();
  bool _old = false;

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance, side = widget.side;
    final q = foldText(_find.text.trim());
    bool hit(Project p) => q.isEmpty || foldText('${p.name} ${p.about} ${p.category}').contains(q);
    final all = projectList(v), old = projectList(v, archived: true);
    final list = all.where(hit).toList(), gone = old.where(hit).toList();
    if (all.isEmpty && old.isEmpty) return _Empty(side: side, bottom: widget.bottom, onOpen: widget.onOpen);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth - side * 2, gap = w < 480 ? Sp.md : Sp.lg;
      final n = max(2, ((w + gap) / (250 + gap)).floor()).clamp(2, 5), cell = (w - gap * (n - 1)) / n, tight = cell < 210;
      final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
      Widget grid(List<Project> items) => Wrap(spacing: gap, runSpacing: gap, children: [
            for (final (i, p) in items.indexed)
              Entrance(
                key: ValueKey(p.id),
                delay: Duration(milliseconds: 30 * min(i, 8)),
                offset: 8,
                child: SizedBox(
                  width: cell - .01,
                  height: (tight ? 118 : 126) * (1 + (scale - 1) * .7) + ProjectFolder.lip,
                  child: Builder(builder: (bc) => ProjectFolder(p, tight: tight, onTap: () => widget.onOpen(p), onMenu: (at) => projectMenu(bc, p, at))),
                ),
              ),
          ]);
      return EdgeFade(
        top: 12,
        bottom: 32,
        child: ListView(
          padding: EdgeInsets.fromLTRB(side, Sp.xs, side, Sp.x2 + widget.bottom),
          children: [
            if (all.length + old.length > 6 || _find.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.lg),
                child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: w < 480 ? w : 320, child: Field(controller: _find, dense: true, icon: Ic.search, hint: tr('Search projects', 'Buscar proyectos'), onChanged: (_) => setState(() {})))),
              ),
            if (list.isEmpty && gone.isEmpty) Text(tr('No project with "${_find.text.trim()}"', 'Ningún proyecto con «${_find.text.trim()}»'), style: TextStyle(fontSize: Fs.md, color: C.faint, fontWeight: FontWeight.w500)) else grid(list),
            if (gone.isNotEmpty) ...[
              const SizedBox(height: Sp.xl),
              Align(
                alignment: Alignment.centerLeft,
                child: Transform.translate(
                  offset: const Offset(-Sp.sm, 0),
                  child: Hover(
                    onTap: () => setState(() => _old = !_old),
                    r: R.sm,
                    padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                    builder: (h) => SizedBox(
                      height: touchUI(context) ? 40 : 32,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(tr('Archived', 'Archivados'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.muted)),
                        const SizedBox(width: Sp.xs + 2),
                        Text('${gone.length}', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
                        const SizedBox(width: Sp.xs),
                        AnimatedRotation(turns: _old || q.isNotEmpty ? .25 : 0, duration: reduceMotion ? Duration.zero : Mo.fast, child: Icon(Ic.chevronRight, size: 14, color: C.faint)),
                      ]),
                    ),
                  ),
                ),
              ),
              if (_old || q.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Sp.sm), child: grid(gone)),
            ],
          ],
        ),
      );
    });
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.side, required this.bottom, required this.onOpen});
  final double side, bottom;
  final ValueChanged<Project> onOpen;

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance;
    final subs = v.subjects.values.toList()..sort((a, b) => (subjectNotes(v, b).length + subjectFiles(v, b).length).compareTo(subjectNotes(v, a).length + subjectFiles(v, a).length));
    return LayoutBuilder(
      builder: (context, box) => EdgeFade(
        top: 12,
        bottom: 32,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(side, 0, side, Sp.xl + bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - Sp.xl - bottom),
            child: Align(
              alignment: const Alignment(0, -.35),
              child: SizedBox(
                width: 460,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(alignment: Alignment.centerLeft, child: SizedBox(width: 132, height: 96, child: CustomPaint(painter: FolderPainter(Color(subs.firstOrNull?.color ?? C.palette.first), 3, .6, C.light)))),
                  const SizedBox(height: Sp.xl),
                  Text(tr('One place per subject', 'Un sitio para cada tema'), style: TextStyle(fontSize: Fs.x2, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -.6, color: C.text)),
                  const SizedBox(height: Sp.sm),
                  Text(
                    tr('Put your notes and files in a project and Tiqo will know them in every chat you start there.', 'Mete tus apuntes y archivos en un proyecto y Tiqo se los sabrá en todos los chats que abras ahí.'),
                    style: TextStyle(fontSize: Fs.base, height: 1.5, color: C.muted, fontWeight: FontWeight.w500),
                  ),
                  if (subs.isNotEmpty) ...[
                    const SizedBox(height: Sp.xl),
                    Text(tr('Start with a subject, notes included', 'Empieza con una asignatura, apuntes incluidos'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                    const SizedBox(height: Sp.xs),
                    for (final s in subs.take(4))
                      Bleed(
                        child: Hover(
                          onTap: () => onOpen(projectFromSubject(context, s)),
                          r: R.md,
                          padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: touchUI(context) ? Sp.md : Sp.sm + 2),
                          builder: (h) {
                            final n = subjectNotes(v, s).length, f = subjectFiles(v, s).length;
                            return Row(children: [
                              Glyph(subjectGlyph(s), size: 18, color: C.ink(Color(s.color))),
                              const SizedBox(width: Sp.md),
                              Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w500, color: C.text))),
                              const SizedBox(width: Sp.md),
                              Text([if (n > 0) countOf(n, 'note', 'notes', 'nota', 'notas'), if (f > 0) countOf(f, 'file', 'files', 'archivo', 'archivos')].join(' · '), style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
                              const SizedBox(width: Sp.sm),
                              Icon(Ic.plus, size: 15, color: h ? C.text : C.dim),
                            ]);
                          },
                        ),
                      ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
