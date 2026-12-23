import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../dots.dart' show pigment;
import '../files/file_face.dart';
import '../kit.dart';
import 'db_actions.dart';
import 'db_cells.dart';
import 'db_file.dart';

class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.db, required this.view, required this.row, this.lifted = false, this.hot = false, this.cover});
  final Database db;
  final DbView view;
  final DbRow row;
  final bool lifted, hot;
  final Widget? cover;

  @override
  Widget build(BuildContext context) {
    final props = [
      for (final p in db.props.skip(1))
        if (!view.hidden.contains(p.id) && (cover != null || p.id != view.groupProp) && !(cover != null && p.type == PropType.file) && row.cells[p.id] != null && row.cells[p.id] != false) p,
    ].take(5);
    final t = db.rowTitle(row);
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 10, Sp.md, Sp.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(t.isEmpty ? tr('Untitled', 'Sin título') : t, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: t.isEmpty ? C.dim : C.text, height: 1.3)),
        for (final p in props) ...[
          const SizedBox(height: 7),
          p.type == PropType.check
              ? Row(children: [const DbCheck(on: true), const SizedBox(width: 6), Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint)))])
              : DbCellView(prop: p, value: row.cells[p.id], wrap: true),
        ],
      ]),
    );
    return AnimatedContainer(
      duration: Mo.fast,
      clipBehavior: Clip.antiAlias,
      decoration: sqBox(color: (lifted || hot) && !C.light ? C.s6 : C.s4, r: R.md, shadow: lifted ? Sh.lifted : Sh.card(hot)),
      child: cover == null
          ? body
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: 5, child: ColoredBox(color: C.s3, child: cover)),
              Expanded(flex: 6, child: EdgeFade(top: 0, bottom: 20, child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: body))),
            ]),
    );
  }
}

class DbBoard extends StatefulWidget {
  const DbBoard({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  State<DbBoard> createState() => _DbBoardState();
}

class _DbBoardState extends State<DbBoard> {
  final _h = ScrollController();
  String? _over, _landed;

  @override
  void dispose() {
    _h.dispose();
    super.dispose();
  }

  void _move(DbRow r, DbProp p, String? key) {
    if (key == null) {
      r.cells.remove(p.id);
    } else {
      r.cells[p.id] = p.type == PropType.check ? true : key;
    }
    saveDb(widget.db, r);
  }

  @override
  Widget build(BuildContext context) {
    final db = widget.db, view = widget.view;
    final p = db.prop(view.groupProp) ?? db.props.where(groupable).firstOrNull;
    final side = widget.embedded ? 0.0 : pageSide(context);
    final touch = touchUI(context);
    if (p == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('A board needs a Select property for its columns.', 'Un tablero necesita una propiedad de opción para sus columnas.'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
            const SizedBox(height: Sp.md),
            Btn(tr('Add Status', 'Añadir Estado'), icon: Ic.plus, onTap: () {
              view.groupProp = addStatusProp(db).id;
              saveDb(db);
            }),
          ]),
        ),
      );
    }
    final cols = groupRows(p, widget.rows);
    Widget column((String?, String, int, List<DbRow>) g) {
      final (key, label, color, rows) = g;
      final cards = [
        for (final r in widget.embedded ? rows.take(6) : rows)
          Padding(
            key: ValueKey(r.id),
            padding: const EdgeInsets.only(bottom: Sp.sm),
            child: LayoutBuilder(builder: (context, c) {
              Widget card = Pressable(onTap: () => openRow(context, db, r, among: widget.rows), child: _BoardCard(db: db, view: view, row: r));
              if (_landed == r.id) card = _Settle(key: ValueKey('${r.id}$key'), child: card);
              final feedback = Material(type: MaterialType.transparency, child: SizedBox(width: c.maxWidth, child: Transform.rotate(angle: .02, child: _BoardCard(db: db, view: view, row: r, lifted: true))));
              final ghost = Opacity(opacity: .3, child: _BoardCard(db: db, view: view, row: r));
              return GestureDetector(
                onSecondaryTapUp: (d) => rowMenu(context, db, r, d.globalPosition, among: widget.rows),
                child: touch
                    ? LongPressDraggable<DbRow>(data: r, feedback: feedback, childWhenDragging: ghost, child: card)
                    : Draggable<DbRow>(data: r, feedback: feedback, childWhenDragging: ghost, child: MouseRegion(cursor: SystemMouseCursors.click, child: card)),
              );
            }),
          ),
      ];
      return DragTarget<DbRow>(
        onWillAcceptWithDetails: (d) {
          setState(() => _over = key ?? '');
          return true;
        },
        onLeave: (_) => setState(() => _over = null),
        onAcceptWithDetails: (d) {
          setState(() {
            _over = null;
            _landed = d.data.id;
          });
          _move(d.data, p, key);
        },
        builder: (context, cand, _) => AnimatedContainer(
          duration: Mo.fast,
          width: 272,
          margin: const EdgeInsets.only(right: Sp.md),
          padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.sm, Sp.sm, 0),
          decoration: BoxDecoration(color: _over == (key ?? '') ? C.active : C.s1, borderRadius: BorderRadius.circular(R.lg)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.xs, 0, 0, Sp.sm),
              child: Row(children: [
                const SizedBox(width: Sp.xs),
                Container(width: 8, height: 8, decoration: sqBox(color: pigment(Color(color)), r: 3)),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(children: [
                    Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text))),
                    const SizedBox(width: 6),
                    Text('${rows.length}', style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                ),
                IconBtn(Ic.plus, size: 26, iconSize: 14, tip: tr('New', 'Nueva'), onTap: () => addRow(context, db, view, group: key)),
              ]),
            ),
            if (widget.embedded) ...[
              ...cards,
              if (rows.length > 6)
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: Sp.sm),
                  child: Text(tr('${rows.length - 6} more', '${rows.length - 6} más'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                ),
            ] else
              Expanded(child: ListView(padding: EdgeInsets.only(bottom: touch ? 120 : Sp.sm), children: cards)),
          ]),
        ),
      );
    }

    final list = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final g in cols) column(g)]);
    return Scrollbar(
      controller: _h,
      child: SingleChildScrollView(
        controller: _h,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(side, 0, side, widget.embedded ? Sp.sm : 0),
        child: widget.embedded ? list : LayoutBuilder(builder: (context, c) => SizedBox(height: c.maxHeight, child: list)),
      ),
    );
  }
}

class _Settle extends StatelessWidget {
  const _Settle({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 0 : 1, end: 0),
        duration: const Duration(milliseconds: 420),
        curve: Mo.pop,
        child: child,
        builder: (_, t, child) => Transform.rotate(angle: .02 * t, child: Transform.scale(scale: 1 + .035 * t, child: child)),
      );
}

class DbGallery extends StatelessWidget {
  const DbGallery({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final side = embedded ? 0.0 : pageSide(context);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.3);
    final cover = db.props.where((p) => p.type == PropType.file && !view.hidden.contains(p.id) && db.rows.any((r) => r.cells[p.id] is Map)).firstOrNull;
    final grid = SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 260, mainAxisSpacing: Sp.md, crossAxisSpacing: Sp.md, mainAxisExtent: (cover == null ? 168 : 252) * scale.toDouble());
    Widget item(int i) => i == rows.length
        ? NewTile(label: tr('New', 'Nueva'), onTap: () => addRow(context, db, view))
        : GestureDetector(
            onSecondaryTapUp: (d) => rowMenu(context, db, rows[i], d.globalPosition, among: rows),
            onLongPressStart: (d) => rowMenu(context, db, rows[i], d.globalPosition, among: rows),
            child: _GalleryCard(key: ValueKey(rows[i].id), db: db, view: view, row: rows[i], cover: cover, onTap: () => openRow(context, db, rows[i], among: rows)),
          );
    if (embedded) {
      return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), gridDelegate: grid, itemCount: rows.length + 1, itemBuilder: (_, i) => item(i));
    }
    return EdgeFade(
      bottom: touchUI(context) ? 64 : 0,
      child: GridView.builder(
      padding: EdgeInsets.fromLTRB(side, 0, side, touchUI(context) ? 120 : Sp.xl),
      gridDelegate: grid,
      itemCount: rows.length + 1,
      itemBuilder: (_, i) => item(i),
      ),
    );
  }
}

class _GalleryCard extends StatefulWidget {
  const _GalleryCard({super.key, required this.db, required this.view, required this.row, required this.cover, required this.onTap});
  final Database db;
  final DbView view;
  final DbRow row;
  final DbProp? cover;
  final VoidCallback onTap;

  @override
  State<_GalleryCard> createState() => _GalleryCardState();
}

class _GalleryCardState extends State<_GalleryCard> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.cover == null ? null : widget.row.cells[widget.cover!.id];
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hot = true),
      onExit: (_) => setState(() => _hot = false),
      child: Pressable(
        onTap: widget.onTap,
        child: _BoardCard(
          db: widget.db,
          view: widget.view,
          row: widget.row,
          hot: _hot,
          cover: widget.cover == null
              ? null
              : v is Map
                  ? FileFace(name: '${v['name'] ?? ''}', path: v['path'] as String?, bytes: keptBytes(v), hot: _hot)
                  : Center(child: Icon(Ic.file, size: 22, color: C.ghost)),
        ),
      ),
    );
  }
}
