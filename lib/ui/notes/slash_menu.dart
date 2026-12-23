import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../common.dart' show EdgeFade;
import '../kit.dart';

class SlashItem {
  const SlashItem(this.icon, this.en, this.es, this.snippet, {this.keys = '', this.block = false, this.inline = false, this.glyph, this.stage, this.sub});
  final IconData? icon;

  final String? glyph;
  final String en;
  final String es;

  final String snippet;

  final String keys;

  final bool block;

  final bool inline;

  final String? stage;

  final String? sub;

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
  const SlashItem(Ic.columns3, 'Table', 'Tabla', '', keys: 'table tabla grid', block: true, stage: 'table'),
  const SlashItem(Ic.sigma, 'Formula', 'Fórmula', '\$\$\n‸\n\$\$', keys: 'math latex formula ecuacion equation', block: true),
  const SlashItem(Ic.gitBranch, 'Diagram', 'Diagrama', '```mermaid\ngraph LR\n  A[‸] --> B\n```', keys: 'diagram mermaid flow esquema grafico', block: true),
  const SlashItem(Ic.minus, 'Divider', 'Separador', '---\n‸', keys: 'divider hr line linea separador', block: true),
  const SlashItem(Ic.database, 'Database', 'Base de datos', '', keys: 'database base datos db collection coleccion colección', block: true, stage: 'db'),
  const SlashItem(Ic.book2, 'Book', 'Libro', '', keys: 'book libro library biblioteca lectura reading', block: true, stage: 'book'),
  const SlashItem(Ic.book, 'Bookshelf', 'Estantería', '', keys: 'shelf estanteria books libros library biblioteca reading lectura', block: true, stage: 'shelf'),
  const SlashItem(Ic.board, 'Canvas', 'Tablero', '', keys: 'canvas board tablero whiteboard pizarra embed incrustar', block: true, stage: 'board'),
  const SlashItem(Ic.pencilLine, 'Sketch', 'Lienzo', '', keys: 'sketch drawing canvas lienzo dibujo embed incrustar', block: true, stage: 'sketch'),
  const SlashItem(Ic.notebook, 'Embed a note', 'Incrustar nota', '', keys: 'embed incrustar insertar nota note', block: true, stage: 'note'),
  const SlashItem(Ic.bookmark, 'Template', 'Plantilla', '', keys: 'template plantilla snippet modelo', block: true, stage: 'template'),
  const SlashItem(Ic.link, 'Link to a note', 'Enlace a nota', '[[‸', keys: 'link enlace wiki', inline: true),
  SlashItem(Ic.calendar, 'Today\'s date', 'Fecha de hoy', '', keys: 'date fecha today hoy', inline: true),
];

String tableSnippet(int cols, int rows) {
  final head = [for (var i = 1; i <= cols; i++) tr('Column $i', 'Columna $i')];
  final body = [
    for (var r = 0; r < rows - 1; r++) '| ${[for (var c = 0; c < cols; c++) r == 0 && c == 0 ? '‸' : ''].join(' | ')} |',
  ];
  return ['| ${head.join(' | ')} |', '| ${List.filled(cols, '---').join(' | ')} |', ...body].join('\n');
}

final _sizeQuery = RegExp(r'^(\d{1,2})x(\d{1,2})$');

SlashItem? tableFromQuery(String q) {
  final m = _sizeQuery.firstMatch(q.trim().toLowerCase());
  if (m == null) return null;
  final c = int.parse(m.group(1)!).clamp(1, 12), r = int.parse(m.group(2)!).clamp(2, 40);
  return SlashItem(Ic.columns3, 'Table $c × $r', 'Tabla $c × $r', tableSnippet(c, r), block: true);
}

String slashSnippet(SlashItem it) {
  if (it.en == 'Table') return tableSnippet(2, 2);
  if (it.en != 'Today\'s date') return it.snippet;
  return '${DateFormat(Lang.es ? "d 'de' MMMM 'de' y" : 'MMMM d, y', Lang.code).format(DateTime.now())}‸';
}

List<SlashItem> pickMatches(List<SlashItem> all, String q) {
  final f = _fold(q.trim());
  return f.isEmpty ? all : [for (final it in all) if (it.stage == null ? _fold(it.label).contains(f) : it.stage!.startsWith('new')) it];
}

String _fold(String s) => s.toLowerCase().replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i').replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ñ', 'n');

List<SlashItem> slashMatches(String q) {
  final sized = tableFromQuery(q);
  if (sized != null) return [sized];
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

class SlashPanel extends StatefulWidget {
  const SlashPanel({super.key, required this.items, required this.selected, required this.onPick, required this.onHover, this.title, this.empty});
  final List<SlashItem> items;

  final String? title;
  final String? empty;
  final int selected;
  final ValueChanged<SlashItem> onPick;
  final ValueChanged<int> onHover;

  static const width = 264.0;
  static double rowH(bool touch) => touch ? 42 : 34;
  static const maxRows = 8;

  static const headH = 30.0;

  static double heightFor(int n, bool touch) => headH + n.clamp(1, maxRows) * rowH(touch) + Sp.xs * 2 + 2;

  @override
  State<SlashPanel> createState() => _SlashPanelState();
}

class _SlashPanelState extends State<SlashPanel> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(SlashPanel old) {
    super.didUpdateWidget(old);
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
            borderRadius: BorderRadius.circular(R.md),
            border: Border.all(color: C.line),
            boxShadow: Sh.float,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: SlashPanel.headH,
              alignment: Alignment.bottomLeft,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 2),
              child: Text(items.isEmpty ? (widget.empty ?? tr('No blocks match', 'Ningún bloque coincide')) : (widget.title ?? tr('Insert block', 'Insertar bloque')),
                  style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            ),
            Flexible(
              child: EdgeFade(top: 14, bottom: 22, child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(Sp.xs),
                shrinkWrap: true,
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final it = items[i];
                  final on = i == selected;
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
                          if (it.sub != null)
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 88),
                              child: Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Text(it.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim))),
                            ),
                          if (on && !touch) Text('  ↵', style: TextStyle(fontSize: Fs.xs, color: C.faint)),
                        ]),
                      ),
                    ),
                  );
                },
              )),
            ),
          ]),
        ),
      ),
    );
  }
}

class TablePicker extends StatelessWidget {
  const TablePicker({super.key, required this.cols, required this.rows, required this.onHover, required this.onPick});
  final int cols;
  final int rows;
  final void Function(int cols, int rows) onHover;
  final VoidCallback onPick;

  static const maxCols = 8, maxRows = 8;
  static const cell = 22.0, gap = 3.0;
  static const width = maxCols * (cell + gap) - gap + Sp.md * 2 + 2;
  static const height = 30 + maxRows * (cell + gap) - gap + Sp.md + 30;

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            width: width,
            decoration: BoxDecoration(
              color: C.s5,
              borderRadius: BorderRadius.circular(R.md),
              border: Border.all(color: C.line),
              boxShadow: Sh.float,
            ),
            padding: const EdgeInsets.symmetric(horizontal: Sp.md),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                height: 30,
                alignment: Alignment.bottomLeft,
                padding: const EdgeInsets.only(bottom: 6, left: 2),
                child: Text(tr('Table size', 'Tamaño de la tabla'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onPick,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (var r = 1; r <= maxRows; r++)
                      Padding(
                        padding: EdgeInsets.only(bottom: r < maxRows ? gap : 0),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          for (var c = 1; c <= maxCols; c++)
                            Padding(
                              padding: EdgeInsets.only(right: c < maxCols ? gap : 0),
                              child: MouseRegion(
                                onEnter: (_) => onHover(c, r < 2 ? 2 : r),
                                child: AnimatedContainer(
                                  duration: Mo.fast,
                                  width: cell,
                                  height: cell,
                                  decoration: BoxDecoration(
                                    color: c <= cols && r <= rows ? (r == 1 ? C.lineStrong : C.hover) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(R.xs - 2),
                                    border: Border.all(color: c <= cols && r <= rows ? C.lineStrong : C.line),
                                  ),
                                ),
                              ),
                            ),
                        ]),
                      ),
                  ]),
                ),
              ),
              Container(
                height: 30,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 2),
                child: Row(children: [
                  Text(tr('$cols × $rows', '$cols × $rows'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
                  const SizedBox(width: 6),
                  Text(tr('columns × rows', 'columnas × filas'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                  const Spacer(),
                  Text('↵', style: TextStyle(fontSize: Fs.xs, color: C.faint)),
                ]),
              ),
            ]),
          ),
        ),
      );
}
