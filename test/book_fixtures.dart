import 'dart:convert';
import 'dart:typed_data';

import 'epub_fixture.dart' show picture;

String fb2() => '''<?xml version="1.0" encoding="utf-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0" xmlns:l="http://www.w3.org/1999/xlink"><description><title-info><author><first-name>Ana</first-name><middle-name>M.</middle-name><last-name>Ruiz</last-name></author><book-title>El faro</book-title><coverpage><image l:href="#tapa.png"/></coverpage><lang>es</lang></title-info></description>
<body><title><p>El faro</p></title><section><title><p>Primera parte</p></title><section><title><p>La isla</p></title><p>Texto <emphasis>suave</emphasis> y <style name="x">con nombre</style>.<a l:href="#n1" type="note">1</a></p><image l:href="#mapa.png"/><poem><stanza><v>Verso uno</v><v>Verso dos</v></stanza><text-author>Yo</text-author></poem></section></section><section><title><p>Segunda parte</p></title><empty-line/><p>Fin.</p></section></body>
<body name="notes"><title><p>Notas</p></title><section id="n1"><title><p>1</p></title><p>La nota al pie.</p></section></body>
<binary id="tapa.png" content-type="image/png">${base64Encode(picture(60, 90))}</binary><binary id="mapa.png" content-type="image/png">
${base64Encode(picture(80, 50))}</binary></FictionBook>'''
    .replaceFirst('<title><p>El faro</p></title><section>', '<section>');

List<int> _be(int v, int n) => [for (var i = n - 1; i >= 0; i--) (v >> (i * 8)) & 0xff];

Uint8List mobi({int packing = 2, int lock = 0}) {
  const a = '<html><head><guide></guide></head><body><h1>Uno</h1><p>Hola <a filepos=';
  const z = ' >va</a>.</p><p><img recindex="00001"/></p><mbp:pagebreak/>';
  final to = (a.length + 10 + z.length).toString().padLeft(10, '0');
  final text = utf8.encode('$a$to$z<h1>Dos</h1><p>Adiós.</p></body></html>');
  final (chunk, extra) = switch (packing) {
    1 => (text, <List<int>>[]),
    2 => ([for (final c in text) if (c == 0 || (c > 8 && c < 0x80)) c else ...[1, c]], <List<int>>[]),
    _ => _huff(text),
  };
  final title = utf8.encode('La niebla'), who = utf8.encode('Leo Mar');
  final exth = [...utf8.encode('EXTH'), ..._be(12 + 8 + who.length + 12, 4), ..._be(2, 4), ..._be(100, 4), ..._be(8 + who.length, 4), ...who, ..._be(201, 4), ..._be(12, 4), ..._be(0, 4)];
  final head = Uint8List(248)
    ..setAll(0, _be(packing, 2))
    ..setAll(4, _be(text.length, 4))
    ..setAll(8, _be(1, 2))
    ..setAll(10, _be(4096, 2))
    ..setAll(12, _be(lock, 2))
    ..setAll(16, utf8.encode('MOBI'))
    ..setAll(20, _be(232, 4))
    ..setAll(28, _be(65001, 4))
    ..setAll(36, _be(6, 4))
    ..setAll(84, _be(248 + exth.length, 4))
    ..setAll(88, _be(title.length, 4))
    ..setAll(108, _be(2 + extra.length, 4))
    ..setAll(112, _be(2, 4))
    ..setAll(116, _be(extra.length, 4))
    ..setAll(128, _be(0x40, 4))
    ..setAll(192, _be(0xffffffff, 4))
    ..setAll(244, _be(0xffffffff, 4));
  return _palm([[...head, ...exth, ...title], chunk, ...extra, picture(60, 90)]);
}

Uint8List _palm(List<List<int>> recs) {
  final out = <int>[...List.filled(60, 0), ...utf8.encode('BOOKMOBI'), ...List.filled(8, 0), ..._be(recs.length, 2)];
  var at = 78 + recs.length * 8;
  for (final r in recs) {
    out.addAll([..._be(at, 4), 0, 0, 0, 0]);
    at += r.length;
  }
  return Uint8List.fromList([...out, for (final r in recs) ...r]);
}

(List<int>, List<List<int>>) _huff(List<int> text) {
  const n = 8;
  final huff = [
    ...utf8.encode('HUFF'), ..._be(24, 4), ..._be(24, 4), ..._be(24 + 1024, 4), ...List.filled(8, 0),
    for (var i = 0; i < 256; i++) ..._be((255 << 8) | 0x80 | n, 4),
    for (var i = 0; i < 32; i++) ...[..._be(0, 4), ..._be(0, 4)],
  ];
  final words = [for (var i = 0; i < 256; i++) i == 0 ? ([255 - 72, 255 - 111], false) : ([i], true)];
  final slots = <int>[], body = <int>[];
  for (final (w, plain) in words) {
    slots.addAll(_be(512 + body.length, 2));
    body.addAll([..._be(w.length | (plain ? 0x8000 : 0), 2), ...w]);
  }
  final cdic = [...utf8.encode('CDIC'), ..._be(16, 4), ..._be(256, 4), ..._be(8, 4), ...slots, ...body];
  final out = <int>[];
  for (var i = 0; i < text.length; i++) {
    if (i + 1 < text.length && text[i] == 72 && text[i + 1] == 111) {
      out.add(255);
      i++;
    } else {
      out.add(255 - text[i]);
    }
  }
  return (out, [huff, cdic]);
}

List<int> _le(int v, int n) => _be(v, n).reversed.toList();

Uint8List rar(Map<String, Uint8List> files, {bool five = false, bool squeezed = false}) {
  final out = <int>[0x52, 0x61, 0x72, 0x21, 0x1a, 0x07, if (five) ...[1, 0] else 0];
  if (five) {
    void block(List<int> h, [List<int> data = const []]) => out.addAll([0, 0, 0, 0, ..._vint(h.length), ...h, ...data]);
    block([1, 0, 0]);
    files.forEach((n, b) => block([2, 2, ..._vint(b.length), 0, ..._vint(b.length), 0, ..._vint(squeezed ? 3 << 7 : 0), 1, ..._vint(n.length), ...utf8.encode(n)], b));
    block([5, 0, 0]);
  } else {
    out.addAll([0, 0, 0x73, 0, 0, 13, 0, 0, 0, 0, 0, 0, 0]);
    files.forEach((n, b) => out.addAll([0, 0, 0x74, 0, 0x80, ..._le(32 + n.length, 2), ..._le(b.length, 4), ..._le(b.length, 4), 3, 0, 0, 0, 0, 0, 0, 0, 0, 20, squeezed ? 0x33 : 0x30, ..._le(n.length, 2), 0, 0, 0, 0, ...utf8.encode(n), ...b]));
    out.addAll([0, 0, 0x7b, 0, 0x40, 7, 0]);
  }
  return Uint8List.fromList(out);
}

List<int> _vint(int v) {
  final out = <int>[];
  var x = v;
  while (x > 127) {
    out.add((x & 127) | 128);
    x >>= 7;
  }
  return out..add(x);
}
