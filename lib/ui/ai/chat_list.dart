import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/epub.dart' show foldText;
import '../../mobile/m_kit.dart' show M;
import '../common.dart';
import '../kit.dart';
import 'chat_run.dart';

String _group(DateTime d, DateTime now) {
  final n = calDays(d, now);
  if (n <= 0) return tr('Today', 'Hoy');
  if (n == 1) return tr('Yesterday', 'Ayer');
  if (n < 7) return tr('This week', 'Esta semana');
  return n < 31 ? tr('This month', 'Este mes') : tr('Older', 'Antes');
}

/// Las conversaciones guardadas. El texto va en línea con el título de la página.
class ChatList extends StatefulWidget {
  const ChatList({super.key, required this.onOpen, required this.onNew, this.side = kSide});
  final VoidCallback onOpen, onNew;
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

  Future<void> _menu(BuildContext context, ChatThread t, Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('name', tr('Rename', 'Cambiar nombre'), icon: Ic.pencil),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ], title: t.title);
    if (!context.mounted || r == null) return;
    final v = Vault.instance;
    if (r == 'name') {
      final n = await askText(context, tr('Rename chat', 'Cambiar nombre'), initial: t.title, ok: tr('Save', 'Guardar'));
      if (n != null && n.trim().isNotEmpty) v.renameChat(t, n);
    } else {
      deleteChat(context, t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance, now = DateTime.now();
    final phone = MediaQuery.sizeOf(context).width < 600, touch = touchUI(context);
    final q = foldText(_find.text.trim());
    final list = [for (final t in v.threadList) if (q.isEmpty || foldText(t.title).contains(q) || t.msgs.any((m) => foldText(m.text).contains(q))) t];
    final side = widget.side;
    final rows = <Widget>[];
    var group = '';
    for (final t in list) {
      final g = _group(t.updated, now);
      if (g != group) {
        group = g;
        rows.add(Padding(
          padding: EdgeInsets.fromLTRB(side, rows.isEmpty ? Sp.sm : Sp.lg, side, Sp.xs),
          child: Text(g, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ));
      }
      rows.add(Padding(
        key: ValueKey(t.id),
        padding: EdgeInsets.symmetric(horizontal: side - Sp.sm),
        child: Builder(
          builder: (bc) => Hover(
            onTap: () {
              v.openChat(t.id);
              widget.onOpen();
            },
            onSecondary: (at) => _menu(bc, t, at),
            onLongPress: () => _menu(bc, t, (bc.findRenderObject()! as RenderBox).localToGlobal(const Offset(Sp.xl, 40))),
            on: t == v.thread && !phone,
            onColor: C.active,
            r: R.sm,
            padding: const EdgeInsets.only(left: Sp.sm),
            builder: (h) => SizedBox(
              height: touch ? 48 : 34,
              child: Row(children: [
                Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: phone ? Fs.base : Fs.sm, fontWeight: FontWeight.w500, color: t == v.thread || phone || h ? C.text : C.text2))),
                if (ChatRun.instance.busyIn(t))
                  const Padding(padding: EdgeInsets.symmetric(horizontal: Sp.sm), child: BlockLoader(color: C.muted))
                else if (h || touch)
                  Builder(builder: (ic) => IconBtn(Ic.ellipsis, size: 30, iconSize: 15, color: C.faint, tip: tr('More', 'Más'), onTap: () => _menu(bc, t, (ic.findRenderObject()! as RenderBox).localToGlobal(const Offset(0, 32)))))
                else
                  const SizedBox(width: Sp.sm),
              ]),
            ),
          ),
        ),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(side - Sp.sm, 0, side - Sp.sm, Sp.sm),
        child: Hover(
          onTap: widget.onNew,
          r: R.sm,
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
          builder: (h) => SizedBox(
            height: touch ? 44 : 34,
            child: Row(children: [
              Icon(Ic.squarePen, size: 16, color: h ? C.text : C.text2),
              const SizedBox(width: Sp.sm + 2),
              Expanded(child: Text(tr('New chat', 'Chat nuevo'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: phone ? Fs.base : Fs.sm, fontWeight: FontWeight.w600, color: h ? C.text : C.text2))),
            ]),
          ),
        ),
      ),
      if (v.threadList.length > 5 || _find.text.isNotEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(phone ? side : side - Sp.sm, 0, phone ? side : side - Sp.sm, Sp.xs),
          child: Field(controller: _find, dense: true, icon: Ic.search, hint: tr('Search chats', 'Buscar en los chats'), onChanged: (_) => setState(() {})),
        ),
      Expanded(
        child: list.isEmpty
            ? Padding(
                padding: EdgeInsets.fromLTRB(side, Sp.md, side, 0),
                child: Text(q.isEmpty ? tr('Your chats will be here', 'Aquí estarán tus chats') : tr('No chats with "${_find.text.trim()}"', 'Ningún chat con «${_find.text.trim()}»'), style: const TextStyle(fontSize: Fs.sm, height: 1.4, color: C.faint)),
              )
            : EdgeFade(top: 12, bottom: 32, child: ListView(padding: EdgeInsets.only(bottom: phone ? M.side + MediaQuery.paddingOf(context).bottom + Sp.x2 : Sp.xl), children: rows)),
      ),
    ]);
  }
}

void deleteChat(BuildContext context, ChatThread t) {
  final v = Vault.instance;
  if (ChatRun.instance.busyIn(t)) ChatRun.instance.stop();
  final open = t == v.thread;
  v.deleteChat(t);
  toast(context, tr('Chat deleted', 'Chat borrado'), onUndo: () => v.restoreChat(t, open: open && v.thread.msgs.isEmpty));
}
