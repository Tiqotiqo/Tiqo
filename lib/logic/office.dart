import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'epub.dart' show decodeText;

enum DocKind { title, heading, text, item, table, slide }

class DocSpan {
  const DocSpan(this.text, {this.bold = false, this.italic = false, this.under = false, this.struck = false, this.href});
  final String text;
  final bool bold, italic, under, struck;
  final String? href;

  bool like(DocSpan o) => bold == o.bold && italic == o.italic && under == o.under && struck == o.struck && href == o.href;
}

class DocBlock {
  const DocBlock(this.kind, this.spans, {this.level = 1, this.marker = '', this.rows = const []});
  final DocKind kind;
  final List<DocSpan> spans;
  final int level;

  final String marker;
  final List<List<String>> rows;

  String get text => kind == DocKind.table ? rows.map((r) => r.join(' · ')).join('\n') : spans.map((s) => s.text).join();
}

sealed class Peek {
  const Peek();
}

class PeekDoc extends Peek {
  const PeekDoc(this.blocks, {this.cut = false});
  final List<DocBlock> blocks;

  final bool cut;
}

class PeekSheets extends Peek {
  const PeekSheets(this.sheets, {this.cut = false});
  final List<(String, List<List<String>>)> sheets;
  final bool cut;
}

class PeekZip extends Peek {
  const PeekZip(this.files, {this.cut = false});
  final List<(String, int)> files;
  final bool cut;
}

class PeekText extends Peek {
  const PeekText(this.markdown);
  final String markdown;
}

enum PeekFault { broken, tooBig, locked, empty }

class PeekNone extends Peek {
  const PeekNone(this.why);
  final PeekFault why;
}

const officeExts = {'docx', 'odt', 'rtf', 'pptx', 'odp', 'xlsx', 'ods'};
const peekExts = {...officeExts, 'zip', 'ipynb'};

const _maxPart = 48 << 20, _maxBlocks = 6000, _maxRows = 5000, _maxCols = 120, _maxFiles = 4000;

Peek readPeek((String, Uint8List) p) {
  final (ext, b) = p;
  if (b.isEmpty) return const PeekNone(PeekFault.empty);
  try {
    if (ext == 'rtf') return _rtf(latin1.decode(b));
    if (ext == 'ipynb') return _notebook(b);
    if (b.length > 4 && b[0] == 0xD0 && b[1] == 0xCF && b[2] == 0x11) return const PeekNone(PeekFault.locked);
    if (b.length < 4 || b[0] != 0x50 || b[1] != 0x4b) return const PeekNone(PeekFault.broken);
    final zip = _Zip(b);
    return switch (ext) {
      'docx' => _Word(zip).read(),
      'pptx' => _slides(zip),
      'xlsx' => _Excel(zip).read(),
      'odt' || 'odp' || 'ods' => _Open(zip).read(ext == 'ods'),
      _ => _list(zip),
    };
  } on _Fault catch (e) {
    return PeekNone(e.why);
  } catch (_) {
    return const PeekNone(PeekFault.broken);
  }
}

class _Fault implements Exception {
  const _Fault(this.why);
  final PeekFault why;
}

class _Zip {
  _Zip(Uint8List b) : files = ZipDecoder().decodeBytes(b).files;
  final List<ArchiveFile> files;

  XmlDocument? xml(String name) {
    for (final f in files) {
      if (f.name.replaceAll('\\', '/') != name) continue;
      if (f.size > _maxPart) throw const _Fault(PeekFault.tooBig);
      final d = f.readBytes();
      return d == null ? null : XmlDocument.parse(decodeText(d));
    }
    return null;
  }
}

Peek _list(_Zip z) {
  final l = [for (final f in z.files) if (f.isFile) (f.name.replaceAll('\\', '/'), f.size)]..sort((a, b) => a.$1.toLowerCase().compareTo(b.$1.toLowerCase()));
  return l.isEmpty ? const PeekNone(PeekFault.empty) : PeekZip(l.take(_maxFiles).toList(), cut: l.length > _maxFiles);
}

extension on XmlElement {
  XmlElement? kid(String n) => childElements.where((e) => e.name.local == n).firstOrNull;
  Iterable<XmlElement> kids(String n) => childElements.where((e) => e.name.local == n);

  String? at(String n) => attributes.where((a) => a.name.local == n).firstOrNull?.value;
  String? get rel => attributes.where((a) => a.name.prefix != null && a.name.local == 'id').firstOrNull?.value;

  Iterable<XmlElement> deep(String n) => descendants.whereType<XmlElement>().where((e) => e.name.local == n);
}

class _Spans {
  final list = <DocSpan>[];
  void add(DocSpan s) {
    if (s.text.isEmpty) return;
    if (list.isNotEmpty && list.last.like(s)) {
      list[list.length - 1] = DocSpan('${list.last.text}${s.text}', bold: s.bold, italic: s.italic, under: s.under, struck: s.struck, href: s.href);
    } else {
      list.add(s);
    }
  }

  bool get blank => list.every((s) => s.text.trim().isEmpty);
  String get text => list.map((s) => s.text).join();
}

String _abc(int n) => n <= 0 ? '' : '${_abc((n - 1) ~/ 26)}${String.fromCharCode(97 + (n - 1) % 26)}';

String _roman(int n) {
  const v = [(1000, 'm'), (900, 'cm'), (500, 'd'), (400, 'cd'), (100, 'c'), (90, 'xc'), (50, 'l'), (40, 'xl'), (10, 'x'), (9, 'ix'), (5, 'v'), (4, 'iv'), (1, 'i')];
  final b = StringBuffer();
  for (final (k, s) in v) {
    while (n >= k) {
      b.write(s);
      n -= k;
    }
  }
  return '$b';
}

String _count(String? how, int n) => switch (how) {
      'lowerLetter' || 'a' => '${_abc(n)}.',
      'upperLetter' || 'A' => '${_abc(n).toUpperCase()}.',
      'lowerRoman' || 'i' => '${_roman(n)}.',
      'upperRoman' || 'I' => '${_roman(n).toUpperCase()}.',
      _ => '$n.',
    };

class _Word {
  _Word(this.zip);
  final _Zip zip;
  final _heads = <String, int>{};
  final _links = <String, String>{};
  final _lists = <String, Map<int, String>>{};
  final _nums = <String, Map<int, int>>{};

  Peek read() {
    final doc = zip.xml('word/document.xml');
    if (doc == null) return const PeekNone(PeekFault.broken);
    for (final s in zip.xml('word/styles.xml')?.rootElement.kids('style') ?? const <XmlElement>[]) {
      final id = s.at('styleId'), name = (s.kid('name')?.at('val') ?? '').toLowerCase();
      if (id == null) continue;
      final outline = int.tryParse(s.kid('pPr')?.kid('outlineLvl')?.at('val') ?? '');
      if (name == 'title') {
        _heads[id] = 0;
      } else if (outline != null && outline < 6) {
        _heads[id] = outline + 1;
      } else if (RegExp(r'^heading (\d)$').firstMatch(name) case final m?) {
        _heads[id] = int.parse(m[1]!);
      }
    }
    for (final r in zip.xml('word/_rels/document.xml.rels')?.rootElement.childElements ?? const <XmlElement>[]) {
      if (r.at('TargetMode') == 'External') _links[r.at('Id') ?? ''] = r.at('Target') ?? '';
    }
    if (zip.xml('word/numbering.xml')?.rootElement case final n?) {
      final base = {
        for (final a in n.kids('abstractNum')) a.at('abstractNumId'): {for (final l in a.kids('lvl')) int.tryParse(l.at('ilvl') ?? '') ?? 0: l.kid('numFmt')?.at('val') ?? 'bullet'},
      };
      for (final x in n.kids('num')) {
        _lists[x.at('numId') ?? ''] = base[x.kid('abstractNumId')?.at('val')] ?? const {};
      }
    }
    final body = doc.rootElement.kid('body');
    if (body == null) return const PeekNone(PeekFault.broken);
    final out = <DocBlock>[];
    final cut = !_walk(body, out);
    return out.isEmpty ? const PeekNone(PeekFault.empty) : PeekDoc(out, cut: cut);
  }

  bool _walk(XmlElement e, List<DocBlock> out) {
    for (final c in e.childElements) {
      if (out.length >= _maxBlocks) return false;
      switch (c.name.local) {
        case 'p':
          final b = _para(c);
          if (b != null) out.add(b);
        case 'tbl':
          final rows = [
            for (final r in c.kids('tr'))
              [for (final t in r.kids('tc')) t.deep('p').map((p) => _runs(p).text.trim()).where((s) => s.isNotEmpty).join('\n')],
          ];
          if (rows.isNotEmpty) out.add(DocBlock(DocKind.table, const [], rows: rows));
        case 'sdt':
          if (c.kid('sdtContent') case final s? when !_walk(s, out)) return false;
      }
    }
    return true;
  }

  DocBlock? _para(XmlElement p) {
    final s = _runs(p), pr = p.kid('pPr');
    if (s.blank) return null;
    final head = _heads[pr?.kid('pStyle')?.at('val')];
    if (head != null) return DocBlock(head == 0 ? DocKind.title : DocKind.heading, s.list, level: max(1, head));
    final num = pr?.kid('numPr'), id = num?.kid('numId')?.at('val');
    if (id != null && id != '0') {
      final lvl = int.tryParse(num!.kid('ilvl')?.at('val') ?? '') ?? 0, how = _lists[id]?[lvl] ?? 'bullet', seen = _nums.putIfAbsent(id, () => {});
      seen.removeWhere((k, _) => k > lvl);
      seen[lvl] = (seen[lvl] ?? 0) + 1;
      return DocBlock(DocKind.item, s.list, level: lvl, marker: how == 'bullet' || how == 'none' ? '•' : _count(how, seen[lvl]!));
    }
    return DocBlock(DocKind.text, s.list);
  }

  _Spans _runs(XmlElement p) {
    final out = _Spans();
    void walk(XmlElement e, String? href) {
      for (final c in e.childElements) {
        switch (c.name.local) {
          case 'r':
            final pr = c.kid('rPr');
            bool on(String n) => switch (pr?.kid(n)) { null => false, final x => !const {'0', 'false', 'none'}.contains(x.at('val')) };
            final b = StringBuffer();
            for (final t in c.childElements) {
              switch (t.name.local) {
                case 't':
                  b.write(t.innerText);
                case 'tab':
                  b.write('\t');
                case 'br' || 'cr':
                  if (t.at('type') != 'page') b.write('\n');
                case 'noBreakHyphen':
                  b.write('-');
              }
            }
            out.add(DocSpan('$b', bold: on('b'), italic: on('i'), under: on('u') && href == null, struck: on('strike'), href: href));
          case 'hyperlink':
            walk(c, _links[c.at('id')] ?? href);
          case 'ins' || 'smartTag' || 'sdt' || 'sdtContent' || 'fldSimple':
            walk(c, href);
        }
      }
    }

    walk(p, null);
    return out;
  }
}

Peek _slides(_Zip z) {
  final slide = RegExp(r'slides/slide(\d+)\.xml$');
  final n = [
    for (final f in z.files)
      if (f.name.startsWith('ppt/slides/slide'))
        if (slide.firstMatch(f.name) case final m?) int.parse(m[1]!),
  ]..sort();
  final rel = {for (final r in z.xml('ppt/_rels/presentation.xml.rels')?.rootElement.childElements ?? const <XmlElement>[]) r.at('Id'): r.at('Target') ?? ''};
  final said = [
    for (final s in z.xml('ppt/presentation.xml')?.rootElement.deep('sldId') ?? const <XmlElement>[])
      if (slide.firstMatch(rel[s.rel] ?? '') case final m?) int.parse(m[1]!),
  ];
  final out = <DocBlock>[];
  for (final (i, k) in (said.length == n.length ? said : n).indexed) {
    if (out.length >= _maxBlocks) return PeekDoc(out, cut: true);
    final d = z.xml('ppt/slides/slide$k.xml');
    if (d == null) continue;
    out.add(DocBlock(DocKind.slide, [DocSpan('${i + 1}')]));
    for (final sp in d.rootElement.deep('sp')) {
      final ph = sp.deep('ph').firstOrNull, type = ph?.at('type'), title = type == 'title' || type == 'ctrTitle';
      if (const {'sldNum', 'dt', 'ftr'}.contains(type)) continue;
      for (final p in sp.deep('p')) {
        final s = _Spans();
        for (final r in p.childElements) {
          if (r.name.local == 'br') s.add(const DocSpan('\n'));
          if (r.name.local != 'r' && r.name.local != 'fld') continue;
          final pr = r.kid('rPr');
          s.add(DocSpan(r.kid('t')?.innerText ?? '', bold: pr?.at('b') == '1', italic: pr?.at('i') == '1'));
        }
        if (s.blank) continue;
        final lvl = int.tryParse(p.kid('pPr')?.at('lvl') ?? '') ?? 0;
        final list = lvl > 0 || (ph != null && !title && type != 'subTitle');
        out.add(title ? DocBlock(DocKind.heading, s.list, level: 2) : DocBlock(list ? DocKind.item : DocKind.text, s.list, level: lvl, marker: list ? '•' : ''));
      }
    }
    for (final t in d.rootElement.deep('tbl')) {
      out.add(DocBlock(DocKind.table, const [], rows: [for (final r in t.kids('tr')) [for (final c in r.kids('tc')) c.deep('t').map((x) => x.innerText).join(' ')]]));
    }
  }
  return out.every((b) => b.kind == DocKind.slide) ? const PeekNone(PeekFault.empty) : PeekDoc(out);
}

class _Excel {
  _Excel(this.zip);
  final _Zip zip;

  Peek read() {
    final book = zip.xml('xl/workbook.xml');
    if (book == null) return const PeekNone(PeekFault.broken);
    final rel = {for (final r in zip.xml('xl/_rels/workbook.xml.rels')?.rootElement.childElements ?? const <XmlElement>[]) r.at('Id'): r.at('Target') ?? ''};
    final words = [
      for (final s in zip.xml('xl/sharedStrings.xml')?.rootElement.kids('si') ?? const <XmlElement>[]) s.deep('t').where((t) => t.parentElement?.name.local != 'rPh').map((t) => t.innerText).join(),
    ];
    final dates = _dates(), old = book.rootElement.kid('workbookPr')?.at('date1904') == '1';
    final out = <(String, List<List<String>>)>[];
    var cut = false;
    for (final s in book.rootElement.deep('sheet').take(40)) {
      if (s.at('state') == 'hidden' || s.at('state') == 'veryHidden') continue;
      final to = rel[s.rel];
      if (to == null) continue;
      final d = zip.xml(to.startsWith('/') ? to.substring(1) : 'xl/$to');
      final rows = <List<String>>[];
      for (final r in d?.rootElement.kid('sheetData')?.kids('row') ?? const <XmlElement>[]) {
        final at = (int.tryParse(r.at('r') ?? '') ?? rows.length + 1) - 1;
        if (at >= _maxRows) {
          cut = true;
          break;
        }
        while (rows.length < at) {
          rows.add(const []);
        }
        final row = <String>[];
        for (final c in r.kids('c')) {
          final col = _col(c.at('r')) ?? row.length;
          if (col >= _maxCols) {
            cut = true;
            break;
          }
          while (row.length < col) {
            row.add('');
          }
          row.add(_cell(c, words, dates, old));
        }
        rows.add(row);
      }
      final t = trimSheet(rows);
      if (t.isNotEmpty) out.add((s.at('name') ?? '', t));
    }
    return out.isEmpty ? const PeekNone(PeekFault.empty) : PeekSheets(out, cut: cut);
  }

  List<int> _dates() {
    final st = zip.xml('xl/styles.xml')?.rootElement;
    final own = {for (final f in st?.kid('numFmts')?.kids('numFmt') ?? const <XmlElement>[]) int.tryParse(f.at('numFmtId') ?? '') ?? -1: (f.at('formatCode') ?? '').replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), '').toLowerCase()};
    return [
      for (final x in st?.kid('cellXfs')?.kids('xf') ?? const <XmlElement>[])
        switch (int.tryParse(x.at('numFmtId') ?? '') ?? 0) {
          >= 14 && <= 17 => 1,
          >= 18 && <= 21 || >= 45 && <= 47 => 2,
          22 => 3,
          9 || 10 => 4,
          final k => switch (own[k]) {
              null => 0,
              final f => f.contains('%') ? 4 : (RegExp(r'[yd]').hasMatch(f) ? 1 : 0) | (RegExp(r'[hs]').hasMatch(f) ? 2 : 0),
            },
        },
    ];
  }

  static int? _col(String? ref) {
    final m = RegExp(r'^[A-Z]+').firstMatch(ref ?? '');
    if (m == null) return null;
    var n = 0;
    for (final c in m[0]!.codeUnits) {
      n = n * 26 + c - 64;
    }
    return n - 1;
  }

  static String _cell(XmlElement c, List<String> words, List<int> dates, bool old) {
    final v = c.kid('v')?.innerText ?? '';
    switch (c.at('t')) {
      case 's':
        return words.elementAtOrNull(int.tryParse(v) ?? words.length) ?? '';
      case 'inlineStr':
        return c.deep('t').map((t) => t.innerText).join();
      case 'b':
        return v == '1' ? '✓' : '–';
      case 'str' || 'e' || 'd':
        return v;
    }
    final n = double.tryParse(v);
    if (n == null) return v;
    final how = dates.elementAtOrNull(int.tryParse(c.at('s') ?? '') ?? dates.length) ?? 0;
    if (how == 0) return neatNumber(n);
    if (how == 4) return '${neatNumber(n * 100)} %';
    if (n < 0 || n > 2958466) return neatNumber(n);
    final d = DateTime.utc(old ? 1904 : 1899, old ? 1 : 12, old ? 1 : 30).add(Duration(seconds: (n * 86400).round()));
    String two(int x) => '$x'.padLeft(2, '0');
    return [if (how & 1 != 0) '${d.year}-${two(d.month)}-${two(d.day)}', if (how & 2 != 0) '${two(d.hour)}:${two(d.minute)}'].join(' ');
  }
}

String neatNumber(double n) {
  if (n == n.roundToDouble() && n.abs() < 1e15) return '${n.toInt()}';
  final s = n.toStringAsPrecision(12);
  return s.contains('e') || !s.contains('.') ? s : s.replaceFirst(RegExp(r'\.?0+$'), '');
}

List<List<String>> trimSheet(List<List<String>> rows) {
  var end = rows.length, start = 0;
  bool blank(List<String> r) => r.every((x) => x.trim().isEmpty);
  while (end > 0 && blank(rows[end - 1])) {
    end--;
  }
  while (start < end && blank(rows[start])) {
    start++;
  }
  final l = rows.sublist(start, end);
  var from = 1 << 20;
  for (final r in l) {
    final i = r.indexWhere((x) => x.trim().isNotEmpty);
    if (i >= 0) from = min(from, i);
  }
  return [
    for (final r in l)
      () {
        var z = r.length;
        while (z > from && r[z - 1].trim().isEmpty) {
          z--;
        }
        return from < z ? r.sublist(from, z) : const <String>[];
      }(),
  ];
}

typedef _Look = (bool bold, bool italic, bool under, bool struck);

class _Open {
  _Open(this.zip);
  final _Zip zip;
  final _styles = <String, _Look>{};
  final _parent = <String, String>{};
  final _lists = <String, Map<int, String?>>{};

  Peek read(bool sheet) {
    if (zip.xml('META-INF/manifest.xml')?.rootElement.deep('encryption-data').isNotEmpty ?? false) return const PeekNone(PeekFault.locked);
    final d = zip.xml('content.xml');
    final body = d?.rootElement.kid('body')?.childElements.firstOrNull;
    if (d == null || body == null) return const PeekNone(PeekFault.broken);
    if (sheet) return _sheets(body);
    for (final s in d.rootElement.kid('automatic-styles')?.childElements ?? const <XmlElement>[]) {
      final name = s.at('name');
      if (name == null) continue;
      if (s.name.local == 'list-style') {
        _lists[name] = {for (final l in s.childElements) int.tryParse(l.at('level') ?? '') ?? 1: l.name.local == 'list-level-style-number' ? (l.at('num-format') ?? '1') : null};
        continue;
      }
      if (s.at('parent-style-name') case final p?) _parent[name] = p;
      final t = s.kid('text-properties');
      if (t == null) continue;
      bool line(String a) => (t.at(a) ?? 'none') != 'none';
      _styles[name] = (t.at('font-weight') == 'bold', t.at('font-style') == 'italic', line('text-underline-style'), line('text-line-through-style'));
    }
    final out = <DocBlock>[];
    if (body.name.local == 'presentation') {
      var n = 0;
      for (final p in body.kids('page')) {
        out.add(DocBlock(DocKind.slide, [DocSpan('${++n}')]));
        for (final f in p.kids('frame')) {
          final from = out.length;
          for (final b in f.childElements) {
            b.name.local == 'table' ? _walk(f, out, 0, null) : _walk(b, out, 0, null);
          }
          if (f.at('class') != 'title') continue;
          for (var i = from; i < out.length; i++) {
            out[i] = DocBlock(DocKind.heading, out[i].spans, level: 2);
          }
        }
      }
      return out.length == n ? const PeekNone(PeekFault.empty) : PeekDoc(out);
    }
    _walk(body, out, 0, null);
    return out.isEmpty ? const PeekNone(PeekFault.empty) : PeekDoc(out.take(_maxBlocks).toList(), cut: out.length > _maxBlocks);
  }

  void _walk(XmlElement e, List<DocBlock> out, int depth, String? style) {
    for (final c in e.childElements) {
      if (out.length > _maxBlocks) return;
      switch (c.name.local) {
        case 'h':
          final s = _runs(c);
          if (!s.blank) out.add(DocBlock(DocKind.heading, s.list, level: (int.tryParse(c.at('outline-level') ?? '') ?? 1).clamp(1, 6)));
        case 'p':
          final s = _runs(c), named = c.at('style-name');
          if (!s.blank) out.add(DocBlock(named == 'Title' || _parent[named] == 'Title' ? DocKind.title : DocKind.text, s.list));
        case 'list':
          _list(c, out, depth, c.at('style-name') ?? style);
        case 'table':
          out.add(DocBlock(DocKind.table, const [], rows: [for (final r in c.deep('table-row')) [for (final t in r.kids('table-cell')) t.deep('p').map((p) => _runs(p).text).join('\n')]]));
        case 'section' || 'text-box' || 'index-body' || 'table-of-content':
          _walk(c, out, depth, style);
      }
    }
  }

  void _list(XmlElement l, List<DocBlock> out, int depth, String? style) {
    var n = 0;
    final how = _lists[style]?[depth + 1];
    for (final i in l.kids('list-item')) {
      n++;
      var first = true;
      for (final c in i.childElements) {
        if (c.name.local == 'list') {
          _list(c, out, depth + 1, c.at('style-name') ?? style);
        } else if (c.name.local == 'p' || c.name.local == 'h') {
          final s = _runs(c);
          if (s.blank) continue;
          out.add(DocBlock(DocKind.item, s.list, level: depth, marker: !first ? '' : (how == null || how.isEmpty ? '•' : _count(how, n))));
          first = false;
        }
      }
    }
  }

  _Spans _runs(XmlElement p) {
    final out = _Spans();
    void walk(XmlNode e, _Look f, String? href) {
      void put(String t) => out.add(DocSpan(t, bold: f.$1, italic: f.$2, under: f.$3 && href == null, struck: f.$4, href: href));
      for (final c in e.children) {
        if (c is XmlText) {
          put(c.value.replaceAll(RegExp(r'\s+'), ' '));
        } else if (c is XmlElement) {
          switch (c.name.local) {
            case 's':
              put(' ' * (int.tryParse(c.at('c') ?? '') ?? 1).clamp(1, 80));
            case 'tab':
              put('\t');
            case 'line-break':
              put('\n');
            case 'a':
              walk(c, f, c.at('href') ?? href);
            case 'span':
              final s = _styles[c.at('style-name')] ?? (false, false, false, false);
              walk(c, (f.$1 || s.$1, f.$2 || s.$2, f.$3 || s.$3, f.$4 || s.$4), href);
            case 'note' || 'annotation' || 'frame' || 'tracked-changes':
              break;
            default:
              walk(c, f, href);
          }
        }
      }
    }

    walk(p, _styles[p.at('style-name')] ?? (false, false, false, false), null);
    return out;
  }

  Peek _sheets(XmlElement body) {
    final out = <(String, List<List<String>>)>[];
    var cut = false;
    for (final t in body.kids('table').take(40)) {
      final rows = <List<String>>[];
      for (final r in t.deep('table-row')) {
        final row = <String>[];
        for (final c in r.childElements) {
          final v = c.kids('p').map((p) => p.innerText).join('\n'), n = int.tryParse(c.at('number-columns-repeated') ?? '') ?? 1;
          for (var i = 0; i < n && row.length < _maxCols; i++) {
            row.add(v);
          }
        }
        final n = int.tryParse(r.at('number-rows-repeated') ?? '') ?? 1, blank = row.every((x) => x.isEmpty);
        for (var i = 0; i < n && rows.length < _maxRows; i++) {
          rows.add(row);
        }
        if (rows.length >= _maxRows) {
          cut = cut || !blank;
          break;
        }
      }
      final l = trimSheet(rows);
      if (l.isNotEmpty) out.add((t.at('name') ?? '', l));
    }
    return out.isEmpty ? const PeekNone(PeekFault.empty) : PeekSheets(out, cut: cut);
  }
}

Peek _rtf(String s) {
  if (!s.startsWith(r'{\rtf')) return const PeekNone(PeekFault.broken);
  const skip = {'fonttbl', 'colortbl', 'stylesheet', 'info', 'pict', 'header', 'footer', 'headerl', 'headerr', 'footerl', 'footerr', 'object', 'themedata', 'datastore', 'listtable', 'listoverridetable', 'generator', 'fldinst', 'xe', 'latentstyles', 'rsidtbl'};
  const high = {0x80: '€', 0x82: '‚', 0x84: '„', 0x85: '…', 0x91: '‘', 0x92: '’', 0x93: '“', 0x94: '”', 0x95: '•', 0x96: '–', 0x97: '—', 0x99: '™'};
  final out = <DocBlock>[];
  var run = _Spans(), bold = false, italic = false, under = false, hush = false, uc = 1, eat = 0;
  final stack = <(bool, bool, bool, bool, int)>[];
  void put(String t) {
    if (hush) return;
    if (eat > 0) {
      eat--;
      return;
    }
    run.add(DocSpan(t, bold: bold, italic: italic, under: under));
  }

  void end() {
    if (hush) return;
    if (!run.blank) out.add(DocBlock(DocKind.text, run.list));
    run = _Spans();
  }

  final word = RegExp(r'\\([a-zA-Z]+)(-?\d+)? ?'), plain = RegExp(r'[^\\{}\r\n]+');
  for (var i = 0; i < s.length;) {
    if (out.length >= _maxBlocks) return PeekDoc(out, cut: true);
    final c = s[i];
    if (c == '{') {
      stack.add((bold, italic, under, hush, uc));
      i++;
    } else if (c == '}') {
      if (stack.isNotEmpty) (bold, italic, under, hush, uc) = stack.removeLast();
      i++;
    } else if (c == '\\' && i + 1 < s.length) {
      final n = s[i + 1];
      if (n == "'" && i + 3 < s.length) {
        final v = int.tryParse(s.substring(i + 2, i + 4), radix: 16) ?? 63;
        put(high[v] ?? String.fromCharCode(v));
        i += 4;
      } else if (n == '*') {
        hush = true;
        i += 2;
      } else if (n == '~') {
        put('\u00A0');
        i += 2;
      } else if (word.matchAsPrefix(s, i) case final m?) {
        final k = m[1]!, v = int.tryParse(m[2] ?? '');
        i = m.end;
        if (skip.contains(k)) {
          hush = true;
        } else if (k == 'par' || k == 'row') {
          end();
        } else if (k == 'line') {
          put('\n');
        } else if (k == 'tab' || k == 'cell') {
          put('\t');
        } else if (k == 'b') {
          bold = v != 0;
        } else if (k == 'i') {
          italic = v != 0;
        } else if (k == 'ul') {
          under = v != 0;
        } else if (k == 'ulnone') {
          under = false;
        } else if (k == 'plain') {
          bold = italic = under = false;
        } else if (k == 'uc') {
          uc = v ?? 1;
        } else if (k == 'u' && v != null) {
          put(String.fromCharCode(v < 0 ? v + 65536 : v));
          eat = uc;
        } else if (k == 'bin' && v != null) {
          i += max(0, v);
        }
      } else {
        if (const {'\\', '{', '}'}.contains(n)) put(n);
        i += 2;
      }
    } else if (c == '\n' || c == '\r' || c == '\\') {
      i++;
    } else {
      final m = plain.matchAsPrefix(s, i)!, k = min(eat, m[0]!.length);
      eat -= k;
      i = m.end;
      if (k < m[0]!.length) put(m[0]!.substring(k));
    }
  }
  end();
  return out.isEmpty ? const PeekNone(PeekFault.empty) : PeekDoc(out);
}

Peek _notebook(Uint8List b) {
  if (b.length > _maxPart) return const PeekNone(PeekFault.tooBig);
  final j = jsonDecode(decodeText(b)) as Map;
  String words(Object? v) => v is List ? v.join() : '${v ?? ''}';
  final lang = '${((j['metadata'] as Map?)?['kernelspec'] as Map?)?['language'] ?? 'python'}';
  final out = <String>[];
  for (final c in (j['cells'] as List).whereType<Map>()) {
    final src = words(c['source']);
    if (c['cell_type'] != 'code') {
      out.add(src);
      continue;
    }
    if (src.trim().isNotEmpty) out.add('```$lang\n$src\n```');
    for (final o in (c['outputs'] as List? ?? const []).whereType<Map>()) {
      final t = words(o['text'] ?? (o['data'] as Map?)?['text/plain'] ?? '').trimRight();
      if (t.isNotEmpty) out.add('```text\n${t.length > 4000 ? '${t.substring(0, 4000)}…' : t}\n```');
    }
  }
  final t = out.where((s) => s.trim().isNotEmpty).join('\n\n');
  return t.isEmpty ? const PeekNone(PeekFault.empty) : PeekText(t);
}
