import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/assistant.dart';
import 'package:tiqo/logic/epub.dart';
import 'package:tiqo/logic/paste_lines.dart';
import 'package:tiqo/logic/projects.dart';
import 'package:tiqo/ui/ai/project_know.dart';
import 'package:tiqo/ui/reader/read_marks.dart';
import 'package:tiqo/ui/reader/reader_kit.dart';

import 'epub_fixture.dart';

EpubBook _book(String body) => parseEpub(zipOf({
      'META-INF/container.xml': container,
      'OEBPS/content.opf': '<package><metadata><title>x</title></metadata><manifest><item id="a" href="a.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/></spine></package>',
      'OEBPS/a.xhtml': page(body),
    }));

void main() {
  late AppState s;
  final v = Vault.instance;

  setUpAll(() async {
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_rev')).path);
    await v.load();
  });

  Project make(String name) {
    final p = Project(id: v.newId(), name: name);
    v.saveProject(p);
    return p;
  }

  group('Copias', () {
    test('ninguna clave sale en la copia ni entra desde ella', () {
      for (final k in ['aiKey:groq', 'sttKey:groq', 'mcpToken', 'syncPass']) {
        s.setSetting(k, 'secreto-$k');
      }
      s.setSetting('aiAccounts', '[{"key":"secreto-cuenta"}]');
      expect(s.exportJson(), isNot(contains('secreto-')));
      s.importJson(jsonEncode({'app': 'tiqo', 'settings': {'sttKey:groq': 'ajena'}}));
      expect(s.setting('sttKey:groq', ''), 'secreto-sttKey:groq');
    });

    for (final stream in [false, true]) {
      test('si el servicio repite la clave en su error, no se guarda (${stream ? 'poco a poco' : 'de una vez'})', () async {
        const key = 'gsk_clave-inventada-123';
        final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        srv.listen((r) async {
          await r.drain<void>();
          r.response
            ..statusCode = stream ? 200 : 401
            ..write(stream ? 'data: {"error":{"message":"bad key $key"}}\n\n' : '{"error":{"message":"bad key $key"}}');
          await r.response.close();
        });
        s
          ..setSetting('aiProvider', 'groq')
          ..setSetting('aiKey:groq', key)
          ..setSetting('aiBase:groq', 'http://127.0.0.1:${srv.port}/v1');
        final (text, _) = await askAssistant([ChatMsg('user', 'hola')], onDelta: stream ? (_) {} : null);
        await srv.close(force: true);
        expect(text, contains('bad key'));
        expect(text, isNot(contains(key)));
      });
    }

    test('un proyecto o un chat que no se entiende no arrastra sus archivos', () {
      v.importMap({
        'chats': {
          'project:raro': '{"id":"raro","name":"Raro","color":"azul","files":[{"id":"k9","n":"tema.txt"}]}',
          'know:k9': 'lo que ponía el tema',
          'chat:raro': '{"id":7,"msgs":[{"r":"user","t":"mira","f":[{"n":"a.png","b":"b9"}]}]}',
          'file:b9': 'AAAA',
        },
      });
      expect(v.knowledge('k9'), 'lo que ponía el tema');
      expect(v.chatBlob('b9'), 'AAAA');
      v.importMap({
        'chats': {'project:raro': '{"id":"raro","name":"Raro","files":[]}', 'chat:raro': '{"id":"raro","msgs":[]}'},
      });
      expect(v.knowledge('k9'), isNull, reason: 'ya se entienden y nadie los usa');
      expect(v.chatBlob('b9'), isNull);
    });
  });

  group('Proyectos', () {
    test('un archivo que tarda en leerse no pisa lo que cambió mientras', () async {
      final p = make('Química'), wait = Completer<Uint8List?>();
      final done = KnowLoad.instance.add(p, [('tabla.txt', () => wait.future)]);
      v.reloadChats();
      v.saveProject(v.projects[p.id]!..memory = '- El examen es el lunes');
      wait.complete(utf8.encode('Hidrógeno, helio, litio'));
      expect(await done, isEmpty);
      final now = v.projects[p.id]!;
      expect(now.memories, ['El examen es el lunes']);
      expect(now.files.single.name, 'tabla.txt');
    });

    test('dos tandas de archivos a la vez se cuentan bien', () async {
      final p = make('Dos tandas'), a = Completer<Uint8List?>(), b = Completer<Uint8List?>();
      final one = KnowLoad.instance.add(p, [('a.txt', () => a.future)]);
      final two = KnowLoad.instance.add(p, [('b.txt', () => b.future)]);
      expect(KnowLoad.instance.left(p.id), 2);
      a.complete(utf8.encode('uno'));
      await one;
      expect(KnowLoad.instance.left(p.id), 1);
      b.complete(utf8.encode('dos'));
      await two;
      expect(KnowLoad.instance.left(p.id), 0);
      expect(v.projects[p.id]!.files.length, 2);
    });

    test('recordar algo no resucita un proyecto borrado', () {
      final p = make('Borrado');
      v.deleteProject(p);
      expect(remember(p, 'Prefiere ejemplos'), isNull);
      expect(v.projects.containsKey(p.id), isFalse);
    });
  });

  group('Lector', () {
    test('un subrayado que empieza en un espacio no salta a otra parte', () {
      final e = _book('<p>El faro seguía encendido.</p><p>Nadie sabía por qué el faro seguía encendido.</p>');
      final t = e.blocks[1].text, at = t.indexOf(' faro');
      final m = ReadMark(block: 1, char: at, endBlock: 1, endChar: t.length, text: t.substring(at).trim())..settle(e);
      expect((m.block, m.char), (1, at));
    });

    test('si el archivo ha cambiado, vuelve a su frase más cercana', () {
      final e = _book('<p>Llovía otra vez.</p><p>Un párrafo nuevo.</p><p>Otro más.</p><p>Al salir, llovía. Llovía otra vez.</p>');
      final m = ReadMark(block: 2, char: 0, endBlock: 2, endChar: 16, text: 'Llovía otra vez.')..settle(e);
      expect((m.block, e.blocks[m.block].text.substring(m.char, m.endChar)), (3, 'Llovía otra vez.'));
    });

    test('cambiar de EPUB a PDF y volver no se lleva los subrayados', () {
      final b = v.newBook(title: 'Prueba')
        ..fileName = 'a.epub'
        ..marks = [ReadMark(block: 3, char: 1, endBlock: 3, endChar: 9, text: 'del epub', note: 'mía').toJson(), {'raro': true, 'a': [1]}];
      b.fileName = 'a.pdf';
      expect(marksOf(b), isEmpty);
      keepMarks(b, [ReadMark(page: 4, text: 'del pdf')]);
      expect(marksOf(b).single.text, 'del pdf');
      b.fileName = 'a.epub';
      expect((marksOf(b).single.text, marksOf(b).single.note), ('del epub', 'mía'));
      expect(b.marks.length, 3);
      expect([placeFits('3:20', pdf: true), placeFits('3:20', pdf: false), placeFits('7', pdf: true), placeFits('7', pdf: false)], [false, true, true, false]);
    });

    test('una cita corta no se da por pasada si solo está dentro de otra', () {
      const body = 'Mis notas\n\n> El faro seguía encendido\n> — *p. 3*\n';
      expect(alreadyQuoted(body, '> El faro'), isFalse);
      expect(alreadyQuoted(body, '> El faro seguía encendido'), isTrue);
    });

    test('un libro solo puede abrir enlaces de internet o de correo', () {
      expect(['https://a.es', 'HTTP://a.es', 'mailto:a@b.es'].every(safeLink), isTrue);
      expect(['file:///usr/bin/algo', 'smb://x/y', 'javascript:alert(1)', '/etc/passwd', 'ms-settings:', 'https:', ''].any(safeLink), isFalse);
    });

    test('una lista numerada con un principio absurdo no se atasca', () {
      final e = _book('<ol type="i" start="3000000"><li>Uno</li></ol><ol type="I" start="4"><li>Cuatro</li></ol>');
      expect([for (final b in e.blocks) b.marker], ['3000000.', 'IV.']);
    });
  });

  group('Pegar tareas', () {
    test('lo que cuelga de una ya hecha no se cuelga de la anterior', () {
      expect(pastedTasks('- [ ] Maleta\n  - [ ] Calcetines\n- [x] Billetes\n  - [ ] Imprimirlos\n- [ ] Hotel\n  - [ ] Llamar'), [
        (text: 'Maleta', depth: 0),
        (text: 'Calcetines', depth: 1),
        (text: 'Imprimirlos', depth: 0),
        (text: 'Hotel', depth: 0),
        (text: 'Llamar', depth: 1),
      ]);
    });

    test('las rayas de separar no son tareas', () {
      expect([for (final t in pastedTasks('Pan\n---\n- \n* * *\nLeche')) t.text], ['Pan', 'Leche']);
    });
  });

  test('un libro borrado con el lector abierto no vuelve a la balda', () {
    final v = Vault.instance;
    final b = v.newBook(title: 'Prueba');
    v.keepReading(b);
    expect(v.books.containsKey(b.id), isTrue);
    v.deleteBook(b);
    v.keepReading(b);
    keepMarks(b, const []);
    expect(v.books.containsKey(b.id), isFalse);
  });
}
