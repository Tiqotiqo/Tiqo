import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/epub.dart' show foldText;
import '../../logic/projects.dart';
import '../common.dart';
import '../dots.dart' show pigment;
import '../glyph.dart';
import '../kit.dart';
import 'ai_parts.dart' show Bleed;
import 'project_edit.dart';
import 'project_folder.dart';

class ProjectsGrid extends StatefulWidget {
  const ProjectsGrid({super.key, required this.side, required this.onOpen, required this.onNew, this.bottom = 0});
  final double side, bottom;
  final ValueChanged<Project> onOpen;

  final ValueChanged<Project> onNew;

  @override
  State<ProjectsGrid> createState() => _ProjectsGridState();
}

class _ProjectsGridState extends State<ProjectsGrid> {
  final _find = TextEditingController();
  bool _old = false, _seek = false, _had = false;

  static const _sorts = ['recent', 'name', 'created'];
  static String _sortName(String k) => switch (k) {
        'name' => tr('Name', 'Nombre'),
        'created' => tr('Date created', 'Fecha de creación'),
        _ => tr('Most recent', 'Más recientes'),
      };

  String get _sort => AppState.instance.setting<String>('projectSort', 'recent');

  List<Project> _sorted(List<Project> l) {
    final by = _sort;
    if (by == 'recent') return l;
    final names = {for (final p in l) p: foldText(p.name)};
    return l..sort((a, b) => a.pinned != b.pinned ? (a.pinned ? -1 : 1) : (by == 'name' ? names[a]!.compareTo(names[b]!) : b.created.compareTo(a.created)));
  }

  Future<void> _order(BuildContext context) async {
    final at = rectOf(context)!, now = _sort;
    final r = await menuAt<String>(context, at.bottomLeft, [for (final k in _sorts) MenuOpt(k, _sortName(k), selected: k == now)], title: tr('Sort by', 'Ordenar por'), anchor: at);
    if (r == null || !mounted) return;
    AppState.instance.setSettingQuiet('projectSort', r);
    setState(() {});
  }

  void _search(bool on) => setState(() {
        _seek = on;
        if (!on) _find.clear();
      });

  Widget _tab(String label, int n, bool old) {
    final on = _old == old;
    return Semantics(
      selected: on,
      child: Hover(
        onTap: () => setState(() => _old = old),
        r: R.sm,
        padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
        builder: (h) => ConstrainedBox(
          constraints: BoxConstraints(minHeight: touchUI(context) ? 40 : 32),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: on ? C.text : (h ? C.text2 : C.faint)))),
            if (n > 0) Padding(padding: const EdgeInsets.only(left: Sp.xs + 2), child: Text('$n', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: on ? C.muted : C.faint))),
          ]),
        ),
      ),
    );
  }

  Widget _bar(double w, int live, int old) => _seek
      ? Row(children: [
          Expanded(
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => _search(false)},
              child: Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 360), child: Field(controller: _find, dense: true, autofocus: true, icon: Ic.search, hint: tr('Search projects', 'Buscar proyectos'), onChanged: (_) => setState(() {})))),
            ),
          ),
          const SizedBox(width: Sp.sm),
          IconBtn(Ic.x, iconSize: 16, color: C.muted, tip: tr('Close search', 'Cerrar la búsqueda'), onTap: () => _search(false)),
        ])
      : Row(children: [
          Expanded(
            child: Transform.translate(
              offset: const Offset(-Sp.sm, 0),
              child: Row(children: [
                Flexible(child: _tab(w < 480 ? tr('Yours', 'Tuyos') : tr('Your projects', 'Tus proyectos'), live, false)),
                Flexible(child: _tab(tr('Archived', 'Archivados'), old, true)),
              ]),
            ),
          ),
          if (live + old > 1) ...[
            IconBtn(Ic.search, iconSize: 16, color: C.muted, tip: tr('Search projects', 'Buscar proyectos'), onTap: () => _search(true)),
            Builder(builder: (bc) => IconBtn(Ic.arrowDownUp, iconSize: 16, color: C.muted, tip: tr('Sort: ${_sortName(_sort)}', 'Orden: ${_sortName(_sort)}'), onTap: () => _order(bc))),
          ],
        ]);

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
    final all = _sorted(projectList(v)), old = _sorted(projectList(v, archived: true));
    if (_old && _had && old.isEmpty) _old = false;
    _had = old.isNotEmpty;
    final list = q.isEmpty ? (_old ? old : all) : [...all, ...old].where(hit).toList();
    if (all.isEmpty && old.isEmpty) return _Empty(side: side, bottom: widget.bottom, onOpen: widget.onOpen);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth - side * 2, gap = w < 480 ? Sp.md : Sp.lg;
      final n = max(2, ((w + gap) / (250 + gap)).floor()).clamp(2, 5), cell = (w - gap * (n - 1)) / n, tight = cell < 210;
      Widget grid(List<Project> items) => Wrap(spacing: gap, runSpacing: Sp.xl, children: [
            for (final (i, p) in items.indexed)
              Entrance(
                key: ValueKey(p.id),
                delay: Duration(milliseconds: 30 * min(i, 8)),
                offset: 8,
                child: SizedBox(
                  width: cell - .01,
                  child: Builder(builder: (bc) => ProjectFolder(p, tight: tight, onTap: () => widget.onOpen(p), onNew: () => widget.onNew(p), onMenu: (at) => projectMenu(bc, p, at, onNew: () => widget.onNew(p)))),
                ),
              ),
          ]);
      return EdgeFade(
        top: 12,
        bottom: 32,
        child: ListView(
          padding: EdgeInsets.fromLTRB(side, Sp.xs, side, Sp.x2 + widget.bottom),
          children: [
            Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: _bar(w, all.length, old.length)),
            if (list.isEmpty)
              Text(
                q.isNotEmpty
                    ? tr('No project with "${_find.text.trim()}"', 'Ningún proyecto con «${_find.text.trim()}»')
                    : (_old ? tr('Nothing archived. Finished ones can wait here, with their chats inside.', 'Nada archivado. Los que termines pueden esperar aquí, con sus chats dentro.') : tr('They are all archived', 'Están todos archivados')),
                style: TextStyle(fontSize: Fs.md, height: 1.45, color: C.faint, fontWeight: FontWeight.w500),
              )
            else
              grid(list),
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
                  Align(alignment: Alignment.centerLeft, child: SizedBox(width: 156, height: 96, child: CustomPaint(painter: FolderPainter(pigment(Color(subs.firstOrNull?.color ?? C.palette.first)), const [Sheet.chat, Sheet.note, Sheet.picture], .6, C.light)))),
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
