import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/assistant.dart';
import 'package:tiqo/logic/tiqo_context.dart';

Future<(HttpServer, List<String>)> fake(List<String> replies) async {
  final seen = <String>[];
  final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  var i = 0;
  srv.listen((req) async {
    seen.add(await utf8.decoder.bind(req).join());
    final text = i < replies.length ? replies[i++] : 'fin';
    req.response
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({
        'choices': [
          {'message': {'role': 'assistant', 'content': text}},
        ],
      }));
    await req.response.close();
  });
  return (srv, seen);
}

void main() {
  late AppState s;
  setUpAll(() async {
    await initializeDateFormatting('es');
    final dir = await Directory.systemTemp.createTemp('tiqo_agent');
    s = await AppState.load(path: dir.path);
    await Vault.instance.load();
    s.setSetting('aiProvider', 'custom');
  });

  test('consulta, recibe resultados y actúa en una segunda vuelta', () async {
    final (srv, seen) = await fake([
      'Miro qué tienes de física.\n<tiqo>{"tool":"search_tasks","args":{"query":"física"}}</tiqo>',
      'No tienes nada de física, te lo apunto.\n<tiqo>{"tool":"add_task","args":{"text":"Repasar física mañana"}}</tiqo>',
    ]);
    addTearDown(() => srv.close(force: true));
    s.setSetting('aiBase:custom', 'http://127.0.0.1:${srv.port}/v1');

    final (reply, done) = await askAssistant([ChatMsg('user', '¿Tengo algo de física? Si no, apúntamelo para mañana')]);

    expect(seen, hasLength(2));
    expect(seen[1], contains('<resultados>'));
    expect(seen[1], contains('[search_tasks]'));
    expect(reply, contains('Miro qué tienes de física.'));
    expect(reply, contains('te lo apunto'));
    expect(reply, isNot(contains('<tiqo>')));
    expect(done, hasLength(1));
    expect(s.tasks.values.any((t) => t.title.toLowerCase().contains('repasar física')), isTrue);
  });

  test('con un libro abierto solo va la página, y lee más si se le pide', () async {
    final read = <int>[];
    final book = OpenBook(count: () => 300, at: () => 41, chapters: () => [('Uno', 1), ('Dos', 40)], read: (p) async {
      read.add(p);
      return 'texto de la hoja $p';
    });
    TiqoContext.book = book;
    addTearDown(() => TiqoContext.book = null);
    var (srv, seen) = await fake(['Va de barcos.']);
    s.setSetting('aiBase:custom', 'http://127.0.0.1:${srv.port}/v1');
    await askAssistant([ChatMsg('user', '¿Qué significa esto?')]);
    await srv.close(force: true);
    expect(read, isEmpty);
    expect(seen.single, contains('va por la 41'));
    expect(seen.single, isNot(contains('texto de la hoja')));

    (srv, seen) = await fake(['<tiqo>{"tool":"read_book","args":{"from":40,"to":42}}</tiqo>', 'Resumen.']);
    addTearDown(() => srv.close(force: true));
    s.setSetting('aiBase:custom', 'http://127.0.0.1:${srv.port}/v1');
    final (reply, _) = await askAssistant([ChatMsg('user', 'Resume el capítulo dos')]);
    expect(read, [40, 41, 42]);
    expect(seen.last, contains('texto de la hoja 42'));
    expect(reply, 'Resumen.');

    final part = await OpenBook(count: () => 10, at: () => 1, chapters: () => const [], read: (p) async => 'x' * 50).part(1, 10, 180);
    expect(part, contains('Sigue desde la'));
  });

  test('una acción solo de escritura no gasta otra llamada', () async {
    final (srv, seen) = await fake(['Hecho.\n<tiqo>{"tool":"add_task","args":{"text":"Comprar pan"}}</tiqo>']);
    addTearDown(() => srv.close(force: true));
    s.setSetting('aiBase:custom', 'http://127.0.0.1:${srv.port}/v1');
    final (_, done) = await askAssistant([ChatMsg('user', 'apunta comprar pan')]);
    expect(seen, hasLength(1));
    expect(done, hasLength(1));
  });

  test('si una acción falla, se lo dice y deja que se corrija', () async {
    final (srv, seen) = await fake([
      '<tiqo>{"tool":"complete_task","args":{"task":"tarea que no existe"}}</tiqo>',
      'Esa tarea no existe; no he tocado nada.',
    ]);
    addTearDown(() => srv.close(force: true));
    s.setSetting('aiBase:custom', 'http://127.0.0.1:${srv.port}/v1');
    final (reply, done) = await askAssistant([ChatMsg('user', 'completa la tarea que no existe')]);
    expect(seen, hasLength(2));
    expect(reply, contains('no existe'));
    expect(done, isEmpty);
  });

  test('las acciones se enseñan sin ids ni fechas ISO', () {
    final now = DateTime.now();
    final iso = '${now.year}-12-13';
    final h = humanAction('Creada: [765bc25c] Dentista · fecha ${iso}T10:00 · prioridad high');
    expect(h, isNot(contains('765bc25c')));
    expect(h, isNot(contains(iso)));
    expect(h, contains('13 dic, 10:00'));
    expect(h, contains('prioridad alta'));
  });

  test('no da vueltas sin fin, aunque cada vez pida algo distinto', () async {
    final (srv, seen) = await fake([for (var i = 0; i < 20; i++) '<tiqo>{"tool":"search","args":{"query":"cosa $i"}}</tiqo>']);
    addTearDown(() => srv.close(force: true));
    s.setSetting('aiBase:custom', 'http://127.0.0.1:${srv.port}/v1');
    await askAssistant([ChatMsg('user', 'hola')]);
    expect(seen, hasLength(maxAgentRounds));
  });

  test('si el modelo contesta siempre lo mismo se para antes', () async {
    final (srv, seen) = await fake(List.filled(20, '<tiqo>{"tool":"overview","args":{}}</tiqo>'));
    addTearDown(() => srv.close(force: true));
    s.setSetting('aiBase:custom', 'http://127.0.0.1:${srv.port}/v1');
    await askAssistant([ChatMsg('user', 'hola')]);
    expect(seen.length, lessThan(4));
  });
}
