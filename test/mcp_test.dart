import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/assistant.dart';
import 'package:tiqo/logic/mcp.dart';
import 'package:tiqo/logic/net/net.dart';

void main() {
  late AppState s;
  final v = Vault.instance, mcp = Mcp.instance;
  setUpAll(() async {
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_mcp')).path);
    await v.load();
    s.setSetting('mcpPort', 0);
    expect(await mcp.start(), isNull);
  });
  tearDownAll(mcp.stop);

  Future<(int, dynamic, HttpHeaders)> send(Object? body, {String? auth = 'ok', String method = 'POST', Map<String, String> headers = const {}, String type = 'application/json', String? raw}) async {
    final c = HttpClient();
    final r = await c.open(method, '127.0.0.1', McpHost.port, '/mcp');
    if (method == 'POST') r.headers.set('content-type', type);
    if (auth != null) r.headers.set('authorization', auth == 'ok' ? 'Bearer ${mcp.token}' : auth);
    headers.forEach((k, x) => r.headers.set(k, x));
    if (method == 'POST') r.add(utf8.encode(raw ?? jsonEncode(body)));
    final res = await r.close();
    final t = await utf8.decoder.bind(res).join();
    c.close(force: true);
    return (res.statusCode, t.isEmpty ? null : jsonDecode(t), res.headers);
  }

  Map<String, dynamic> rpc(String m, [Object? p, Object? id = 1]) => {'jsonrpc': '2.0', 'id': ?id, 'method': m, 'params': ?p};
  Future<dynamic> call(String name, [Map args = const {}]) async => (await send(rpc('tools/call', {'name': name, 'arguments': args}))).$2;

  group('puerta', () {
    test('sin clave o con otra, 401 y no pasa nada', () async {
      for (final a in [null, 'Bearer nada', 'Basic x', 'Bearer ${mcp.token}x', 'Bearer ']) {
        final (code, body, h) = await send(rpc('tools/call', {'name': 'add_task', 'arguments': {'text': 'colada'}}), auth: a);
        expect(code, 401, reason: '$a');
        expect(h.value('www-authenticate'), startsWith('Bearer'));
        expect('$body', isNot(contains(mcp.token)));
      }
      expect(s.tasks.values.any((t) => t.title == 'colada'), isFalse);
    });

    test('ni otra web ni otro nombre de equipo entran, aunque traigan la clave', () async {
      expect((await send(rpc('ping'), headers: {'origin': 'http://127.0.0.1:${McpHost.port}'})).$1, 403);
      expect((await send(rpc('ping'), headers: {'host': 'malo.com:${McpHost.port}'})).$1, 403);
      expect((await send(rpc('ping'), headers: {'host': '127.0.0.1.malo.com'})).$1, 403);
      expect((await send(rpc('ping'), headers: {'host': 'localhost:${McpHost.port}'})).$1, 200);
    });

    test('quien ya lo tenía sigue entrando hasta que se exige la clave', () async {
      final old = mcp.token;
      s
        ..setSetting('mcpToken', null)
        ..setSetting('mcpOn', true);
      expect(mcp.token, isNot(old));
      expect(mcp.openDoor, isTrue);
      expect((await send(rpc('ping'), auth: null)).$1, 200);
      expect((await send(rpc('ping'), auth: 'Bearer mala')).$1, 401);
      mcp.requireKey();
      expect((await send(rpc('ping'), auth: null)).$1, 401);
      final was = mcp.token;
      mcp.newToken();
      expect((await send(rpc('ping'), auth: 'Bearer $was')).$1, 401);
      expect((await send(rpc('ping'))).$1, 200);
    });

    test('métodos, tipo y tamaño', () async {
      final (code, _, h) = await send(null, method: 'GET');
      expect(code, 405);
      expect(h.value('allow'), 'POST');
      expect((await send(rpc('ping'), type: 'text/plain')).$1, 415);
      expect((await send(null, raw: '"${'a' * (5 << 20)}"')).$1, 413);
    });
  });

  group('protocolo', () {
    test('initialize acuerda la versión', () async {
      for (final x in Mcp.versions) {
        expect((await send(rpc('initialize', {'protocolVersion': x}))).$2['result']['protocolVersion'], x);
      }
      final r = (await send(rpc('initialize', {'protocolVersion': '1999-01-01', 'clientInfo': {'name': 'Probador'}}))).$2['result'];
      expect(r['protocolVersion'], Mcp.versions.first);
      expect(r['serverInfo']['name'], 'tiqo');
      expect(mcp.client, 'Probador');
    });

    test('errores de JSON-RPC', () async {
      expect((await send(null, raw: '{mal')).$2['error']['code'], -32700);
      expect((await send({'id': 1, 'method': 'ping'})).$2['error']['code'], -32600);
      expect((await send([])).$2['error']['code'], -32600);
      expect((await send(rpc('nada'))).$2['error']['code'], -32601);
      expect((await send(rpc('tools/call', {'name': 'nada'}))).$2['error']['code'], -32602);
      expect((await send(rpc('tools/list', [1]))).$2['error']['code'], -32602);
      expect((await send(rpc('resources/read', {'uri': 'tiqo://note/nada'}))).$2['error']['code'], -32002);
      expect((await send(rpc('ping', null, 'a'))).$2, {'jsonrpc': '2.0', 'id': 'a', 'result': {}});
    });

    test('las notificaciones no llevan respuesta', () async {
      final (code, body, _) = await send(rpc('notifications/initialized', null, null));
      expect(code, 202);
      expect(body, isNull);
      final (_, list, _) = await send([rpc('ping', null, 1), rpc('notifications/x', null, null), rpc('ping', null, 2)]);
      expect(list, hasLength(2));
    });

    test('cada herramienta tiene descripción, esquema cerrado y avisos', () async {
      final tools = (await send(rpc('tools/list'))).$2['result']['tools'] as List;
      expect(tools, hasLength(agentTools.length));
      for (final t in tools) {
        expect(t['description'], isNotEmpty, reason: t['name']);
        expect(t['inputSchema']['type'], 'object');
        expect(t['annotations']['readOnlyHint'], isA<bool>());
      }
      expect(tools.map((t) => t['name']).toSet(), hasLength(tools.length));
    });

    test('recursos y propuestas', () async {
      final n = v.newNote(title: 'Órbitas', body: 'Kepler');
      final sub = v.newSubject('Física');
      v.saveSubject(sub);
      final list = (await send(rpc('resources/list'))).$2['result']['resources'] as List;
      expect(list.map((r) => r['uri']), containsAll(['tiqo://today', 'tiqo://note/${n.id}', 'tiqo://subject/${sub.id}']));
      expect((await send(rpc('resources/read', {'uri': 'tiqo://note/${n.id}'}))).$2['result']['contents'][0]['text'], contains('Kepler'));
      expect((await send(rpc('prompts/get', {'name': 'quiz', 'arguments': {'subject': 'Física'}}))).$2['result']['messages'], hasLength(1));
      expect((await send(rpc('prompts/get', {'name': 'quiz', 'arguments': {'subject': 'Nada'}}))).$2['error']['code'], -32602);
    });
  });

  group('permisos', () {
    test('en solo lectura no se ofrece ni se deja cambiar', () async {
      mcp.setWrites(false);
      final tools = (await send(rpc('tools/list'))).$2['result']['tools'] as List;
      expect(tools.every((t) => t['annotations']['readOnlyHint'] == true), isTrue);
      final r = (await call('add_task', {'text': 'no debe'}))['result'];
      expect(r['isError'], isTrue);
      expect(s.tasks.values.any((t) => t.title == 'no debe'), isFalse);
      mcp.setWrites(true);
    });

    test('argumentos malos: error que el modelo puede leer, y sin tocar nada', () async {
      final n = s.tasks.length;
      for (final a in [<String, Object>{}, {'text': ['x']}, {'text': 'x', 'otro': 1}]) {
        expect((await call('add_task', a))['result']['isError'], isTrue, reason: '$a');
      }
      expect(s.tasks.length, n);
    });

    test('queda apuntado quién ha hecho qué, sin argumentos, y se deshace', () async {
      await send(rpc('initialize', {'protocolVersion': '2025-11-25', 'clientInfo': {'name': 'Probador'}}));
      expect((await call('add_task', {'text': 'Secreto de Laura'}))['result']['isError'], isFalse);
      final c = mcp.calls.first;
      expect(c.tool, 'add_task');
      expect(c.client, 'Probador');
      expect(c.text, isNot(contains('Laura')));
      expect(s.tasks.values.any((t) => t.title == 'Secreto de Laura'), isTrue);
      mcp.undo(c);
      expect(s.tasks.values.any((t) => t.title == 'Secreto de Laura'), isFalse);
    });
  });

  group('herramientas', () {
    (String, bool) run(String n, Map<String, dynamic> a, [ToolUndo? u]) => runToolChecked(n, a, undo: u);
    void ok(String n, Map<String, dynamic> a, [ToolUndo? u]) {
      final (out, bad) = run(n, a, u);
      expect(bad, isFalse, reason: '$n: $out');
    }

    test('borrar y cambiar en bloque se deshace, cada cosa', () {
      final sub = v.newSubject('Historia');
      sub.topics.add(Topic(id: 't1', name: 'Roma'));
      v.saveSubject(sub);
      v.newNote(title: 'Apuntes', body: 'original');
      v.saveBook(v.newBook(title: 'Ulises'));
      for (final (n, a, check) in <(String, Map<String, dynamic>, String Function())>[
        ('delete_note', {'title': 'Apuntes'}, () => '${v.byTitle('Apuntes')?.body}'),
        ('update_note', {'title': 'Apuntes', 'body': 'otra'}, () => '${v.byTitle('Apuntes')?.body}'),
        ('delete_subject', {'subject': 'Historia'}, () => '${v.subjects.values.where((x) => x.name == 'Historia').map((x) => x.topics.length)}'),
        ('set_topic_status', {'subject': 'Historia', 'topic': 'Roma', 'status': 'dominado'}, () => '${v.subjects[sub.id]?.topics.first.status}'),
        ('add_exam', {'subject': 'Historia', 'date': '2027-01-20'}, () => '${v.subjects[sub.id]?.exams.length}'),
        ('delete_book', {'book': 'Ulises'}, () => '${v.books.values.map((b) => b.title)}'),
        ('add_cards', {'subject': 'Historia', 'cards': [{'question': '¿Fundación?', 'answer': '753 a. C.'}]}, () => '${v.notes.length} ${v.subjects[sub.id]?.items.length}'),
        ('create_database', {'name': 'Gastos', 'columns': [{'name': 'Qué'}, {'name': 'Euros', 'type': 'number'}]}, () => '${v.dbs.length}'),
        ('add_to_board', {'board': 'Mapa', 'cards': ['A', 'B'], 'links': [{'from': 'A', 'to': 'B'}]}, () => '${v.boards.length}'),
      ]) {
        final before = check(), u = ToolUndo();
        ok(n, a, u);
        u.close();
        expect(check(), isNot(before), reason: n);
        expect(u.run(), isTrue, reason: n);
        expect(check(), before, reason: n);
      }
    });

    test('bases de datos: filas con su tipo y columnas que no existen', () {
      ok('create_database', {'name': 'Notas', 'columns': [{'name': 'Examen'}, {'name': 'Nota', 'type': 'number'}]});
      ok('add_rows', {'database': 'Notas', 'rows': [{'Examen': 'Uno', 'Nota': 7.5}]});
      ok('update_row', {'database': 'Notas', 'row': 'Uno', 'values': {'Nota': 9}});
      expect(run('read_database', {'database': 'Notas'}).$1, allOf(contains('Uno'), contains('9')));
      expect(run('add_rows', {'database': 'Notas', 'rows': [{'Nada': 1}]}).$2, isTrue);
      expect(v.dbs.values.firstWhere((d) => d.name == 'Notas').rows, hasLength(1), reason: 'la fila a medias no se queda');
    });

    test('con dos parecidas pregunta en vez de elegir', () {
      ok('add_task', {'text': 'Llamar a Ana'});
      ok('add_task', {'text': 'Llamar a Luis'});
      final (out, bad) = run('delete_task', {'task': 'llamar'});
      expect(bad, isTrue);
      expect(out, allOf(contains('Ana'), contains('Luis')));
    });

    test('repartir tareas por días', () {
      ok('add_tasks', {'items': ['p1', 'p2', 'p3', 'p4']});
      final u = ToolUndo();
      ok('update_tasks', {'tasks': ['p1', 'p2', 'p3', 'p4'], 'due': '2027-02-01', 'spread_days': 4}, u);
      u.close();
      final days = s.tasks.values.where((t) => RegExp(r'^p\d$').hasMatch(t.title)).map((t) => t.due!.day).toList()..sort();
      expect(days, [1, 2, 3, 4]);
      expect(u.run(), isTrue);
      expect(s.tasks.values.where((t) => RegExp(r'^p\d$').hasMatch(t.title)).every((t) => t.due == null), isTrue);
    });
  });

  group('la versión sin saludo', () {
    const v = '2026-07-28', k = 'io.modelcontextprotocol';
    Map<String, dynamic> now(String m, [Map p = const {}, String version = v]) => rpc(m, {...p, '_meta': {'$k/protocolVersion': version, '$k/clientInfo': {'name': 'Moderna', 'version': '1'}, '$k/clientCapabilities': {}}});
    Map<String, String> heads(String m, [String? name, String version = v]) => {'mcp-protocol-version': version, 'mcp-method': m, 'mcp-name': ?name};

    test('todo el recorrido, sin initialize', () async {
      var (code, r, _) = await send(now('server/discover'), headers: heads('server/discover'));
      expect(code, 200);
      expect(r['result']['supportedVersions'], [Mcp.modern, ...Mcp.versions]);
      expect(r['result']['_meta']['$k/serverInfo']['name'], 'tiqo');
      for (final m in ['tools/list', 'resources/list', 'resources/templates/list', 'prompts/list']) {
        (code, r, _) = await send(now(m), headers: heads(m));
        expect((code, r['result']['resultType'], r['result']['cacheScope'], r['result']['ttlMs']), (200, 'complete', 'private', 0), reason: m);
      }
      (code, r, _) = await send(now('tools/call', {'name': 'overview', 'arguments': {}}), headers: heads('tools/call', 'overview'));
      expect((code, r['result']['isError'], r['result']['resultType']), (200, false, 'complete'));
      expect(mcp.calls.first.client, 'Moderna');
      expect(mcp.guests.first.name, 'Moderna');
      final uri = 'tiqo://note/nada';
      (code, r, _) = await send(now('resources/read', {'uri': uri}), headers: heads('resources/read', '=?base64?${base64Encode(utf8.encode(uri))}?='));
      expect(r['error']['code'], -32602);
    });

    test('versión rara, cabeceras que no cuadran y método que no existe', () async {
      var (code, r, _) = await send(now('tools/list', {}, '1900-01-01'), headers: heads('tools/list', null, '1900-01-01'));
      expect((code, r['error']['code'], r['error']['data']['requested']), (400, -32022, '1900-01-01'));
      for (final h in [heads('tools/call', 'otra'), heads('tools/call'), heads('tools/list', 'overview'), {'mcp-protocol-version': v}, heads('tools/call', 'overview', '2025-11-25')]) {
        (code, r, _) = await send(now('tools/call', {'name': 'overview'}), headers: h);
        expect((code, r['error']['code']), (400, -32020), reason: '$h');
      }
      for (final m in ['ping', 'nada']) {
        (code, r, _) = await send(now(m), headers: heads(m));
        expect((code, r['error']['code']), (404, -32601));
      }
    });

    test('dos apps a la vez no se confunden, y una clave mala se ve', () async {
      await send(rpc('initialize', {'protocolVersion': '2025-11-25', 'clientInfo': {'name': 'Una'}}), headers: {'user-agent': 'una/1'});
      await send(rpc('initialize', {'protocolVersion': '2025-11-25', 'clientInfo': {'name': 'Otra'}}), headers: {'user-agent': 'otra/1'});
      await send(rpc('tools/call', {'name': 'overview'}), headers: {'user-agent': 'una/1', 'mcp-protocol-version': '2025-11-25'});
      expect(mcp.calls.first.client, 'Una');
      expect(mcp.guests.map((g) => g.name), containsAll(['Una', 'Otra']));
      expect((await send(rpc('tools/list'), auth: 'Bearer mala')).$1, 401);
      expect(mcp.refused, isNotNull);
    });
  });
}
