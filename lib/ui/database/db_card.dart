import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import 'db_cells.dart';
import 'db_cover.dart';
import 'db_file.dart';

class DbCard extends StatelessWidget {
  const DbCard({super.key, required this.db, required this.view, required this.row, this.lifted = false, this.hot = false, this.picked = false, this.skip, this.top});
  final Database db;
  final DbView view;
  final DbRow row;
  final bool lifted, hot, picked;

  final String? skip;

  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final cover = top == null ? db.coverOf(view) : null;
    final v = cover == null ? null : row.cells[cover.id];
    final shape = view.shape ?? CoverShape.wide;
    final body = _Body(db: db, view: view, row: row, skip: skip, plain: top != null);
    Widget face() => CoverFace(value: v, tone: rowColor(db, row), seed: coverSeed(row));
    final Widget child;
    if (top != null) {
      child = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        top!,
        Expanded(child: EdgeFade(top: 0, bottom: 20, child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: body))),
      ]);
    } else if (v is! Map) {
      child = body;
    } else if (shape == CoverShape.wide) {
      child = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [AspectRatio(aspectRatio: shape.ratio, child: face()), body]);
    } else {
      child = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.all(Sp.sm),
          child: ClipRRect(borderRadius: BorderRadius.circular(R.xs), child: SizedBox(width: 68, height: 68 / shape.ratio, child: face())),
        ),
        Expanded(child: Transform.translate(offset: const Offset(-Sp.xs, 0), child: body)),
      ]);
    }
    return AnimatedContainer(
      duration: Mo.fast,
      clipBehavior: Clip.antiAlias,
      decoration: sqBox(color: (lifted || hot) && !C.light ? C.s6 : C.s4, r: R.md, shadow: lifted ? Sh.lifted : Sh.card(hot)),
      foregroundDecoration: sqBox(color: C.s4.withValues(alpha: 0), r: R.md, border: picked ? C.text2 : C.text2.withValues(alpha: 0), bw: 1.5),
      child: child,
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.db, required this.view, required this.row, required this.skip, required this.plain});
  final Database db;
  final DbView view;
  final DbRow row;
  final String? skip;
  final bool plain;

  @override
  Widget build(BuildContext context) {
    bool has(DbProp p) {
      final v = row.cells[p.id];
      return p.type != PropType.image && !(plain && p.type == PropType.file) && p.id != skip && !view.hidden.contains(p.id) && v != false && (p.type == PropType.rating ? v is num && v > 0 : cellText(p, v).isNotEmpty);
    }

    final props = [for (final p in db.props.skip(1)) if (has(p)) p];
    final chips = [
      for (final p in props)
        if (p.type == PropType.select) ?p.option(row.cells[p.id]) else if (p.type == PropType.multi) for (final id in row.cells[p.id]! as List) ?p.option(id),
    ];
    final rest = [for (final p in props) if (p.type != PropType.select && p.type != PropType.multi) p].take(4);
    final t = db.rowTitle(row);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 10, Sp.md, Sp.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(t.isEmpty ? tr('Untitled', 'Sin título') : t,
            maxLines: plain ? 2 : 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: t.isEmpty ? C.dim : C.text, height: 1.3)),
        if (chips.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Wrap(spacing: 4, runSpacing: 4, children: [
              for (final o in chips.take(4)) OptChip(o),
              if (chips.length > 4) Padding(padding: const EdgeInsets.only(top: 3), child: Text('+${chips.length - 4}', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
            ]),
          ),
        for (final p in rest) Padding(padding: const EdgeInsets.only(top: 7), child: _Fact(p, row.cells[p.id])),
      ]),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.p, this.v);
  final DbProp p;
  final Object? v;

  @override
  Widget build(BuildContext context) {
    final soft = TextStyle(fontSize: Fs.xs, height: 1.35, fontWeight: FontWeight.w500, color: C.faint);
    final strong = soft.copyWith(color: C.text2, fontFeatures: const [FontFeature.tabularFigures()]);
    Widget named(String text) => Text.rich(TextSpan(children: [TextSpan(text: '${p.name}  ', style: soft), TextSpan(text: text, style: strong)]), maxLines: 1, overflow: TextOverflow.ellipsis);
    return switch (p.type) {
      PropType.check => Row(children: [const DbCheck(on: true), const SizedBox(width: 6), Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: soft))]),
      PropType.number => named(cellText(p, v)),
      PropType.date => named(dateLabel('$v')),
      PropType.text => Text('$v', maxLines: 3, overflow: TextOverflow.ellipsis, style: strong),
      PropType.file => FileTag(v),
      _ => DbCellView(prop: p, value: v, wrap: true),
    };
  }
}

double cardWidth(DbView view, double or) => (view.widths['#card'] ?? or).clamp(130, 520);
void setCardWidth(DbView view, double w) => view.widths['#card'] = w.clamp(130, 520);

class DbGrip extends StatefulWidget {
  const DbGrip({super.key, required this.onDrag, required this.onEnd, required this.onReset, this.tall = 16});
  final ValueChanged<double> onDrag;
  final VoidCallback onEnd;
  final VoidCallback onReset;
  final double tall;

  @override
  State<DbGrip> createState() => _DbGripState();
}

class _DbGripState extends State<DbGrip> {
  bool _h = false, _down = false;

  @override
  Widget build(BuildContext context) {
    final off = C.dim.withValues(alpha: 0);
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => setState(() => _down = true),
        onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
        onHorizontalDragEnd: (_) {
          setState(() => _down = false);
          widget.onEnd();
        },
        onHorizontalDragCancel: () => setState(() => _down = false),
        onDoubleTap: widget.onReset,
        child: Align(
          alignment: Alignment.centerRight,
          child: AnimatedContainer(
            duration: Mo.fast,
            width: 2,
            height: _down ? widget.tall + 8 : widget.tall,
            decoration: BoxDecoration(color: _down ? C.text2 : (_h ? C.dim : off), borderRadius: BorderRadius.circular(1)),
          ),
        ),
      ),
    );
  }
}

double guessTall(Database db, DbView view, DbRow r, double wide) {
  final cover = db.coverOf(view), shape = view.shape ?? CoverShape.wide;
  final art = cover != null && r.cells[cover.id] is Map;
  final beside = art && shape != CoverShape.wide;
  final lines = (db.rowTitle(r).length * 7.4 / max(40, wide - 24 - (beside ? 76 : 0))).ceil().clamp(1, 3);
  final facts = db.props.skip(1).where((p) => !view.hidden.contains(p.id) && p.type != PropType.image && cellText(p, r.cells[p.id]).isNotEmpty).length.clamp(0, 5);
  final text = 22.0 + lines * 17 + facts * 26;
  return beside ? max(text, 68 / shape.ratio + 16) : text + (art ? wide / shape.ratio : 0);
}
