import 'package:flutter/material.dart';

import '../app/icons.dart';
import '../app/keymap.dart';
import '../app/lang.dart';
import '../app/nav.dart';
import '../logic/plain.dart';
import 'common.dart';
import 'kit.dart';

final shortcutGroups = <(String, List<(String, String)>)>[for (final g in keyGroups) (g.title, g.rows)];

Future<void> showShortcuts(BuildContext context) => showSqDialog(context, width: 760, builder: (ctx) => _Shortcuts(dest: Nav.instance.dest));

class _Shortcuts extends StatefulWidget {
  const _Shortcuts({required this.dest});
  final Dest dest;

  @override
  State<_Shortcuts> createState() => _ShortcutsState();
}

class _ShortcutsState extends State<_Shortcuts> {
  String _q = '';

  bool _hit(KeyGroup g, (String, String) r) => _q.isEmpty || plain('${g.title} ${r.$2} ${r.$1}').contains(_q) || plain(r.$1.replaceAll(' ', '')).contains(_q.replaceAll(RegExp(r'[ +]'), ''));

  Widget _row((String, String) r) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(r.$2, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2, height: 1.3))),
          const SizedBox(width: Sp.md),
          for (final (i, p) in r.$1.split(' ').where((x) => x.isNotEmpty).indexed) ...[if (i > 0) const SizedBox(width: 4), Kbd(p)],
        ]),
      );

  Widget _group(KeyGroup g) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(g.title, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
        const SizedBox(height: Sp.xs),
        for (final r in g.rows) if (_hit(g, r)) _row(r),
      ]);

  /// Reparte los grupos en columnas parejas, por número de filas.
  List<List<KeyGroup>> _columns(List<KeyGroup> gs, int n) {
    final cols = List.generate(n, (_) => <KeyGroup>[]);
    final tall = List.filled(n, 0);
    for (final g in gs) {
      final i = tall.indexOf(tall.reduce((a, b) => a <= b ? a : b));
      cols[i].add(g);
      tall[i] += g.rows.where((r) => _hit(g, r)).length + 2;
    }
    return cols;
  }

  Widget _here(KeyGroup g, bool two) {
    final rows = [for (final r in g.rows) if (_hit(g, r)) r];
    final cut = (rows.length / 2).ceil();
    return Container(
      margin: const EdgeInsets.only(bottom: Sp.xl),
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md + 2, Sp.lg, Sp.md),
      decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(child: Text(g.title, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text))),
          Text(tr('You are here', 'Estás aquí'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ]),
        const SizedBox(height: Sp.sm),
        if (!two) for (final r in rows) _row(r) else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(children: [for (final r in rows.take(cut)) _row(r)])),
            const SizedBox(width: Sp.x2),
            Expanded(child: Column(children: [for (final r in rows.skip(cut)) _row(r)])),
          ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = [for (final g in keysFor(widget.dest)) if (g.rows.any((r) => _hit(g, r))) g];
    final here = [for (final g in all) if (g.dests.contains(widget.dest)) g];
    final rest = [for (final g in all) if (!g.dests.contains(widget.dest)) g];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .82),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg + 2, Sp.lg, Sp.md),
          child: Row(children: [
            Expanded(child: Text(tr('Keyboard shortcuts', 'Atajos de teclado'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3))),
            const SizedBox(width: Sp.md),
            Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Field(dense: true, autofocus: !touchUI(context), icon: Ic.search, hint: tr('Search a key or action', 'Busca una tecla o acción'), onChanged: (v) => setState(() => _q = plain(v.trim()))))),
            const SizedBox(width: Sp.sm),
            IconBtn(Ic.x, tip: tr('Close  Esc', 'Cerrar  Esc'), iconSize: 16, onTap: () => Navigator.pop(context)),
          ]),
        ),
        Flexible(
          child: EdgeFade(
            top: 24,
            bottom: 56,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xs, Sp.xl, Sp.lg),
              child: LayoutBuilder(builder: (context, box) {
                final two = box.maxWidth > 520;
                if (all.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: Sp.x3),
                    child: Text(tr('No shortcut does that yet.', 'Ningún atajo hace eso todavía.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.md, color: C.faint)),
                  );
                }
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final g in here) _here(g, two),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final (i, col) in _columns(rest, two ? 2 : 1).indexed) ...[
                      if (i > 0) const SizedBox(width: Sp.x2 + Sp.sm),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final g in col) Padding(padding: const EdgeInsets.only(bottom: Sp.xl), child: _group(g))])),
                    ],
                  ]),
                ]);
              }),
            ),
          ),
        ),
      ]),
    );
  }
}
