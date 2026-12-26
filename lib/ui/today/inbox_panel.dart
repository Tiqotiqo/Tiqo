import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../common.dart';
import '../empty.dart';
import '../kit.dart';
import '../tasks/task_tile.dart';
import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/lang.dart';

const _inset = 22.0;

class InboxPanel extends StatefulWidget {
  const InboxPanel({super.key});

  @override
  State<InboxPanel> createState() => _InboxPanelState();
}

class _InboxPanelState extends State<InboxPanel> {
  String _filter = 'all';

  static final _filters = [('all', tr('All', 'Todo')), ('tasks', tr('Tasks', 'Tareas')), ('notes', tr('Notes', 'Notas'))];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final dest = context.select<Nav, Dest>((n) => n.dest);
    final dup = dest == Dest.today || dest == Dest.home;
    bool keep(Task t) => _filter == 'all' || (_filter == 'tasks' ? !t.isNote : t.isNote);
    final top = s.tasks.values.where((t) => t.deletedAt == null && (t.parentId == null || !s.tasks.containsKey(t.parentId))).where(keep);
    final overdue = dup ? <Task>[] : top.where((t) => t.shownOpen && !t.isNote && (t.isOverdue(now) || !t.isOpen && t.due != null && dateOnly(t.due!).isBefore(today)) && dateOnly(t.due!) != today).toList()
      ..sort(s.compareFor(SortBy.date));
    final inbox = top.where((t) => t.shownOpen && (t.listId == null || !s.lists.containsKey(t.listId)) && t.due == null).toList()..sort(s.compareFor(SortBy.created));
    final todayT = dup ? <Task>[] : top.where((t) => t.shownOpen && !t.isNote && t.due != null && dateOnly(t.due!) == today).toList()
      ..sort(s.compareFor(SortBy.smart));
    final notes = _filter == 'tasks' ? <Task>[] : (top.where((t) => t.isNote && t.listId != null).toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(_inset, Sp.lg + 2, Sp.md, Sp.md),
        child: SizedBox(
          height: 32,
          child: Row(children: [
            Expanded(
              child: Text(tr('Inbox', 'Bandeja'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
            ),
            Builder(
              builder: (bc) => Hover(
                onTap: () async {
                  final box = bc.findRenderObject() as RenderBox;
                  final at = box.localToGlobal(Offset(0, box.size.height + 4));
                  final v = await menuAt<String>(bc, at, [for (final (k, l) in _filters) MenuOpt(k, l, selected: k == _filter)]);
                  if (v != null && mounted) setState(() => _filter = v);
                },
                padding: const EdgeInsets.only(left: 10, right: 6),
                builder: (h) => SizedBox(
                  height: 28,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(_filters.firstWhere((f) => f.$1 == _filter).$2,
                        style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.muted)),
                    const SizedBox(width: 2),
                    Icon(Ic.mExpandMoreRounded, size: 16, color: h ? C.text : C.faint),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 2),

          ]),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: Sp.md),
        child: _InboxAdd(),
      ),
      Expanded(
        child: EdgeFade(
          top: 12,
          child: ListView(padding: const EdgeInsets.fromLTRB(Sp.sm + 2, Sp.xs, Sp.sm + 2, Sp.x3 + 12), children: [
            if (overdue.isNotEmpty) ...[
              _H(tr('Overdue', 'Vencidas'), overdue.where((t) => t.isOpen).length),
              for (final t in overdue) TaskTile(key: ValueKey('io${t.id}'), task: t, dense: true, showList: false, calm: true, draggable: true),
            ],
            if (overdue.isNotEmpty || notes.isNotEmpty || todayT.isNotEmpty) _H(tr('Inbox', 'Bandeja'), inbox.where((t) => t.isOpen).length),
            if (inbox.isEmpty && (overdue.isNotEmpty || notes.isNotEmpty || todayT.isNotEmpty))
              Padding(
                padding: EdgeInsets.fromLTRB(_inset - Sp.sm - 2, 0, Sp.md, Sp.sm),
                child: Text(tr('Nothing to sort. What you jot down above lands here.', 'Nada sin ordenar. Lo que apuntes arriba cae aquí.'), style: TextStyle(color: C.faint, fontSize: Fs.sm)),
              )
            else if (inbox.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: Sp.xl),
                child: Column(children: [
                  EmptyArt(icon: Ic.inbox, size: 144),
                  SizedBox(height: Sp.lg),
                  Text(tr('Nothing left to sort', 'Nada por ordenar'), style: TextStyle(color: C.muted, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
                ]),
              ),
            for (final t in inbox) TaskTile(key: ValueKey('ii${t.id}'), task: t, dense: true, showList: false, draggable: true),
            if (notes.isNotEmpty) ...[
              _H(tr('Notes', 'Notas'), notes.length),
              for (final t in notes.take(8)) TaskTile(key: ValueKey('in${t.id}'), task: t, dense: true, draggable: true),
            ],
            if (todayT.isNotEmpty) ...[
              _H(tr('Today', 'Hoy'), todayT.where((t) => t.isOpen).length),
              for (final t in todayT) TaskTile(key: ValueKey('it${t.id}'), task: t, dense: true, showDate: false, draggable: true),
            ],
          ]),
        ),
      ),
    ]);
  }
}

class _InboxAdd extends StatefulWidget {
  const _InboxAdd();

  @override
  State<_InboxAdd> createState() => _InboxAddState();
}

class _InboxAddState extends State<_InboxAdd> {
  final _c = TextEditingController();
  final _f = FocusNode();
  bool _on = false;
  bool _h = false;

  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (mounted && _on != _f.hasFocus) setState(() => _on = _f.hasFocus);
    });
    _c.addListener(_typed);
  }

  bool _had = false;
  void _typed() {
    final has = _c.text.trim().isNotEmpty;
    if (has != _had && mounted) setState(() => _had = has);
  }

  @override
  void dispose() {
    _c.removeListener(_typed);
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    final s = AppState.instance;
    final p = parseQuick(text, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
    s.addParsed(p, context: const Sel.smart(SmartList.inbox));
    haptic();
    _c.clear();
    _f.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final has = _c.text.trim().isNotEmpty;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: _f.requestFocus,
        child: AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          height: 36,
          padding: const EdgeInsets.only(left: _inset - Sp.md - 1, right: 4),
          decoration: BoxDecoration(
            color: _on || _h ? C.s4 : C.s3,
            borderRadius: BorderRadius.circular(R.md),
            border: Border.all(color: _on ? C.lineStrong : Colors.transparent),
          ),
          child: Row(children: [
            Icon(Ic.plus, size: 16, color: _on ? C.text2 : C.faint),
            const SizedBox(width: Sp.sm + 2),
            Expanded(
              child: TextField(
                controller: _c,
                focusNode: _f,
                onSubmitted: (_) => _submit(),
                textAlignVertical: TextAlignVertical.center,
                style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text, height: 1.2, leadingDistribution: TextLeadingDistribution.even),
                strutStyle: const StrutStyle(fontSize: Fs.sm, height: 1.2, leadingDistribution: TextLeadingDistribution.even, forceStrutHeight: true),
                cursorColor: C.text,
                cursorWidth: 1.5,
                cursorHeight: 16,
                decoration: InputDecoration(
                  hintText: tr('Add to inbox', 'Apuntar en la bandeja'),
                  hintStyle: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, height: 1.2, leadingDistribution: TextLeadingDistribution.even),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isCollapsed: true,
                  contentPadding: EdgeInsets.only(bottom: 3),
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: has ? 1 : 0,
              duration: Mo.fast,
              child: IgnorePointer(
                ignoring: !has,
                child: Tooltip(
                  message: tr('Add (Enter)', 'Añadir (Intro)'),
                  child: Hover(
                    onTap: _submit,
                    r: R.xs,
                    color: C.primary,
                    hoverColor: C.light ? const Color(0x1FFFFFFF) : const Color(0x14000000),
                    builder: (_) => SizedBox(width: 26, height: 26, child: Icon(Ic.arrowUp, size: 14, color: C.onPrimary)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _H extends StatelessWidget {
  const _H(this.title, this.count);
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(_inset - Sp.sm - 2, Sp.lg + 4, Sp.md, Sp.xs + 2),
      child: Row(children: [
        Text(title, style: TextStyle(color: C.muted, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
        if (count > 0) ...[
          const SizedBox(width: 6),
          Text('$count', style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ]),
    );
  }
}
