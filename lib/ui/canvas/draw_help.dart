import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../logic/plain.dart' show plain;
import '../common.dart';
import '../kit.dart';
import 'draw_kit.dart';

List<(String, List<(String, String)>)> _groups() {
  final shift = tr('Shift', 'Mayús');
  return [
    (tr('Tools', 'Herramientas'), [
      for (final t in drawTools()) (t.keys, t.label),
      ('9', tr('Insert an image', 'Insertar una imagen')),
      ('Q', tr('Keep the same tool', 'No soltar la herramienta')),
    ]),
    (tr('View', 'Vista'), [
      ('Ctrl +', tr('Zoom in', 'Acercar')),
      ('Ctrl −', tr('Zoom out', 'Alejar')),
      ('Ctrl 0', tr('Actual size', 'Tamaño real')),
      ('$shift 1', tr('Fit the whole drawing', 'Ver todo el dibujo')),
      ('$shift 2', tr('Fit the selection', 'Ver lo seleccionado')),
      ("Ctrl '", tr('Grid', 'Cuadrícula')),
      ('Alt S', tr('Snap to shapes', 'Ajustar a las formas')),
      ('Alt Z', tr('Drawing only', 'Solo el dibujo')),
      ('Alt R', tr('Read mode', 'Modo lectura')),
      ('Ctrl F', tr('Find text', 'Buscar texto')),
    ]),
    (tr('Edit', 'Editar'), [
      ('Ctrl Z', tr('Undo', 'Deshacer')),
      ('Ctrl $shift Z', tr('Redo', 'Rehacer')),
      ('Ctrl C', tr('Copy', 'Copiar')),
      ('Ctrl X', tr('Cut', 'Cortar')),
      ('Ctrl V', tr('Paste', 'Pegar')),
      ('Ctrl D', tr('Duplicate', 'Duplicar')),
      ('Ctrl A', tr('Select all', 'Seleccionar todo')),
      (tr('Del', 'Supr'), tr('Delete', 'Borrar')),
      ('Ctrl Alt C', tr('Copy style', 'Copiar el estilo')),
      ('Ctrl Alt V', tr('Paste style', 'Pegar el estilo')),
      ('Ctrl K', tr('Link', 'Enlace')),
      ('S', tr('Stroke color', 'Color del trazo')),
      ('G', tr('Fill color', 'Color del relleno')),
      ('$shift F', tr('Font', 'Letra')),
    ]),
    (tr('Arrange', 'Colocar'), [
      ('Ctrl G', tr('Group', 'Agrupar')),
      ('Ctrl $shift G', tr('Ungroup', 'Desagrupar')),
      ('Ctrl ]', tr('Bring forward', 'Subir una capa')),
      ('Ctrl [', tr('Send backward', 'Bajar una capa')),
      ('Ctrl $shift L', tr('Lock or unlock', 'Bloquear o desbloquear')),
      ('$shift H', tr('Flip across', 'Voltear a lo ancho')),
      ('$shift V', tr('Flip down', 'Voltear a lo alto')),
      ('Ctrl ↑↓←→', tr('Next box of a diagram', 'Siguiente caja del esquema')),
    ]),
  ];
}

Future<void> showDrawHelp(BuildContext context) => showSqDialog(context, width: 760, builder: (_) => const _DrawHelp());

class _DrawHelp extends StatefulWidget {
  const _DrawHelp();

  @override
  State<_DrawHelp> createState() => _DrawHelpState();
}

class _DrawHelpState extends State<_DrawHelp> {
  String _q = '';
  late final _all = _groups();

  Widget _group((String, List<(String, String)>) g) => Padding(
        padding: const EdgeInsets.only(bottom: Sp.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(g.$1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
          const SizedBox(height: Sp.xs),
          for (final (keys, what) in g.$2)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(what, style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w500, color: C.text2))),
                const SizedBox(width: Sp.md),
                for (final (i, k) in keys.split(' ').indexed) ...[if (i > 0) const SizedBox(width: 4), Kbd(k)],
              ]),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final gs = [
      for (final g in _all)
        (g.$1, [for (final r in g.$2) if (_q.isEmpty || plain('${r.$1} ${r.$2}').contains(_q)) r]),
    ].where((g) => g.$2.isNotEmpty).toList();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .82),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg + 2, Sp.lg, Sp.md),
          child: Row(children: [
            Expanded(child: Text(tr('Drawing shortcuts', 'Atajos del lienzo'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3))),
            const SizedBox(width: Sp.md),
            SizedBox(width: MediaQuery.sizeOf(context).width < 480 ? 150 : 220, child: Field(dense: true, autofocus: !touchUI(context), icon: Ic.search, hint: tr('Search a key or action', 'Busca una tecla o acción'), onChanged: (v) => setState(() => _q = plain(v.trim())))),
            const SizedBox(width: Sp.sm),
            IconBtn(Ic.x, tip: tr('Close  Esc', 'Cerrar  Esc'), iconSize: 16, onTap: () => Navigator.pop(context)),
          ]),
        ),
        Flexible(
          child: EdgeFade(
            top: 24,
            bottom: 56,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xs, Sp.xl, 0),
              child: gs.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: Sp.x3),
                      child: Text(tr('No shortcut does that yet.', 'Ningún atajo hace eso todavía.'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, color: C.faint)),
                    )
                  : LayoutBuilder(builder: (_, box) {
                      if (box.maxWidth < 520) return Column(children: [for (final g in gs) _group(g)]);
                      final cols = [<Widget>[], <Widget>[]], tall = [0, 0];
                      for (final g in gs) {
                        final i = tall[0] <= tall[1] ? 0 : 1;
                        cols[i].add(_group(g));
                        tall[i] += g.$2.length + 2;
                      }
                      return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: Sp.x2 + Sp.sm, children: [for (final c in cols) Expanded(child: Column(children: c))]);
                    }),
            ),
          ),
        ),
      ]),
    );
  }
}
