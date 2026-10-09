import 'package:flutter/material.dart';
import '../common.dart' show fmtTime;
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../glyph.dart';
import '../kit.dart' show IconBtn, SegTabs;
import '../lists/list_dialogs.dart';
import 'quick_add.dart';
import 'task_detail.dart';

const bText = C.text;
const bMuted = C.muted;
const bFaint = C.faint;
const bLine = C.line;
const bCol = C.s1;
const bCard = C.s4;
const bCardHover = C.s6;

String shortId(Task t) => 'TQ-${t.id.replaceAll('-', '').substring(0, 4).toUpperCase()}';

class TasksHeader extends StatelessWidget {
  const TasksHeader({
    super.key,
    required this.sel,
    required this.openCount,
    required this.query,
    required this.onQuery,
    required this.prio,
    required this.onPrio,
    this.onMenu,
    this.extra = const [],
  });
  final Sel sel;
  final int openCount;
  final String query;
  final ValueChanged<String> onQuery;
  final Priority? prio;
  final ValueChanged<Priority?> onPrio;
  final VoidCallback? onMenu;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = sel.listId == null ? null : s.lists[sel.listId];
    final view = s.viewOf(sel);
    final color = list?.colorValue ?? bMuted;
    final crumb = list?.folder?.isNotEmpty == true ? list!.folder! : (sel.tag != null ? 'Etiquetas' : (sel.filter != null ? 'Filtros' : 'Tareas'));

    Widget tab(String label, IconData icon, bool on, VoidCallback onTap) => _Tab(label: label, icon: icon, on: on, onTap: onTap);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 18, 20, 0),
        child: Row(children: [
          if (onMenu != null) ...[IconBtn(Ic.menu, onTap: onMenu), const SizedBox(width: 4)],
          Text(crumb, style: const TextStyle(color: bMuted, fontSize: 13, fontWeight: FontWeight.w500)),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('/', style: TextStyle(color: bFaint, fontSize: 13))),
          Flexible(
            child: Text(s.titleOf(sel),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: bText, fontSize: 13, fontWeight: FontWeight.w500)),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 18, 20, 0),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(R.sm),
              border: Border.all(color: color.withValues(alpha: .25)),
            ),
            child: Center(
              child: list != null && list.emoji.isNotEmpty
                  ? Glyph(list.emoji, color: color, size: 16)
                  : Icon(sel.tag != null ? Ic.hash : (sel.filter != null ? Ic.funnel : Ic.squareCheckBig), size: 16, color: color),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(children: [
          Flexible(
            child: Text(s.titleOf(sel),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: bText, fontSize: Fs.xl, fontWeight: FontWeight.w600, letterSpacing: -.4)),
          ),
          const SizedBox(width: 12),
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(color: C.hover, borderRadius: BorderRadius.circular(R.xs), border: Border.all(color: C.line)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 6, height: 6, decoration: BoxDecoration(color: openCount == 0 ? C.green : C.blue, shape: BoxShape.circle)),
              const SizedBox(width: 7),
              Text(openCount == 0 ? 'Al día' : '$openCount abiertas',
                  style: const TextStyle(color: C.text2, fontSize: Fs.xs, height: 1, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
          ),
            ]),
          ),
          ...extra,
        ]),
      ),
      const SizedBox(height: Sp.md + 2),
      Stack(alignment: Alignment.bottomLeft, children: [
      Container(height: 1, color: C.lineSoft),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
          tab('Lista', Ic.list, view == 'list', () => s.setView(sel, 'list')),
          tab('Tablero', Ic.columns3, view == 'kanban', () => s.setView(sel, 'kanban')),
          tab('Línea de tiempo', Ic.timeline, view == 'timeline', () => s.setView(sel, 'timeline')),
          if (list != null)
            _Tab(label: 'Sección', icon: Ic.plus, on: false, faint: true, onTap: () => addSectionDialog(context, list)),
        ]),
        ),
      ),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 12, 20, 6),
        child: Row(children: [
          Flexible(
            child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: ShadInput(
              initialValue: query,
              placeholder: const Text('Buscar tareas', style: TextStyle(fontSize: 13)),
              leading: const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Ic.search, size: 14, color: bMuted)),
              style: const TextStyle(fontSize: 13, color: bText),
              onChanged: onQuery,
            ),
          ),
          ),
          const SizedBox(width: 8),
          _FilterButton(prio: prio, onPrio: onPrio),
          const SizedBox(width: 4),
          Flexible(child: _SortButton()),
        ]),
      ),
    ]);
  }
}

class _Tab extends StatefulWidget {
  const _Tab({required this.label, required this.icon, required this.on, required this.onTap, this.faint = false});
  final String label;
  final IconData icon;
  final bool on;
  final bool faint;
  final VoidCallback onTap;
  @override
  State<_Tab> createState() => _TabState();
}
