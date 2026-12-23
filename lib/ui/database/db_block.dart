import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../kit.dart';
import 'db_view.dart';

const blockRows = 12;

class DbBlock extends StatefulWidget {
  const DbBlock({super.key, required this.code});
  final String code;

  @override
  State<DbBlock> createState() => _DbBlockState();
}

class _DbBlockState extends State<DbBlock> {
  late final List<String> _lines = widget.code.trim().split('\n').map((l) => l.trim()).toList();
  late String? _view = _lines.length > 1 ? _lines[1] : null;

  @override
  Widget build(BuildContext context) {
    final db = context.select<Vault, Database?>((v) => v.dbs[_lines.first]);
    context.select<Vault, DateTime?>((v) => v.dbs[_lines.first]?.updated);
    if (db == null) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: Sp.xs),
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm + 2),
        decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Ic.database, size: 14, color: C.faint),
          const SizedBox(width: Sp.sm),
          Flexible(child: Text(tr('This database was deleted', 'Esta base de datos se borró'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
        ]),
      );
    }
    final view = db.view(_view);
    final total = viewRows(db, view).length;
    final cut = const {ViewKind.table, ViewKind.list, ViewKind.gallery}.contains(view.kind) && total > blockRows;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.sm),
      child: Container(
        padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.sm),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            DbIcon(db: db, size: 26),
            const SizedBox(width: Sp.sm + 2),
            Expanded(
              child: Row(children: [
                Flexible(
                  child: GestureDetector(
                    onTap: () => openDbPage(db.id),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Text(db.name.isEmpty ? tr('Untitled', 'Sin título') : db.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
                    ),
                  ),
                ),
                const SizedBox(width: Sp.sm),
                Text(rowCount(db.rows.length), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ]),
            ),
            IconBtn(Ic.maximize2, size: 30, iconSize: 15, tip: tr('Open', 'Abrir'), onTap: () => openDbPage(db.id)),
          ]),
          const SizedBox(height: Sp.sm),
          DbToolbar(db: db, view: view, compact: true, onView: (id) => setState(() => _view = id)),
          DbBody(db: db, view: view, embedded: true, limit: blockRows),
          if (cut)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: Sp.xs),
                child: Btn(tr('Show all $total', 'Ver las $total'), icon: Ic.maximize2, ghost: true, dense: true, onTap: () => openDbPage(db.id)),
              ),
            ),
        ]),
      ),
    );
  }
}
