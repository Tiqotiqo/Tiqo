import 'dart:async';

import 'package:flutter/material.dart';

import '../dots.dart' show pigment;
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/epub.dart' show foldText;
import '../../logic/projects.dart';
import '../../mobile/m_kit.dart' show M;
import '../common.dart';
import '../kit.dart';
import '../glyph.dart';
import 'chat_run.dart';
import 'project_edit.dart';

String _group(DateTime d, DateTime now) {
  final n = calDays(d, now);
  if (n <= 0) return 'today';
  if (n == 1) return 'yesterday';
  if (n < 7) return 'week';
  return n < 31 ? 'month' : 'older';
}

String _groupName(String g) => switch (g) {
      'pinned' => tr('Pinned', 'Fijados'),
      'recent' => tr('Recent', 'Recientes'),
      'today' => tr('Today', 'Hoy'),
      'yesterday' => tr('Yesterday', 'Ayer'),
      'week' => tr('This week', 'Esta semana'),
      'month' => tr('This month', 'Este mes'),
      _ => tr('Older', 'Antes'),
    };

class ChatList extends StatefulWidget {
  const ChatList({super.key, required this.onOpen, required this.onNew, required this.onProjects, required this.onProject, required this.onNewIn, this.at, this.inProjects = false, this.side = kSide});
  final VoidCallback onOpen, onNew, onProjects;
  final ValueChanged<Project> onProject, onNewIn;

  final Project? at;
  final bool inProjects;
  final double side;

  @override
  State<ChatList> createState() => _ChatListState();
}

class _ChatListState extends State<ChatList> {
  final _find = TextEditingController();

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  Set<String> get _folded => AppState.instance.setting<String>('chatFolds', '').split(',').where((x) => x.isNotEmpty).toSet();

  void _fold(String g) {
    final now = _folded;
    if (!now.remove(g)) now.add(g);
    AppState.instance.setSettingQuiet('chatFolds', now.join(','));
    setState(() {});
  }

  Widget _head(String g, double side, {required bool first, required bool folded, int count = 0}) => Padding(
        padding: EdgeInsets.fromLTRB(side - Sp.sm, first ? Sp.xs : Sp.lg, side - Sp.sm, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: true,
            expanded: !folded,
            child: Hover(
              onTap: () => _fold(g),
              r: R.sm,
              hoverColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              builder: (h) => ConstrainedBox(
                constraints: BoxConstraints(minHeight: touchUI(context) ? 36 : 26),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(_groupName(g), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: h ? C.text : C.muted))),
                  if (folded && count > 0) Padding(padding: const EdgeInsets.only(left: Sp.xs + 2), child: Text('$count', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
                  const SizedBox(width: Sp.xs),
                  AnimatedOpacity(
                    duration: Mo.fast,
                    opacity: h || folded || touchUI(context) ? 1 : 0,
                    child: AnimatedRotation(turns: folded ? 0 : .25, duration: reduceMotion ? Duration.zero : Mo.fast, child: Icon(Ic.chevronRight, size: 12, color: h ? C.text2 : C.faint)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _project(Project p) => Builder(
        builder: (bc) => _Drop(
          takes: (t) => t.project != p.id,
          onDrop: (t) => moveChatTo(bc, t, p.id),
          child: _Entry(p.name, glyph: p.icon, tint: C.ink(pigment(Color(p.color))), on: widget.at == p, onTap: () => widget.onProject(p), onMenu: (at) => projectMenu(bc, p, at, onNew: () => widget.onNewIn(p))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance, now = DateTime.now();
    final phone = MediaQuery.sizeOf(context).width < 600, touch = touchUI(context);
    final q = foldText(_find.text.trim());
    final list = [
      for (final t in v.threadList)
        if (q.isEmpty ? !(v.projectOf(t)?.archived ?? false) : foldText(t.title).contains(q) || t.msgs.any((m) => foldText(m.text).contains(q))) t,
    ]..sort((a, b) => a.pinned == b.pinned ? b.updated.compareTo(a.updated) : (a.pinned ? -1 : 1));
    final found = q.isEmpty ? const <Project>[] : [for (final p in [...projectList(v), ...projectList(v, archived: true)]) if (foldText('${p.name} ${p.about} ${p.category}').contains(q)) p];
    final side = widget.side;
    final rows = <Widget Function()>[];
    var group = '', day = '';
    if (found.isNotEmpty) {
      rows.add(() => Padding(padding: EdgeInsets.fromLTRB(side, Sp.sm, side, Sp.xs), child: Text(tr('Projects', 'Proyectos'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))));
      for (final p in found) {
        rows.add(() => Padding(
          padding: EdgeInsets.symmetric(horizontal: side - Sp.sm),
          child: _project(p),
        ));
      }
    }
    final folds = q.isEmpty ? _folded : const <String>{};
    final pins = q.isEmpty ? [for (final p in projectList(v)) if (p.pinned) p] : const <Project>[];
    final open = !folds.contains('pinned');
    if (pins.isNotEmpty) {
      group = 'pinned';
      rows.add(() => _head('pinned', side, first: true, folded: !open, count: pins.length + list.where((t) => t.pinned).length));
      if (open) {
        for (final p in pins) {
          rows.add(() => Padding(key: ValueKey('p:${p.id}'), padding: EdgeInsets.symmetric(horizontal: side - Sp.sm), child: _project(p)));
        }
      }
    }
    for (final t in list) {
      final g = t.pinned ? 'pinned' : 'recent';
      final p = v.projectOf(t), bit = q.isEmpty || foldText(t.title).contains(q) ? '' : _snippet(t, q);
      if (g != group) {
        group = g;
        final first = rows.isEmpty;
        rows.add(() => _head(g, side, first: first, folded: folds.contains(g), count: list.where((x) => x.pinned == t.pinned).length));
      }
      if (folds.contains(g)) continue;
      final when = t.pinned ? '' : _group(t.updated, now);
      if (when != day) {
        final first = day.isEmpty;
        day = when;
        rows.add(() => Padding(
              padding: EdgeInsets.fromLTRB(side, first ? 2 : Sp.sm + 2, side, 2),
              child: Text(_groupName(when), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            ));
      }
      rows.add(() => Padding(
        key: ValueKey(t.id),
        padding: EdgeInsets.symmetric(horizontal: side - Sp.sm),
        child: ChatDrag(t, child: Builder(
          builder: (bc) => Hover(
            onTap: () {
              v.openChat(t.id);
              widget.onOpen();
            },
            onSecondary: (at) => chatMenu(bc, t, at),
            onLongPress: () => chatMenu(bc, t, (bc.findRenderObject()! as RenderBox).localToGlobal(const Offset(Sp.xl, 40))),
            on: t == v.thread && !phone && widget.at == null && !widget.inProjects,
            onColor: C.active,
            r: R.sm,
            padding: const EdgeInsets.only(left: Sp.sm),
            builder: (h) => SizedBox(
              height: (touch ? 48 : 34) + (bit.isEmpty ? 0 : 16),
              child: Row(children: [
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: phone ? Fs.base : Fs.sm, fontWeight: FontWeight.w500, color: t == v.thread || phone || h ? C.text : C.text2)),
                    if (bit.isNotEmpty) Text(bit, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.faint)),
                  ]),
                ),
                if (h && !touch)
                  IconBtn(t.pinned ? IcF.pin : Ic.pin, size: 26, iconSize: 14, color: t.pinned ? C.text2 : C.faint, tip: t.pinned ? tr('Unpin', 'Dejar de fijar') : tr('Pin', 'Fijar'), onTap: () => v.pinChat(t, !t.pinned))
                else if (p != null)
                  Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Tooltip(message: p.name, child: Glyph(p.icon, size: 14, color: C.ink(pigment(Color(p.color)))))),
                if (ChatRun.instance.busyIn(t))
                  Padding(padding: EdgeInsets.symmetric(horizontal: Sp.sm), child: BlockLoader(color: C.muted))
                else if (h || touch)
                  Builder(builder: (ic) => IconBtn(Ic.ellipsis, size: 30, iconSize: 15, color: C.faint, tip: tr('More', 'Más'), onTap: () => chatMenu(bc, t, (ic.findRenderObject()! as RenderBox).localToGlobal(const Offset(0, 32)))))
                else
                  const SizedBox(width: Sp.sm),
              ]),
            ),
          ),
        )),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(side - Sp.sm, 0, side - Sp.sm, Sp.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Entry(tr('New chat', 'Chat nuevo'), icon: Ic.squarePen, strong: true, onTap: widget.onNew),
          _Drop(onHold: widget.onProjects, child: _Entry(tr('Projects', 'Proyectos'), icon: Ic.folder, strong: true, on: widget.inProjects || (widget.at != null && !(open && pins.contains(widget.at))), onTap: widget.onProjects)),
        ]),
      ),
      if (v.threadList.length + v.projects.length > 5 || _find.text.isNotEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(phone ? side : side - Sp.sm, 0, phone ? side : side - Sp.sm, Sp.xs),
          child: Field(controller: _find, dense: true, icon: Ic.search, hint: tr('Search chats and projects', 'Buscar chats y proyectos'), onChanged: (_) => setState(() {})),
        ),
      Expanded(
        child: rows.isEmpty
            ? Padding(
                padding: EdgeInsets.fromLTRB(side, Sp.md, side, 0),
                child: Text(q.isEmpty ? tr('Your chats will be here', 'Aquí estarán tus chats') : tr('Nothing with "${_find.text.trim()}"', 'Nada con «${_find.text.trim()}»'), style: TextStyle(fontSize: Fs.sm, height: 1.4, color: C.faint)),
              )
            : EdgeFade(top: 12, child: ListView.builder(padding: EdgeInsets.only(bottom: phone ? M.side + MediaQuery.paddingOf(context).bottom + Sp.x2 : Sp.xl), itemCount: rows.length, itemBuilder: (_, i) => rows[i]())),
      ),
    ]);
  }
}

String _snippet(ChatThread t, String q) {
  for (final m in t.msgs) {
    final flat = m.text.replaceAll(RegExp(r'\s+'), ' '), i = foldText(flat).indexOf(q);
    if (i < 0) continue;
    final from = i > 14 ? i - 14 : 0;
    return '${from > 0 ? '…' : ''}${flat.substring(from, (i + 60).clamp(0, flat.length))}';
  }
  return '';
}

class _Entry extends StatelessWidget {
  const _Entry(this.label, {this.icon, this.glyph, this.tint, required this.onTap, this.onMenu, this.on = false, this.strong = false});
  final String label;
  final IconData? icon;
  final String? glyph;
  final Color? tint;
  final bool on, strong;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMenu;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Hover(
      onTap: onTap,
      onSecondary: onMenu,
      onLongPress: onMenu == null ? null : () => onMenu!(rectOf(context)!.centerLeft + const Offset(Sp.xl, 0)),
      on: on,
      onColor: C.active,
      r: R.sm,
      padding: EdgeInsets.only(left: Sp.sm, right: onMenu == null ? Sp.sm : 0),
      builder: (h) => SizedBox(
        height: touchUI(context) ? (phone && glyph != null ? 48 : 44) : 34,
        child: Row(children: [
          if (glyph != null) Glyph(glyph!, size: 16, color: tint) else Icon(icon, size: 16, color: h || on ? C.text : C.text2),
          const SizedBox(width: Sp.sm + 2),
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: phone ? Fs.base : Fs.sm, fontWeight: strong ? FontWeight.w600 : FontWeight.w500, color: h || on || (phone && glyph != null) ? C.text : C.text2))),
          if (onMenu != null && (h || touchUI(context))) Builder(builder: (ic) => IconBtn(Ic.ellipsis, size: 30, iconSize: 15, color: C.faint, tip: tr('More', 'Más'), onTap: () => onMenu!(rectOf(ic)!.bottomLeft))),
        ]),
      ),
    );
  }
}

void moveChatTo(BuildContext context, ChatThread t, String to) {
  final v = Vault.instance, was = t.project;
  if (was == to) return;
  v.moveChat(t, to);
  final p = v.projects[to];
  toast(context, p == null ? tr('Out of the project', 'Fuera del proyecto') : tr('Moved to ${p.name}', 'Movido a ${p.name}'), onUndo: () => v.moveChat(t, was));
}

class ChatDrag extends StatelessWidget {
  const ChatDrag(this.t, {super.key, required this.child});
  final ChatThread t;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (touchUI(context)) return child;
    return Draggable<ChatThread>(
      data: t,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Transform.translate(
        offset: const Offset(Sp.md, Sp.sm),
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 240),
            padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
            decoration: sqBox(color: C.s7, r: R.md, shadow: kDepthHot),
            child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text)),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: .4, child: child),
      child: child,
    );
  }
}

class _Drop extends StatefulWidget {
  const _Drop({this.takes, this.onDrop, this.onHold, required this.child});
  final bool Function(ChatThread t)? takes;
  final ValueChanged<ChatThread>? onDrop;
  final VoidCallback? onHold;
  final Widget child;

  @override
  State<_Drop> createState() => _DropState();
}

class _DropState extends State<_Drop> {
  bool _over = false;
  Timer? _hold;

  void _set(bool on) {
    _hold?.cancel();
    if (on && widget.onHold != null) _hold = Timer(const Duration(milliseconds: 450), widget.onHold!);
    if (mounted && on != _over) setState(() => _over = on);
  }

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DragTarget<ChatThread>(
        onWillAcceptWithDetails: (d) {
          final ok = widget.takes?.call(d.data) ?? true;
          if (ok) _set(true);
          return ok && widget.onDrop != null;
        },
        onLeave: (_) => _set(false),
        onAcceptWithDetails: (d) {
          _set(false);
          widget.onDrop?.call(d.data);
        },
        builder: (_, _, _) => DecoratedBox(decoration: sqBox(color: _over ? C.active : Colors.transparent, r: R.sm), child: widget.child),
      );
}

Future<void> chatMenu(BuildContext context, ChatThread t, Offset at) async {
  final v = Vault.instance, here = v.projectOf(t);
  final r = await menuAt<String>(context, at, [
    MenuOpt('pin', t.pinned ? tr('Unpin', 'Dejar de fijar') : tr('Pin', 'Fijar'), icon: Ic.pin),
    MenuOpt('name', tr('Rename', 'Cambiar nombre'), icon: Ic.pencil),
    MenuOpt('', tr('Move to a project', 'Mover a un proyecto'), icon: Ic.folderInput, children: [
      for (final p in projectList(v)) MenuOpt('p:${p.id}', p.name, icon: glyphIcon(glyphKey(p.icon)) ?? Ic.folder, color: C.ink(pigment(Color(p.color))), selected: p == here),
      MenuOpt('new', tr('New project…', 'Proyecto nuevo…'), icon: Ic.plus, divider: projectList(v).isNotEmpty),
    ]),
    if (here != null) MenuOpt('out', tr('Take out of ${here.name}', 'Sacar de ${here.name}'), icon: Ic.folderOpen),
    MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
  ], title: t.title);
  if (!context.mounted || r == null || r.isEmpty) return;
  void move(String to) => moveChatTo(context, t, to);

  switch (r) {
    case 'pin':
      v.pinChat(t, !t.pinned);
    case 'name':
      final n = await askText(context, tr('Rename chat', 'Cambiar nombre'), initial: t.title, ok: tr('Save', 'Guardar'));
      if (n != null && n.trim().isNotEmpty) v.renameChat(t, n);
    case 'out':
      move('');
    case 'new':
      final p = await editProject(context);
      if (p != null && context.mounted) move(p.id);
    case 'delete':
      deleteChat(context, t);
    default:
      move(r.substring(2));
  }
}

void deleteChat(BuildContext context, ChatThread t) {
  final v = Vault.instance;
  if (ChatRun.instance.busyIn(t)) ChatRun.instance.stop();
  final open = t == v.thread;
  v.deleteChat(t);
  toast(context, tr('Chat deleted', 'Chat borrado'), many: (n) => n == 1 ? tr('Chat deleted', 'Chat borrado') : tr('$n chats deleted', '$n chats borrados'), onUndo: () => v.restoreChat(t, open: open && v.thread.msgs.isEmpty));
}
