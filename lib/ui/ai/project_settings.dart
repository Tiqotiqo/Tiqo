import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart' show fmtCount;
import '../../logic/projects.dart';
import '../common.dart';
import '../dots.dart' show pigment;
import '../glyph.dart';
import '../kit.dart';
import 'project_edit.dart';
import 'project_folder.dart';
import 'project_know.dart';
import 'project_page.dart' show KnowList;

enum ProjectPart { general, rules, memory, files }

String _name(ProjectPart x) => switch (x) {
      ProjectPart.general => tr('General', 'General'),
      ProjectPart.rules => tr('Instructions', 'Instrucciones'),
      ProjectPart.memory => tr('Memory', 'Memoria'),
      ProjectPart.files => tr('Knowledge', 'Lo que sabe'),
    };

Future<bool> projectSettings(BuildContext context, Project p, {ProjectPart part = ProjectPart.general}) async {
  final save = _Saver(p), sheet = MediaQuery.sizeOf(context).width < 700;
  final r = await showSqDialog<String>(context, width: sheet ? 500 : 780, scroll: sheet, builder: (_) => _Settings(p, save, sheet: sheet, part: part));
  save.flush();
  if (r == null || !context.mounted) return false;
  if (r == 'delete') return deleteProject(context, p);
  return archiveProject(context, p);
}

class _Saver {
  _Saver(this.p);
  final Project p;
  Timer? _t;

  void soon() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 400), flush);
  }

  void flush() {
    if (_t == null) return;
    _t!.cancel();
    _t = null;
    if (Vault.instance.projects.containsKey(p.id)) Vault.instance.saveProject(p);
  }
}

class _Settings extends StatefulWidget {
  const _Settings(this.p, this.save, {required this.sheet, required this.part});
  final Project p;
  final _Saver save;
  final bool sheet;
  final ProjectPart part;

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  late ProjectPart _part = widget.part;
  Project get p => widget.p;

  void _set(VoidCallback f) {
    setState(f);
    widget.save.soon();
  }

  Widget _body(ProjectPart x) => switch (x) {
        ProjectPart.general => _General(p, _set),
        ProjectPart.rules => _Rules(p, _set),
        ProjectPart.memory => _Memory(p, _set),
        ProjectPart.files => _Files(p),
      };

  Widget _entry(String label, IconData icon, VoidCallback onTap, {bool on = false, bool danger = false}) => Hover(
        onTap: onTap,
        on: on,
        onColor: C.active,
        r: R.sm,
        padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
        builder: (h) {
          final c = danger ? C.red : (h || on ? C.text : C.text2);
          return SizedBox(
            height: touchUI(context) ? 44 : 34,
            child: Row(children: [
              Icon(icon, size: 16, color: c),
              const SizedBox(width: Sp.sm + 2),
              Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: c))),
            ]),
          );
        },
      );

  List<Widget> _end() => [
        _entry(p.archived ? tr('Take out of the archive', 'Sacar del archivo') : tr('Archive', 'Archivar'), Ic.archive, () => Navigator.pop(context, 'archive')),
        _entry(tr('Delete', 'Borrar'), Ic.trash2, () => Navigator.pop(context, 'delete'), danger: true),
      ];

  @override
  Widget build(BuildContext context) {
    final head = Row(children: [
      Glyph(p.icon, size: 20, color: C.ink(pigment(Color(p.color)))),
      const SizedBox(width: Sp.md),
      Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, letterSpacing: -.2, color: C.text))),
      IconBtn(Ic.x, tip: tr('Close', 'Cerrar'), size: touchUI(context) ? 40 : 30, iconSize: 16, onTap: () => Navigator.pop(context)),
    ]);
    if (widget.sheet) {
      return Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          head,
          for (final x in ProjectPart.values) ...[
            SizedBox(height: x == ProjectPart.general ? Sp.md : Sp.x2),
            if (x != ProjectPart.general) Padding(padding: const EdgeInsets.only(bottom: Sp.sm), child: _title(x)),
            _body(x),
          ],
          const SizedBox(height: Sp.xl),
          SizedBox(height: 1, child: ColoredBox(color: C.line)),
          const SizedBox(height: Sp.sm),
          Transform.translate(offset: const Offset(-Sp.sm, 0), child: Column(children: _end())),
        ]),
      );
    }
    return SizedBox(
      height: min(600, MediaQuery.sizeOf(context).height - Sp.xl * 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.md, Sp.md, Sp.md), child: head),
        SizedBox(height: 1, child: ColoredBox(color: C.line)),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 196,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.sm, Sp.lg),
                child: Column(children: [
                  for (final x in ProjectPart.values)
                    _entry(
                      _name(x),
                      switch (x) { ProjectPart.general => Ic.settings, ProjectPart.rules => Ic.slidersHorizontal, ProjectPart.memory => Ic.magic, ProjectPart.files => Ic.fileText },
                      () => setState(() => _part = x),
                      on: x == _part,
                    ),
                  Padding(padding: const EdgeInsets.all(Sp.sm), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: C.line))),
                  ..._end(),
                ]),
              ),
            ),
            SizedBox(width: 1, child: ColoredBox(color: C.line)),
            Expanded(
              child: EdgeFade(
                top: 0,
                bottom: 32,
                child: SingleChildScrollView(
                  key: ValueKey(_part),
                  padding: const EdgeInsets.all(Sp.xl),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_title(_part), const SizedBox(height: Sp.md), _body(_part)]),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _title(ProjectPart x) => Text(_name(x), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text));
}

Widget _hint(String t) => Text(t, style: TextStyle(fontSize: Fs.sm, height: 1.45, fontWeight: FontWeight.w500, color: C.muted));

class _General extends StatefulWidget {
  const _General(this.p, this.set);
  final Project p;
  final void Function(VoidCallback) set;

  @override
  State<_General> createState() => _GeneralState();
}

class _GeneralState extends State<_General> {
  late final _name = TextEditingController(text: widget.p.name);
  late final _about = TextEditingController(text: widget.p.about);
  late final _cat = TextEditingController(text: widget.p.category);

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    _cat.dispose();
    super.dispose();
  }

  Future<void> _subject(BuildContext at) async {
    final v = Vault.instance, p = widget.p;
    final r = await menuAt<String>(at, rectOf(at)!.bottomLeft, [
      MenuOpt('-', tr('None', 'Ninguna'), icon: Ic.x, selected: p.subjectId.isEmpty),
      for (final s in v.subjects.values) MenuOpt(s.id, s.name, icon: glyphIcon(glyphKey(subjectGlyph(s))) ?? Ic.folder, color: C.ink(pigment(Color(s.color))), selected: s.id == p.subjectId),
    ], title: tr('Linked subject', 'Asignatura enlazada'));
    if (r != null) widget.set(() => p.subjectId = r == '-' ? '' : r);
  }

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance, p = widget.p, set = widget.set, linked = v.subjects[p.subjectId];
    final cats = projectCategories(v).take(8).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(
        controller: _name,
        hint: tr('Name', 'Nombre'),
        onChanged: (t) {
          if (t.trim().isNotEmpty) set(() => p.name = t.trim());
        },
      ),
      const SizedBox(height: Sp.sm),
      Field(controller: _about, hint: tr('What it is about (optional)', 'De qué va (opcional)'), onChanged: (t) => set(() => p.about = t.trim())),
      dialogLabel(tr('Category', 'Categoría')),
      Field(controller: _cat, hint: tr('Pick one or write your own', 'Elige una o escribe la tuya'), onChanged: (t) => set(() => p.category = t.trim())),
      if (cats.isNotEmpty) ...[
        const SizedBox(height: Sp.sm),
        Wrap(spacing: Sp.xs + 2, runSpacing: Sp.xs + 2, children: [
          for (final c in cats)
            Pill(
              label: c,
              selected: foldEq(p.category, c),
              onTap: () => set(() => _cat.text = p.category = foldEq(p.category, c) ? '' : c),
            ),
        ]),
      ],
      if (v.subjects.isNotEmpty) ...[
        dialogLabel(tr('Linked subject', 'Asignatura enlazada')),
        Row(children: [
          Expanded(child: _hint(linked == null ? tr('Link one and Tiqo will know its topics and exams', 'Enlaza una y Tiqo sabrá sus temas y exámenes') : tr('Tiqo knows its topics and exams', 'Tiqo sabe sus temas y exámenes'))),
          const SizedBox(width: Sp.md),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Builder(builder: (bc) => Btn(linked?.name ?? tr('Choose', 'Elegir'), fill: C.light ? null : C.s7, onTap: () => _subject(bc))),
          ),
        ]),
      ],
      dialogLabel(tr('Color and icon', 'Color e icono')),
      ColorDots(value: p.color, onChanged: (c) => set(() => p.color = c)),
      const SizedBox(height: Sp.md),
      ProjectIcons(value: p.icon, color: p.color, onChanged: (k) => set(() => p.icon = k)),
    ]);
  }
}

class _Rules extends StatefulWidget {
  const _Rules(this.p, this.set);
  final Project p;
  final void Function(VoidCallback) set;

  @override
  State<_Rules> createState() => _RulesState();
}

class _RulesState extends State<_Rules> {
  late final _c = TextEditingController(text: widget.p.rules);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = _c.text.trim().length, over = n > maxRules;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hint(tr('How you want Tiqo to answer in every chat here.', 'Cómo quieres que conteste Tiqo en todos los chats de aquí.')),
      const SizedBox(height: Sp.md),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 300),
        child: Field(
          controller: _c,
          maxLines: 12,
          hint: tr('Explain step by step, use my notes\' notation, and finish with a question…', 'Explícame paso a paso, usa la notación de mis apuntes y acaba con una pregunta…'),
          onChanged: (t) => widget.set(() {
            final x = t.trim();
            widget.p.rules = x.length > maxRules ? x.substring(0, maxRules) : x;
          }),
        ),
      ),
      const SizedBox(height: Sp.sm),
      Text(
        over ? tr('${fmtCount(n)} / ${fmtCount(maxRules)}. The rest is left out', '${fmtCount(n)} / ${fmtCount(maxRules)}. Lo que sobra se queda fuera') : '${fmtCount(n)} / ${fmtCount(maxRules)}',
        textAlign: TextAlign.right,
        style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: over ? C.red : C.faint, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    ]);
  }
}

class _Memory extends StatefulWidget {
  const _Memory(this.p, this.set);
  final Project p;
  final void Function(VoidCallback) set;

  @override
  State<_Memory> createState() => _MemoryState();
}

class _MemoryState extends State<_Memory> {
  final _new = TextEditingController(), _focus = FocusNode();
  var _lines = <TextEditingController>[];
  var _last = '';

  @override
  void initState() {
    super.initState();
    _read();
    Vault.instance.addListener(_outside);
  }

  @override
  void dispose() {
    Vault.instance.removeListener(_outside);
    _new.dispose();
    _focus.dispose();
    for (final c in _lines) {
      c.dispose();
    }
    super.dispose();
  }

  void _read() {
    _lines = [for (final m in widget.p.memories) TextEditingController(text: m)];
    _last = widget.p.memory;
  }

  void _outside() {
    if (!mounted || widget.p.memory == _last) return;
    final old = _lines;
    setState(_read);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in old) {
        c.dispose();
      }
    });
  }

  void _keep() => widget.set(() {
        final out = StringBuffer();
        for (final c in _lines) {
          final t = c.text.replaceAll('\n', ' ').trim();
          if (t.isEmpty) continue;
          if (out.length + t.length + 3 > maxMemory) break;
          if (out.isNotEmpty) out.write('\n');
          out.write('- $t');
        }
        widget.p.memory = _last = out.toString();
      });

  void _add() {
    final t = _new.text.trim();
    if (t.isEmpty) return;
    _new.clear();
    _lines.add(TextEditingController(text: t));
    _keep();
    _focus.requestFocus();
  }

  void _drop(TextEditingController c) {
    _lines.remove(c);
    _keep();
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p, touch = touchUI(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hint(tr('What Tiqo keeps in mind between chats.', 'Lo que Tiqo tiene presente de un chat a otro.')),
      const SizedBox(height: Sp.lg),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Chats share what they know', 'Los chats comparten lo que saben'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
            Text(tr('Tiqo saves what is useful and knows what the other chats are about. You can undo it', 'Tiqo guarda lo útil y sabe de qué van los otros chats. Lo puedes deshacer'), style: TextStyle(fontSize: Fs.sm, height: 1.4, color: C.faint, fontWeight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(width: Sp.md),
        Toggle(p.remembers, (x) => widget.set(() => p.remembers = x)),
      ]),
      const SizedBox(height: Sp.lg),
      for (final c in _lines)
        Padding(
          key: ObjectKey(c),
          padding: const EdgeInsets.only(bottom: Sp.sm),
          child: Row(children: [
            Expanded(child: Field(controller: c, maxLines: null, keyboard: TextInputType.text, onChanged: (_) => _keep())),
            const SizedBox(width: Sp.xs),
            IconBtn(Ic.x, tip: tr('Forget it', 'Olvidarlo'), size: touch ? 40 : 30, iconSize: 14, color: C.muted, onTap: () => _drop(c)),
          ]),
        ),
      Row(children: [
        Expanded(child: Field(controller: _new, focus: _focus, hint: tr('Something to remember', 'Algo que recordar'), onSubmit: (_) => _add())),
        const SizedBox(width: Sp.xs),
        IconBtn(Ic.plus, tip: tr('Add', 'Añadir'), size: touch ? 40 : 30, iconSize: 16, onTap: _add),
      ]),
    ]);
  }
}

class _Files extends StatelessWidget {
  const _Files(this.p);
  final Project p;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Vault.instance,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KnowList(p),
          const SizedBox(height: Sp.md),
          Align(alignment: Alignment.centerLeft, child: Builder(builder: (bc) => Btn(tr('Add', 'Añadir'), icon: Ic.plus, fill: C.light ? null : C.s7, onTap: () => knowMenu(bc, p)))),
        ]),
      );
}
