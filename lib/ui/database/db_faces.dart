import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show isDesktop;
import '../../data/vault.dart';
import '../common.dart';
import '../files/file_face.dart';
import '../kit.dart';
import 'db_actions.dart';
import 'db_card.dart';
import 'db_cells.dart';
import 'db_cover.dart';
import 'db_file.dart';

export 'db_board.dart';

double galleryWidth(DbView view) => cardWidth(view, switch (view.shape) { CoverShape.tall => 186, CoverShape.square => 210, _ => 260 });

class DbGallery extends StatelessWidget {
  const DbGallery({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final side = embedded ? 0.0 : pageSide(context);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.3).toDouble();
    final image = db.coverOf(view);
    final file = image != null || view.cover == '' ? null : db.props.where((p) => p.type == PropType.file && !view.hidden.contains(p.id) && db.rows.any((r) => r.cells[p.id] is Map)).firstOrNull;
    final shown = [for (final p in db.props.skip(1)) if (p.type != PropType.image && !(p.type == PropType.file && (image != null || file != null)) && !view.hidden.contains(p.id)) p];
    var chips = false, facts = 0;
    for (final r in rows.take(200)) {
      var n = 0;
      for (final p in shown) {
        final v = r.cells[p.id];
        if (v == null || v == false || v == 0 || v == '' || v is List && v.isEmpty) continue;
        p.type == PropType.select || p.type == PropType.multi ? chips = true : n++;
      }
      facts = max(facts, min(n, 4));
    }
    return LayoutBuilder(builder: (context, c) {
      final most = galleryWidth(view), room = c.maxWidth - 2 * side;
      final n = max(room < 420 && most < 260 ? 2 : 1, ((room + Sp.md) / (most + Sp.md)).round());
      final wide = max(80.0, (room - Sp.md * (n - 1)) / n);
      final art = image != null ? wide / (view.shape ?? CoverShape.wide).ratio : (file != null ? wide / 1.75 : 0.0);
      final grid = SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: n, mainAxisSpacing: Sp.md, crossAxisSpacing: Sp.md, mainAxisExtent: art + (rows.isEmpty ? 120 : 41 + (chips ? 29 : 0) + 23.0 * facts) * scale);
      final bare = rows.isEmpty && image != null && isDesktop;
      Widget item(int i) => i == rows.length
          ? NewTile(
              label: rows.isEmpty ? tr('Add the first one', 'Añadir la primera') : tr('New', 'Nueva'),
              sub: bare ? tr('Or drop images here: each one will be a card', 'O suelta aquí imágenes: cada una será una ficha') : null,
              onTap: () => addRow(context, db, view),
            )
          : GestureDetector(
              key: ValueKey(rows[i].id),
              onSecondaryTapUp: (d) => rowMenu(context, db, rows[i], d.globalPosition, among: rows),
              onLongPressStart: (d) => rowMenu(context, db, rows[i], d.globalPosition, among: rows),
              child: CoverSpot(row: rows[i], child: _GalleryCard(db: db, view: view, row: rows[i], image: image, file: file, art: art, onTap: () => openRow(context, db, rows[i], among: rows))),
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
    });
  }
}

class _GalleryCard extends StatefulWidget {
  const _GalleryCard({required this.db, required this.view, required this.row, required this.image, required this.file, required this.art, required this.onTap});
  final Database db;
  final DbView view;
  final DbRow row;
  final DbProp? image, file;
  final double art;
  final VoidCallback onTap;

  @override
  State<_GalleryCard> createState() => _GalleryCardState();
}

class _GalleryCardState extends State<_GalleryCard> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) {
    final w = widget, image = w.image, file = w.file;
    final v = w.row.cells[(image ?? file)?.id];
    final top = image != null
        ? SizedBox(
            height: w.art,
            child: Stack(fit: StackFit.expand, children: [
              CoverFace(value: v, tone: rowColor(w.db, w.row), seed: coverSeed(w.row)),
              if (!touchUI(context))
                Positioned(
                  right: Sp.sm,
                  top: Sp.sm,
                  child: AnimatedOpacity(
                    duration: Mo.fast,
                    opacity: _hot ? 1 : 0,
                    child: Builder(
                      builder: (bc) => Tooltip(
                        message: v is Map ? tr('Change the cover', 'Cambiar la portada') : tr('Add a cover', 'Poner portada'),
                        child: Hover(
                          r: R.pill,
                          color: C.s5,
                          padding: const EdgeInsets.all(7),
                          onTap: () => coverMenu(context, w.db, w.row, image, belowOf(bc)),
                          builder: (h) => Icon(Ic.imagePlus, size: 15, color: h ? C.text : C.text2),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          )
        : file != null
            ? SizedBox(
                height: w.art,
                child: ColoredBox(
                  color: C.s3,
                  child: v is Map ? FileFace(name: '${v['name'] ?? ''}', path: v['path'] as String?, bytes: keptBytes(v), hot: _hot) : Center(child: Icon(Ic.file, size: 22, color: C.ghost)),
                ),
              )
            : const SizedBox.shrink();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hot = true),
      onExit: (_) => setState(() => _hot = false),
      child: Pressable(onTap: w.onTap, child: DbCard(db: w.db, view: w.view, row: w.row, hot: _hot, top: top)),
    );
  }
}
