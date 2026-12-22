import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/epub.dart';

import 'epub_fixture.dart';

Matcher fault(EpubFault f) => throwsA(isA<EpubError>().having((e) => e.fault, 'fault', f));

void main() {
  test('un EPUB 3 completo: datos, portada, índice y contenido', () {
    final b = parseEpub(goodEpub());
    expect((b.title, b.author, b.language, b.year), ('El desván de la luz', 'Marina Ferrer', 'es', 2021));
    expect(imageSize(b.cover!), (300, 440));
    expect(b.toc.map((c) => (c.title, c.depth)), [('Capítulo 1', 0), ('Capítulo 2', 0), ('El mapa', 1), ('Capítulo 3', 0), ('Capítulo 4', 0)]);
    expect(b.sections.length, 4);
    expect(b.blocks[b.toc[1].block].text, 'Capítulo 2');
    expect(b.blocks[b.toc[2].block].text, startsWith('Se sentó en el suelo'));
    final kinds = b.blocks.map((x) => x.kind).toSet();
    expect(kinds, containsAll([BlockKind.heading, BlockKind.para, BlockKind.quote, BlockKind.item, BlockKind.image, BlockKind.row, BlockKind.rule]));
    final pic = b.blocks.firstWhere((x) => x.kind == BlockKind.image);
    expect((pic.w, pic.h, pic.marker), (600, 360, 'El mapa'));
    expect(b.images.keys, contains('OEBPS/img/mapa viejo.png'));
  });

  test('negrita, cursiva, enlaces y notas al pie caen en su sitio', () {
    final b = parseEpub(goodEpub());
    final p = b.blocks.firstWhere((x) => x.text.contains('ciudades'));
    String of(int f) => p.spans.where((s) => s.flags & f != 0).map((s) => p.text.substring(s.start, s.end)).join('|');
    expect(of(Pen.italic), 'Las ciudades invisibles');
    expect(of(Pen.bold), 'no prestaba');
    final note = p.spans.firstWhere((s) => s.href != null);
    expect(p.text.substring(note.start, note.end), '1');
    expect(b.notes[note.href], 'Italo Calvino, 1972.');
    expect(b.blocks.any((x) => x.text.contains('Italo')), isFalse);
    final link = b.blocks.firstWhere((x) => x.text.startsWith('Sigue en')).spans.single;
    expect(b.blocks[b.anchors[link.href]!].text, 'Capítulo 2');
    final sub = b.blocks[1];
    expect((sub.align, sub.spans.single.flags), (1, Pen.italic));
  });

  test('un EPUB 2 con ncx, entidades HTML y portada por meta', () {
    final b = parseEpub(oldEpub());
    expect((b.title, b.author), ('Cartas', 'Ana Gil'));
    expect(b.toc.map((c) => c.title), ['Primera', 'Posdata', 'Segunda']);
    expect(b.toc[1].depth, 1);
    expect(b.blocks[1].text, 'Querida\u00a0Ana… mañana llego.');
    expect(b.blocks[b.toc[1].block].text, 'P.\u00a0D. Trae pan.');
    expect(imageSize(b.cover!), (200, 300));
  });

  test('uno mal hecho se lee igual', () {
    final b = parseEpub(brokenEpub());
    expect(b.title, 'A medias');
    expect(b.blocks.map((x) => x.text), ['Título sin cerrar', 'Primero negrita las dos suelta', 'Dos < tres & cuatro &noexiste; dibujo', 'suelto']);
    expect(b.toc.single.title, 'Título sin cerrar');
  });

  test('lo que no se puede leer lo dice claro', () {
    expect(() => parseEpub(Uint8List.fromList([1, 2, 3, 4, 5])), fault(EpubFault.broken));
    expect(() => parseEpub(zipOf({'hola.txt': 'nada'})), fault(EpubFault.broken));
    expect(() => parseEpub(zipOf({'a.opf': '<package><manifest><item id="a" href="a.html" media-type="text/html"/></manifest><spine><itemref idref="a"/></spine></package>', 'a.html': '<p> </p>'})), fault(EpubFault.empty));
    String lock(String how) => '<encryption><enc:EncryptedData xmlns:enc="x"><enc:EncryptionMethod Algorithm="$how"/><enc:CipherData/></enc:EncryptedData></encryption>';
    final opf = {'a.opf': '<package><manifest><item id="a" href="a.html" media-type="text/html"/></manifest><spine><itemref idref="a"/></spine></package>', 'a.html': '<p>Hola</p>'};
    expect(() => parseEpub(zipOf({...opf, 'META-INF/encryption.xml': lock('http://www.w3.org/2001/04/xmlenc#aes128-cbc')})), fault(EpubFault.drm));
    expect(parseEpub(zipOf({...opf, 'META-INF/encryption.xml': lock('http://www.idpf.org/2008/embedding')})).blocks.single.text, 'Hola');
  });

  test('un zip que se hincha no se abre', () {
    expect(() => parseEpub(zipOf({'a.opf': '<package><manifest><item id="a" href="a.html" media-type="text/html"/></manifest><spine><itemref idref="a"/></spine></package>', 'a.html': Uint8List(40 << 20)})), fault(EpubFault.tooBig));
  });

  test('la posición va y vuelve, y no depende del tamaño de la letra', () {
    final b = parseEpub(goodEpub());
    for (final o in [0, 1, 500, 4321, b.length - 1]) {
      final (k, c) = b.placeAt(o);
      expect(b.offsetOf(k, c), o);
    }
    expect(b.sectionOf(b.sections[2] + 3), 2);
    expect(b.chapterTitle(b.toc[2].block + 1), 'El mapa');
    expect(b.chapterEnd(b.toc[1].block), b.toc[2].block);
  });

  test('buscar no mira tildes ni mayúsculas', () {
    final b = parseEpub(goodEpub(chapters: 1, paras: 5));
    final h = b.find('MANANA');
    expect(h, isEmpty);
    final r = b.find('desvan');
    expect(r.single.found, 'desván');
    expect(b.blocks[r.single.block].text.substring(r.single.start, r.single.end), 'desván');
    expect(b.find('a'), isEmpty);
  });

  test('un capítulo enorme se parte en trozos', () {
    final body = [for (var i = 0; i < 900; i++) '<p>${'palabra ' * 30}</p>'].join();
    final b = parseEpub(zipOf({'a.opf': '<package><manifest><item id="a" href="a.html" media-type="text/html"/></manifest><spine><itemref idref="a"/></spine></package>', 'a.html': '<h1>Uno</h1>$body'}));
    expect(b.sections.length, greaterThan(3));
    expect(b.sections.first, 0);
  });

  test('medidas de imagen y textos en otra codificación', () {
    expect(imageSize(picture(7, 9)), (7, 9));
    expect(imageSize(Uint8List(3)), isNull);
    expect(decodeText(Uint8List.fromList([...'<?xml encoding="windows-1252"?>'.codeUnits, 0xf1, 0x97])), endsWith('ñ—'));
    expect(decodeText(Uint8List.fromList([0xff, 0xfe, 0xf1, 0])), 'ñ');
  });
}
