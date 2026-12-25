import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart' show XmlDefaultEntityMapping;

enum EpubFault { broken, drm, empty, tooBig, password, packed, kindle }

class EpubError implements Exception {
  const EpubError(this.fault);
  final EpubFault fault;

  @override
  String toString() => 'EpubError(${fault.name})';
}

enum BlockKind { heading, para, quote, item, pre, row, image, rule }

abstract final class Pen {
  static const bold = 1, italic = 2, code = 4, sup = 8, sub = 16, strike = 32;
}

class EpubSpan {
  const EpubSpan(this.start, this.end, this.flags, [this.href]);
  final int start;
  final int end;
  final int flags;
  final String? href;
}

class EpubBlock {
  const EpubBlock(this.kind, {this.text = '', this.spans = const [], this.level = 0, this.marker = '', this.align = 0, this.image, this.w = 0, this.h = 0, this.cells = const [], this.edge = 0});
  final BlockKind kind;
  final String text;
  final List<EpubSpan> spans;

  final int level;
  final String marker;

  final int align;
  final String? image;
  final int w;
  final int h;
  final List<String> cells;

  final int edge;

  int get weight => kind == BlockKind.image ? 300 : (kind == BlockKind.rule ? 1 : max(1, text.length));
}

class EpubChapter {
  const EpubChapter(this.title, this.block, this.depth);
  final String title;
  final int block;
  final int depth;
}

class EpubHit {
  const EpubHit(this.block, this.start, this.end, this.before, this.found, this.after);
  final int block;
  final int start;
  final int end;
  final String before;
  final String found;
  final String after;
}

class EpubBook {
  EpubBook({required this.title, required this.author, required this.language, required this.cover, required this.blocks, required this.sections, required this.toc, required this.images, required this.anchors, required this.notes, this.year = 0, this.away = const {}, this.rtl = false});
  final String title;
  final String author;
  final String language;
  final int year;
  final Uint8List? cover;
  final List<EpubBlock> blocks;

  final List<int> sections;
  final List<EpubChapter> toc;
  final Map<String, Uint8List> images;

  final Set<String> away;

  final bool rtl;
  final Map<String, int> anchors;
  final Map<String, String> notes;

  late final List<int> starts = () {
    final out = List<int>.filled(blocks.length + 1, 0);
    for (var i = 0; i < blocks.length; i++) {
      out[i + 1] = out[i] + blocks[i].weight;
    }
    return out;
  }();

  int get length => starts.last;

  late final bool comic = blocks.length > 3 && blocks.every((b) => b.kind == BlockKind.image);

  int get paperPages => max(1, (length / 1600).round());

  int offsetOf(int block, int char) {
    final b = block.clamp(0, blocks.length - 1);
    return starts[b] + char.clamp(0, blocks[b].weight);
  }

  (int, int) placeAt(int offset) {
    final o = offset.clamp(0, max(0, length - 1)).toInt();
    final b = lastAtOrBefore(starts, o).clamp(0, blocks.length - 1);
    return (b, blocks[b].text.isEmpty ? 0 : min(o - starts[b], blocks[b].text.length));
  }

  int sectionOf(int block) => max(0, lastAtOrBefore(sections, block));

  int sectionEnd(int section) => section + 1 < sections.length ? sections[section + 1] : blocks.length;

  int chapterOf(int block) {
    var at = -1;
    for (var i = 0; i < toc.length; i++) {
      if (toc[i].block <= block) at = i;
    }
    return at;
  }

  String chapterTitle(int block) {
    final i = chapterOf(block);
    return i < 0 ? '' : toc[i].title;
  }

  int chapterEnd(int block) {
    for (final c in toc) {
      if (c.block > block) return c.block;
    }
    return blocks.length;
  }

  List<EpubHit> find(String query, {int limit = 200}) {
    final q = foldText(query.trim());
    if (q.length < 2) return const [];
    final out = <EpubHit>[];
    for (var i = 0; i < blocks.length; i++) {
      final t = blocks[i].text;
      if (t.length < q.length) continue;
      final f = foldText(t);
      for (var at = f.indexOf(q); at >= 0; at = f.indexOf(q, at + q.length)) {
        final a = max(0, at - 42), z = min(t.length, at + q.length + 70);
        out.add(EpubHit(i, at, at + q.length, '${a > 0 ? '…' : ''}${t.substring(a, at)}', t.substring(at, at + q.length), '${t.substring(at + q.length, z)}${z < t.length ? '…' : ''}'));
        if (out.length >= limit) return out;
      }
    }
    return out;
  }
}

int lastAtOrBefore(List<int> l, int v) {
  var lo = 0, hi = l.length - 1, at = -1;
  while (lo <= hi) {
    final m = (lo + hi) >> 1;
    if (l[m] <= v) {
      at = m;
      lo = m + 1;
    } else {
      hi = m - 1;
    }
  }
  return at;
}

const _accents = {'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c', '’': '\'', '‘': '\'', '“': '"', '”': '"', '\u00a0': ' ', '\n': ' '};

String foldText(String s) {
  final low = s.toLowerCase();
  final src = low.length == s.length ? low : s;
  final b = StringBuffer();
  for (var i = 0; i < src.length; i++) {
    b.write(_accents[src[i]] ?? src[i]);
  }
  return b.toString();
}

const _maxText = 30 << 20, _maxImage = 24 << 20, _maxImages = 220 << 20, _maxFiles = 20000, _longPara = 6000;

EpubBook parseEpub(Uint8List bytes, {int? keep}) => _parse(() => _Epub(bytes, keep));

EpubBook parseParts(Map<String, Uint8List> files) => _parse(() => _Epub.parts(files));

EpubBook _parse(_Epub Function() open) {
  try {
    return open().read();
  } on EpubError {
    rethrow;
  } catch (_) {
    throw const EpubError(EpubFault.broken);
  }
}

class _Style {
  int on = 0;
  int off = 0;
  int? align;
  bool hidden = false;
  double size = 1;
}

class _Epub {
  _Epub.parts(Map<String, Uint8List> files) : keep = null {
    files.forEach((n, b) => _put(n, ArchiveFile.bytes(n, b)));
  }

  _Epub(Uint8List bytes, this.keep) {
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4b) throw const EpubError(EpubFault.broken);
    final zip = ZipDecoder().decodeBytes(bytes);
    if (zip.files.length > _maxFiles) throw const EpubError(EpubFault.tooBig);
    for (final f in zip.files) {
      if (!f.isFile) continue;
      _put(f.name.replaceAll('\\', '/'), f);
    }
    if (_files.isEmpty) throw const EpubError(EpubFault.broken);
  }

  void _put(String n, ArchiveFile f) {
    _files[n] = f;
    _loose.putIfAbsent(n.toLowerCase(), () => n);
    _byName.putIfAbsent(n.split('/').last.toLowerCase(), () => n);
  }

  final int? keep;
  final _away = <String>{};

  final _breaks = <int>{};

  final _files = <String, ArchiveFile>{};
  final _loose = <String, String>{};
  final _byName = <String, String>{};
  final _css = <String, _Style>{};
  final _blocks = <EpubBlock>[];
  final _sections = <int>[];
  final _images = <String, Uint8List>{};
  final _sizes = <String, (int, int)>{};
  final _anchors = <String, int>{};
  final _notes = <String, String>{};
  int _textLeft = _maxText;
  int _imagesLeft = _maxImages;
  int _kept = 0;

  String? _find(String path) => _files.containsKey(path) ? path : (_loose[path.toLowerCase()] ?? _byName[path.split('/').last.toLowerCase()]);

  Uint8List? _raw(String path, int cap) {
    final f = _files[path];
    if (f == null || f.size > cap) return null;
    try {
      final b = f.readBytes();
      return b == null || b.isEmpty ? null : b;
    } catch (_) {
      return null;
    }
  }

  String? _text(String path) {
    final f = _files[path];
    if (f == null) return null;
    if (f.size > _textLeft) throw const EpubError(EpubFault.tooBig);
    final b = _raw(path, _textLeft);
    if (b == null) return null;
    _textLeft -= b.length;
    return decodeText(b);
  }

  static String _dir(String p) => p.contains('/') ? p.substring(0, p.lastIndexOf('/') + 1) : '';

  static String _join(String base, String href) {
    var h = href;
    try {
      h = Uri.decodeFull(href);
    } catch (_) {}
    h = h.replaceAll('\\', '/');
    final out = <String>[];
    for (final s in (h.startsWith('/') ? h.substring(1) : '$base$h').split('/')) {
      if (s == '..') {
        if (out.isNotEmpty) out.removeLast();
      } else if (s != '.' && s.isNotEmpty) {
        out.add(s);
      }
    }
    return out.join('/');
  }

  void _checkLock() {
    final p = _find('META-INF/encryption.xml');
    if (p == null || !p.toLowerCase().contains('meta-inf')) return;
    final root = parseMarkup(_text(p) ?? '');
    for (final e in root.all('encrypteddata')) {
      final how = e.all('encryptionmethod').firstOrNull?.attrs['algorithm'] ?? '';
      if (!how.contains('idpf.org/2008/embedding') && !how.contains('ns.adobe.com/pdf/enc')) throw const EpubError(EpubFault.drm);
    }
  }

  String _package() {
    final c = _find('META-INF/container.xml');
    if (c != null) {
      for (final r in parseMarkup(_text(c) ?? '').all('rootfile')) {
        final p = _find(_join('', r.attrs['full-path'] ?? ''));
        if (p != null && p.isNotEmpty) return p;
      }
    }
    final any = _files.keys.where((k) => k.toLowerCase().endsWith('.opf')).firstOrNull;
    if (any == null) throw const EpubError(EpubFault.broken);
    return any;
  }

  EpubBook read() {
    _checkLock();
    final opf = _package();
    final base = _dir(opf);
    final root = parseMarkup(_text(opf) ?? '');

    String meta(String tag) => root.all(tag).map((e) => e.words).firstWhere((s) => s.isNotEmpty, orElse: () => '');
    final writers = [for (final e in root.all('creator')) if (e.words.isNotEmpty && const {'', 'aut'}.contains(e.attrs['role'] ?? '')) e.words];
    if (writers.isEmpty) writers.addAll([for (final e in root.all('creator')) if (e.words.isNotEmpty) e.words].take(1));

    final items = <String, ({String path, String type, String props})>{};
    for (final i in root.all('item')) {
      final id = i.attrs['id'] ?? '', href = i.attrs['href'] ?? '';
      final path = href.isEmpty ? null : _find(_join(base, href.split('#').first));
      if (path != null) items[id] = (path: path, type: i.attrs['media-type'] ?? '', props: i.attrs['properties'] ?? '');
    }
    bool isPage(String type, String path) => type.contains('html') || RegExp(r'\.x?html?$', caseSensitive: false).hasMatch(path);

    final spine = <String>[], later = <String>[];
    for (final r in root.all('itemref')) {
      final i = items[r.attrs['idref']];
      if (i == null || !isPage(i.type, i.path)) continue;
      (r.attrs['linear'] == 'no' ? later : spine).add(i.path);
    }
    if (spine.isEmpty) spine.addAll([for (final i in items.values) if (isPage(i.type, i.path)) i.path]);
    if (spine.isEmpty) spine.addAll((_files.keys.where((k) => isPage('', k)).toList()..sort()));

    for (final i in items.values) {
      if (i.type == 'text/css' || i.path.toLowerCase().endsWith('.css')) _readCss(_raw(i.path, 2 << 20));
    }

    for (final p in {...spine, ...later}) {
      final t = _text(p);
      if (t == null) continue;
      final from = _blocks.length;
      _anchors[p] = from;
      _Walk(this, p).run(parseMarkup(t));
      if (_blocks.length > from) _sections.add(from);
    }
    if (_blocks.isEmpty) throw const EpubError(EpubFault.empty);
    for (final k in _anchors.keys.toList()) {
      if (_anchors[k]! >= _blocks.length) _anchors[k] = _blocks.length - 1;
    }

    final toc = _toc(root, items, base);
    _splitLong(toc);

    return EpubBook(
      title: meta('title'),
      author: writers.take(3).join(', '),
      language: meta('language'),
      year: int.tryParse(RegExp(r'\d{4}').firstMatch(meta('date'))?.group(0) ?? '') ?? 0,
      cover: _cover(root, items, base, spine),
      blocks: _blocks,
      sections: _sections,
      toc: toc,
      images: _images,
      away: _away,
      rtl: root.all('spine').firstOrNull?.attrs['page-progression-direction'] == 'rtl',
      anchors: _anchors,
      notes: _notes,
    );
  }

  void _splitLong(List<EpubChapter> toc) {
    final heads = {for (final c in toc) c.block};
    final all = {..._sections, for (final b in _breaks) if (b > 0 && b < _blocks.length) b}.toList()..sort();
    _sections
      ..clear()
      ..addAll(all);
    final out = <int>[];
    for (var s = 0; s < _sections.length; s++) {
      final end = s + 1 < _sections.length ? _sections[s + 1] : _blocks.length;
      out.add(_sections[s]);
      var n = 0;
      for (var i = _sections[s]; i < end; i++) {
        final b = _blocks[i];
        final title = heads.contains(i) || (b.kind == BlockKind.heading && b.level <= 2);
        if (i > out.last && ((title && n > 6000) || n > 50000)) {
          out.add(i);
          n = 0;
        }
        n += b.weight;
      }
    }
    _sections
      ..clear()
      ..addAll(out);
  }

  List<EpubChapter> _toc(MarkNode root, Map<String, ({String path, String type, String props})> items, String base) {
    final out = <EpubChapter>[];
    void add(String title, String file, String href, int depth) {
      final t = title.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (t.isEmpty || href.isEmpty) return;
      final cut = href.indexOf('#');
      final path = _find(_join(_dir(file), cut < 0 ? href : href.substring(0, cut))) ?? (cut == 0 ? file : '');
      final at = (cut < 0 ? null : _anchors['$path#${_id(href.substring(cut + 1))}']) ?? _anchors[path];
      if (at != null) out.add(EpubChapter(t, at, min(depth, 4)));
    }

    final nav = items.values.where((i) => i.props.split(' ').contains('nav')).firstOrNull;
    if (nav != null) {
      final all = parseMarkup(_text(nav.path) ?? '').all('nav').toList();
      final n = all.where((e) => (e.attrs['type'] ?? '').contains('toc')).firstOrNull ?? all.firstOrNull;
      void list(MarkNode ol, int depth) {
        for (final li in ol.kids.where((k) => k.tag == 'li')) {
          final a = li.kids.where((k) => k.tag == 'a' || k.tag == 'span').firstOrNull ?? li.all('a').firstOrNull;
          if (a != null) add(a.words, nav.path, a.attrs['href'] ?? '', depth);
          for (final sub in li.kids.where((k) => k.tag == 'ol' || k.tag == 'ul')) {
            list(sub, depth + 1);
          }
        }
      }

      final ol = n?.all('ol').firstOrNull ?? n?.all('ul').firstOrNull;
      if (ol != null) list(ol, 0);
    }
    if (out.isEmpty) {
      final id = root.all('spine').firstOrNull?.attrs['toc'];
      final ncx = items[id]?.path ?? items.values.where((i) => i.type.contains('ncx') || i.path.toLowerCase().endsWith('.ncx')).firstOrNull?.path ?? _files.keys.where((k) => k.toLowerCase().endsWith('.ncx')).firstOrNull;
      if (ncx != null) {
        void point(MarkNode p, int depth) {
          final label = p.kids.where((k) => k.tag == 'navlabel').firstOrNull;
          final src = p.kids.where((k) => k.tag == 'content').firstOrNull?.attrs['src'] ?? '';
          add(label?.words ?? '', ncx, src, depth);
          for (final k in p.kids.where((k) => k.tag == 'navpoint')) {
            point(k, depth + 1);
          }
        }

        for (final p in parseMarkup(_text(ncx) ?? '').all('navmap').expand((m) => m.kids).where((k) => k.tag == 'navpoint')) {
          point(p, 0);
        }
      }
    }
    if (out.isEmpty) {
      final heads = [for (final (i, b) in _blocks.indexed) if (b.kind == BlockKind.heading && b.text.isNotEmpty) (i, b)];
      final top = heads.fold(6, (a, h) => min(a, h.$2.level));
      for (final (i, b) in heads) {
        if (b.level <= top + 1) out.add(EpubChapter(b.text.replaceAll('\n', ' '), i, b.level - top));
      }
    }
    final order = [for (final (i, c) in out.indexed) (i, c)]..sort((a, b) => a.$2.block != b.$2.block ? a.$2.block - b.$2.block : a.$1 - b.$1);
    return [for (final (_, c) in order) c];
  }

  Uint8List? _cover(MarkNode root, Map<String, ({String path, String type, String props})> items, String base, List<String> spine) {
    Uint8List? take(String? path) {
      if (path == null) return null;
      final b = _images[path] ?? _raw(path, _maxImage);
      return b != null && imageSize(b) != null ? b : null;
    }

    final byProp = items.values.where((i) => i.props.split(' ').contains('cover-image')).firstOrNull;
    final id = root.all('meta').where((m) => m.attrs['name']?.toLowerCase() == 'cover').firstOrNull?.attrs['content'];
    final named = items.entries.where((e) => e.value.type.startsWith('image/') && (e.key.toLowerCase().contains('cover') || e.value.path.split('/').last.toLowerCase().contains('cover'))).firstOrNull;
    final byMeta = items[id]?.path ?? (id == null || !id.contains('.') ? null : _find(_join(base, id)));
    return take(byProp?.path) ?? take(byMeta) ?? take(named?.value.path) ?? take(_blocks.take(3).where((b) => b.kind == BlockKind.image && b.h >= b.w).firstOrNull?.image);
  }

  void _readCss(Uint8List? b) {
    if (b == null || _css.length > 5000) return;
    final src = decodeText(b).replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
    for (final m in RegExp(r'([^{}@;]+)\{([^{}]*)\}').allMatches(src)) {
      final keys = [for (final s in m[1]!.split(',')) if (RegExp(r'^\w*(\.[\w-]+)?$').hasMatch(s.trim()) && s.trim().isNotEmpty) s.trim()];
      if (keys.isEmpty) continue;
      final rule = {for (final d in m[2]!.toLowerCase().split(';')) if (d.contains(':')) d.substring(0, d.indexOf(':')).trim(): d.substring(d.indexOf(':') + 1).replaceAll('!important', '').trim()};
      for (final k in keys) {
        _styleFrom(rule, _css.putIfAbsent(k.startsWith('.') ? k : k.replaceFirstMapped(RegExp(r'^\w+'), (t) => t[0]!.toLowerCase()), _Style.new));
      }
    }
  }

  static void _styleFrom(Map<String, String> r, _Style s) {
    void flag(int f, bool? on) {
      if (on == null) return;
      s.on = on ? s.on | f : s.on & ~f;
      s.off = on ? s.off & ~f : s.off | f;
    }

    flag(Pen.italic, switch (r['font-style']) { 'italic' || 'oblique' => true, 'normal' => false, _ => null });
    final w = r['font-weight'];
    if (w != null) flag(Pen.bold, w.startsWith('bold') || (int.tryParse(w) ?? 0) >= 600);
    s.align = switch (r['text-align']) { 'center' => 1, 'right' || 'end' => 2, 'left' || 'justify' || 'start' => 0, _ => s.align };
    if (r['display'] == 'none' || r['visibility'] == 'hidden') s.hidden = true;
    final m = RegExp(r'^([\d.]+)(em|rem|%)$').firstMatch(r['font-size'] ?? '');
    if (m != null) s.size = (double.tryParse(m[1]!) ?? 1) / (m[2] == '%' ? 100 : 1);
  }

  _Style _look(MarkNode e) {
    final out = _Style();
    void add(_Style? s) {
      if (s == null) return;
      out.on = (out.on | s.on) & ~s.off;
      out.off = (out.off | s.off) & ~s.on;
      out.align = s.align ?? out.align;
      out.hidden |= s.hidden;
      if (s.size != 1) out.size = s.size;
    }

    add(_css[e.tag]);
    for (final c in (e.attrs['class'] ?? '').split(' ')) {
      if (c.isEmpty) continue;
      add(_css['.$c']);
      add(_css['${e.tag}.$c']);
    }
    out.align ??= switch (e.attrs['align']) { 'center' => 1, 'right' => 2, _ => null };
    final own = e.attrs['style'];
    if (own != null) {
      final s = _Style();
      _styleFrom({for (final d in own.toLowerCase().split(';')) if (d.contains(':')) d.substring(0, d.indexOf(':')).trim(): d.substring(d.indexOf(':') + 1).trim()}, s);
      add(s);
    }
    return out;
  }

  static String _id(String s) {
    try {
      return Uri.decodeComponent(s);
    } catch (_) {
      return s;
    }
  }

  (int, int)? _image(String path) {
    final known = _sizes[path];
    if (known != null) return known;
    final b = _raw(path, keep == null ? min(_maxImage, _imagesLeft) : _maxImage);
    final size = b == null ? null : imageSize(b);
    if (size == null) return null;
    if (keep != null && _kept + b!.length > keep!) {
      _away.add(path);
    } else {
      _imagesLeft -= b!.length;
      _kept += b.length;
      _images[path] = b;
    }
    return _sizes[path] = size;
  }
}

class _Ctx {
  const _Ctx({this.flags = 0, this.href, this.align = 0, this.quote = 0, this.list = 0, this.head = 0, this.pre = false});
  final int flags;
  final String? href;
  final int align;
  final int quote;
  final int list;
  final int head;
  final bool pre;

  _Ctx but({int? flags, String? href, int? align, int? quote, int? list, int? head, bool? pre}) =>
      _Ctx(flags: flags ?? this.flags, href: href ?? this.href, align: align ?? this.align, quote: quote ?? this.quote, list: list ?? this.list, head: head ?? this.head, pre: pre ?? this.pre);
}

const _blockTags = {'p', 'div', 'section', 'article', 'header', 'footer', 'main', 'aside', 'figure', 'figcaption', 'blockquote', 'ul', 'ol', 'li', 'dl', 'dt', 'dd', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'pre', 'hr', 'table', 'tr', 'td', 'th', 'caption', 'address', 'center', 'body', 'html', 'nav', 'details', 'summary', 'form'};
const _skipTags = {'head', 'script', 'style', 'template', 'title', 'audio', 'video', 'iframe', 'object', 'math', 'rp', 'rt'};

class _Walk {
  _Walk(this.e, this.file);
  final _Epub e;
  final String file;

  final _buf = StringBuffer();
  final _spans = <EpubSpan>[];
  bool _space = false;
  String _marker = '';

  void run(MarkNode root) {
    _go(root, const _Ctx(), 0);
    _flush(const _Ctx());
  }

  void _put(String raw, _Ctx c) {
    if (raw.isEmpty) return;
    var s = raw;
    if (!c.pre) {
      s = raw.replaceAll(RegExp(r'[ \t\r\n\f]+'), ' ').replaceAll('\u00ad', '');
      final bare = _buf.isEmpty || _space;
      if (bare && s.startsWith(' ')) s = s.substring(1);
      if (s.isEmpty) return;
      _space = s.endsWith(' ');
    }
    final from = _buf.length;
    _buf.write(s);
    if (c.flags == 0 && c.href == null) return;
    final last = _spans.lastOrNull;
    if (last != null && last.end == from && last.flags == c.flags && last.href == c.href) _spans.removeLast();
    _spans.add(EpubSpan(last != null && last.end == from && last.flags == c.flags && last.href == c.href ? last.start : from, _buf.length, c.flags, c.href));
  }

  void _flush(_Ctx c, {bool title = false}) {
    var t = _buf.toString();
    _buf.clear();
    final spans = List.of(_spans);
    _spans.clear();
    _space = false;
    if (t.trim().isEmpty) return;
    t = c.pre ? t.replaceAll('\t', '    ').trimRight() : t.trimRight();
    while (t.startsWith('\n')) {
      t = t.substring(1);
      for (var i = 0; i < spans.length; i++) {
        spans[i] = EpubSpan(max(0, spans[i].start - 1), spans[i].end - 1, spans[i].flags, spans[i].href);
      }
    }
    if (!c.pre && c.head == 0 && RegExp(r'^[\s*•·⁂~#_—–-]{1,14}$').hasMatch(t)) {
      e._blocks.add(const EpubBlock(BlockKind.rule));
      return;
    }
    final head = c.head > 0 ? c.head : (title && t.length < 120 ? 2 : 0);
    final kind = c.pre ? BlockKind.pre : (head > 0 ? BlockKind.heading : (c.list > 0 ? BlockKind.item : (c.quote > 0 ? BlockKind.quote : BlockKind.para)));
    final level = head > 0 ? head : (c.list > 0 ? c.list : c.quote);
    for (var from = 0; from < t.length;) {
      var to = t.length;
      if (to - from > _longPara) {
        final cut = t.lastIndexOf(' ', from + _longPara);
        to = cut > from ? cut + 1 : from + _longPara;
      }
      e._blocks.add(EpubBlock(
        kind,
        text: t.substring(from, to),
        spans: [
          for (final s in spans)
            if (s.end > from && s.start < to && min(s.end, to) > max(s.start, from)) EpubSpan(max(s.start, from) - from, min(s.end, to) - from, s.flags, s.href),
        ],
        level: level,
        marker: from == 0 ? _marker : '',
        align: c.align,
      ));
      from = to;
    }
    _marker = '';
  }

  void _mark(MarkNode n) {
    final id = n.attrs['id'] ?? (n.tag == 'a' ? n.attrs['name'] : null);
    if (id != null) e._anchors.putIfAbsent('$file#$id', () => e._blocks.length);
  }

  static String _join(String a, String b) => _Epub._join(a, b);

  String? _link(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (RegExp(r'^(https?|mailto):', caseSensitive: false).hasMatch(raw)) return raw;
    if (RegExp(r'^[a-z][a-z\d+.-]*:', caseSensitive: false).hasMatch(raw)) return null;
    final cut = raw.indexOf('#');
    final path = cut == 0 ? file : e._find(_join(_Epub._dir(file), cut < 0 ? raw : raw.substring(0, cut)));
    if (path == null) return null;
    return cut < 0 ? path : '$path#${_Epub._id(raw.substring(cut + 1))}';
  }

  void _picture(MarkNode n, _Ctx c) {
    final src = n.attrs['src'] ?? n.attrs['href'] ?? '';
    final alt = (n.attrs['alt'] ?? '').trim();
    if (src.startsWith('data:') || src.isEmpty) return;
    final path = e._find(_join(_Epub._dir(file), src));
    final size = path == null ? null : e._image(path);
    if (size == null) {
      if (alt.isNotEmpty) _put(alt, c);
      return;
    }
    if (size.$2 < 40 && _buf.isNotEmpty) {
      if (alt.isNotEmpty) _put(alt, c);
      return;
    }
    if (size.$1 < 3 || size.$2 < 3) return;
    _flush(c);
    e._blocks.add(EpubBlock(BlockKind.image, image: path, w: size.$1, h: size.$2, marker: alt));
  }

  void _table(MarkNode n, _Ctx c, int deep) {
    final rows = [
      for (final r in n.all('tr'))
        [for (final k in r.kids) if (k.tag == 'td' || k.tag == 'th') k],
    ]..removeWhere((r) => r.isEmpty);
    final grid = rows.any((r) => r.length > 1) && !rows.any((r) => r.any((k) => k.all('table').isNotEmpty || k.all('img').isNotEmpty));
    if (!grid) {
      for (final k in rows.expand((r) => r)) {
        _go(k, c, deep + 1);
        _flush(c);
      }
      return;
    }
    for (final cap in n.all('caption')) {
      _go(cap, c.but(align: 1, flags: c.flags | Pen.italic), deep + 1);
      _flush(c.but(align: 1));
    }
    final wide = min(8, rows.fold(1, (a, r) => max(a, r.length)));
    for (final (i, r) in rows.indexed) {
      final cells = [for (var k = 0; k < wide; k++) k < r.length ? _cut(r[k].words, 900) : ''];
      if (cells.every((s) => s.isEmpty)) continue;
      e._blocks.add(EpubBlock(BlockKind.row, text: cells.join('\t'), cells: cells, level: r.every((k) => k.tag == 'th') ? 1 : 0, edge: (i == 0 ? 1 : 0) | (i == rows.length - 1 ? 2 : 0)));
    }
  }

  static String _cut(String s, int n) => s.length <= n ? s : '${s.substring(0, n)}…';

  static String _count(int n, String type) {
    if (type == 'a' || type == 'A') {
      final s = String.fromCharCode(97 + (n - 1) % 26);
      return '${type == 'a' ? s : s.toUpperCase()}.';
    }
    if ((type == 'i' || type == 'I') && n < 4000) {
      var left = n;
      final b = StringBuffer();
      for (final (v, s) in const [(1000, 'm'), (900, 'cm'), (500, 'd'), (400, 'cd'), (100, 'c'), (90, 'xc'), (50, 'l'), (40, 'xl'), (10, 'x'), (9, 'ix'), (5, 'v'), (4, 'iv'), (1, 'i')]) {
        while (left >= v) {
          b.write(s);
          left -= v;
        }
      }
      return '${type == 'i' ? b : b.toString().toUpperCase()}.';
    }
    return '$n.';
  }

  void _go(MarkNode n, _Ctx c, int deep) {
    if (n.tag.isEmpty) {
      for (final k in n.kids) {
        _node(k, c, deep);
      }
      return;
    }
    _node(n, c, deep);
  }

  void _node(MarkNode n, _Ctx c, int deep) {
    if (n.tag == '#') return _put(n.text, c);
    final t = n.tag;
    if (_skipTags.contains(t)) return;
    if (deep > 180) return _put(n.words, c);
    final look = e._look(n);
    if (look.hidden || n.attrs.containsKey('hidden')) return;
    final block = _blockTags.contains(t);
    if (block) _flush(c);
    _mark(n);

    final type = n.attrs['type'] ?? '';
    if ((t == 'aside' || t == 'li' || t == 'div') && RegExp(r'\b(footnote|rearnote|endnote)\b').hasMatch(type) && n.attrs['id'] != null) {
      e._notes['$file#${n.attrs['id']}'] = n.words.replaceAll(RegExp(r'\s*[↩↑⏎]\s*$'), '');
      if (t == 'aside') return;
    }

    var flags = c.flags | switch (t) {
      'b' || 'strong' || 'th' || 'dt' => Pen.bold,
      'i' || 'em' || 'cite' || 'dfn' || 'var' => Pen.italic,
      'code' || 'kbd' || 'samp' || 'tt' => Pen.code,
      'sup' => Pen.sup,
      'sub' => Pen.sub,
      's' || 'del' || 'strike' => Pen.strike,
      _ => 0,
    };
    flags = (flags | look.on) & ~look.off;
    var next = c.but(flags: flags, align: block ? (look.align ?? (t == 'center' ? 1 : c.align)) : c.align);

    switch (t) {
      case 'br':
        if (_buf.isNotEmpty) {
          _buf.write('\n');
          _space = true;
        }
        return;
      case 'hr':
        e._blocks.add(const EpubBlock(BlockKind.rule));
        return;
      case 'pagebreak':
        _flush(c);
        e._breaks.add(e._blocks.length);
        return;
      case 'img' || 'image':
        return _picture(n, c);
      case 'table':
        return _table(n, next, deep);
      case 'a':
        final to = _link(n.attrs['href']);
        next = next.but(href: to);
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        next = next.but(head: int.parse(t[1]), flags: flags & ~Pen.bold);
      case 'blockquote' || 'dd':
        next = next.but(quote: min(3, c.quote + 1));
      case 'pre':
        next = next.but(pre: true);
      case 'ul' || 'ol':
        next = next.but(list: min(4, c.list + 1));
        var i = int.tryParse(n.attrs['start'] ?? '') ?? 1;
        for (final k in n.kids) {
          if (k.tag == 'li') {
            _flush(next);
            i = int.tryParse(k.attrs['value'] ?? '') ?? i;
            _marker = t == 'ul' ? '•' : _count(max(1, i), n.attrs['type'] ?? '1');
            i++;
          }
          _node(k, next, deep + 1);
        }
        _flush(next);
        _marker = '';
        return;
    }
    for (final k in n.kids) {
      _node(k, next, deep + 1);
    }
    if (block) _flush(next, title: look.size >= 1.35 && (t == 'p' || t == 'div'));
  }
}

class MarkNode {
  MarkNode(this.tag, [this.attrs = const {}]);
  final String tag;
  final Map<String, String> attrs;
  final kids = <MarkNode>[];
  String text = '';

  Iterable<MarkNode> all(String t) sync* {
    final stack = [...kids.reversed];
    while (stack.isNotEmpty) {
      final n = stack.removeLast();
      if (n.tag == t) yield n;
      stack.addAll(n.kids.reversed);
    }
  }

  String get words {
    final b = StringBuffer();
    final stack = [this];
    while (stack.isNotEmpty) {
      final n = stack.removeLast();
      if (n.tag == '#') b.write(n.text);
      if (n.tag == 'br' || n.tag == 'p' || n.tag == 'li') b.write(' ');
      if (n.tag != 'script' && n.tag != 'style') stack.addAll(n.kids.reversed);
    }
    return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

const _names = XmlDefaultEntityMapping.html5();

String decodeEntities(String s) {
  if (!s.contains('&')) return s;
  return s.replaceAllMapped(RegExp(r'&(#[xX]?[0-9a-fA-F]{1,7}|[a-zA-Z][a-zA-Z0-9]{1,31});?'), (m) {
    try {
      return _names.decodeEntity(m[1]!) ?? m[0]!;
    } catch (_) {
      return m[0]!;
    }
  });
}

const _void = {'br', 'hr', 'img', 'link', 'input', 'col', 'wbr', 'source', 'area', 'base'};
const _heads = {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};
const _closesP = {'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'blockquote', 'table', 'section', 'hr', 'pre'};

final _attr = RegExp(r'''([^\s=/>"']+)(?:\s*=\s*("[^"]*"|'[^']*'|[^\s>]+))?''');

String _local(String n) => n.substring(n.lastIndexOf(':') + 1).toLowerCase();

MarkNode parseMarkup(String src) {
  final root = MarkNode('');
  final stack = [root];
  var i = 0;

  void text(String s, {bool raw = false}) {
    if (s.isEmpty) return;
    stack.last.kids.add(MarkNode('#')..text = raw ? s : decodeEntities(s));
  }

  while (i < src.length) {
    final lt = src.indexOf('<', i);
    if (lt < 0) {
      text(src.substring(i));
      break;
    }
    if (lt > i) text(src.substring(i, lt));
    if (src.startsWith('<!--', lt)) {
      final z = src.indexOf('-->', lt + 4);
      i = z < 0 ? src.length : z + 3;
      continue;
    }
    if (src.startsWith('<![CDATA[', lt)) {
      final z = src.indexOf(']]>', lt + 9);
      text(src.substring(lt + 9, z < 0 ? src.length : z), raw: true);
      i = z < 0 ? src.length : z + 3;
      continue;
    }
    if (src.startsWith('<!', lt) || src.startsWith('<?', lt)) {
      var z = src.indexOf('>', lt);
      final open = src.indexOf('[', lt);
      if (open >= 0 && z >= 0 && open < z) z = src.indexOf(']>', open) < 0 ? z : src.indexOf(']>', open) + 1;
      i = z < 0 ? src.length : z + 1;
      continue;
    }
    if (lt + 1 >= src.length || !RegExp(r'[a-zA-Z/_]').hasMatch(src[lt + 1])) {
      text('<');
      i = lt + 1;
      continue;
    }
    var gt = lt + 1;
    String? q;
    for (; gt < src.length; gt++) {
      final ch = src[gt];
      if (q != null) {
        if (ch == q) q = null;
      } else if ((ch == '"' || ch == '\'') && src[gt - 1] == '=' || (ch == '"' && RegExp(r'=\s*$').hasMatch(src.substring(max(lt, gt - 4), gt)))) {
        q = ch;
      } else if (ch == '>') {
        break;
      }
    }
    if (gt >= src.length) {
      gt = src.indexOf('>', lt);
      if (gt < 0) break;
    }
    var body = src.substring(lt + 1, gt);
    i = gt + 1;
    if (body.startsWith('/')) {
      final name = _local(body.substring(1).trim());
      for (var k = stack.length - 1; k > 0; k--) {
        if (stack[k].tag == name) {
          stack.removeRange(k, stack.length);
          break;
        }
      }
      continue;
    }
    final self = body.endsWith('/');
    if (self) body = body.substring(0, body.length - 1);
    final cut = body.indexOf(RegExp(r'[\s/]'));
    final name = _local(cut < 0 ? body : body.substring(0, cut));
    final attrs = <String, String>{};
    if (cut >= 0) {
      for (final m in _attr.allMatches(body, cut)) {
        final v = m[2] ?? '';
        attrs.putIfAbsent(_local(m[1]!), () => decodeEntities(v.length > 1 && (v[0] == '"' || v[0] == '\'') ? v.substring(1, v.length - 1) : v));
      }
    }
    if (stack.last.tag == 'p' && _closesP.contains(name)) stack.removeLast();
    if (_heads.contains(stack.last.tag) && (name == 'p' || _heads.contains(name))) stack.removeLast();
    if (name == 'li' && stack.last.tag == 'li') stack.removeLast();
    final n = MarkNode(name, attrs);
    stack.last.kids.add(n);
    if (self || _void.contains(name)) continue;
    if (name == 'script' || name == 'style') {
      final z = src.toLowerCase().indexOf('</$name', i);
      final end = z < 0 ? -1 : src.indexOf('>', z);
      i = end < 0 ? src.length : end + 1;
      continue;
    }
    if (stack.length < 400) stack.add(n);
  }
  return root;
}

const _win1252 = [0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F, 0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178];

const _win1251 = [
  0x402, 0x403, 0x201A, 0x453, 0x201E, 0x2026, 0x2020, 0x2021, 0x20AC, 0x2030, 0x409, 0x2039, 0x40A, 0x40C, 0x40B, 0x40F, //
  0x452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x98, 0x2122, 0x459, 0x203A, 0x45A, 0x45C, 0x45B, 0x45F,
  0xA0, 0x40E, 0x45E, 0x408, 0xA4, 0x490, 0xA6, 0xA7, 0x401, 0xA9, 0x404, 0xAB, 0xAC, 0xAD, 0xAE, 0x407,
  0xB0, 0xB1, 0x406, 0x456, 0x491, 0xB5, 0xB6, 0xB7, 0x451, 0x2116, 0x454, 0xBB, 0x458, 0x405, 0x455, 0x457,
];

String decodeLoose(Uint8List b) {
  if (b.length > 1 && b[0] >= 0xfe) return decodeText(b);
  try {
    final t = utf8.decode(b);
    return t.startsWith('\uFEFF') ? t.substring(1) : t;
  } catch (_) {
    return String.fromCharCodes([for (final c in b) c >= 0x80 && c < 0xa0 ? _win1252[c - 0x80] : c]);
  }
}

String decodeText(Uint8List b) {
  if (b.length > 2 && b[0] == 0xef && b[1] == 0xbb && b[2] == 0xbf) return utf8.decode(Uint8List.sublistView(b, 3), allowMalformed: true);
  if (b.length > 1 && ((b[0] == 0xff && b[1] == 0xfe) || (b[0] == 0xfe && b[1] == 0xff))) {
    final d = ByteData.sublistView(b), e = b[0] == 0xff ? Endian.little : Endian.big;
    return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) d.getUint16(i, e)]);
  }
  final head = latin1.decode(Uint8List.sublistView(b, 0, min(b.length, 400))).toLowerCase();
  if (RegExp(r'''(encoding|charset)\s*=\s*["']?\s*(windows-1251|cp1251)''').hasMatch(head)) {
    return String.fromCharCodes([for (final c in b) c < 0x80 ? c : (c >= 0xc0 ? c + 0x350 : _win1251[c - 0x80])]);
  }
  if (RegExp(r'''(encoding|charset)\s*=\s*["']?\s*(iso-8859-1|latin-?1|windows-1252|cp1252)''').hasMatch(head)) {
    return String.fromCharCodes([for (final c in b) c >= 0x80 && c < 0xa0 ? _win1252[c - 0x80] : c]);
  }
  return utf8.decode(b, allowMalformed: true);
}

(int, int)? imageSize(Uint8List b) {
  try {
    final d = ByteData.sublistView(b);
    if (b[0] == 0x89 && b[1] == 0x50) return (d.getUint32(16), d.getUint32(20));
    if (b[0] == 0x47 && b[1] == 0x49) return (d.getUint16(6, Endian.little), d.getUint16(8, Endian.little));
    if (b[0] == 0x42 && b[1] == 0x4d) return (d.getInt32(18, Endian.little), d.getInt32(22, Endian.little).abs());
    if (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57) {
      final kind = String.fromCharCodes(b.sublist(12, 16));
      if (kind == 'VP8X') return (1 + b[24] + (b[25] << 8) + (b[26] << 16), 1 + b[27] + (b[28] << 8) + (b[29] << 16));
      if (kind == 'VP8L') {
        final v = d.getUint32(21, Endian.little);
        return ((v & 0x3fff) + 1, ((v >> 14) & 0x3fff) + 1);
      }
      return (d.getUint16(26, Endian.little) & 0x3fff, d.getUint16(28, Endian.little) & 0x3fff);
    }
    if (b[0] == 0xff && b[1] == 0xd8) {
      var i = 2;
      while (i + 9 < b.length) {
        if (b[i] != 0xff) {
          i++;
          continue;
        }
        final m = b[i + 1];
        if (m >= 0xc0 && m <= 0xcf && m != 0xc4 && m != 0xc8 && m != 0xcc) return (d.getUint16(i + 7), d.getUint16(i + 5));
        if (m == 0xff || m == 0x01 || (m >= 0xd0 && m <= 0xd9)) {
          i += m == 0xff ? 1 : 2;
          continue;
        }
        i += 2 + d.getUint16(i + 2);
      }
    }
  } catch (_) {}
  return null;
}
