import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:markdown/markdown.dart' as md;

import 'epub.dart';
import 'mobi.dart';

const bookExts = ['fb2.zip', 'epub', 'pdf', 'mobi', 'azw3', 'azw', 'fb2', 'cbz', 'cbr', 'txt', 'md', 'markdown'];

const bookPickExts = ['epub', 'pdf', 'mobi', 'azw3', 'azw', 'fb2', 'zip', 'cbz', 'cbr', 'txt', 'md', 'markdown'];

String bookExt(String name) {
  final n = name.toLowerCase();
  return bookExts.where((e) => n.endsWith('.$e')).firstOrNull ?? '';
}

bool isComicName(String name) => const {'cbz', 'cbr'}.contains(bookExt(name));

String formatName(String name) => switch (bookExt(name)) {
      'azw' || 'azw3' || 'mobi' => 'Kindle',
      'fb2.zip' => 'FB2',
      'md' || 'markdown' => 'Markdown',
      '' => '',
      final e => e.toUpperCase(),
    };

const _maxPlain = 30 << 20, _maxFb2 = 120 << 20;

EpubBook parseBook(Uint8List b, String name, {int? keep}) {
  bool has(int at, String s) {
    if (b.length < at + s.length) return false;
    for (var i = 0; i < s.length; i++) {
      if (b[at + i] != s.codeUnitAt(i)) return false;
    }
    return true;
  }

  if (b.isEmpty) throw const EpubError(EpubFault.empty);
  if (has(60, 'BOOKMOBI')) return parseMobi(b);
  if (has(1, 'DRMION')) throw const EpubError(EpubFault.drm);
  if (has(0, 'TPZ') || has(0, 'CONT') || has(60, 'TEXtREAd')) throw const EpubError(EpubFault.kindle);
  final ext = bookExt(name);
  if (has(0, 'PK')) {
    if (ext == 'fb2.zip' || ext == 'fb2') return parseFb2(_onlyFb2(b));
    return parseEpub(b, keep: keep);
  }
  if (ext == 'fb2' || ext == 'fb2.zip') return parseFb2(b);
  if (ext == 'txt') return parseText(b, name);
  if (ext == 'md' || ext == 'markdown') return parseMarkdown(b, name);
  throw const EpubError(EpubFault.broken);
}

Uint8List _onlyFb2(Uint8List b) {
  try {
    for (final f in ZipDecoder().decodeBytes(b).files) {
      if (!f.isFile || !f.name.toLowerCase().endsWith('.fb2')) continue;
      if (f.size > _maxFb2) throw const EpubError(EpubFault.tooBig);
      return f.readBytes() ?? (throw const EpubError(EpubFault.broken));
    }
  } on EpubError {
    rethrow;
  } catch (_) {}
  throw const EpubError(EpubFault.broken);
}

String esc(String s) => const HtmlEscape(HtmlEscapeMode.attribute).convert(s);

Uint8List _utf(String s) => utf8.encode(s);

Map<String, Uint8List> bookParts({required String title, String author = '', String language = '', String date = '', required List<String> pages, List<(String, String, int)> toc = const [], Map<String, Uint8List> images = const {}, String? cover, bool rtl = false, String css = ''}) => {
      'book.opf': _utf('<package><metadata><title>${esc(title)}</title>${author.isEmpty ? '' : '<creator>${esc(author)}</creator>'}<language>${esc(language)}</language><date>${esc(date)}</date></metadata><manifest>'
          '${[for (var i = 0; i < pages.length; i++) '<item id="p$i" href="p$i.xhtml" media-type="application/xhtml+xml"/>'].join()}'
          '${[for (final n in images.keys) '<item id="${esc(n)}" href="${esc(n)}" media-type="image/*"${n == cover ? ' properties="cover-image"' : ''}/>'].join()}'
          '${css.isEmpty ? '' : '<item id="css" href="s.css" media-type="text/css"/>'}${toc.isEmpty ? '' : '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>'}'
          '</manifest><spine${rtl ? ' page-progression-direction="rtl"' : ''}>${[for (var i = 0; i < pages.length; i++) '<itemref idref="p$i"/>'].join()}</spine></package>'),
      if (toc.isNotEmpty) 'nav.xhtml': _utf('<nav type="toc">${_nest(toc)}</nav>'),
      if (css.isNotEmpty) 's.css': _utf(css),
      for (final (i, p) in pages.indexed) 'p$i.xhtml': _utf('\uFEFF<html><body>$p</body></html>'),
      ...images,
    };

String _nest(List<(String, String, int)> toc) {
  final b = StringBuffer('<ol>');
  var deep = 0, open = false;
  for (final (t, to, d) in toc) {
    final want = min(d, open ? deep + 1 : 0);
    if (want > deep) {
      b.write('<ol>');
      deep++;
    } else {
      if (open) b.write('</li>');
      while (deep > want) {
        b.write('</ol></li>');
        deep--;
      }
    }
    b.write('<li><a href="${esc(to)}">${esc(t)}</a>');
    open = true;
  }
  while (deep-- > 0) {
    b.write('</li></ol>');
  }
  return '$b${open ? '</li>' : ''}</ol>';
}

String bareName(String name) {
  final n = name.split(RegExp(r'[\\/]')).last, e = bookExt(n);
  return e.isEmpty ? n : n.substring(0, n.length - e.length - 1);
}


final _chapter = RegExp(r'^(cap[ií]tulo|chapter|parte|part|libro|book|acto|act|escena|scene|secci[oó]n|section|canto|volumen|volume|tomo|chapitre|capitolo|kapitel)\s+([\divxlc]+|[a-záéíóúñü-]+)\b.{0,80}$', caseSensitive: false);
final _alone = RegExp(r'^(pr[oó]logo|ep[ií]logo|prefacio|introducci[oó]n|dedicatoria|agradecimientos|prologue|epilogue|preface|introduction|foreword|afterword|contents|[ivxlc]{1,7}\.?|\d{1,3}\.?)$', caseSensitive: false);

EpubBook parseText(Uint8List bytes, String name) {
  if (bytes.length > _maxPlain) throw const EpubError(EpubFault.tooBig);
  final t = decodeLoose(bytes).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (_binary(t)) throw const EpubError(EpubFault.broken);
  final lines = t.split('\n');
  final full = lines.where((l) => l.trim().isNotEmpty).length;
  if (full == 0) throw const EpubError(EpubFault.empty);
  final loose = full > 3 && (lines.length - full) < full * .04;
  final hard = !loose && lines.where((l) => l.length > 40 && l.length < 90).length > full * .4;
  final out = StringBuffer();
  void para(List<String> l) {
    if (l.isEmpty) return;
    final one = l.map((s) => s.trim()).join(' ');
    if (l.length <= 2 && one.length < 90 && (_chapter.hasMatch(one) || (l.length == 1 && _alone.hasMatch(one)))) {
      out.write('<h2>${esc(one)}</h2>');
      return;
    }
    final verse = l.length > 1 && (!hard || l.take(l.length - 1).every((s) => s.trim().length < 48));
    out.write('<p>${verse ? l.map((s) => esc(s.trim())).join('<br/>') : esc(one)}</p>');
  }

  var run = <String>[];
  for (final l in lines) {
    if (l.trim().isEmpty) {
      para(run);
      run = [];
    } else if (loose) {
      para([l]);
    } else {
      run.add(l);
    }
  }
  para(run);
  return parseParts(bookParts(title: '', pages: ['$out']));
}

bool _binary(String t) {
  var odd = 0;
  final n = min(t.length, 4000);
  for (var i = 0; i < n; i++) {
    final c = t.codeUnitAt(i);
    if (c == 0xfffd || (c < 32 && c != 9 && c != 10 && c != 12)) odd++;
  }
  return odd > n * .05;
}

EpubBook parseMarkdown(Uint8List bytes, String name) {
  if (bytes.length > _maxPlain) throw const EpubError(EpubFault.tooBig);
  var t = decodeLoose(bytes).replaceAll('\r\n', '\n');
  var title = '', author = '';
  final head = RegExp(r'^---\n(.*?)\n(?:---|\.\.\.)\n', dotAll: true).firstMatch(t);
  if (head != null) {
    String take(String k) => RegExp('^$k:\\s*(.+)\$', multiLine: true, caseSensitive: false).firstMatch(head[1]!)?[1]?.replaceAll(RegExp(r'''^["']|["']$'''), '').trim() ?? '';
    title = take('title');
    author = take('author');
    t = t.substring(head.end);
  }
  if (_binary(t)) throw const EpubError(EpubFault.broken);
  return parseParts(bookParts(title: title, author: author, pages: [md.markdownToHtml(t, extensionSet: md.ExtensionSet.gitHubWeb)]));
}


EpubBook parseFb2(Uint8List bytes) {
  if (bytes.length > _maxFb2) throw const EpubError(EpubFault.tooBig);
  final src = decodeText(bytes).replaceAll(RegExp(r'<style(?=[\s>])'), '<span').replaceAll('</style>', '</span>');
  final root = parseMarkup(src).all('fictionbook').firstOrNull;
  if (root == null) throw const EpubError(EpubFault.broken);
  final info = root.all('title-info').firstOrNull ?? MarkNode('');
  String word(MarkNode n, String tag) => n.all(tag).firstOrNull?.words ?? '';
  final images = <String, Uint8List>{};
  for (final b in root.kids.where((k) => k.tag == 'binary')) {
    final id = b.attrs['id'] ?? '';
    if (id.isEmpty) continue;
    try {
      final raw = base64Decode(b.kids.map((k) => k.text).join().replaceAll(RegExp(r'\s+'), ''));
      if (imageSize(raw) != null) images['img/$id'] = raw;
    } catch (_) {}
  }
  final cover = (info.all('coverpage').firstOrNull?.all('image').firstOrNull?.attrs['href'] ?? '').replaceFirst('#', 'img/');
  final toc = <(String, String, int)>[];
  final pages = <String>[], notes = StringBuffer();
  var made = 0;

  void kids(MarkNode n, StringBuffer o, int deep, {bool note = false}) {
    for (final k in n.kids) {
      final id = k.attrs['id'] == null ? '' : ' id="${esc(k.attrs['id']!)}"';
      void wrap(String tag, [String more = '']) {
        o.write('<$tag$id$more>');
        kids(k, o, deep, note: note);
        o.write('</$tag>');
      }

      if (k.tag == '#') {
        o.write(esc(k.text));
        continue;
      }
      switch (k.tag) {
        case 'section':
          if (note && k.attrs['id'] != null) {
            final title = k.kids.where((x) => x.tag == 'title').firstOrNull;
            if (title != null) k.kids.remove(title);
            o.write('<aside type="footnote"$id>');
            kids(k, o, deep + 1, note: true);
            o.write('</aside>');
          } else {
            if (deep == 0) o.write('<pagebreak/>');
            o.write('<div$id>');
            kids(k, o, deep + 1, note: note);
            o.write('</div>');
          }
        case 'title':
          final t = k.words, at = 't${made++}';
          if (t.isEmpty) break;
          final h = min(deep + 1, 5);
          if (!note) toc.add((t, 'p0.xhtml#$at', max(0, deep - 1)));
          o.write('<h$h id="$at">');
          for (final (i, p) in k.kids.where((x) => x.tag == 'p').indexed) {
            if (i > 0) o.write('<br/>');
            kids(p, o, deep);
          }
          o.write('</h$h>');
        case 'subtitle':
          wrap('h5', ' align="center"');
        case 'epigraph' || 'cite' || 'annotation':
          wrap('blockquote');
        case 'poem' || 'date':
          wrap('div');
        case 'stanza':
          String line(MarkNode x) {
            final b = StringBuffer();
            kids(x, b, deep);
            return '$b';
          }
          final v = [for (final x in k.kids.where((x) => x.tag == 'v')) line(x)];
          o.write('<blockquote><p>${v.join('<br/>')}</p></blockquote>');
        case 'text-author':
          o.write('<p align="right"><i>');
          kids(k, o, deep);
          o.write('</i></p>');
        case 'empty-line':
          break;
        case 'image':
          o.write('<img src="img/${esc((k.attrs['href'] ?? '').replaceFirst('#', ''))}" alt="${esc(k.attrs['alt'] ?? '')}"/>');
        case 'emphasis':
          wrap('em');
        case 'strikethrough':
          wrap('s');
        case 'a':
          final note = k.attrs['type'] == 'note';
          o.write('<a href="${esc(k.attrs['href'] ?? '')}"${note ? ' type="noteref"' : ''}>${note ? '<sup>' : ''}');
          kids(k, o, deep);
          o.write('${note ? '</sup>' : ''}</a>');
        case 'p' || 'strong' || 'sup' || 'sub' || 'code' || 'span' || 'table' || 'tr' || 'td' || 'th':
          wrap(k.tag);
        default:
          kids(k, o, deep, note: note);
      }
    }
  }

  final bodies = root.kids.where((k) => k.tag == 'body').toList();
  for (final (i, b) in bodies.indexed) {
    final side = i > 0 && RegExp('note|comment|прим').hasMatch((b.attrs['name'] ?? '').toLowerCase());
    if (side) {
      kids(b..kids.removeWhere((k) => k.tag == 'title'), notes, 0, note: true);
    } else {
      final o = StringBuffer();
      kids(b, o, 0);
      pages.add('$o');
    }
  }
  if (pages.isEmpty) throw const EpubError(EpubFault.empty);
  final who = [
    for (final a in info.kids.where((k) => k.tag == 'author'))
      [word(a, 'first-name'), word(a, 'middle-name'), word(a, 'last-name')].where((s) => s.isNotEmpty).join(' ').ifEmpty(word(a, 'nickname')),
  ].where((s) => s.isNotEmpty);
  return parseParts(bookParts(
    title: word(info, 'book-title'),
    author: who.take(3).join(', '),
    language: word(info, 'lang'),
    date: word(info, 'date'),
    pages: ['${pages.join('<pagebreak/>')}$notes'],
    toc: toc,
    images: images,
    cover: cover,
  ));
}

extension _Empty on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
