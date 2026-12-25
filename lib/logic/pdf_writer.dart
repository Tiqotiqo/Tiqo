import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZLibEncoder;

class PdfWord {
  const PdfWord(this.text, this.x, this.y, this.w, this.h);
  final String text;
  final double x, y, w, h;
}

class PdfLinkArea {
  const PdfLinkArea(this.url, this.x, this.y, this.w, this.h);
  final String url;
  final double x, y, w, h;
}

class PdfWriter {
  PdfWriter({this.title = '', this.lang = 'en'});
  final String title, lang;

  static const pageW = 595.28, pageH = 841.89;

  final _objs = <int, Uint8List>{};
  final _pages = <int>[];
  int _next = 6;

  static String _n(double v) => v.toStringAsFixed(2);

  void _put(int id, String dict, [Uint8List? stream]) {
    final b = BytesBuilder();
    if (stream == null) {
      b.add(latin1.encode(dict));
    } else {
      b
        ..add(latin1.encode('<<$dict/Length ${stream.length}>>\nstream\n'))
        ..add(stream)
        ..add(latin1.encode('\nendstream'));
    }
    _objs[id] = b.takeBytes();
  }

  static String? webUrl(String href) {
    final u = Uri.tryParse(href.trim());
    if (u == null || !const {'http', 'https', 'mailto'}.contains(u.scheme)) return null;
    final s = u.toString();
    if (s.codeUnits.any((c) => c < 0x20 || c > 0x7E)) return null;
    return s.replaceAllMapped(RegExp(r'[()\\]'), (m) => '\\${m[0]}');
  }

  static Uint8List _zip(List<int> b) => Uint8List.fromList(const ZLibEncoder().encode(b));

  static String _hex(String s) => [for (final c in s.codeUnits) if (c < 0xD800 || c > 0xDFFF) c.toRadixString(16).padLeft(4, '0')].join();

  void addPage({required Uint8List rgb, required int w, required int h, required double x, required double y, required double width, required double height, List<PdfWord> words = const [], List<PdfLinkArea> links = const [], String footer = ''}) {
    final image = _next++, content = _next++, page = _next++;
    _put(image, '/Type/XObject/Subtype/Image/Width $w/Height $h/ColorSpace/DeviceRGB/BitsPerComponent 8/Filter/FlateDecode', _zip(rgb));
    final s = StringBuffer('q ${_n(width)} 0 0 ${_n(height)} ${_n(x)} ${_n(pageH - y - height)} cm /I Do Q\nBT 3 Tr\n');
    for (final t in words) {
      final hex = _hex(t.text), n = hex.length ~/ 4;
      if (n == 0 || t.w <= 0 || t.h <= 0) continue;
      final size = t.h * .78;
      s.write('/T ${_n(size)} Tf ${_n(100 * t.w / (n * size))} Tz 1 0 0 1 ${_n(t.x)} ${_n(pageH - t.y - t.h * .77)} Tm <$hex> Tj\n');
    }
    s.write('ET\n');
    if (footer.isNotEmpty) s.write('BT 0 Tr 100 Tz /H 9 Tf .55 g ${_n(pageW / 2 - footer.length * 2.4)} 26 Td (${footer.replaceAll(RegExp(r'[()\\]'), '')}) Tj ET\n');
    _put(content, '/Filter/FlateDecode', _zip(latin1.encode('$s')));
    final notes = <int>[];
    for (final l in links) {
      final url = webUrl(l.url);
      if (url == null || l.w <= 0 || l.h <= 0) continue;
      notes.add(_next++);
      _put(notes.last, '<</Type/Annot/Subtype/Link/F 4/Border[0 0 0]/Rect[${_n(l.x)} ${_n(pageH - l.y - l.h)} ${_n(l.x + l.w)} ${_n(pageH - l.y)}]/A<</S/URI/URI($url)>>>>');
    }
    _put(page, '<</Type/Page/Parent 2 0 R/MediaBox[0 0 $pageW $pageH]/Contents $content 0 R/Resources<</XObject<</I $image 0 R>>/Font<</T 3 0 R/H 5 0 R>>>>${notes.isEmpty ? '' : '/Annots[${notes.map((n) => '$n 0 R').join(' ')}]'}>>');
    _pages.add(page);
  }

  Uint8List close() {
    final cmap = StringBuffer('/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n/CMapName /U def\n/CMapType 2 def\n1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n');
    String x(int v) => v.toRadixString(16).padLeft(4, '0');
    final rows = [for (var i = 0; i < 256; i++) if (i < 0xD8 || i > 0xDF) '<${x(i << 8)}> <${x(i << 8 | 255)}> <${x(i << 8)}>'];
    for (var i = 0; i < rows.length; i += 100) {
      final part = rows.sublist(i, i + 100 > rows.length ? rows.length : i + 100);
      cmap.write('${part.length} beginbfrange\n${part.join('\n')}\nendbfrange\n');
    }
    cmap.write('endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend');
    _put(1, '<</Type/Catalog/Pages 2 0 R/Lang($lang)>>');
    _put(2, '<</Type/Pages/Count ${_pages.length}/Kids[${_pages.map((p) => '$p 0 R').join(' ')}]>>');
    final cid = _next++, desc = _next++, info = _next++;
    _put(3, '<</Type/Font/Subtype/Type0/BaseFont/Tiqo/Encoding/Identity-H/DescendantFonts[$cid 0 R]/ToUnicode 4 0 R>>');
    _put(4, '/Filter/FlateDecode', _zip(latin1.encode('$cmap')));
    _put(5, '<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>');
    _put(cid, '<</Type/Font/Subtype/CIDFontType2/BaseFont/Tiqo/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/DW 1000/FontDescriptor $desc 0 R>>');
    _put(desc, '<</Type/FontDescriptor/FontName/Tiqo/Flags 4/FontBBox[0 -220 1000 780]/ItalicAngle 0/Ascent 780/Descent -220/CapHeight 700/StemV 80>>');
    _put(info, '<</Title<feff${_hex(title)}>/Producer(Tiqo)>>');

    final out = BytesBuilder()..add(latin1.encode('%PDF-1.5\n%\xE2\xE3\xCF\xD3\n'));
    final ids = _objs.keys.toList()..sort(), at = <int, int>{};
    for (final id in ids) {
      at[id] = out.length;
      out
        ..add(latin1.encode('$id 0 obj\n'))
        ..add(_objs[id]!)
        ..add(latin1.encode('\nendobj\n'));
    }
    final from = out.length;
    out.add(latin1.encode('xref\n0 ${ids.last + 1}\n0000000000 65535 f \n${[for (var i = 1; i <= ids.last; i++) '${'${at[i]}'.padLeft(10, '0')} 00000 n \n'].join()}trailer\n<</Size ${ids.last + 1}/Root 1 0 R/Info $info 0 R>>\nstartxref\n$from\n%%EOF\n'));
    return out.takeBytes();
  }
}
