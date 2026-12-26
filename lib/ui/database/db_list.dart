import 'package:flutter/material.dart';

import '../../app/soft_box.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import 'db_actions.dart';
import 'db_cells.dart';

class DbList extends StatelessWidget {
  const DbList({super.key, required this.db, required this.view, required this.rows, this.embedded = false, this.filtered = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded, filtered;

  void _move(int from, int to) {
    final r = rows[from], rest = [...rows]..removeAt(from);
    db.moveRow(r, next: to < rest.length ? rest[to] : null, prev: to > 0 ? rest[to - 1] : null);
    haptic(true);
    saveDb(db);
  }

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context);
    final side = embedded ? 0.0 : pageSide(context);
    final free = !embedded && view.sortProp == null;
    final shown = [for (final p in db.props.skip(1)) if (!view.hidden.contains(p.id)) p];
    final tick = shown.where((p) => p.type == PropType.check).firstOrNull;
    final rest = [for (final p in shown) if (p != tick) p];
    Widget line(int i, {bool lifted = false}) => _Line(
          db: db,
          row: rows[i],
          tick: tick,
          props: rest,
          index: free && !touch ? i : null,
          lifted: lifted,
          onOpen: () => openRow(context, db, rows[i], among: rows),
          onMenu: (at) => rowMenu(context, db, rows[i], at, among: rows),
        );
    final add = Hover(
      r: R.sm,
      onTap: () => addRow(context, db, view),
      builder: (h) => SizedBox(
        height: touch ? 52 : 42,
        child: Row(children: [
          SizedBox(width: 30, child: Icon(Ic.plus, size: 14, color: h ? C.text2 : C.dim)),
          Text(tr('New', 'Nueva'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text2 : C.dim)),
        ]),
      ),
    );
    final empty = Padding(
      padding: const EdgeInsets.fromLTRB(30, Sp.lg, Sp.lg, Sp.md),
      child: Text(filtered || view.filters.isNotEmpty ? tr('No row fits what you asked for.', 'Ninguna fila cumple lo que pides.') : tr('Nothing here yet. Write the first one.', 'Aún no hay nada. Escribe la primera.'),
          style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
    );
    if (embedded) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < rows.length; i++) line(i), add]);
    }
    return EdgeFade(
      top: 16,
      bottom: 48,
      child: CustomScrollView(slivers: [
        if (rows.isEmpty) SliverPadding(padding: EdgeInsets.symmetric(horizontal: side), sliver: SliverToBoxAdapter(child: empty)),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: side),
          sliver: SliverReorderableList(
            itemCount: rows.length,
            onReorder: (from, to) => _move(from, to > from ? to - 1 : to),
            onReorderStart: (_) => haptic(),
            proxyDecorator: (_, i, a) => AnimatedBuilder(
              animation: a,
              builder: (_, _) => Transform.scale(scale: 1 + .012 * Mo.enter.transform(a.value), child: Material(type: MaterialType.transparency, child: line(i, lifted: true))),
            ),
            itemBuilder: (_, i) => KeyedSubtree(
              key: ValueKey(rows[i].id),
              child: free && touch ? ReorderableDelayedDragStartListener(index: i, child: line(i)) : line(i),
            ),
          ),
        ),
        SliverPadding(padding: EdgeInsets.fromLTRB(side, 0, side, touch ? 120 : 72), sliver: SliverToBoxAdapter(child: add)),
      ]),
    );
  }
}

class _Line extends StatefulWidget {
  const _Line({required this.db, required this.row, required this.tick, required this.props, required this.index, required this.lifted, required this.onOpen, required this.onMenu});
  final Database db;
  final DbRow row;
  final DbProp? tick;
  final List<DbProp> props;
  final int? index;
  final bool lifted;
  final VoidCallback onOpen;
  final ValueChanged<Offset> onMenu;

  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> {
  bool _hot = false;

  Widget _side(DbProp p, Object? v) {
    if (p.type != PropType.multi) return DbCellView(prop: p, value: v);
    final all = [for (final id in (v is List ? v : const [])) ?p.option(id)];
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: OptChip(all.first)),
      if (all.length > 1) Padding(padding: const EdgeInsets.only(left: 6), child: Text('+${all.length - 1}', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, r = w.row, touch = touchUI(context);
    final done = w.tick != null && r.cells[w.tick!.id] == true;
    bool has(DbProp p) => cellText(p, r.cells[p.id]).isNotEmpty;
    final name = Text(rowName(w.db, r),
        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: done || w.db.rowTitle(r).isEmpty ? C.faint : C.text, letterSpacing: -.1));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hot = true),
      onExit: (_) => setState(() => _hot = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: w.onOpen,
        onSecondaryTapUp: (d) => w.onMenu(d.globalPosition),
        child: AnimatedContainer(
          duration: Mo.fast,
          height: (touch ? 60 : 42) * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4),
          decoration: SoftBox(
            color: w.lifted ? C.s6 : (_hot && !touch ? C.hover : C.hover.withValues(alpha: 0)),
            borderRadius: BorderRadius.circular(R.sm),
            boxShadow: w.lifted ? Sh.lifted : null,
          ),
          child: Stack(fit: StackFit.expand, children: [
            Positioned(left: 30, right: 0, bottom: 0, height: 1, child: AnimatedOpacity(duration: Mo.fast, opacity: _hot || w.lifted ? 0 : 1, child: ColoredBox(color: C.lineSoft))),
            LayoutBuilder(builder: (context, c) {
              final fit = touch || c.maxWidth < 480 ? 1 : ((c.maxWidth - 260) / 150).floor().clamp(1, 5);
              final side = w.props.where(has).take(fit).toList();
              return Row(children: [
                SizedBox(
                  width: 30,
                  height: double.infinity,
                  child: w.index == null
                      ? null
                      : ReorderableDragStartListener(
                          index: w.index!,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: AnimatedOpacity(duration: Mo.fast, opacity: _hot || w.lifted ? 1 : 0, child: Tooltip(message: tr('Drag to reorder', 'Arrastra para ordenar'), child: Icon(Ic.menu, size: 14, color: C.dim))),
                          ),
                        ),
                ),
                if (w.tick != null) ...[
                  Semantics(
                    label: w.tick!.name,
                    checked: done,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        done ? r.cells.remove(w.tick!.id) : r.cells[w.tick!.id] = true;
                        haptic();
                        saveDb(w.db, r);
                      },
                      child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: DbCheck(on: done)),
                    ),
                  ),
                  const SizedBox(width: Sp.md),
                ],
                Expanded(child: name),
                for (final p in side) ...[
                  const SizedBox(width: Sp.md),
                  ConstrainedBox(constraints: BoxConstraints(maxWidth: touch ? 130 : 150), child: _side(p, r.cells[p.id])),
                ],
                const SizedBox(width: Sp.sm),
              ]);
            }),
          ]),
        ),
      ),
    );
  }
}
