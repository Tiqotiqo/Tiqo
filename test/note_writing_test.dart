import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/emojis.dart';
import 'package:tiqo/logic/note_html.dart';
import 'package:tiqo/logic/note_inks.dart';
import 'package:tiqo/logic/pdf_writer.dart';
import 'package:tiqo/ui/common.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/notes/emoji_panel.dart';
import 'package:tiqo/ui/notes/ink_bar.dart';
import 'package:tiqo/ui/notes/note_face.dart';
import 'package:tiqo/ui/notes/note_md.dart';
import 'package:tiqo/ui/notes/note_paint.dart';
import 'package:tiqo/ui/notes/note_pdf.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/notes/tiqo_stickers.dart';
import 'package:tiqo/ui/voice/read_aloud.dart';
import 'package:tiqo/ui/voice/speech.dart';

Widget _app(Widget child) => MultiProvider(
      providers: [ChangeNotifierProvider.value(value: AppState.instance), ChangeNotifierProvider.value(value: Vault.instance), ChangeNotifierProvider.value(value: NoteNav.instance)],
      child: MaterialApp(theme: buildTheme(Brightness.dark, AppState.instance.accent, AppState.instance.style), home: Scaffold(body: child)),
    );

Finder get _body => find.byWidgetPredicate((w) => w is TextField && w.maxLines == null && w.expands);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es');
    final dir = await Directory.systemTemp.createTemp('tiqo_writing');
    await AppState.load(path: dir.path);
    await Vault.instance.load();
  });

  group('emoji', () {
    (int, String)? q(String s) => emojiQuery(s, s.length);
    test('sale con dos letras tras los dos puntos', () {
      expect(q('hola :ri'), (5, 'ri'));
      expect(q(':corazón'), (0, 'corazón'));
      expect(q('- [ ] (:fuego'), (7, 'fuego'));
      expect(q('hola :r'), isNull);
      expect(q('hola :'), isNull);
    });
    test('no salta en horas, direcciones, código ni fórmulas', () {
      for (final s in ['a las 10:30', 'a las 10:am', 'https://web', 'mira http://x.com:puerto', 'nota:importante', 'usa `map :clave', 'sea \$a :beta', '```python\nx = d[1 :fin', '\$\$\nf :nat', '::ok']) {
        expect(q(s), isNull, reason: s);
      }
      expect(q('```\ncodigo\n```\ny ahora :ri'), isNotNull);
    });
    test('se encuentra por su nombre en los dos idiomas, sin tildes y con lo reciente delante', () {
      expect(findEmoji('corazon', es: true).first.text, '❤️');
      expect(findEmoji('fire', es: true).map((e) => e.text), contains('🔥'));
      expect(findEmoji('fuego', es: false).map((e) => e.text), contains('🔥'));
      expect(findEmoji('zzqq', es: true), isEmpty);
      expect(findEmoji('fiesta', es: true, recent: ['🎉']).indexWhere((e) => e.text == '🎉'), lessThan(findEmoji('fiesta', es: true).length));
      expect(findEmoji('', es: true, recent: ['🍕']).first.text, '🍕');
      expect(findEmoji('tiqo', es: true).where((e) => e.sticker != null), hasLength(tiqoFaces.length));
      expect({for (final e in emojis) e.text}, hasLength(emojis.length));
    });
    test('una pegatina se escribe en cristiano y vale en los dos idiomas', () {
      expect(findEmoji('feliz', es: true).map((e) => e.text), contains(':tiqo-feliz:'));
      expect(stickerKey('feliz'), stickerKey('happy'));
      expect(stickersToEmoji('Bien :tiqo-feliz: y :tiqo-nada:'), 'Bien 😊 y :tiqo-nada:');
    });
  });

  group('color', () {
    final brick = textInks[0];
    test('se guarda como HTML corriente y se cambia sin anidar', () {
      final (a, x, y) = paintRange('uno dos tres', 4, 7, color: brick);
      expect(a, 'uno <span style="color:#C4563A">dos</span> tres');
      expect(a.substring(x, y), '<span style="color:#C4563A">dos</span>');
      final (b, _, _) = paintRange(a, x, y, back: textInks[3]);
      expect(b, 'uno <mark style="background:#3B78B0">dos</mark> tres');
      final inner = a.indexOf('dos');
      expect(paintRange(a, inner, inner + 3).$1, 'uno dos tres');
    });
    test('varias líneas: cada una lleva lo suyo y las marcas quedan fuera', () {
      const t = '- uno\n\n## dos\n- [ ] tres';
      expect(paintRange(t, 0, t.length, color: brick).$1, '- <span style="color:#C4563A">uno</span>\n\n## <span style="color:#C4563A">dos</span>\n- [ ] <span style="color:#C4563A">tres</span>');
      expect(paintRange(paintRange(t, 0, t.length, color: brick).$1, 0, 200.clamp(0, paintRange(t, 0, t.length, color: brick).$1.length)).$1, t);
    });
    test('un color no es una etiqueta ni cuenta como palabras', () {
      final n = Note(id: 'x', body: 'uno <span style="color:#C4563A">dos</span> <mark style="background: #55864A">tres</mark> #tema');
      expect(n.tags, ['tema']);
      expect(n.words, 4);
      expect(plainLine(n.body), 'uno dos tres');
    });
    test('se lee en claro y en oscuro', () {
      for (final light in [false, true]) {
        C.light = light;
        for (final c in textInks) {
          for (final paper in [C.bg, C.s3]) {
            final a = inkOn(c).computeLuminance(), b = paper.computeLuminance();
            expect(((a > b ? a : b) + .05) / ((a > b ? b : a) + .05), greaterThan(4.4), reason: '$c $light');
          }
        }
      }
      C.light = false;
    });
    test('va también en el HTML, con las notas al pie y las pegatinas', () {
      final h = noteBodyHtml('Un <span style="color:#C4563A">**aviso**</span> y <mark style="background:#3B78B0">esto</mark> :tiqo-feliz: con nota[^1].\n\n[^1]: La fuente.');
      expect(h, contains('<span style="color:#C4563A"><strong>aviso</strong></span>'));
      expect(h, contains('<mark style="background:#3B78B055">esto</mark>'));
      expect(h, contains('😊'));
      expect(h, contains('La fuente.'));
      expect(h, isNot(contains('[^1]')));
      expect(noteBodyHtml('<script>x</script> <span onclick="x">a</span>'), isNot(contains('style=')));
    });
  });

  testWidgets('la nota pinta colores, pegatinas y notas al pie en su frase', (t) async {
    const text = 'Un <span style="color:#C4563A">aviso **serio**</span> :tiqo-feliz: con nota[^1].';
    await t.pumpWidget(_app(NoteFeet(notes: footnotesOf('$text\n\n[^1]: La fuente.'), child: const Align(alignment: Alignment.topLeft, child: NoteMd(text)))));
    expect(t.takeException(), isNull);
    expect(find.textContaining('span', findRichText: true), findsNothing);
    expect(find.byType(TiqoSticker), findsOneWidget);
    expect(t.widget<Tooltip>(find.byType(Tooltip)).message, 'La fuente.');
    expect(t.getSize(find.byType(NoteMd)).height, lessThan(46));
    await t.pumpWidget(_app(const Align(alignment: Alignment.topLeft, child: NoteMd(':tiqo-dormido:'))));
    expect(t.getSize(find.byType(TiqoSticker)).height, greaterThan(100));
    await t.pumpWidget(_app(const Align(alignment: Alignment.topLeft, child: NoteMd('[^1]: La fuente.'))));
    expect(find.textContaining('La fuente.', findRichText: true), findsOneWidget);
  });

  testWidgets('todas las pegatinas se dibujan', (t) async {
    await t.pumpWidget(_app(Wrap(children: [for (final f in tiqoFaces) TiqoSticker(f.$1)])));
    expect(t.takeException(), isNull);
  });

  Future<Note> open(WidgetTester t, String body, String mode) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final n = Vault.instance.newNote(title: 'Escribir', body: body);
    NoteNav.instance.openNote(n.id);
    NoteNav.instance.setMode(mode);
    await t.pumpWidget(_app(const NotesView()));
    await t.pump(const Duration(milliseconds: 600));
    return n;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('dos puntos y dos letras: flechas, Intro y Esc', (t) async {
    await open(t, '', 'edit');
    await t.enterText(_body, 'Vamos :coh');
    await t.pump();
    expect(find.byType(EmojiPanel), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(t.widget<TextField>(_body).controller!.text, 'Vamos 🚀');
    expect(recentEmojis().first, '🚀');
    expect(find.byType(EmojiPanel), findsNothing);
    await t.enterText(_body, 'Vamos :tiqo');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(t.widget<TextField>(_body).controller!.text, matches(RegExp(r'^Vamos :tiqo-[a-z]+:$')));
    await t.enterText(_body, 'Vamos :coh');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.byType(EmojiPanel), findsNothing);
    await t.enterText(_body, 'A las 10:30');
    await t.pump();
    expect(find.byType(EmojiPanel), findsNothing);
    await close(t);
  });

  testWidgets('al seleccionar sale la barra y el color se guarda', (t) async {
    final n = await open(t, 'uno dos tres', 'edit');
    await t.showKeyboard(_body);
    final c = t.widget<TextField>(_body).controller!;
    c.selection = const TextSelection(baseOffset: 4, extentOffset: 7);
    await t.pump();
    expect(find.byType(InkBar), findsNothing);
    await t.pump(const Duration(milliseconds: 700));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(InkBar), findsOneWidget);
    await t.tap(find.byType(InkSwatch).first);
    await t.pump();
    expect(c.text, 'uno <span style="color:#C4563A">dos</span> tres');
    await t.pump(const Duration(seconds: 2));
    flushSaves('n:${n.id}');
    expect(n.body, c.text);
    await close(t);
  });

  group('leer en voz alta', () {
    test('salta lo que no se puede decir y parte lo largo', () {
      final p = spokenParts('---\ntags: x\n---\n\n# Título\n\nHola **a** todos :tiqo-feliz: y <span style="color:#C4563A">ya</span>[^1].\n\n```dart\nx\n```\n\n\$\$\nx\n\$\$\n\n${'Una frase cualquiera. ' * 90}');
      expect(p.first.text, 'Título.');
      expect(p[1].text, 'Hola a todos y ya.');
      expect(p.length, greaterThan(4));
      expect(p.every((x) => x.text.length <= 701), isTrue);
    });
    test('el idioma sale del texto', () {
      expect(spokenLang('La casa de los libros que hay en la calle'), 'es');
      expect(spokenLang('The house of the books that is in the street'), 'en');
    });
    test('pausa, sigue por donde iba y termina', () async {
      final said = <String>[];
      var gate = Completer<void>();
      TiqoVoice.fake = (s) {
        said.add(s);
        return gate.future;
      };
      addTearDown(() => TiqoVoice.fake = null);
      final r = ReadAloud.instance;
      expect(r.start('n', 'Uno.\n\nDos.\n\nTres.'), isTrue);
      await pumpEventQueue();
      expect(said, ['Uno.']);
      var g = gate;
      gate = Completer<void>();
      g.complete();
      await pumpEventQueue();
      expect((said.last, r.at, r.now!.start), ('Dos.', 1, 6));
      r.toggle();
      await pumpEventQueue();
      expect((r.playing, r.active), (false, true));
      r.toggle();
      await pumpEventQueue();
      expect(said, ['Uno.', 'Dos.', 'Dos.']);
      gate.complete();
      await pumpEventQueue();
      expect(said.last, 'Tres.');
      expect(r.active, isFalse);
    });
    test('si la voz falla se queda en pausa, no pasa de largo', () async {
      TiqoVoice.fake = (_) async => throw 'sin voz';
      addTearDown(() => TiqoVoice.fake = null);
      ReadAloud.instance.start('n', 'Uno.\n\nDos.');
      await pumpEventQueue();
      expect((ReadAloud.instance.playing, ReadAloud.instance.at), (false, 0));
      ReadAloud.instance.stop();
    });
    testWidgets('sin voz no hay botón; con ella se lee y se ve por dónde va', (t) async {
      await open(t, 'Uno.\n\nDos.', 'read');
      expect(find.byTooltip('Leer en voz alta'), findsNothing);
      await close(t);
      final gate = Completer<void>();
      TiqoVoice.fake = (_) => gate.future;
      await open(t, 'Uno.\n\nDos.', 'read');
      await t.tap(find.byTooltip('Leer en voz alta'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('1 / 2'), findsOneWidget);
      expect(t.widgetList<AnimatedOpacity>(find.descendant(of: find.byType(SpokenBlock), matching: find.byType(AnimatedOpacity))).map((w) => w.opacity), [1, 0]);
      await close(t);
      expect(ReadAloud.instance.active, isFalse);
      TiqoVoice.fake = null;
    });
  });

  group('PDF', () {
    test('las hojas no parten líneas y no se atascan con algo más alto que ellas', () {
      final c = pdfCuts(2500, [(980, 1020), (1900, 4000)], page: 1000);
      expect(c.first, (0.0, 980.0));
      expect(c.last.$2, 2500);
      expect(pdfCuts(0, const []), hasLength(1));
    });
    test('archivo bien formado y con su texto', () {
      final w = PdfWriter(title: 'Física ñ');
      w.addPage(rgb: Uint8List(12), w: 2, h: 2, x: 0, y: 0, width: 10, height: 10, words: const [PdfWord('Año', 5, 5, 30, 12)]);
      final b = w.close(), s = latin1.decode(b);
      expect(s, startsWith('%PDF-'));
      final xref = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(s)![1]!);
      expect(s.substring(xref), startsWith('xref'));
      for (final m in RegExp(r'^(\d{10}) 00000 n', multiLine: true).allMatches(s.substring(xref)).indexed) {
        expect(s.substring(int.parse(m.$2[1]!)), startsWith('${m.$1 + 1} 0 obj'));
      }
    });
    testWidgets('los enlaces del PDF se pueden pulsar', (t) async {
      await t.pumpWidget(_app(const SizedBox()));
      final n = Vault.instance.newNote(title: 'Enlaces', body: 'Mira [la guía (larga)](https://example.org/a_(b)?q=ñ&x=1) y https://example.com/hola\n\n| Sitio |\n|---|\n| [correo](mailto:a@example.org) |\n\n[[Otra nota]]');
      final s = latin1.decode((await t.runAsync(() => notePdf(t.element(find.byType(Scaffold)), n)))!);
      final urls = [for (final m in RegExp(r'/S/URI/URI\((.*?)\)>>>>').allMatches(s)) m[1]];
      expect(urls.toSet().toList(), [r'https://example.org/a_\(b\)?q=%C3%B1&x=1', 'https://example.com/hola', 'mailto:a@example.org']);
      for (final m in RegExp(r'/Rect\[([\d.]+) ([\d.]+) ([\d.]+) ([\d.]+)\]').allMatches(s)) {
        expect(double.parse(m[3]!), greaterThan(double.parse(m[1]!) + 5));
        expect(double.parse(m[4]!), greaterThan(double.parse(m[2]!) + 5));
      }
      expect(RegExp(r'/Annots\[').allMatches(s), hasLength(1));
      expect(Vault.instance.byTitle('Otra nota'), isNull);
    });
    testWidgets('una nota larga sale en varias hojas y la app sigue en su modo', (t) async {
      await t.pumpWidget(_app(const SizedBox()));
      final n = Vault.instance.newNote(title: 'Larga', body: '## Uno\n\n${'Un párrafo de prueba con algo de texto para llenar la hoja.\n\n' * 60}\n\n```dart\nfinal x = 1;\n```\n\n\$\$\nx^2\n\$\$');
      final light = C.light;
      final pdf = await t.runAsync(() => notePdf(t.element(find.byType(Scaffold)), n));
      expect(t.takeException(), isNull);
      expect(C.light, light);
      final s = latin1.decode(pdf!);
      expect(int.parse(RegExp(r'/Count (\d+)').firstMatch(s)![1]!), greaterThan(1));
      final streams = [for (final m in RegExp(r'<</Filter/FlateDecode/Length (\d+)>>\nstream\n').allMatches(s)) latin1.decode(const ZLibDecoder().decodeBytes(pdf.sublist(m.end, m.end + int.parse(m[1]!))))];
      final hex = 'párrafo'.codeUnits.map((c) => c.toRadixString(16).padLeft(4, '0')).join();
      expect(streams.any((x) => x.contains('<$hex>')), isTrue);
    });
  });
}
