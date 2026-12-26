import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../common.dart' show EdgeFade, fmtTime;
import '../kit.dart';
import 'ref_things.dart' show RefKind, refCatalog, refKindOf;

class SlashItem {
  const SlashItem(this.icon, this.en, this.es, this.snippet, {this.keys = '', this.block = false, this.inline = false, this.glyph, this.stage, this.sub, this.group = 'text', this.lead, this.now, this.ref});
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

  final String group;

  final Widget Function()? lead;

  final String Function()? now;

  final (String, String)? ref;

  String get label => tr(en, es);
}

String _longDate(DateTime d) => DateFormat(Lang.es ? "d 'de' MMMM 'de' y" : 'MMMM d, y', Lang.code).format(d);

const _studyKinds = {'task', 'subject', 'exam', 'cards', 'class'};

SlashItem _kindItem(RefKind k, String group) => SlashItem(k.icon, k.en, k.es, '', keys: k.keys, group: group, inline: true, stage: k.kind);

final slashItems = <SlashItem>[
  const SlashItem(Ic.table, 'Table', 'Tabla', '', keys: 'table tabla grid', group: 'block', block: true, stage: 'table'),
  const SlashItem(Ic.code, 'Code', 'Código', '', keys: 'code codigo snippet programa', group: 'block', block: true, stage: 'lang'),
  const SlashItem(Ic.info, 'Callout', 'Aviso', '> [!note] ‸', keys: 'callout llamada note nota info aviso', group: 'block'),
  const SlashItem(Ic.triangleAlert, 'Warning', 'Advertencia', '> [!warning] ‸', keys: 'warning cuidado atencion callout', group: 'block'),
  const SlashItem(Ic.chevronRight, 'Toggle', 'Desplegable', '> [!toggle]- ‸\n> ', keys: 'toggle desplegable fold plegar collapse details acordeon', group: 'block', block: true),
  const SlashItem(Icons.view_column_outlined, 'Columns', 'Columnas', '> [!columns]\n> ‸\n>\n> ---\n>\n> ', keys: 'columns columnas two dos layout', group: 'block', block: true),
  const SlashItem(Ic.columns3, 'Three columns', 'Tres columnas', '> [!columns]\n> ‸\n>\n> ---\n>\n> \n>\n> ---\n>\n> ', keys: 'three tres columns columnas layout', group: 'block', block: true),
  const SlashItem(Ic.daysCols, 'Beside the one above', 'Al lado del de arriba', '', keys: 'beside side lado juntos columna column next', group: 'block', stage: 'beside'),
  const SlashItem(Ic.gitBranch, 'Diagram', 'Diagrama', '```mermaid\ngraph LR\n  A[‸] --> B\n```', keys: 'diagram mermaid flow esquema grafico', group: 'block', block: true),
  const SlashItem(Ic.minus, 'Divider', 'Separador', '---\n‸', keys: 'divider hr line linea separador', group: 'block', block: true),
  for (final k in refCatalog)
    if (!_studyKinds.contains(k.kind)) _kindItem(k, 'yours'),
  const SlashItem(Ic.book, 'Bookshelf', 'Estantería', '', keys: 'shelf estanteria books libros library biblioteca reading lectura', group: 'yours', block: true, stage: 'shelf'),
  const SlashItem(Ic.bookmark, 'Template', 'Plantilla', '', keys: 'template plantilla snippet modelo', group: 'yours', block: true, stage: 'template'),
  for (final k in refCatalog)
    if (_studyKinds.contains(k.kind)) _kindItem(k, 'study'),
  const SlashItem(Ic.cards, 'Flashcard', 'Tarjeta de estudio', '‸ :: ', keys: 'card tarjeta flashcard pregunta question repaso study', group: 'study'),
  const SlashItem(Ic.eye, 'Hidden gap', 'Hueco para repasar', '{{‸}}', keys: 'gap hueco cloze tapar hide', group: 'study', inline: true),
  const SlashItem(Ic.sigma, 'Formula', 'Fórmula', '\$\$\n‸\n\$\$', keys: 'math latex formula ecuacion equation', group: 'study', block: true),
  const SlashItem(Ic.sigma, 'Formula in the sentence', 'Fórmula en la frase', '\$‸\$', keys: 'math latex inline formula ecuacion', group: 'study', inline: true),
  SlashItem(Ic.clock, 'Time now', 'Hora', '', keys: 'time hora ahora now reloj clock', group: 'quick', inline: true, now: () => fmtTime(DateTime.now())),
  SlashItem(Ic.calendar, 'Today\'s date', 'Fecha de hoy', '', keys: 'date fecha today hoy', group: 'quick', inline: true, now: () => _longDate(DateTime.now())),
  SlashItem(Ic.sunrise, 'Tomorrow\'s date', 'Fecha de mañana', '', keys: 'tomorrow manana date fecha', group: 'quick', inline: true, now: () => _longDate(DateUtils.addDaysToDate(DateTime.now(), 1))),
  const SlashItem(Ic.timer, 'Timer', 'Temporizador', '', keys: 'timer temporizador cronometro minutos minutes pomodoro', group: 'quick', inline: true, stage: 'timer'),
  const SlashItem(Ic.chartColumn, 'Progress', 'Progreso', '', keys: 'progress progreso avance barra bar porcentaje percent', group: 'quick', inline: true, stage: 'progress'),
  const SlashItem(null, 'Heading 1', 'Título 1', '# ‸', keys: 'h1 title titulo encabezado', glyph: 'H1'),
  const SlashItem(null, 'Heading 2', 'Título 2', '## ‸', keys: 'h2 subtitle subtitulo encabezado', glyph: 'H2'),
  const SlashItem(null, 'Heading 3', 'Título 3', '### ‸', keys: 'h3 encabezado', glyph: 'H3'),
  const SlashItem(Ic.squareCheck, 'To-do', 'Casilla', '- [ ] ‸', keys: 'todo check task tarea checkbox'),
  const SlashItem(Icons.format_list_bulleted_rounded, 'Bulleted list', 'Lista', '- ‸', keys: 'bullet ul vinetas'),
  const SlashItem(Icons.format_list_numbered_rounded, 'Numbered list', 'Lista numerada', '1. ‸', keys: 'ol numero ordered'),
  const SlashItem(Icons.format_quote_rounded, 'Quote', 'Cita', '> ‸', keys: 'quote blockquote cita'),
];

String slashGroup(String g) => switch (g) {
      'recent' => tr('At hand', 'A mano'),
      'quick' => tr('Right now', 'Al momento'),
      'study' => tr('Study', 'Estudio'),
      'block' => tr('Blocks', 'Bloques'),
      'yours' => tr('From your things', 'De lo tuyo'),
      _ => tr('Text', 'Texto'),
    };

const _langs = [
  ('Python', 'python', 'py'), ('Java', 'java', ''), ('JavaScript', 'javascript', 'js'), ('TypeScript', 'typescript', 'ts'), ('C', 'c', ''),
  ('C++', 'cpp', 'cpp'), ('C#', 'csharp', 'csharp cs'), ('SQL', 'sql', ''), ('HTML', 'html', ''), ('CSS', 'css', ''), ('R', 'r', ''),
  ('MATLAB', 'matlab', ''), ('Bash', 'bash', 'sh shell'), ('Kotlin', 'kotlin', 'kt'), ('Swift', 'swift', ''), ('Dart', 'dart', ''),
  ('Go', 'go', 'golang'), ('Rust', 'rust', 'rs'), ('PHP', 'php', ''), ('Ruby', 'ruby', 'rb'), ('Haskell', 'haskell', ''), ('JSON', 'json', ''),
];

final slashLangs = <SlashItem>[
  for (final (name, id, keys) in _langs) SlashItem(Ic.code, name, name, '```$id\n‸\n```', keys: keys, group: 'block', block: true),
];

List<SlashItem> codeChoices(List<String> recent) {
  const plain = SlashItem(Ic.code, 'No language', 'Sin lenguaje', '```\n‸\n```', block: true);
  final used = [for (final r in recent) ...slashLangs.where((l) => l.en == r)];
  return [...used, plain, for (final l in slashLangs) if (!used.contains(l)) l];
}

String tableSnippet(int cols, int rows) {
  final head = [for (var i = 1; i <= cols; i++) tr('Column $i', 'Columna $i')];
  final body = [
    for (var r = 0; r < rows - 1; r++) '| ${[for (var c = 0; c < cols; c++) r == 0 && c == 0 ? '‸' : ''].join(' | ')} |',
  ];
  return ['| ${head.join(' | ')} |', '| ${List.filled(cols, '---').join(' | ')} |', ...body].join('\n');
}

final _sizeQuery = RegExp(r'^(?:(tabla|table|tab)\s*)?(\d{1,2})(?:\s?[x×]\s?(\d{1,2})?)?$');

final slashQuery = RegExp(r'(^|\s)/([\p{L}\d]{0,20}(?: \d{1,2}(?:\s?[x×]\s?\d{0,2})?)?)$', unicode: true);

SlashItem? tableFromQuery(String q) {
  final m = _sizeQuery.firstMatch(q.trim().toLowerCase());
  if (m == null || (m[1] == null && m[3] == null)) return null;
  final c = int.parse(m[2]!).clamp(1, 12), r = int.parse(m[3] ?? '3').clamp(2, 40);
  return SlashItem(Ic.table, 'Table $c × $r', 'Tabla $c × $r', tableSnippet(c, r), group: 'block', block: true);
}

String slashSnippet(SlashItem it) {
  if (it.en == 'Table') return tableSnippet(2, 2);
  return it.now == null ? it.snippet : '${it.now!()}‸';
}

List<SlashItem> pickMatches(List<SlashItem> all, String q) {
  final words = _fold(q.trim()).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return all;
  bool hit(SlashItem it) {
    final text = _fold('${it.label} ${it.keys}');
    return words.every(text.contains);
  }

  final first = words.first;
  final found = [for (final it in all) if (it.stage == null ? hit(it) : it.stage!.startsWith('new')) it];
  return [
    for (final it in found) if (it.stage == null && _fold(it.label).startsWith(first)) it,
    for (final it in found) if (it.stage != null || !_fold(it.label).startsWith(first)) it,
  ];
}

List<String> slashTop(List<String> recent) => {...recent.where((r) => slashItems.any((it) => it.en == r)), 'Table', 'Book', 'Sketch', 'To-do'}.take(slashRecents).toList();

final _staged = RegExp(r'(^|\s)/(\p{L}{3,20}) ([^\n/]{0,40})$', unicode: true);

({int at, String stage, int skip, String query})? slashStaged(String line) {
  final m = _staged.firstMatch(line);
  if (m == null) return null;
  final w = _fold(m[2]!);
  bool can(SlashItem it) => it.stage != null && it.inline;
  final items = [for (final k in refCatalog) _kindItem(k, ''), ...slashItems.where((it) => can(it) && refKindOf(it.stage) == null)];
  final it = items.where((it) => can(it) && (_fold(it.en) == w || _fold(it.es) == w)).firstOrNull ??
      items.where((it) => can(it) && (_fold(it.en).split(' ').first == w || _fold(it.es).split(' ').first == w)).firstOrNull ??
      items.where((it) => can(it) && it.keys.split(' ').contains(w)).firstOrNull;
  return it == null ? null : (at: m.start + m[1]!.length, stage: it.stage!, skip: m[2]!.length + 1, query: m[3]!);
}

final dashQuery = RegExp(r'(^|\s)-(\p{L}{3,20})$', unicode: true);

List<SlashItem> dashMatches(String q) {
  final f = _fold(q);
  bool named(SlashItem it) => [_fold(it.en), _fold(it.es)].any((n) => n.startsWith(f));
  final all = slashItems.where((it) => it.group != 'text' || it.en == 'To-do').toList();
  return [for (final it in all) if (named(it)) it, for (final it in all) if (!named(it) && it.keys.split(' ').any((k) => k.startsWith(f))) it];
}

const _plain = {'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ñ': 'n', 'ç': 'c'};

String _fold(String s) => s.toLowerCase().replaceAllMapped(RegExp('[áàâäéèêëíìîïóòôöúùûüñç]'), (m) => _plain[m[0]]!).replaceAll(RegExp('[\u0300-\u036f]'), '');

const slashRecents = 4;

List<SlashItem> slashMatches(String q, {List<String> recent = const []}) {
  final sized = tableFromQuery(q);
  if (sized != null) return [sized];
  final f = _fold(q.trim());
  final used = [for (final r in recent) ...slashItems.where((it) => it.en == r)];
  if (f.isEmpty) {
    final top = used.take(slashRecents).toList();
    return [...top, for (final it in slashItems) if (!top.contains(it)) it];
  }
  final exact = <SlashItem>[], starts = <SlashItem>[], has = <SlashItem>[];
  for (final it in [...used, for (final it in slashItems) if (!used.contains(it)) it]) {
    final names = [_fold(it.en), _fold(it.es)];
    if (names.contains(f)) {
      exact.add(it);
    } else if (names.any((n) => n.startsWith(f))) {
      starts.add(it);
    } else if (names.any((n) => n.contains(f)) || _fold(it.keys).split(' ').any((k) => k.startsWith(f))) {
      has.add(it);
    }
  }
  int far(SlashItem it) => used.contains(it) ? used.indexOf(it) - used.length : [_fold(it.en), _fold(it.es)].where((n) => n.startsWith(f)).fold(99, (m, n) => n.length < m ? n.length : m);
  final order = {for (final (i, it) in starts.indexed) it: i};
  starts.sort((a, b) => far(a) != far(b) ? far(a) - far(b) : order[a]! - order[b]!);
  final langs = f.length < 2 ? const <SlashItem>[] : slashLangs.where((l) => _fold(l.en).startsWith(f) || l.keys.split(' ').contains(f));
  return [...exact, ...starts, ...has, ...langs];
}

List<String> withRecent(List<String> recent, String name) => [name, for (final r in recent) if (r != name) r].take(8).toList();

class SlashPanel extends StatefulWidget {
  const SlashPanel({super.key, required this.items, required this.selected, required this.onPick, required this.onHover, this.title, this.empty, this.recents});
  final List<SlashItem> items;

  final String? title;
  final String? empty;

  final int? recents;
  final int selected;

  static String? groupAt(List<SlashItem> items, int? recents, int i) {
    if (recents == null) return null;
    String of(int k) => k < recents ? 'recent' : items[k].group;
    return i == 0 || of(i) != of(i - 1) ? of(i) : null;
  }

  static int groupsIn(List<SlashItem> items, int? recents) => [for (var i = 1; i < items.length; i++) if (groupAt(items, recents, i) != null) i].length;
  final ValueChanged<SlashItem> onPick;
  final ValueChanged<int> onHover;

  static const width = 264.0;
  static double rowH(bool touch) => touch ? 42 : 34;
  static const maxRows = 8;

  static const headH = 30.0;

  static double heightFor(int n, bool touch, [int groups = 0]) => headH + (n.clamp(1, 99) * rowH(touch) + groups * headH).clamp(0, maxRows * rowH(touch)) + Sp.xs * 2 + 2;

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
    var heads = 0;
    for (var i = 1; i <= widget.selected && i < widget.items.length; i++) {
      if (SlashPanel.groupAt(widget.items, widget.recents, i) != null) heads++;
    }
    final top = widget.selected * rowH + heads * SlashPanel.headH, view = _scroll.position.viewportDimension - Sp.xs * 2;
    final off = _scroll.offset;
    final to = top < off ? top : (top + rowH > off + view ? top + rowH - view : off);
    if (to != off) _scroll.animateTo(to.clamp(0, _scroll.position.maxScrollExtent), duration: Mo.fast, curve: Mo.move);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _head(String t, [double left = 14]) => Container(
        height: SlashPanel.headH,
        alignment: Alignment.bottomLeft,
        padding: EdgeInsets.fromLTRB(left, 0, left, 2),
        child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
      );

  @override
  Widget build(BuildContext context) {
    final items = widget.items, selected = widget.selected;
    final touch = touchUI(context);
    return TextFieldTapRegion(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: SlashPanel.width,
          constraints: BoxConstraints(maxHeight: SlashPanel.heightFor(items.length, touch, SlashPanel.groupsIn(items, widget.recents))),
          decoration: BoxDecoration(
            color: C.s5,
            borderRadius: BorderRadius.circular(R.md),
            border: Border.all(color: C.line),
            boxShadow: Sh.float,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _head(items.isEmpty
                ? (widget.empty ?? tr('No blocks match', 'Ningún bloque coincide'))
                : (widget.recents != null ? slashGroup(SlashPanel.groupAt(items, widget.recents, 0)!) : (widget.title ?? tr('Insert block', 'Insertar bloque')))),
            Flexible(
              child: EdgeFade(top: 14, bottom: 22, child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(Sp.xs),
                shrinkWrap: true,
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final it = items[i];
                  final on = i == selected;
                  final group = i == 0 ? null : SlashPanel.groupAt(items, widget.recents, i);
                  final row = MouseRegion(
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
                          if (it.lead != null) SizedBox(width: 24, height: touch ? 34 : 28, child: it.lead!()) else SizedBox(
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
                  return group == null ? row : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_head(slashGroup(group), 10), row]);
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
