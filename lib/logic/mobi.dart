import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'book_formats.dart' show bookParts;
import 'epub.dart';

EpubBook parseMobi(Uint8List bytes) {
  try {
    return _Mobi(bytes).read();
  } on EpubError {
    rethrow;
  } catch (_) {
    throw const EpubError(EpubFault.broken);
  }
}

const _none = 0xffffffff, _maxText = 30 << 20, _maxImages = 220 << 20;

class _Head {
  _Head(this.at, this.d) : length = d.length > 24 && _ascii(d, 16, 4) == 'MOBI' ? _u32(d, 20) : 0;

  final int at;
  final Uint8List d;
  final int length;

  int u32(int o) => o + 4 <= min(d.length, 16 + length) ? _u32(d, o) : _none;
  int get packing => _u16(d, 0);
  int get size => _u32(d, 4);
  int get chunks => _u16(d, 8);
  int get lock => _u16(d, 12);
  int get version => u32(36);
  bool get utf => u32(28) == 65001;
  int get firstImage => u32(108);
  int get tails => length >= 228 && d.length > 243 ? _u16(d, 242) : 0;

  late final Map<int, List<Uint8List>> extra = () {
    final out = <int, List<Uint8List>>{};
    if (length == 0 || u32(128) & 0x40 == 0) return out;
    var o = 16 + length;
    if (o + 12 > d.length || _ascii(d, o, 4) != 'EXTH') return out;
    final n = _u32(d, o + 8);
    o += 12;
    for (var i = 0; i < n && o + 8 <= d.length; i++) {
      final t = _u32(d, o), l = _u32(d, o + 4);
      if (l < 8 || o + l > d.length) break;
      (out[t] ??= []).add(Uint8List.sublistView(d, o + 8, o + l));
      o += l;
    }
    return out;
  }();

  String text(Uint8List b) => utf ? utf8.decode(b, allowMalformed: true) : decodeLoose(b);
  String word(int t) => (extra[t] ?? const []).map(text).join(', ').trim();
  int number(int t) => switch (extra[t]?.firstOrNull) { final b? when b.length == 4 => _u32(b, 0), _ => _none };

  String get title {
    final better = word(503);
    if (better.isNotEmpty) return better;
    final a = u32(84), n = u32(88);
    return a == _none || n == _none || a + n > d.length ? '' : text(Uint8List.sublistView(d, a, a + n)).trim();
  }
}

int _u16(Uint8List b, int o) => (b[o] << 8) | b[o + 1];
int _u32(Uint8List b, int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
String _ascii(Uint8List b, int o, int n) => o + n > b.length ? '' : String.fromCharCodes(b, o, o + n);

typedef _Row = ({String name, Map<int, List<int>> tags});

class _Mobi {
  _Mobi(this.b) {
    final n = _u16(b, 76);
    for (var i = 0; i < n; i++) {
      final o = _u32(b, 78 + i * 8);
      if (o > b.length || (_at.isNotEmpty && o < _at.last)) throw const EpubError(EpubFault.broken);
      _at.add(o);
    }
    if (_at.isEmpty) throw const EpubError(EpubFault.broken);
    _at.add(b.length);
  }

  final Uint8List b;
  final _at = <int>[];

  int get _count => _at.length - 1;
  Uint8List _rec(int i) => i < 0 || i >= _count ? Uint8List(0) : Uint8List.sublistView(b, _at[i], _at[i + 1]);

  EpubBook read() {
    final old = _Head(0, _rec(0));
    if (old.lock != 0) throw const EpubError(EpubFault.drm);
    var h = old;
    final twin = old.number(121);
    if (old.version != 8 && twin != _none && twin > 0 && twin < _count && _ascii(_rec(twin - 1), 0, 8) == 'BOUNDARY') {
      final k = _Head(twin, _rec(twin));
      if (k.length > 0 && k.version == 8) h = k;
    }
    if (h.lock != 0) throw const EpubError(EpubFault.drm);
    if (h.size > _maxText) throw const EpubError(EpubFault.tooBig);
    final raw = _text(h);
    if (raw.isEmpty) throw const EpubError(EpubFault.empty);

    final first = old.firstImage == _none ? h.firstImage : old.firstImage;
    final images = <String, Uint8List>{};
    var room = _maxImages;
    if (first != _none) {
      for (var i = first; i < _count; i++) {
        final r = _rec(i);
        if (_ascii(r, 0, 8) == 'BOUNDARY') break;
        if (r.length < 32 || r.length > room || imageSize(r) == null) continue;
        room -= r.length;
        images['img/${i - first + 1}'] = r;
      }
    }
    final cover = h.number(201) == _none ? null : 'img/${h.number(201) + 1}';
    final (pages, toc, css) = h.version == 8 ? _modern(h, raw) : _classic(h, raw);
    final right = h.word(527).toLowerCase() == 'rtl';
    return parseParts(bookParts(
      title: h.title.isEmpty ? old.title : h.title,
      author: h.word(100),
      language: h.word(524),
      date: h.word(106),
      pages: pages,
      toc: toc,
      css: css,
      images: images,
      cover: images.containsKey(cover) ? cover : null,
      rtl: right,
    ));
  }


  Uint8List _text(_Head h) {
    final out = BytesBuilder(copy: false);
    final huff = h.packing == 17480 ? _Huff(_rec(h.at + h.u32(112)), [for (var i = 1; i < h.u32(116); i++) _rec(h.at + h.u32(112) + i)]) : null;
    if (huff == null && h.packing != 1 && h.packing != 2) throw const EpubError(EpubFault.kindle);
    for (var i = 1; i <= h.chunks; i++) {
      var r = _rec(h.at + i);
      r = Uint8List.sublistView(r, 0, max(0, r.length - _tail(r, h.tails)));
      out.add(huff != null ? huff.unpack(r) : (h.packing == 2 ? unpackPalm(r) : r));
      if (out.length > _maxText) throw const EpubError(EpubFault.tooBig);
    }
    final all = out.takeBytes();
    return h.size > 0 && h.size < all.length ? Uint8List.sublistView(all, 0, h.size) : all;
  }

  static int _tail(Uint8List r, int flags) {
    var cut = 0;
    for (var f = flags >> 1; f != 0; f >>= 1) {
      if (f & 1 == 0) continue;
      var v = 0;
      for (var i = max(0, r.length - cut - 4); i < r.length - cut; i++) {
        if (r[i] & 0x80 != 0) v = 0;
        v = (v << 7) | (r[i] & 0x7f);
      }
      cut += v;
    }
    if (flags & 1 != 0 && r.length > cut) cut += (r[r.length - cut - 1] & 3) + 1;
    return min(cut, r.length);
  }


  static (int, int) _num(Uint8List d, int o) {
    var v = 0;
    for (var i = o; i < d.length; i++) {
      v = (v << 7) | (d[i] & 0x7f);
      if (d[i] & 0x80 != 0) return (v, i + 1);
    }
    return (v, d.length);
  }

  (List<_Row>, Map<int, String>) _index(_Head h, int o) {
    final rows = <_Row>[], words = <int, String>{};
    final i = h.u32(o);
    if (i == _none || i == 0) return (rows, words);
    final at = h.at + i, main = _rec(at);
    if (_ascii(main, 0, 4) != 'INDX') return (rows, words);
    final parts = _u32(main, 24), said = _u32(main, 52), tagx = _u32(main, 4);
    if (_ascii(main, tagx, 4) != 'TAGX') return (rows, words);
    final end = _u32(main, tagx + 4), bytes = _u32(main, tagx + 8);
    final tags = [for (var k = tagx + 12; k + 4 <= tagx + end; k += 4) (main[k], main[k + 1], main[k + 2], main[k + 3])];
    for (var p = 1; p <= parts; p++) {
      final d = _rec(at + p);
      if (_ascii(d, 0, 4) != 'INDX') break;
      final idxt = _u32(d, 20), n = _u32(d, 24);
      final starts = [for (var k = 0; k < n; k++) _u16(d, idxt + 4 + k * 2), idxt];
      for (var k = 0; k < n; k++) {
        final from = starts[k], len = d[from];
        rows.add((name: _ascii(d, from + 1, len), tags: _tags(Uint8List.sublistView(d, 0, starts[k + 1]), from + 1 + len, bytes, tags)));
      }
    }
    for (var c = 0; c < said; c++) {
      final d = _rec(at + parts + 1 + c);
      for (var o = 0; o < d.length;) {
        final (n, from) = _num(d, o);
        if (n == 0 || from + n > d.length) break;
        words[(c << 16) + o] = h.text(Uint8List.sublistView(d, from, from + n));
        o = from + n;
      }
    }
    return (rows, words);
  }

  static Map<int, List<int>> _tags(Uint8List d, int at, int bytes, List<(int, int, int, int)> table) {
    final want = <(int, int?, int?, int)>[];
    var ctl = 0, o = at + bytes;
    for (final (tag, each, mask, stop) in table) {
      if (stop == 1) {
        ctl++;
        continue;
      }
      var v = d[at + ctl] & mask, m = mask;
      if (v == 0) continue;
      final several = m & (m - 1) != 0;
      if (v == mask && several) {
        final (n, next) = _num(d, o);
        o = next;
        want.add((tag, null, n, each));
      } else {
        while (m & 1 == 0) {
          m >>= 1;
          v >>= 1;
        }
        want.add((tag, v, null, each));
      }
    }
    final out = <int, List<int>>{};
    for (final (tag, count, size, each) in want) {
      final l = <int>[], end = size == null ? null : o + size;
      while (o < d.length && (end == null ? l.length < count! * each : o < end)) {
        final (v, next) = _num(d, o);
        l.add(v);
        o = next;
      }
      out[tag] = l;
    }
    return out;
  }


  (List<String>, List<(String, String, int)>, String) _classic(_Head h, Uint8List raw) {
    final src = latin1.decode(raw);
    final (rows, words) = _index(h, 244);
    final link = RegExp(r'''\bfilepos\s*=\s*["']?(\d+)["']?''', caseSensitive: false);
    final spots = {for (final m in link.allMatches(src)) int.parse(m[1]!), for (final r in rows) ...?r.tags[1]?.take(1)};
    var t = _pin(src, 0, spots);
    t = t.replaceAllMapped(link, (m) => 'href="#at${int.parse(m[1]!)}"');
    t = t.replaceAllMapped(RegExp(r'''\b(?:hi|lo)?recindex\s*=\s*["']?(\d+)["']?''', caseSensitive: false), (m) => 'src="img/${int.parse(m[1]!)}"');
    t = t.replaceAll(RegExp(r'</?mbp:pagebreak[^>]*>', caseSensitive: false), '<pagebreak/>');
    final toc = [for (final r in rows) if (r.tags[1]?.firstOrNull case final at?) (words[r.tags[3]?.firstOrNull] ?? '', 'p0.xhtml#at$at', r.tags[4]?.firstOrNull ?? 0)];
    return ([h.text(latin1.encode(t))], toc, '');
  }

  static String _pin(String src, int base, Iterable<int> spots) {
    final sorted = spots.where((p) => p >= base && p <= base + src.length).toList()..sort();
    if (sorted.isEmpty) return src;
    final out = StringBuffer();
    var from = 0;
    for (final p in sorted) {
      var at = p - base;
      final open = at == 0 ? -1 : src.lastIndexOf('<', at - 1), shut = at == 0 ? -1 : src.lastIndexOf('>', at - 1);
      if (open > shut) at = open;
      if (at < from) at = from;
      out
        ..write(src.substring(from, at))
        ..write('<a id="at$p"></a>');
      from = at;
    }
    out.write(src.substring(from));
    return '$out';
  }


  static int _b32(String s) => int.tryParse(s, radix: 32) ?? 0;

  (List<String>, List<(String, String, int)>, String) _modern(_Head h, Uint8List raw) {
    var flows = [raw];
    final fdst = h.u32(192);
    if (fdst != _none) {
      final d = _rec(h.at + fdst);
      if (_ascii(d, 0, 4) == 'FDST') {
        final n = _u32(d, 8), all = [for (var i = 0; i < n && 20 + i * 8 <= d.length; i++) (_u32(d, 12 + i * 8), _u32(d, 16 + i * 8))];
        final good = [for (final (a, z) in all) if (a <= z && z <= raw.length) Uint8List.sublistView(raw, a, z)];
        if (good.isNotEmpty) flows = good;
      }
    }
    final text = latin1.decode(flows.first);
    final (bones, _) = _index(h, 252);
    final (bits, _) = _index(h, 248);
    final (rows, words) = _index(h, 244);

    final whole = <(int, String)>[];
    var f = 0;
    for (final s in bones) {
      final pos = s.tags[6]![0], len = s.tags[6]![1];
      final page = StringBuffer();
      var skin = text.substring(pos, pos + len), base = pos + len;
      var done = 0, put = 0;
      for (var i = 0; i < (s.tags[1]?.firstOrNull ?? 0) && f < bits.length; i++, f++) {
        final to = int.parse(bits[f].name) - pos, n = bits[f].tags[6]![1];
        final cut = to - put;
        if (cut < done || cut > skin.length) {
          final so = '$page${skin.substring(done)}';
          skin = so.substring(0, to.clamp(0, so.length)) + text.substring(base, base + n) + so.substring(to.clamp(0, so.length));
          page.clear();
          done = put = 0;
        } else {
          page
            ..write(skin.substring(done, cut))
            ..write(text.substring(base, base + n));
          done = cut;
          put += n;
        }
        base += n;
      }
      page.write(skin.substring(done));
      whole.add((pos, '$page'));
    }
    if (whole.isEmpty) whole.add((0, text));

    final link = RegExp(r'kindle:pos:fid:([0-9A-V]+):off:([0-9A-V]+)');
    int? spot(int fid, int off) => fid >= bits.length ? null : (int.tryParse(bits[fid].name) ?? 0) + off;
    final spots = <int>{};
    for (final (_, t) in whole) {
      for (final m in link.allMatches(t)) {
        if (spot(_b32(m[1]!), _b32(m[2]!)) case final p?) spots.add(p);
      }
    }
    int? of(_Row r) => switch (r.tags[6]) { [final a, final z, ...] => spot(a, z), _ => r.tags[1]?.firstOrNull };
    spots.addAll([for (final r in rows) ?of(r)]);
    String where(int p) {
      var i = 0;
      for (var k = 0; k < whole.length; k++) {
        if (whole[k].$1 <= p) i = k;
      }
      return 'p$i.xhtml#at$p';
    }

    final pages = [
      for (final (at, t) in whole)
        h.text(latin1.encode(_pin(t, at, spots.where((p) => p >= at && p < at + t.length))
            .replaceAllMapped(link, (m) => switch (spot(_b32(m[1]!), _b32(m[2]!))) { final p? => where(p), _ => '' })
            .replaceAllMapped(RegExp(r'kindle:embed:([0-9A-V]+)[^"' "'" r')\s]*'), (m) => 'img/${_b32(m[1]!)}'))),
    ];
    final css = [
      for (final s in flows.skip(1))
        if (h.text(s) case final t when !t.trimLeft().startsWith('<')) t.replaceAll(RegExp(r'@[a-z-]+[^{};]*;'), ''),
    ].join('\n');
    final toc = [for (final r in rows) if (of(r) case final p?) (words[r.tags[3]?.firstOrNull] ?? '', where(p), r.tags[4]?.firstOrNull ?? 0)];
    return (pages, toc, css);
  }
}

Uint8List unpackPalm(Uint8List d) {
  final out = <int>[];
  for (var i = 0; i < d.length;) {
    final c = d[i++];
    if (c >= 1 && c <= 8) {
      for (var k = 0; k < c && i < d.length; k++) {
        out.add(d[i++]);
      }
    } else if (c < 0x80) {
      out.add(c);
    } else if (c >= 0xc0) {
      out
        ..add(32)
        ..add(c ^ 0x80);
    } else if (i < d.length) {
      final v = (c << 8) | d[i++], back = (v >> 3) & 0x7ff, n = (v & 7) + 3;
      if (back == 0 || back > out.length) throw const EpubError(EpubFault.broken);
      for (var k = 0; k < n; k++) {
        out.add(out[out.length - back]);
      }
    }
  }
  return Uint8List.fromList(out);
}

class _Huff {
  _Huff(Uint8List huff, List<Uint8List> cdic) {
    if (_ascii(huff, 0, 4) != 'HUFF') throw const EpubError(EpubFault.broken);
    final a = _u32(huff, 8), z = _u32(huff, 12);
    for (var i = 0; i < 256; i++) {
      final v = _u32(huff, a + i * 4), n = v & 0x1f;
      if (n == 0) throw const EpubError(EpubFault.broken);
      _quick.add((n, v & 0x80 != 0, (((v >> 8) + 1) << (32 - n)) - 1));
    }
    for (var n = 1; n <= 32; n++) {
      _low.add(_u32(huff, z + (n - 1) * 8) << (32 - n));
      _high.add(((_u32(huff, z + (n - 1) * 8 + 4) + 1) << (32 - n)) - 1);
    }
    for (final c in cdic) {
      if (_ascii(c, 0, 4) != 'CDIC') throw const EpubError(EpubFault.broken);
      final total = _u32(c, 8), bits = _u32(c, 12);
      final n = min(1 << bits, total - _words.length);
      for (var i = 0; i < n; i++) {
        final o = 16 + _u16(c, 16 + i * 2), l = _u16(c, o);
        _words.add(Uint8List.sublistView(c, o + 2, o + 2 + (l & 0x7fff)));
        _plain.add(l & 0x8000 != 0);
      }
    }
  }

  final _quick = <(int, bool, int)>[];
  final _low = <int>[0], _high = <int>[0];
  final _words = <Uint8List>[];
  final _plain = <bool>[];

  Uint8List unpack(Uint8List d, [int deep = 0]) {
    if (deep > 40) throw const EpubError(EpubFault.broken);
    final out = BytesBuilder(copy: false);
    final total = d.length * 8;
    int peek(int bit) {
      var v = 0;
      final at = bit >> 3;
      for (var i = 0; i < 5; i++) {
        v = (v << 8) | (at + i < d.length ? d[at + i] : 0);
      }
      return (v >> (8 - (bit & 7))) & 0xffffffff;
    }

    for (var bit = 0; bit < total;) {
      final code = peek(bit);
      var (n, sure, top) = _quick[code >> 24];
      if (!sure) {
        while (n < 32 && code < _low[n]) {
          n++;
        }
        top = _high[n];
      }
      bit += n;
      if (bit > total) break;
      final w = (top - code) >> (32 - n);
      if (w < 0 || w >= _words.length) throw const EpubError(EpubFault.broken);
      if (!_plain[w]) {
        _words[w] = unpack(_words[w], deep + 1);
        _plain[w] = true;
      }
      out.add(_words[w]);
      if (out.length > _maxText) throw const EpubError(EpubFault.tooBig);
    }
    return out.takeBytes();
  }
}
