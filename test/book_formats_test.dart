import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/book_formats.dart';
import 'package:tiqo/logic/epub.dart';
import 'package:tiqo/logic/mobi.dart' show unpackPalm;
import 'package:tiqo/ui/reader/book_files.dart';

import 'book_fixtures.dart';
import 'epub_fixture.dart' show goodEpub, picture, zipOf;

Matcher fault(EpubFault f) => throwsA(isA<EpubError>().having((e) => e.fault, 'fault', f));
Uint8List bytes(String s) => utf8.encode(s);

void main() {
  late Directory dir;
  setUpAll(() => dir = Directory.systemTemp.createTempSync('tiqo_formats'));
  tearDownAll(() => dir.deleteSync(recursive: true));
  String save(String name, List<int> b) => (File('${dir.path}/$name')..writeAsBytesSync(b)).path;

  test('cada nombre dice su formato', () {
    expect([for (final n in ['a.EPUB', 'b.fb2.zip', 'c.azw3', 'd.cbz', 'e.docx', 'f.md']) bookExt(n)], ['epub', 'fb2.zip', 'azw3', 'cbz', '', 'md']);
    expect(bareName('/x/El viaje.fb2.zip'), 'El viaje');
    expect((isComicName('a.CBR'), isComicName('a.epub')), (true, false));
  });

  group('texto', () {
    test('con líneas en blanco une los renglones y saca los capítulos', () {
      final b = parseBook(bytes('CAPÍTULO I\n\n${'Era una noche muy larga y muy fría en la que nadie dormía\n' * 3}\n—Hola —dijo.\n\nCapítulo 2\n\nOtra cosa.\n'), 'x.txt');
      expect(b.toc.map((c) => c.title), ['CAPÍTULO I', 'Capítulo 2']);
      expect(b.blocks[1].text, startsWith('Era una noche muy larga y muy fría en la que nadie dormía Era una'));
      expect(b.blocks[2].text, '—Hola —dijo.');
    });

    test('sin líneas en blanco cada línea es un párrafo', () {
      final b = parseBook(bytes([for (var i = 0; i < 40; i++) 'Párrafo $i con <b> & signos.'].join('\n')), 'x.txt');
      expect(b.blocks, hasLength(40));
      expect(b.blocks[3].text, 'Párrafo 3 con <b> & signos.');
    });

    test('lee lo escrito en Windows y rechaza lo que no es texto', () {
      expect(parseBook(Uint8List.fromList(latin1.encode('El niño soñó.')), 'x.txt').blocks.single.text, 'El niño soñó.');
      expect(() => parseBook(Uint8List.fromList([for (var i = 0; i < 900; i++) i * 7 % 23]), 'x.txt'), fault(EpubFault.broken));
      expect(() => parseBook(bytes('\n \n'), 'x.txt'), fault(EpubFault.empty));
      expect(() => parseBook(Uint8List(0), 'x.txt'), fault(EpubFault.empty));
    });

    test('un Markdown trae su cabecera, títulos, listas y negritas', () {
      final b = parseBook(bytes('---\ntitle: "Mis apuntes"\nauthor: Lía\n---\n# Uno\n\nTexto **fuerte**.\n\n- a\n- b\n\n## Dos\n'), 'x.md');
      expect((b.title, b.author), ('Mis apuntes', 'Lía'));
      expect(b.toc.map((c) => (c.title, c.depth)), [('Uno', 0), ('Dos', 1)]);
      expect(b.blocks.where((x) => x.kind == BlockKind.item), hasLength(2));
      expect(b.blocks[1].spans.single.flags & Pen.bold, isNot(0));
    });
  });

  group('FB2', () {
    test('datos, portada, índice, versos y notas', () {
      final b = parseBook(bytes(fb2()), 'x.fb2');
      expect((b.title, b.author, b.language), ('El faro', 'Ana M. Ruiz', 'es'));
      expect(b.cover, isNotNull);
      expect(b.toc.map((c) => (c.title, c.depth)), [('Primera parte', 0), ('La isla', 1), ('Segunda parte', 0)]);
      expect(b.blocks.where((x) => x.kind == BlockKind.image), hasLength(1));
      expect(b.blocks.where((x) => x.kind == BlockKind.quote).map((x) => x.text), contains('Verso uno\nVerso dos'));
      expect(b.notes.values, ['La nota al pie.']);
      final link = b.blocks.expand((x) => x.spans).firstWhere((s) => s.href != null);
      expect(b.notes[link.href], 'La nota al pie.');
      expect(b.blocks.map((x) => x.text).join(), contains('con nombre'));
      expect(b.sections.length, greaterThan(1));
    });

    test('dentro de un zip y en ruso de Windows', () {
      final ru = Uint8List.fromList([...latin1.encode('<?xml version="1.0" encoding="windows-1251"?><FictionBook><description><title-info><book-title>'), 0xcc, 0xe8, 0xf0, ...latin1.encode('</book-title></title-info></description><body><section><p>'), 0xc4, 0xe0, ...latin1.encode('</p></section></body></FictionBook>')]);
      final b = parseBook(zipOf({'libro.fb2': ru}), 'x.fb2.zip');
      expect((b.title, b.blocks.single.text), ('Мир', 'Да'));
      expect(() => parseBook(zipOf({'nada.txt': 'x'}), 'x.fb2.zip'), fault(EpubFault.broken));
      expect(() => parseBook(bytes('hola'), 'x.fb2'), fault(EpubFault.broken));
    });
  });

  group('Kindle', () {
    test('un MOBI clásico, comprimido y sin comprimir', () {
      for (final how in [1, 2]) {
        final b = parseBook(mobi(packing: how), 'x.mobi');
        expect((b.title, b.author), ('La niebla', 'Leo Mar'));
        expect(b.blocks.map((x) => x.text), containsAllInOrder(['Uno', 'Dos']));
        expect(b.cover, isNotNull);
        expect(b.blocks.where((x) => x.kind == BlockKind.image), hasLength(1));
        final link = b.blocks.expand((x) => x.spans).firstWhere((s) => s.href != null);
        expect(b.blocks[b.anchors[link.href]!].text, 'Dos');
        expect(b.sections, hasLength(2));
      }
    });

    test('el diccionario de frases', () {
      final b = parseBook(mobi(packing: 17480), 'x.azw');
      expect(b.blocks.map((x) => x.text), containsAllInOrder(['Uno', 'Dos']));
    });

    test('con candado se dice, y a medias no cuelga', () {
      expect(() => parseBook(mobi(lock: 2), 'x.azw3'), fault(EpubFault.drm));
      expect(() => parseBook(bytes('\u00eaDRMION'.replaceFirst('\u00ea', 'x')), 'x.azw3'), fault(EpubFault.drm));
      expect(() => parseBook(bytes('TPZ0hola'), 'x.azw'), fault(EpubFault.kindle));
      final whole = mobi();
      for (var n = 70; n < whole.length; n += 97) {
        try {
          parseBook(Uint8List.sublistView(whole, 0, n), 'x.mobi');
        } on EpubError catch (_) {}
      }
      expect(unpackPalm(Uint8List.fromList([0x61, 0x62, 0x80, 0x10 | 1])), bytes('ababab'));
    });
  });

  test('lo de dentro manda sobre el nombre, y un formato roto se explica', () {
    expect(parseBook(goodEpub(chapters: 1, paras: 2), 'x.mobi').title, 'El desván de la luz');
    expect(() => parseBook(bytes('hola'), 'x.epub'), fault(EpubFault.broken));
    expect(() => parseBook(zipOf({'a.txt': 'x'}), 'x.epub'), fault(EpubFault.broken));
  });

  group('cómics', () {
    test('ordena por número, mide sin abrir y lee su ficha', () {
      final p = save('a.cbz', zipOf({
        'Tomo 1/p10.png': picture(100, 150),
        'Tomo 1/p2.png': picture(300, 150),
        '__MACOSX/._p2.png': 'x',
        'Tomo 2/p1.png': 'esto no es una imagen',
        'ComicInfo.xml': '<ComicInfo><Series>Niebla</Series><Number>3</Number><Writer>Aki</Writer><Year>2001</Year><Manga>YesAndRightToLeft</Manga></ComicInfo>',
      }));
      final c = BookFiles.scanNow(p);
      expect(c.pages.map((x) => (x.name, x.w, x.h)), [('Tomo 1/p2.png', 300, 150), ('Tomo 1/p10.png', 100, 150), ('Tomo 2/p1.png', 0, 0)]);
      expect((c.title, c.author, c.year, c.rtl, c.strips), ('Niebla 3', 'Aki', 2001, true, false));
      expect(c.toc, [('Tomo 1', 0), ('Tomo 2', 2)]);
      expect(BookFiles.pageNow((p, c.pages.first)), picture(300, 150));
      expect(BookFiles.imageNow((p, 'Tomo 1/p10.png')), picture(100, 150));
    });

    test('un RAR sin comprimir se lee, uno comprimido o con contraseña se explica', () {
      for (final five in [false, true]) {
        final c = BookFiles.scanNow(save('b$five.cbr', rar({'1.png': picture(40, 60), '2.png': picture(41, 60)}, five: five)));
        expect(c.pages.map((x) => x.w), [40, 41]);
        expect(() => BookFiles.scanNow(save('c.cbr', rar({'1.png': picture(40, 60)}, five: five, squeezed: true))), fault(EpubFault.packed));
      }
      expect(BookFiles.scanNow(save('zip.cbr', zipOf({'1.png': picture(9, 9)}))).pages, hasLength(1));
      final z = zipOf({'1.png': picture(9, 9)});
      for (var i = 0; i < z.length - 9; i++) {
        if (z[i] == 0x50 && z[i + 1] == 0x4b && z[i + 2] == 1 && z[i + 3] == 2) z[i + 8] |= 1;
      }
      expect(() => BookFiles.scanNow(save('p.cbz', z)), fault(EpubFault.password));
    });

    test('vacío, roto o cortado no cuelga', () {
      expect(() => BookFiles.scanNow(save('v.cbz', zipOf({'a.txt': 'x'}))), fault(EpubFault.empty));
      expect(() => BookFiles.scanNow(save('r.cbz', bytes('nada de nada'))), fault(EpubFault.broken));
      final z = zipOf({'1.png': picture(90, 90), '2.png': picture(90, 90)});
      for (var n = 0; n < z.length; n += 53) {
        expect(() => BookFiles.scanNow(save('t.cbz', z.sublist(0, n))), throwsA(isA<EpubError>()));
      }
    });

    test('un EPUB hecho de láminas se sabe cómic y deja las que no caben en el archivo', () {
      final f = {
        'a.opf': '<package><manifest>${[for (var i = 0; i < 6; i++) '<item id="h$i" href="$i.html" media-type="application/xhtml+xml"/>'].join()}</manifest><spine page-progression-direction="rtl">${[for (var i = 0; i < 6; i++) '<itemref idref="h$i"/>'].join()}</spine></package>',
        for (var i = 0; i < 6; i++) '$i.html': '<html><body><img src="$i.png"/></body></html>',
        for (var i = 0; i < 6; i++) '$i.png': picture(200 + i, 300),
      };
      final b = parseEpub(zipOf(f), keep: picture(200, 300).length * 2 + 50);
      expect((b.comic, b.rtl, b.blocks.length), (true, true, 6));
      expect((b.images.length, b.away.length), (2, 4));
      expect(b.blocks.last.w, 205);
    });
  });

  test('los de dominio público', () {
    final at = Directory(Platform.environment['TIQO_BOOKS'] ?? '/nada');
    if (!at.existsSync()) return;
    for (final f in at.listSync().whereType<File>()) {
      final w = Stopwatch()..start();
      final b = parseBook(f.readAsBytesSync(), f.path.endsWith('utf-8') ? 'x.txt' : 'x.mobi');
      // ignore: avoid_print
      print('${f.path.split('/').last}: ${w.elapsedMilliseconds} ms «${b.title}» ${b.author} ${b.language} ${b.year} bloques ${b.blocks.length} hojas ${b.paperPages} secciones ${b.sections.length} imágenes ${b.images.length} portada ${b.cover?.length} índice ${b.toc.length} ${b.toc.take(4).map((c) => '${c.title}@${b.blocks[c.block].text.split('\n').first}').toList()} enlaces ${b.blocks.expand((x) => x.spans).where((s) => s.href != null).length} sueltos ${b.blocks.expand((x) => x.spans).where((s) => s.href != null && !s.href!.contains(':') && b.anchors[s.href] == null && b.notes[s.href] == null).length}');
    }
  });
}
