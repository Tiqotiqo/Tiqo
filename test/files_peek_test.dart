import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/lang.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/office.dart';
import 'package:tiqo/ui/files/file_kind.dart';
import 'package:tiqo/ui/files/files_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart' show NoteNav;
import 'package:tiqo/ui/notes/note_md.dart' show CheckMark;

Uint8List _zip(Map<String, String> parts) {
  final a = Archive();
  parts.forEach((n, t) => a.addFile(ArchiveFile.bytes(n, utf8.encode(t))));
  return ZipEncoder().encodeBytes(a);
}

String _w(String body) => '<w:document xmlns:w="w" xmlns:r="r"><w:body>$body</w:body></w:document>';

void main() {
  late Directory dir;
  late AppState s;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = await Directory.systemTemp.createTemp('tiqo_peek');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
    await Lang.apply('es');
  });

  group('leer', () {
    test('Word: títulos, listas, formato, enlaces y tablas', () {
      final p = readPeek((
        'docx',
        _zip({
          'word/styles.xml': '<w:styles xmlns:w="w"><w:style w:styleId="T1"><w:name w:val="heading 1"/></w:style></w:styles>',
          'word/numbering.xml': '<w:numbering xmlns:w="w"><w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:numFmt w:val="lowerLetter"/></w:lvl></w:abstractNum><w:num w:numId="3"><w:abstractNumId w:val="0"/></w:num></w:numbering>',
          'word/_rels/document.xml.rels': '<Relationships><Relationship Id="r1" Target="https://example.org" TargetMode="External"/></Relationships>',
          'word/document.xml': _w('<w:p><w:pPr><w:pStyle w:val="T1"/></w:pPr><w:r><w:t>Uno</w:t></w:r></w:p>'
              '<w:p><w:r><w:t xml:space="preserve">Con </w:t></w:r><w:r><w:rPr><w:b/><w:i w:val="0"/></w:rPr><w:t>fuerza</w:t></w:r><w:hyperlink r:id="r1"><w:r><w:t>aquí</w:t></w:r></w:hyperlink></w:p>'
              '${'<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="3"/></w:numPr></w:pPr><w:r><w:t>x</w:t></w:r></w:p>' * 2}'
              '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>A</w:t></w:r></w:p></w:tc><w:tc><w:p/></w:tc></w:tr></w:tbl>'),
        })
      )) as PeekDoc;
      expect([for (final b in p.blocks) b.kind], [DocKind.heading, DocKind.text, DocKind.item, DocKind.item, DocKind.table]);
      final t = p.blocks[1].spans;
      expect((t[1].text, t[1].bold, t[1].italic), ('fuerza', true, false));
      expect(t[2].href, 'https://example.org');
      expect([p.blocks[2].marker, p.blocks[3].marker], ['a.', 'b.']);
      expect(p.blocks.last.rows, [['A', '']]);
    });

    test('Excel: textos, fechas, porcentajes y huecos', () {
      final p = readPeek((
        'xlsx',
        _zip({
          'xl/workbook.xml': '<workbook xmlns:r="r"><sheets><sheet name="Notas" r:id="a"/><sheet name="No" state="hidden" r:id="a"/></sheets></workbook>',
          'xl/_rels/workbook.xml.rels': '<Relationships><Relationship Id="a" Target="worksheets/sheet1.xml"/></Relationships>',
          'xl/sharedStrings.xml': '<sst><si><t>Nombre</t></si></sst>',
          'xl/styles.xml': '<styleSheet><cellXfs><xf numFmtId="0"/><xf numFmtId="14"/><xf numFmtId="9"/></cellXfs></styleSheet>',
          'xl/worksheets/sheet1.xml': '<worksheet><sheetData><row r="2"><c r="B2" t="s"><v>0</v></c><c r="D2"><v>0.30000000000000004</v></c></row><row r="3"><c r="B3" s="1"><v>45292</v></c><c r="C3" s="2"><v>0.5</v></c></row></sheetData></worksheet>',
        })
      )) as PeekSheets;
      expect(p.sheets, hasLength(1));
      expect(p.sheets.single.$2, [['Nombre', '', '0.3'], ['2024-01-01', '50 %']]);
    });

    test('RTF con acentos y sus dos maneras de escribirlos', () {
      final p = readPeek(('rtf', latin1.encode(r"{\rtf1\ansi{\fonttbl{\f0 Arial;}}{\*\generator x;}\b Hola\b0  a\'f1o\par Ni\u241?o y m\'e1s\par}"))) as PeekDoc;
      expect([for (final b in p.blocks) b.text], ['Hola año', 'Niño y más']);
      expect(p.blocks.first.spans.first.bold, isTrue);
    });

    test('cuaderno y ZIP', () {
      final n = readPeek(('ipynb', utf8.encode(jsonEncode({'cells': [{'cell_type': 'markdown', 'source': ['# Hola']}, {'cell_type': 'code', 'source': 'print(1)', 'outputs': [{'text': ['1\n']}]}]})))) as PeekText;
      expect(n.markdown, allOf(contains('# Hola'), contains('```python\nprint(1)\n```'), contains('```text\n1\n```')));
      final z = readPeek(('zip', _zip({'b/uno.txt': 'hola', 'a.txt': 'x'}))) as PeekZip;
      expect(z.files, [('a.txt', 1), ('b/uno.txt', 4)]);
    });

    test('roto, cortado, vacío o con contraseña: se dice y no se cae', () {
      final ok = _zip({'word/document.xml': _w('<w:p><w:r><w:t>x</w:t></w:r></w:p>')});
      for (final e in peekExts) {
        for (final b in [Uint8List(0), Uint8List.fromList(List.filled(900, 9)), Uint8List.sublistView(ok, 0, ok.length ~/ 2), _zip({'otra.xml': '<a/>'})]) {
          if (e == 'zip') continue;
          expect(readPeek((e, b)), isA<PeekNone>(), reason: '$e ${b.length}');
        }
      }
      expect((readPeek(('docx', Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0, 0]))) as PeekNone).why, PeekFault.locked);
    });

    test('las clases de archivo', () {
      expect([for (final n in ['a.docx', 'a.xlsx', 'a.MP3', 'a.tiff', 'a.ipynb', 'a.zip']) kindOf(n)], ['doc', 'doc', 'audio', 'img', 'code', 'other']);
    });
  });

  group('Markdown', () {
    Future<void> open(WidgetTester t, Uint8List bytes, {String? path, Brightness b = Brightness.dark}) async {
      await t.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: Nav.instance), ChangeNotifierProvider.value(value: Vault.instance), ChangeNotifierProvider.value(value: NoteNav.instance)],
        child: MaterialApp(theme: buildTheme(b, s.accent, s.style), home: Scaffold(body: FileViewer(name: 'x.md', bytes: bytes, path: path, onBack: () {}))),
      ));
      await _calm(t);
    }

    testWidgets('las casillas se marcan y se guardan sin cambiar nada más', (t) async {
      const src = '\uFEFF# Lista\r\n\r\n- [ ] uno\r\n- [ ] dos\r\n\r\nfin  \r\n';
      final f = File('${dir.path}/x.md')..writeAsStringSync(src);
      await open(t, f.readAsBytesSync(), path: f.path);
      expect(find.textContaining('Solo lectura'), findsNothing);
      await t.tap(find.byType(CheckMark).at(0));
      await t.tap(find.byType(CheckMark).at(1));
      await _calm(t);
      expect(utf8.decode(f.readAsBytesSync().sublist(3)), src.substring(1).replaceAll('- [ ]', '- [x]'));

      f.writeAsStringSync('- [ ] nuevo\n');
      await t.tap(find.byType(CheckMark).at(0));
      await _calm(t);
      expect(f.readAsStringSync(), '- [ ] nuevo\n');
      expect(find.byType(CheckMark), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('en el ordenador, con ratón y casillas dentro de otras', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      const src = '# Plan\n\n- [x] Leer\n- [ ] Hacer\n  - [ ] Causas\n  - [ ] Efectos\n- [ ] Repasar\n';
      final f = File('${dir.path}/y.md')..writeAsStringSync(src);
      await open(t, f.readAsBytesSync(), path: f.path);
      await open(t, f.readAsBytesSync(), path: f.path, b: Brightness.light);
      await t.tap(find.byType(CheckMark).at(1), kind: PointerDeviceKind.mouse);
      await _calm(t);
      await t.tap(find.byType(CheckMark).at(3), kind: PointerDeviceKind.mouse);
      await _calm(t);
      expect(f.readAsStringSync(), src.replaceFirst('[ ] Hacer', '[x] Hacer').replaceFirst('[ ] Efectos', '[x] Efectos'));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('sin sitio donde guardar, se ve que es solo de lectura', (t) async {
      await open(t, utf8.encode('- [ ] uno\n\nVer [[Nota que no existe]]'));
      expect(find.textContaining('Solo lectura'), findsOneWidget);
      await t.tap(find.byType(CheckMark), warnIfMissed: false);
      await _calm(t);
      expect(t.widget<CheckMark>(find.byType(CheckMark)).on, isFalse);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
    });
  });
}

Future<void> _calm(WidgetTester t) async {
  for (var i = 0; i < 15; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 50));
  }
}
