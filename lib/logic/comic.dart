import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'epub.dart';

abstract interface class ByteSource {
  int get length;
  Uint8List read(int at, int count);

  Uint8List inflate(Uint8List packed, {int? most});
}

class ComicPage {
  const ComicPage({required this.name, required this.at, required this.packed, required this.size, this.squeezed = false, this.zip = true, this.w = 0, this.h = 0});
  final String name;
  final int at, packed, size;
  final bool squeezed, zip;
  final int w, h;

  ComicPage sized((int, int)? s) => ComicPage(name: name, at: at, packed: packed, size: size, squeezed: squeezed, zip: zip, w: s?.$1 ?? 0, h: s?.$2 ?? 0);
}

class Comic {
  const Comic({required this.pages, this.title = '', this.author = '', this.year = 0, this.rtl = false, this.toc = const []});
  final List<ComicPage> pages;
  final String title, author;
  final int year;
  final bool rtl;

  final List<(String, int)> toc;

  bool get strips => areStrips([for (final p in pages) if (p.w > 0) p.h / p.w]);
}

bool areStrips(List<double> tall) => tall.isNotEmpty && ([...tall]..sort())[tall.length ~/ 2] > 2.4;

const _maxPages = 6000, _maxPage = 80 << 20, _maxPixels = 160 * 1000 * 1000;

final _picture = RegExp(r'\.(jpe?g|png|webp|gif|bmp)$', caseSensitive: false);

int byNumber(String a, String b) {
  final cut = RegExp(r'\d+|\D+');
  final x = [for (final m in cut.allMatches(a.toLowerCase())) m[0]!], y = [for (final m in cut.allMatches(b.toLowerCase())) m[0]!];
  for (var i = 0; i < min(x.length, y.length); i++) {
    final n = BigInt.tryParse(x[i]), k = BigInt.tryParse(y[i]);
    final c = n != null && k != null ? n.compareTo(k) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length != y.length ? x.length - y.length : a.compareTo(b);
}

Comic scanComic(ByteSource s) {
  try {
    if (s.length < 8) throw const EpubError(EpubFault.broken);
    final h = s.read(0, 8);
    final rar = h[0] == 0x52 && h[1] == 0x61 && h[2] == 0x72 && h[3] == 0x21;
    if (!rar && (h[0] != 0x50 || h[1] != 0x4b)) throw const EpubError(EpubFault.broken);
    final all = rar ? (h[6] == 1 ? _rar5(s) : _rar4(s)) : zipFiles(s);
    final found = [for (final f in all) if (_picture.hasMatch(f.name) && !f.name.split('/').any((p) => p.startsWith('.') || p == '__MACOSX')) f]..sort((a, b) => byNumber(a.name, b.name));
    if (found.isEmpty) throw const EpubError(EpubFault.empty);
    if (found.length > _maxPages) throw const EpubError(EpubFault.tooBig);
    final pages = [
      for (final p in found) p.sized(_measure(s, p)),
    ];
    if (pages.every((p) => p.w == 0)) throw const EpubError(EpubFault.broken);
    return _dress(s, pages, all.where((f) => f.name.split('/').last.toLowerCase() == 'comicinfo.xml').firstOrNull);
  } on EpubError {
    rethrow;
  } catch (_) {
    throw const EpubError(EpubFault.broken);
  }
}

(int, int)? _measure(ByteSource s, ComicPage p) {
  try {
    (int, int)? ok((int, int)? z) => z == null || z.$1 < 1 || z.$2 < 1 || z.$1 * z.$2 > _maxPixels ? null : z;
    return ok(imageSize(comicBytes(s, p, most: 96 << 10)!)) ?? ok(imageSize(comicBytes(s, p)!));
  } catch (_) {
    return null;
  }
}

Uint8List? comicBytes(ByteSource s, ComicPage p, {int? most}) {
  if (p.size > _maxPage || p.packed > _maxPage) return null;
  var at = p.at;
  if (p.zip) {
    final h = s.read(at, 30);
    if (h.length < 30 || h[0] != 0x50 || h[1] != 0x4b) return null;
    at += 30 + (h[26] | h[27] << 8) + (h[28] | h[29] << 8);
  }
  final raw = s.read(at, most == null ? p.packed : min(p.packed, most));
  return p.squeezed ? s.inflate(raw, most: most ?? _maxPage) : raw;
}

Comic _dress(ByteSource s, List<ComicPage> pages, ComicPage? info) {
  final dirs = <(String, int)>[];
  var last = '';
  for (final (i, p) in pages.indexed) {
    final cut = p.name.lastIndexOf('/'), dir = cut < 0 ? '' : p.name.substring(0, cut);
    if (i > 0 && dir == last) continue;
    last = dir;
    dirs.add((dir.split('/').last.replaceAll('_', ' ').trim(), i));
  }
  var toc = dirs.length > 1 ? [for (final d in dirs) if (d.$1.isNotEmpty) d] : <(String, int)>[];
  MarkNode? x;
  try {
    if (info != null && info.size < 2 << 20) x = parseMarkup(utf8.decode(comicBytes(s, info)!, allowMalformed: true));
  } catch (_) {}
  String word(String t) => x?.all(t).firstOrNull?.words ?? '';
  final marks = [for (final p in x?.all('page') ?? const <MarkNode>[]) if (int.tryParse(p.attrs['image'] ?? '') case final i? when i < pages.length && (p.attrs['bookmark'] ?? '').trim().isNotEmpty) (p.attrs['bookmark']!.trim(), i)];
  if (marks.length > 1) toc = marks;
  final series = word('series'), number = word('number'), own = word('title');
  return Comic(
    pages: pages,
    title: series.isEmpty ? own : [series, if (number.isNotEmpty) number].join(' '),
    author: word('writer').isEmpty ? word('penciller') : word('writer'),
    year: int.tryParse(word('year')) ?? 0,
    rtl: word('manga').toLowerCase() == 'yesandrighttoleft',
    toc: toc,
  );
}

int _w(Uint8List b, int o) => b[o] | b[o + 1] << 8;
int _d(Uint8List b, int o) => b[o] | b[o + 1] << 8 | b[o + 2] << 16 | b[o + 3] << 24;

String _name(Uint8List b, bool utf) {
  String s;
  try {
    s = utf8.decode(b);
  } catch (_) {
    s = utf ? utf8.decode(b, allowMalformed: true) : latin1.decode(b);
  }
  return s.replaceAll('\\', '/');
}

List<ComicPage> zipFiles(ByteSource s) {
  final tail = min(s.length, 66000), end = s.read(s.length - tail, tail);
  var e = end.length - 22;
  while (e >= 0 && !(end[e] == 0x50 && end[e + 1] == 0x4b && end[e + 2] == 5 && end[e + 3] == 6)) {
    e--;
  }
  if (e < 0) throw const EpubError(EpubFault.broken);
  final size = _d(end, e + 12), at = _d(end, e + 16);
  if (at == 0xffffffff || size > 64 << 20) throw const EpubError(EpubFault.tooBig);
  if (at + size > s.length) throw const EpubError(EpubFault.broken);
  final d = s.read(at, size);
  final out = <ComicPage>[];
  var shut = false;
  for (var o = 0; o + 46 <= d.length && _d(d, o) == 0x02014b50;) {
    final flags = _w(d, o + 8), how = _w(d, o + 10), n = _w(d, o + 28);
    final name = _name(Uint8List.sublistView(d, o + 46, o + 46 + n), flags & 0x800 != 0);
    if (flags & 1 != 0) {
      shut = true;
    } else if (!name.endsWith('/') && (how == 0 || how == 8)) {
      out.add(ComicPage(name: name, at: _d(d, o + 42), packed: _d(d, o + 20), size: _d(d, o + 24), squeezed: how == 8));
    }
    o += 46 + n + _w(d, o + 30) + _w(d, o + 32);
  }
  if (out.isEmpty && shut) throw const EpubError(EpubFault.password);
  return out;
}

List<ComicPage> _checked(List<ComicPage> out, int squeezed) {
  if (squeezed > 0) throw const EpubError(EpubFault.packed);
  return out;
}

List<ComicPage> _rar4(ByteSource s) {
  final out = <ComicPage>[];
  var squeezed = 0;
  for (var o = 7; o + 7 <= s.length;) {
    final h = s.read(o, 7), type = h[2], flags = _w(h, 3), size = _w(h, 5);
    if (size < 7) break;
    if (type == 0x73 && flags & 0x80 != 0) throw const EpubError(EpubFault.password);
    var data = 0;
    if (type == 0x74 || type == 0x7a || flags & 0x8000 != 0) {
      final f = s.read(o, size);
      if (f.length < size || size < 11) break;
      data = _d(f, 7);
      if (type == 0x74) {
        final n = _w(f, 26), big = flags & 0x100 != 0, dir = flags & 0xe0 == 0xe0;
        if (big) data += _d(f, 32) << 32;
        final from = big ? 40 : 32, name = _name(Uint8List.sublistView(f, from, min(f.length, from + n)), false).split('\u0000').first;
        if (flags & 4 != 0) throw const EpubError(EpubFault.password);
        if (!dir) {
          if (f[25] == 0x30 && flags & 3 == 0) {
            out.add(ComicPage(name: name, at: o + size, packed: data, size: data, zip: false));
          } else if (_picture.hasMatch(name)) {
            squeezed++;
          }
        }
      }
    }
    if (type == 0x7b) break;
    o += size + data;
  }
  return _checked(out, squeezed);
}

List<ComicPage> _rar5(ByteSource s) {
  final out = <ComicPage>[];
  var squeezed = 0;
  for (var o = 8; o + 7 <= s.length;) {
    final h = s.read(o, 4096);
    var i = 4;
    int next() {
      var v = 0;
      for (var k = 0; k < 63; k += 7) {
        final c = h[i++];
        v |= (c & 0x7f) << k;
        if (c & 0x80 == 0) break;
      }
      return v;
    }

    final size = next(), body = i;
    if (size == 0) break;
    final type = next(), flags = next();
    if (flags & 1 != 0) next();
    final data = flags & 2 != 0 ? next() : 0;
    if (type == 4) throw const EpubError(EpubFault.password);
    if (type == 2) {
      final kind = next();
      next();
      next();
      if (kind & 2 != 0) i += 4;
      if (kind & 4 != 0) i += 4;
      final how = next();
      next();
      final n = next(), name = _name(Uint8List.sublistView(h, i, min(h.length, i + n)), true);
      if (kind & 1 == 0) {
        if ((how >> 7) & 7 == 0 && flags & 0x18 == 0) {
          out.add(ComicPage(name: name, at: o + body + size, packed: data, size: data, zip: false));
        } else if (_picture.hasMatch(name)) {
          squeezed++;
        }
      }
    }
    if (type == 5) break;
    o += body + size + data;
  }
  return _checked(out, squeezed);
}
