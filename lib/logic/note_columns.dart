import 'note_blocks.dart';

final _head = RegExp(r'^> ?\[!(\w+)\]([+-]?) ?(.*)$');
final _break = RegExp(r'\r\n|\n|\r');
final _widths = RegExp(r'^\d{1,3}(\s*/\s*\d{1,3})+$');
final _cut = RegExp(r'^[ \t]*-{3,}[ \t]*$');

class QuoteBox {
  const QuoteBox(this.kind, this.fold, this.title, this.body);
  final String kind, fold, title, body;

  static QuoteBox? parse(String source) {
    final ls = source.split(_break), m = _head.firstMatch(ls.first);
    if (m == null || ls.skip(1).any((l) => !l.startsWith('>'))) return null;
    return QuoteBox(m[1]!.toLowerCase(), m[2]!, m[3]!.trim(), [for (final l in ls.skip(1)) l.replaceFirst(RegExp(r'^> ?'), '')].join('\n'));
  }

  bool get columns => kind == 'columns' || kind == 'columnas';

  String withBody(String body) => ['> [!$kind]$fold${title.isEmpty ? '' : ' $title'}', if (body.isNotEmpty) for (final l in body.split(_break)) l.isEmpty ? '>' : '> $l'].join('\n');
}

class NoteCol {
  NoteCol(this.text, {this.line = 0, this.width});
  String text;

  int line;

  int? width;
}

class NoteColumns {
  NoteColumns(this.cols, {this.title = '', this.kind = 'columns'});
  final List<NoteCol> cols;
  final String title, kind;

  static const most = 4;

  static NoteColumns? parse(String source) {
    if (!source.startsWith('>')) return null;
    final q = QuoteBox.parse(source);
    return q == null || !q.columns ? null : NoteColumns.of(q.title, q.body, kind: q.kind);
  }

  factory NoteColumns.of(String title, String body, {String kind = 'columns'}) {
    final cols = <NoteCol>[];
    var now = <String>[], from = 1;
    String? fence;
    void close() {
      var a = 0, z = now.length;
      while (a < z && now[a].trim().isEmpty) {
        a++;
      }
      while (z > a && now[z - 1].trim().isEmpty) {
        z--;
      }
      cols.add(NoteCol(now.sublist(a, z).join('\n'), line: from + (a < now.length ? a : (now.isEmpty ? 0 : now.length - 1))));
    }

    for (final (i, l) in body.split(_break).indexed) {
      final f = RegExp(r'^\s*(`{3,}|~{3,})').firstMatch(l)?[1];
      if (fence == null) {
        fence = f;
      } else if (f != null && f.startsWith(fence)) {
        fence = null;
      }
      if (fence == null && f == null && _cut.hasMatch(l)) {
        close();
        now = [];
        from = i + 2;
      } else {
        now.add(l);
      }
    }
    close();
    final sized = _widths.hasMatch(title);
    if (sized) {
      final w = [for (final x in title.split('/')) int.parse(x.trim())];
      if (w.length == cols.length && w.every((x) => x > 0)) {
        for (final (i, c) in cols.indexed) {
          c.width = w[i];
        }
      }
    }
    return NoteColumns(cols, title: sized ? '' : title, kind: kind);
  }

  bool get even => cols.every((c) => c.width == null) || cols.map((c) => c.width).toSet().length == 1;

  List<double> get shares {
    if (cols.any((c) => c.width == null)) return List.filled(cols.length, 1 / cols.length);
    final total = cols.fold(0, (n, c) => n + c.width!);
    return [for (final c in cols) c.width! / total];
  }

  void level() {
    for (final c in cols) {
      c.width = null;
    }
  }

  String get source {
    final t = title.isNotEmpty ? title : (even ? '' : cols.map((c) => c.width).join('/'));
    return QuoteBox(kind, '', t, '').withBody(cols.map((c) => c.text).join('\n\n---\n\n'));
  }
}

class NoteSpot {
  const NoteSpot(this.row, [this.col, this.i]);
  final int row;
  final int? col, i;

  @override
  bool operator ==(Object other) => other is NoteSpot && other.row == row && other.col == col && other.i == i;

  @override
  int get hashCode => Object.hash(row, col, i);
}

final _setext = RegExp(r'^ {0,3}-+[ \t]*$');

String _forColumn(String source) {
  if (_cut.hasMatch(source)) return '***';
  final ls = source.split(_break);
  if (ls.length > 1 && _setext.hasMatch(ls.last) && splitBlocks(source).first.kind == BlockKind.para) return '## ${ls.take(ls.length - 1).map((l) => l.trim()).join(' ')}';
  return source;
}

class _Row {
  _Row(this.source, [this.was]);
  String source;

  final int? was;
}

String _write(String text, List<NoteBlock> bs, List<_Row> rows) {
  if (rows.isEmpty) return '';
  final out = StringBuffer(bs.isEmpty ? '' : text.substring(0, bs.first.start));
  for (final (k, r) in rows.indexed) {
    if (k > 0) {
      final p = rows[k - 1], near = p.was != null && r.was == p.was! + 1;
      out.write(blockGapText(p.source, r.source, near ? text.substring(bs[p.was!].end, bs[r.was!].start) : ''));
    }
    out.write(r.source);
  }
  if (bs.isNotEmpty) out.write(text.substring(bs.last.end));
  return out.toString();
}

String? relocateBlock(String text, NoteSpot from, NoteSpot to) {
  final bs = splitBlocks(text);
  if (from.row < 0 || from.row >= bs.length || bs[from.row].fixed) return null;
  final rows = <_Row?>[for (final (i, b) in bs.indexed) _Row(b.source, i)];
  final home = from.col == null ? null : NoteColumns.parse(bs[from.row].source);
  final NoteCol? out;
  final String moved;
  var slot = to.i;
  if (from.col == null) {
    if (to.col != null && to.row == from.row) return null;
    out = null;
    moved = bs[from.row].source;
    rows[from.row] = null;
  } else {
    if (home == null || from.col! >= home.cols.length) return null;
    out = home.cols[from.col!];
    final inner = splitBlocks(out.text);
    if (from.i == null || from.i! >= inner.length) return null;
    moved = inner[from.i!].source;
    out.text = removeBlock(out.text, from.i!);
    if (slot != null && to.row == from.row && to.col == from.col && slot > from.i!) slot--;
  }

  NoteColumns? there;
  if (to.col == null) {
    if (to.row < 0 || to.row > bs.length || to.row == 0 && bs.first.kind == BlockKind.front) return null;
    if (to.row > 0 && bs[to.row - 1].fixed && bs[to.row - 1].kind != BlockKind.front) return null;
  } else {
    if (to.row < 0 || to.row >= bs.length || bs[to.row].fixed) return null;
    there = to.row == from.row ? home : NoteColumns.parse(bs[to.row].source);
    final many = NoteColumns.parse(moved);
    if (to.i != null) {
      if (there == null || many != null || to.col! >= there.cols.length) return null;
      final c = there.cols[to.col!];
      c.text = insertBlock(c.text, slot!, _forColumn(moved));
    } else {
      there ??= NoteColumns([NoteCol(_forColumn(bs[to.row].source))]);
      final fresh = many?.cols ?? [NoteCol(_forColumn(moved))];
      final gone = out != null && out.text.trim().isEmpty && there.cols.contains(out) ? 1 : 0;
      if (there.cols.length - gone + fresh.length > NoteColumns.most || to.col! > there.cols.length) return null;
      there.cols.insertAll(to.col!, fresh);
      there.level();
    }
  }

  List<_Row> settled(NoteColumns c, int row) {
    if (out != null && out.text.trim().isEmpty && c.cols.contains(out)) {
      c.cols.remove(out);
      c.level();
    }
    if (c.cols.length > 1) return [_Row(c.source, row)];
    final only = c.cols.isEmpty ? '' : c.cols.first.text;
    return [if (c.title.isNotEmpty) _Row('**${c.title}**'), if (only.trim().isNotEmpty) _Row(only)];
  }

  final done = <_Row>[];
  for (var i = 0; i <= rows.length; i++) {
    if (to.col == null && i == to.row) done.add(_Row(moved));
    if (i == rows.length) break;
    if (there != null && i == to.row) {
      done.addAll(settled(there, i));
    } else if (home != null && i == from.row) {
      done.addAll(settled(home, i));
    } else if (rows[i] case final r?) {
      done.add(r);
    }
  }
  final next = _write(text, bs, done);
  return next == text ? null : next;
}

String unstackColumns(String text, int row) {
  final bs = splitBlocks(text), c = NoteColumns.parse(bs[row].source);
  if (c == null) return text;
  return _write(text, bs, [
    for (final (i, b) in bs.indexed)
      if (i != row) _Row(b.source, i) else ...[if (c.title.isNotEmpty) _Row('**${c.title}**'), for (final x in c.cols) if (x.text.trim().isNotEmpty) _Row(x.text)],
  ]);
}

int columnOffset(String text, NoteSpot spot) {
  final b = splitBlocks(text)[spot.row], c = NoteColumns.parse(b.source);
  if (c == null || spot.col == null) return b.end;
  final col = c.cols[spot.col!], inner = splitBlocks(col.text);
  final end = inner.isEmpty ? 0 : inner[(spot.i ?? 0).clamp(0, inner.length - 1)].end;
  final line = col.line + '\n'.allMatches(col.text.substring(0, end)).length;
  var at = 0;
  final ls = b.source.split('\n');
  for (var i = 0; i < ls.length; i++) {
    at += ls[i].length;
    if (i >= line) break;
    if (i < ls.length - 1) at++;
  }
  return b.start + at;
}

final _quoted = RegExp(r'^(?:> ?)+');

(String, int) placeSnippet(String text, int start, int end, String snippet, {bool block = false, bool inline = false, bool roomy = false}) {
  final before = text.substring(0, start), after = text.substring(end), line = before.substring(before.lastIndexOf('\n') + 1);
  final q = _quoted.firstMatch(line)?[0], mark = q == null ? '' : (q.endsWith(' ') ? q : '$q ');
  var pre = '', post = '';
  if (q != null) {
    final bare = line.substring(q.length).trim().isEmpty;
    pre = bare ? (q.endsWith(' ') || line.length > q.length ? '' : ' ') : (block ? '\n${mark.trimRight()}\n$mark' : (inline ? '' : '\n$mark'));
    post = block && after.isNotEmpty && !after.startsWith('\n') ? '\n$mark' : '';
  } else if (block) {
    pre = before.isEmpty || before.endsWith('\n\n') ? '' : (before.endsWith('\n') ? '\n' : '\n\n');
    post = roomy || after.isNotEmpty && !after.startsWith('\n') ? '\n' : '';
  } else if (!inline && line.isNotEmpty) {
    pre = '\n';
  }
  final snip = snippet.replaceAll('\n', '\n$mark'), at = snip.indexOf('‸'), clean = snip.replaceFirst('‸', '');
  return ('$before$pre$clean$post$after', start + pre.length + (at < 0 ? clean.length : at));
}

(String, int) besideAbove(String text, int at) {
  final bs = splitBlocks(text), i = bs.lastIndexWhere((b) => b.start < at || b.start == at && b.end > at);
  if (i < 0 || bs[i].fixed) return (text, -1);
  final c = NoteColumns.parse(bs[i].source) ?? NoteColumns([NoteCol(_forColumn(bs[i].source))]);
  if (c.cols.length >= NoteColumns.most) return (text, -1);
  c
    ..cols.add(NoteCol(''))
    ..level();
  final src = '${c.source} ', tail = text.substring(bs[i].end);
  return ('${text.substring(0, bs[i].start)}$src${tail.trim().isEmpty ? '' : tail.replaceFirst(RegExp(r'^\n+'), '\n\n')}', bs[i].start + src.length);
}
