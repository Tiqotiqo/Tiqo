enum CellAlign { none, left, center, right }

class NoteTableData {
  NoteTableData(this.rows, this.aligns);
  final List<List<String>> rows;
  final List<CellAlign> aligns;

  int get cols => aligns.length;

  static NoteTableData? parse(String source) {
    final lines = source.split(RegExp(r'\r\n|\n|\r')).where((l) => l.trim().isNotEmpty).toList();
    if (lines.length < 2) return null;
    final head = splitCells(lines[0]), marks = splitCells(lines[1]);
    if (head.length != marks.length || marks.any((m) => !_mark.hasMatch(m))) return null;
    final aligns = [
      for (final m in marks)
        m.startsWith(':') ? (m.endsWith(':') ? CellAlign.center : CellAlign.left) : (m.endsWith(':') ? CellAlign.right : CellAlign.none),
    ];
    return NoteTableData([
      head,
      for (final l in lines.skip(2))
        [
          for (final (i, c) in splitCells(l).indexed)
            if (i < head.length) c,
        ],
    ], aligns)
      .._pad();
  }

  static final _mark = RegExp(r'^:?-+:?$');

  void _pad() {
    for (final r in rows) {
      while (r.length < cols) {
        r.add('');
      }
    }
  }

  @override
  String toString() {
    String row(Iterable<String> c) => '| ${c.join(' | ')} |';
    return [
      row(rows.first.map(_escape)),
      row([for (final a in aligns) switch (a) { CellAlign.none => '---', CellAlign.left => ':---', CellAlign.center => ':---:', CellAlign.right => '---:' }]),
      for (final r in rows.skip(1)) row(r.map(_escape)),
    ].join('\n');
  }

  void addRow(int at) => rows.insert(at.clamp(1, rows.length), List.filled(cols, '', growable: true));

  void addCol(int at) {
    final i = at.clamp(0, cols);
    aligns.insert(i, CellAlign.none);
    for (final r in rows) {
      r.insert(i, '');
    }
  }

  bool canRemoveRow(int r) => r > 0 && r < rows.length;
  bool canRemoveCol(int c) => cols > 1 && c >= 0 && c < cols;

  void removeRow(int r) {
    if (canRemoveRow(r)) rows.removeAt(r);
  }

  void removeCol(int c) {
    if (!canRemoveCol(c)) return;
    aligns.removeAt(c);
    for (final r in rows) {
      r.removeAt(c);
    }
  }

  bool canMoveRow(int r, int by) => r > 0 && r + by > 0 && r + by < rows.length;
  bool canMoveCol(int c, int by) => c + by >= 0 && c + by < cols;

  void moveRow(int r, int by) {
    if (canMoveRow(r, by)) rows.insert(r + by, rows.removeAt(r));
  }

  void moveCol(int c, int by) {
    if (!canMoveCol(c, by)) return;
    aligns.insert(c + by, aligns.removeAt(c));
    for (final r in rows) {
      r.insert(c + by, r.removeAt(c));
    }
  }
}

final _pipe = RegExp(r'\\\||\[\[[^\]\n]*\]\]|\|');

List<(int, int)> cellSpans(String line) {
  final cuts = [for (final m in _pipe.allMatches(line)) if (m[0] == '|') m.start];
  final out = <(int, int)>[];
  var from = 0;
  for (final c in [...cuts, line.length]) {
    out.add((from, c));
    from = c + 1;
  }
  if (out.length > 1 && line.substring(out.first.$1, out.first.$2).trim().isEmpty) out.removeAt(0);
  if (out.length > 1 && line.substring(out.last.$1, out.last.$2).trim().isEmpty) out.removeLast();
  return out;
}

List<String> splitCells(String line) => [
      for (final (a, b) in cellSpans(line)) line.substring(a, b).trim().replaceAll(r'\|', '|').replaceAll(RegExp(r'<br\s*/?>'), '\n'),
    ];

String _escape(String s) => s.trim().replaceAll(RegExp(r'\r\n|\n|\r'), '<br>').replaceAllMapped(RegExp(r'\[\[[^\]\n]*\]\]|\|'), (m) => m[0] == '|' ? r'\|' : m[0]!);

final _delim = RegExp(r'^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$');

({String text, int at})? tableTab(String text, int at, {bool back = false}) {
  final lines = text.split('\n');
  final starts = <int>[];
  var n = 0;
  for (final l in lines) {
    starts.add(n);
    n += l.length + 1;
  }
  final here = starts.lastIndexWhere((s) => s <= at);
  if (here < 0 || !lines[here].contains('|')) return null;
  var top = here, end = here;
  while (top > 0 && lines[top - 1].contains('|')) {
    top--;
  }
  while (end + 1 < lines.length && lines[end + 1].contains('|')) {
    end++;
  }
  if (end == top || !_delim.hasMatch(lines[top + 1]) || !lines[top + 1].contains('|')) return null;
  final cells = <(int, int)>[
    for (var i = top; i <= end; i++)
      if (i != top + 1)
        for (final (a, b) in cellSpans(lines[i])) (starts[i] + a, starts[i] + b),
  ];
  var i = cells.lastIndexWhere((c) => c.$1 <= at);
  if (i < 0) i = 0;
  final to = i + (back ? -1 : 1);
  if (to < 0) return (text: text, at: at);
  if (to < cells.length) {
    final (a, b) = cells[to];
    final t = text.substring(a, b);
    return (text: text, at: t.trim().isEmpty ? a + (t.isEmpty ? 0 : 1) : a + t.trimRight().length);
  }
  final cols = cellSpans(lines[top]).length;
  final edge = starts[end] + lines[end].length;
  return (text: text.replaceRange(edge, edge, '\n|${'  |' * cols}'), at: edge + 3);
}
