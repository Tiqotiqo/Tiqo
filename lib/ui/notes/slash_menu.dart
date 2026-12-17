// Menú «/» de las notas: escribe / al empezar una línea (o tras un espacio) y elige un bloque.
// Inserta el Markdown que ya sabe pintar el visor: títulos, casillas, listas, cita, aviso, código, tabla,
// fórmula, diagrama, separador, nota incrustada y enlace. ‸ marca dónde queda el cursor.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../kit.dart';

class SlashItem {
  const SlashItem(this.icon, this.en, this.es, this.snippet, {this.keys = '', this.block = false, this.inline = false, this.glyph});
  final IconData? icon;

  /// En lugar del icono, unas letras (H1, H2, H3).
  final String? glyph;
  final String en;
  final String es;

  /// Texto que se pone en lugar de «/consulta». ‸ es el cursor.
  final String snippet;

  /// Palabras extra para buscar (en los dos idiomas).
  final String keys;

  /// Bloque de varias líneas: va en su propio párrafo, separado del texto de alrededor.
  final bool block;

  /// Se mete en medio del texto (enlace, nota incrustada, fecha). El resto empieza línea.
  final bool inline;

  String get label => tr(en, es);
}

final slashItems = <SlashItem>[
  const SlashItem(null, 'Heading 1', 'Título 1', '# ‸', keys: 'h1 title titulo encabezado', glyph: 'H1'),
  const SlashItem(null, 'Heading 2', 'Título 2', '## ‸', keys: 'h2 subtitle subtitulo encabezado', glyph: 'H2'),
  const SlashItem(null, 'Heading 3', 'Título 3', '### ‸', keys: 'h3 encabezado', glyph: 'H3'),
  const SlashItem(Ic.squareCheck, 'To-do', 'Casilla', '- [ ] ‸', keys: 'todo check task tarea checkbox'),
  const SlashItem(Icons.format_list_bulleted_rounded, 'Bulleted list', 'Lista', '- ‸', keys: 'bullet ul vinetas'),
  const SlashItem(Icons.format_list_numbered_rounded, 'Numbered list', 'Lista numerada', '1. ‸', keys: 'ol numero ordered'),
  const SlashItem(Icons.format_quote_rounded, 'Quote', 'Cita', '> ‸', keys: 'quote blockquote cita'),
  const SlashItem(Ic.info, 'Callout', 'Aviso', '> [!note] ‸', keys: 'callout note nota info aviso'),
  const SlashItem(Ic.triangleAlert, 'Warning', 'Advertencia', '> [!warning] ‸', keys: 'warning cuidado atencion callout'),
  const SlashItem(Ic.code, 'Code', 'Código', '```\n‸\n```', keys: 'code codigo snippet', block: true),
  const SlashItem(Ic.columns3, 'Table', 'Tabla', '', keys: 'table tabla grid', block: true),
  const SlashItem(Ic.sigma, 'Formula', 'Fórmula', '\$\$\n‸\n\$\$', keys: 'math latex formula ecuacion equation', block: true),
  const SlashItem(Ic.gitBranch, 'Diagram', 'Diagrama', '```mermaid\ngraph LR\n  A[‸] --> B\n```', keys: 'diagram mermaid flow esquema grafico', block: true),
  const SlashItem(Ic.minus, 'Divider', 'Separador', '---\n‸', keys: 'divider hr line linea separador', block: true),
  const SlashItem(Ic.notebook, 'Embed a note', 'Incrustar nota', '![[‸]]', keys: 'embed incrustar insertar nota note', inline: true),
  const SlashItem(Ic.link, 'Link to a note', 'Enlace a nota', '[[‸', keys: 'link enlace wiki', inline: true),
  SlashItem(Ic.calendar, 'Today\'s date', 'Fecha de hoy', '', keys: 'date fecha today hoy', inline: true),
];

/// La fecha de hoy y los nombres de las columnas se ponen al insertarlos, en el idioma de la app.
String slashSnippet(SlashItem it) {
  if (it.en == 'Table') {
    final a = tr('Column 1', 'Columna 1'), b = tr('Column 2', 'Columna 2');
    return '| $a | $b |\n| --- | --- |\n| ‸ |  |';
  }
  if (it.en != 'Today\'s date') return it.snippet;
  return '${DateFormat(Lang.es ? "d 'de' MMMM 'de' y" : 'MMMM d, y', Lang.code).format(DateTime.now())}‸';
}

String _fold(String s) => s.toLowerCase().replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i').replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ñ', 'n');

/// Los bloques que encajan con lo escrito tras «/», los que empiezan igual primero.
List<SlashItem> slashMatches(String q) {
  final f = _fold(q.trim());
  if (f.isEmpty) return slashItems;
  final starts = <SlashItem>[], has = <SlashItem>[];
  for (final it in slashItems) {
    final names = [_fold(it.en), _fold(it.es)];
    if (names.any((n) => n.startsWith(f))) {
      starts.add(it);
    } else if (names.any((n) => n.contains(f)) || _fold(it.keys).split(' ').any((k) => k.startsWith(f))) {
      has.add(it);
    }
  }
  return [...starts, ...has];
}

/// La caja con los bloques, como un menú de la app: superficie s5, borde fino y la fila elegida en gris.
class SlashPanel extends StatefulWidget {
  const SlashPanel({super.key, required this.items, required this.selected, required this.onPick, required this.onHover});
  final List<SlashItem> items;
  final int selected;
  final ValueChanged<SlashItem> onPick;
  final ValueChanged<int> onHover;

  static const width = 248.0;
  static double rowH(bool touch) => touch ? 42 : 34;
  static const maxRows = 8;

  static const headH = 30.0;

  /// Alto justo: cabecera, filas enteras (nunca una cortada) y el margen de la lista.
  static double heightFor(int n, bool touch) => headH + n.clamp(1, maxRows) * rowH(touch) + Sp.xs * 2 + 2;

  @override
  State<SlashPanel> createState() => _SlashPanelState();
}

class _SlashPanelState extends State<SlashPanel> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(SlashPanel old) {
    super.didUpdateWidget(old);
    // Que la elegida siga a la vista al moverse con las flechas.
    if (old.selected == widget.selected || !_scroll.hasClients) return;
    final rowH = SlashPanel.rowH(touchUI(context));
    final top = widget.selected * rowH, view = _scroll.position.viewportDimension - Sp.xs * 2;
    final off = _scroll.offset;
    final to = top < off ? top : (top + rowH > off + view ? top + rowH - view : off);
    if (to != off) _scroll.animateTo(to.clamp(0, _scroll.position.maxScrollExtent), duration: Mo.fast, curve: Mo.move);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items, selected = widget.selected;
    final touch = touchUI(context);
    return TextFieldTapRegion(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: SlashPanel.width,
          constraints: BoxConstraints(maxHeight: SlashPanel.heightFor(items.length, touch)),
          decoration: BoxDecoration(
            color: C.s5,
            borderRadius: BorderRadius.circular(R.md - 2),
            border: Border.all(color: C.line),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -6)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: SlashPanel.headH,
              alignment: Alignment.bottomLeft,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 2),
              child: Text(items.isEmpty ? tr('No blocks match', 'Ningún bloque coincide') : tr('Insert block', 'Insertar bloque'),
                  style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            ),
            Flexible(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(Sp.xs),
                shrinkWrap: true,
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final it = items[i];
                  final on = i == selected;
                  // Sin Hover: las filas no deben quitarle el foco al editor, que es quien recibe las flechas.
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => widget.onHover(i),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onPick(it),
                      child: AnimatedContainer(
                        duration: Mo.fast,
                        height: SlashPanel.rowH(touch),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(color: on ? C.hover : Colors.transparent, borderRadius: BorderRadius.circular(R.sm)),
                        child: Row(children: [
                          SizedBox(
                            width: 16,
                            child: it.glyph != null
                                ? Text(it.glyph!, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w700, color: on ? C.text2 : C.faint))
                                : Icon(it.icon, size: 15, color: on ? C.text2 : C.faint),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(it.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: on ? C.text : C.text2)),
                          ),
                          if (on && !touch) const Text('↵', style: TextStyle(fontSize: Fs.xs, color: C.faint)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
