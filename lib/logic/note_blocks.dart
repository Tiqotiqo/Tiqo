enum BlockKind { front, heading, para, item, table, quote, fence, math, rule, embed, indented }

class NoteBlock {
  const NoteBlock(this.kind, this.start, this.end, this.source, {this.mark = '', this.fixed = false});
  final BlockKind kind;
  final int start;
  final int end;
  final String source;

  /// En una lista, su marca: `-`, `*`, `+`, `.` o `)`.
  final String mark;

  /// La cabecera de propiedades y un bloque sin cerrar no se pueden mover.
  final bool fixed;

  bool get ordered => kind == BlockKind.item && (mark == '.' || mark == ')');
  bool sameList(NoteBlock o) => kind == BlockKind.item && o.kind == BlockKind.item && mark == o.mark;
}

final _fence = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$');
final _heading = RegExp(r'^ {0,3}#{1,6}(\s|$)');
final _rule = RegExp(r'^ {0,3}([-*_])[ \t]*(\1[ \t]*){2,}$');
final _setext = RegExp(r'^ {0,3}(-+|=+)[ \t]*$');
final _item = RegExp(r'^( {0,3})(?:([-*+])|(\d{1,9})([.)]))(?=\s|$)');
final _quote = RegExp(r'^ {0,3}>');
final _callout = RegExp(r'^> ?\[!\w+\]');
final _delim = RegExp(r'^ {0,3}\|?[ \t]*:?-+:?[ \t]*(\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$');
final _mathFence = RegExp(r'^\s*\$\$\s*$');
final _mathLine = RegExp(r'^\s*\$\$.+\$\$\s*$');
final _embed = RegExp(r'^\s*!\[\[[^\]\|]+(\|[^\]]*)?\]\]\s*$');
final _yaml = RegExp(r'^(\s*$|\s*#|\s*-\s|\s+\S|[^\s:][^:]*:(\s|$))');
final _break = RegExp(r'\r\n|\n|\r');

class _Line {
  _Line(this.text, this.start, this.end);
  final String text;
  final int start;
  final int end;
  bool get blank => text.trim().isEmpty;
}

List<_Line> _linesOf(String s) {
  final out = <_Line>[];
  var at = 0;
  for (final m in _break.allMatches(s)) {
    out.add(_Line(s.substring(at, m.start), at, m.start));
    at = m.end;
  }
  out.add(_Line(s.substring(at), at, s.length));
  return out;
}

int _indent(String l) {
  var n = 0;
  for (final c in l.codeUnits) {
    if (c == 0x20) {
      n++;
    } else if (c == 0x09) {
      n += 4 - n % 4;
    } else {
      break;
    }
  }
  return n;
}

/// Línea que cierra la valla abierta en [i], o null si nunca se cierra.
int? _fenceEnd(List<_Line> ls, int i, String text) {
  final m = _fence.firstMatch(text);
  if (m == null) return null;
  final open = m.group(1)!;
  final close = RegExp('^\\s*${RegExp.escape(open[0])}{${open.length},}\\s*\$');
  for (var j = i + 1; j < ls.length; j++) {
    if (close.hasMatch(ls[j].text)) return j;
  }
  return null;
}

bool _opensFence(String l) {
  final m = _fence.firstMatch(l);
  return m != null && !(m.group(1)!.startsWith('`') && m.group(2)!.contains('`'));
}

bool _startsTable(List<_Line> ls, int i) => ls[i].text.contains('|') && i + 1 < ls.length && ls[i + 1].text.contains('-') && ls[i + 1].text.contains('|') && _delim.hasMatch(ls[i + 1].text);

bool _interrupts(List<_Line> ls, int i, {bool lazy = false}) {
  final l = ls[i].text;
  if (_opensFence(l) || _heading.hasMatch(l) || _quote.hasMatch(l) || _embed.hasMatch(l) || _mathFence.hasMatch(l) || _mathLine.hasMatch(l) || _rule.hasMatch(l)) return true;
  final m = _item.firstMatch(l);
  if (m != null && (lazy || m.group(3) == null || m.group(3) == '1') && (lazy || l.trim().length > m.group(0)!.trim().length)) return true;
  return _startsTable(ls, i);
}

/// Parte el Markdown en bloques de primer nivel sin perder un carácter: lo que no está en un bloque son saltos de línea.
List<NoteBlock> splitBlocks(String text) {
  final ls = _linesOf(text);
  final out = <NoteBlock>[];
  void add(BlockKind k, int a, int b, {String mark = '', bool fixed = false}) =>
      out.add(NoteBlock(k, ls[a].start, ls[b].end, text.substring(ls[a].start, ls[b].end), mark: mark, fixed: fixed));

  var i = 0;
  if (ls.first.text.trimRight() == '---') {
    var j = 1;
    while (j < ls.length && ls[j].text.trimRight() != '---' && _yaml.hasMatch(ls[j].text)) {
      j++;
    }
    if (j > 1 && j < ls.length && ls[j].text.trimRight() == '---' && ls[1].text.contains(':')) {
      add(BlockKind.front, 0, j, fixed: true);
      i = j + 1;
    }
  }
  while (i < ls.length) {
    final l = ls[i].text;
    if (ls[i].blank) {
      i++;
      continue;
    }
    if (_opensFence(l)) {
      final j = _fenceEnd(ls, i, l);
      add(BlockKind.fence, i, j ?? ls.length - 1, fixed: j == null);
      i = (j ?? ls.length - 1) + 1;
      continue;
    }
    if (_mathLine.hasMatch(l)) {
      add(BlockKind.math, i, i);
      i++;
      continue;
    }
    if (_mathFence.hasMatch(l)) {
      var j = i + 1;
      while (j < ls.length && !_mathFence.hasMatch(ls[j].text)) {
        j++;
      }
      final open = j >= ls.length;
      add(BlockKind.math, i, open ? ls.length - 1 : j, fixed: open);
      i = j + 1;
      continue;
    }
    if (_heading.hasMatch(l)) {
      add(BlockKind.heading, i, i);
      i++;
      continue;
    }
    if (_embed.hasMatch(l)) {
      add(BlockKind.embed, i, i);
      i++;
      continue;
    }
    if (_rule.hasMatch(l)) {
      add(BlockKind.rule, i, i);
      i++;
      continue;
    }
    if (_quote.hasMatch(l)) {
      final lazy = !_callout.hasMatch(l);
      var j = i + 1;
      while (j < ls.length && (_quote.hasMatch(ls[j].text) || (lazy && !ls[j].blank && !_interrupts(ls, j)))) {
        j++;
      }
      add(BlockKind.quote, i, j - 1);
      i = j;
      continue;
    }
    final it = _item.firstMatch(l);
    if (it != null) {
      final base = it.group(1)!.length;
      var last = i, j = i, open = false;
      final own = l.substring(it.end).trimLeft();
      if (_opensFence(own)) {
        final e = _fenceEnd(ls, i, own);
        open = e == null;
        last = j = e ?? ls.length - 1;
      }
      j++;
      var gap = false;
      while (j < ls.length) {
        final t = ls[j].text;
        if (ls[j].blank) {
          gap = true;
          j++;
          continue;
        }
        final inside = _indent(t) >= base + 2;
        if (!inside && (gap || _item.hasMatch(t) || _interrupts(ls, j, lazy: true))) break;
        if (inside && _opensFence(t.trimLeft())) {
          final e = _fenceEnd(ls, j, t.trimLeft());
          open = e == null;
          j = e ?? ls.length - 1;
        }
        last = j;
        gap = false;
        j++;
      }
      add(BlockKind.item, i, last, mark: it.group(2) ?? it.group(4)!, fixed: open);
      i = last + 1;
      continue;
    }
    if (_startsTable(ls, i)) {
      var j = i + 2;
      while (j < ls.length && !ls[j].blank && !_interrupts(ls, j)) {
        j++;
      }
      add(BlockKind.table, i, j - 1);
      i = j;
      continue;
    }
    if (_indent(l) >= 4) {
      var last = i;
      for (var j = i + 1; j < ls.length; j++) {
        if (ls[j].blank) continue;
        if (_indent(ls[j].text) < 4) break;
        last = j;
      }
      add(BlockKind.indented, i, last);
      i = last + 1;
      continue;
    }
    var j = i + 1;
    while (j < ls.length && !ls[j].blank) {
      if (_setext.hasMatch(ls[j].text)) {
        j++;
        break;
      }
      if (_interrupts(ls, j)) break;
      j++;
    }
    add(BlockKind.para, i, j - 1);
    i = j;
  }
  return out;
}

/// ¿Basta un salto de línea entre los dos para que sigan siendo dos bloques?
bool _tightOk(NoteBlock a, NoteBlock b) {
  if (a.kind == BlockKind.front) return true;
  if (b.kind == BlockKind.indented || a.kind == BlockKind.indented) return false;
  if (a.sameList(b)) return true;
  switch (a.kind) {
    case BlockKind.heading || BlockKind.fence || BlockKind.math || BlockKind.embed || BlockKind.rule:
      return true;
    default:
      if (b.kind == BlockKind.para || b.kind == BlockKind.table || b.kind == BlockKind.rule || b.kind == BlockKind.item) return false;
      return a.kind != b.kind;
  }
}

int _breaks(String gap) => _break.allMatches(gap).length;

String _joint(NoteBlock a, NoteBlock b, String gap, String eol) => _breaks(gap) >= (_tightOk(a, b) ? 1 : 2) ? gap : '$eol$eol';

final _number = RegExp(r'^( {0,3})(\d{1,9})');

int? _numberOf(String s) => int.tryParse(_number.firstMatch(s)?.group(2) ?? '');

/// Inicio de la numeración si la lista va seguida (4, 5, 6…); null si no.
int? _sequence(List<NoteBlock> bs, int a, int b) {
  final first = _numberOf(bs[a].source);
  if (first == null || a == b) return null;
  for (var i = a; i <= b; i++) {
    if (_numberOf(bs[i].source) != first + i - a) return null;
  }
  return first;
}

(int, int) _run(List<NoteBlock> bs, int i) {
  var a = i, b = i;
  while (a > 0 && bs[a - 1].sameList(bs[i])) {
    a--;
  }
  while (b < bs.length - 1 && bs[b + 1].sameList(bs[i])) {
    b++;
  }
  return (a, b);
}

bool _multi(String s) => s.contains('\n') || s.contains('\r');

/// Mueve el bloque [from] al hueco [slot] (0 = arriba del todo, n = al final). Devuelve el texto nuevo o null si no se
/// puede sin cambiar nada más. En una lista numerada seguida, los números se quedan en su sitio.
String? moveBlock(String text, int from, int slot) {
  final bs = splitBlocks(text);
  if (from < 0 || from >= bs.length || slot < 0 || slot > bs.length || slot == from || slot == from + 1) return null;
  final x = bs[from];
  if (x.fixed) return null;
  if (slot < bs.length && bs[slot].kind == BlockKind.front) return null;
  if (slot > 0 && bs[slot - 1].fixed && bs[slot - 1].kind != BlockKind.front) return null;

  final eol = text.contains('\r\n') ? '\r\n' : '\n';
  final n = bs.length;
  String gapAfter(int i) => text.substring(bs[i].end, i + 1 < n ? bs[i + 1].start : text.length);

  final order = [for (var i = 0; i < n; i++) if (i != from) i];
  final at = slot > from ? slot - 1 : slot;
  order.insert(at, from);

  final src = [for (final b in bs) b.source];
  if (x.ordered) {
    final (ra, rb) = _run(bs, from);
    final seq = _sequence(bs, ra, rb);
    final inSame = slot >= ra && slot <= rb + 1;
    var runs = <(int, List<int>)>[];
    if (seq != null) runs.add((seq, [for (final i in order) if (i >= ra && i <= rb && (inSame || i != from)) i]));
    if (!inSame) {
      final near = at > 0 && bs[order[at - 1]].sameList(x) ? order[at - 1] : (at + 1 < order.length && bs[order[at + 1]].sameList(x) ? order[at + 1] : null);
      if (near != null) {
        final (a, b) = _run(bs, near);
        final s = a == b ? _numberOf(bs[a].source) : _sequence(bs, a, b);
        if (s != null) runs.add((s, [for (final i in order) if ((i >= a && i <= b) || i == from) i]));
      }
    }
    // Un número más largo desplaza lo que cuelga de él: en ese caso no se renumera.
    runs = runs.where((r) => [for (final (k, i) in r.$2.indexed) !_multi(src[i]) || '${r.$1 + k}'.length == '${_numberOf(src[i])}'.length].every((ok) => ok)).toList();
    for (final (start, ids) in runs) {
      for (final (k, i) in ids.indexed) {
        src[i] = src[i].replaceFirstMapped(_number, (m) => '${m[1]}${start + k}');
      }
    }
  }

  String? tightGap(int i) {
    if (i > 0 && bs[i - 1].sameList(bs[i])) return gapAfter(i - 1);
    if (i + 1 < n && bs[i].sameList(bs[i + 1])) return gapAfter(i);
    return null;
  }

  String between(int i, int j) {
    final a = bs[i], b = bs[j];
    if (j == i + 1) return gapAfter(i);
    if (a.sameList(b)) {
      final near = (i == from ? tightGap(j) : tightGap(i)) ?? tightGap(j) ?? tightGap(i);
      if (near != null) return near;
    }
    final cand = [if (i + 1 < n) gapAfter(i), if (j > 0) gapAfter(j - 1)]..sort((p, q) => _breaks(q).compareTo(_breaks(p)));
    return _joint(a, b, cand.isEmpty ? '' : cand.first, eol);
  }

  final out = StringBuffer(text.substring(0, bs.first.start));
  for (var k = 0; k < order.length; k++) {
    if (k > 0) out.write(between(order[k - 1], order[k]));
    out.write(src[order[k]]);
  }
  out.write(gapAfter(n - 1));
  final res = out.toString();

  final check = splitBlocks(res);
  if (check.length != n) return null;
  for (var k = 0; k < n; k++) {
    if (check[k].source != src[order[k]] || check[k].kind != bs[order[k]].kind) return null;
  }
  return res;
}

String duplicateBlock(String text, int i) {
  final b = splitBlocks(text)[i];
  final eol = text.contains('\r\n') ? '\r\n' : '\n';
  final gap = b.kind == BlockKind.item ? eol : '$eol$eol';
  return text.replaceRange(b.end, b.end, '$gap${b.source}');
}

String removeBlock(String text, int i) {
  final bs = splitBlocks(text);
  if (bs.length == 1) return text.replaceRange(bs[i].start, bs[i].end, '');
  if (i == bs.length - 1) return text.replaceRange(bs[i - 1].end, bs[i].end, '');
  if (i == 0) return text.replaceRange(bs[0].start, bs[1].start, '');
  final eol = text.contains('\r\n') ? '\r\n' : '\n';
  final before = text.substring(bs[i - 1].end, bs[i].start), after = text.substring(bs[i].end, bs[i + 1].start);
  final big = _breaks(before) > _breaks(after) ? before : after;
  return text.replaceRange(bs[i - 1].end, bs[i + 1].start, _joint(bs[i - 1], bs[i + 1], big, eol));
}

/// Propiedades de la cabecera, en su orden: `clave: valor`, con las listas juntas.
List<(String, List<String>)> frontProps(String source) {
  final out = <(String, List<String>)>[];
  String clean(String v) => v.trim().replaceAll(RegExp(r'''^["']|["']$'''), '');
  for (final l in source.split(_break)) {
    if (l.trim() == '---' || l.trim().isEmpty || l.trimLeft().startsWith('#')) continue;
    final item = RegExp(r'^\s*-\s+(.*)$').firstMatch(l);
    if (item != null && out.isNotEmpty) {
      out.last.$2.add(clean(item[1]!));
      continue;
    }
    final m = RegExp(r'^\s*([^:]+):\s*(.*)$').firstMatch(l);
    if (m == null) continue;
    final v = m[2]!.trim();
    out.add((
      m[1]!.trim(),
      v.isEmpty
          ? <String>[]
          : v.startsWith('[') && v.endsWith(']')
              ? [for (final x in v.substring(1, v.length - 1).split(',')) if (x.trim().isNotEmpty) clean(x)]
              : [clean(v)],
    ));
  }
  return out;
}
