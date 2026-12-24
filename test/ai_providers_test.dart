import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/assistant.dart';

class Ask {
  Ask(this.req, this.body);
  final HttpRequest req;
  final Map body;
  String get path => req.uri.path;
  String? head(String k) => req.headers.value(k);

  void json(int code, Object o) => req.response
    ..statusCode = code
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(o));

  void events(List<Object> all, {bool named = false}) {
    req.response.headers.contentType = ContentType('text', 'event-stream', charset: 'utf-8');
    for (final e in all) {
      if (e is Map && named) req.response.write('event: ${e['type']}\n');
      req.response.write(e is String ? '$e\n\n' : 'data: ${jsonEncode(e)}\n\n');
    }
  }
}

Map<String, dynamic> bit(Object? text, [String? end]) => {
      'object': 'chat.completion.chunk',
      'choices': [
        {'index': 0, 'delta': {'content': ?text}, 'finish_reason': end},
      ],
    };

void main() {
  late AppState s;
  final cloud = ['openai', 'gemini', 'openrouter', 'groq', 'mistral', 'deepseek'], compatible = [...cloud, 'ollama', 'lmstudio', 'custom'];

  setUpAll(() async {
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_ai')).path);
    await Vault.instance.load();
  });

  Future<List<Ask>> serve(String id, void Function(Ask a, int i) reply, {String? model}) async {
    final seen = <Ask>[];
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((r) async {
      final t = await utf8.decoder.bind(r).join();
      final a = Ask(r, t.isEmpty ? {} : jsonDecode(t) as Map);
      seen.add(a);
      try {
        reply(a, seen.where((x) => x.req.method == 'POST').length - 1);
        await r.response.close();
      } catch (_) {}
    });
    addTearDown(() => srv.close(force: true));
    final root = 'http://127.0.0.1:${srv.port}';
    chatgptBase = '$root/v1';
    s
      ..setSetting('aiProvider', id)
      ..setSetting('aiKey:$id', 'clave-secreta')
      ..setSetting('aiModel:$id', model)
      ..setSetting('aiBase:$id', '$root/v1');
    if (id == 'chatgpt') {
      s.setSetting('aiKey:chatgpt-session', jsonEncode({'client_id': 'c', 'access_token': 'permiso', 'refresh_token': 'r', 'expires_at': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch}));
    }
    return seen;
  }

  Future<(String, AgentTrace, List<String>)> ask({bool stream = true, String text = 'hola'}) async {
    final trace = AgentTrace(), parts = <String>[];
    final (out, _) = await askAssistant([ChatMsg('user', text)], onDelta: stream ? parts.add : null, trace: trace);
    return (out, trace, parts);
  }

  void talk(Ask a, String id, List<String> parts) {
    if (id == 'anthropic') {
      a.events(named: true, [
        {'type': 'message_start', 'message': {'id': 'm', 'role': 'assistant', 'content': []}},
        {'type': 'content_block_start', 'index': 0, 'content_block': {'type': 'thinking', 'thinking': ''}},
        {'type': 'content_block_delta', 'index': 0, 'delta': {'type': 'thinking_delta', 'thinking': 'pienso'}},
        {'type': 'ping'},
        for (final p in parts) {'type': 'content_block_delta', 'index': 1, 'delta': {'type': 'text_delta', 'text': p}},
        {'type': 'message_delta', 'delta': {'stop_reason': 'end_turn'}},
        {'type': 'message_stop'},
      ]);
    } else if (id == 'chatgpt') {
      a.events(named: true, [
        {'type': 'response.created', 'response': {}},
        for (final p in parts) {'type': 'response.output_text.delta', 'delta': p},
        {'type': 'response.completed', 'response': {'status': 'completed'}},
      ]);
    } else {
      a.events([
        if (id == 'openrouter') ': OPENROUTER PROCESSING',
        if (id == 'deepseek' || id == 'groq') {'choices': [{'index': 0, 'delta': {'role': 'assistant', 'content': null, 'reasoning_content': 'pienso', 'reasoning': 'pienso'}}]},
        if (id == 'mistral') bit([{'type': 'thinking', 'thinking': [{'type': 'text', 'text': 'pienso'}]}]),
        for (final p in parts) bit(id == 'mistral' ? [{'type': 'text', 'text': p}] : p),
        bit(null, 'stop'),
        {'choices': [], 'usage': {'total_tokens': 9}},
        'data: [DONE]',
      ]);
    }
  }

  group('cada servicio contesta', () {
    for (final id in ['anthropic', 'chatgpt', ...compatible]) {
      test('$id: poco a poco, con herramienta y sin enseñar lo que piensa', () async {
        final seen = await serve(id, (a, i) {
          if (a.req.method == 'GET') return a.json(200, {'data': [], 'models': [{'slug': 'gpt-x', 'visibility': 'list'}]});
          talk(a, id, i == 0 ? ['Miro. <tiqo>{"tool":"list_', 'tasks","args":{"filter":"all"}}</tiqo>'] : ['Hola, ', 'ya está']);
        });
        final (out, trace, parts) = await ask();
        expect(trace.error, isEmpty);
        expect(out, 'Miro.\n\nHola, ya está');
        expect(parts, contains('Miro.\n\nHola,'));
        expect(trace.steps.single.tool, 'list_tasks');
        final posts = seen.where((x) => x.req.method == 'POST').toList();
        expect(posts, hasLength(2));
        final a = posts.last, b = a.body;
        expect(b['stream'], isTrue);
        for (final old in ['temperature', 'top_p', 'top_k', 'functions', 'max_tokens']) {
          if (old != 'max_tokens' || id != 'anthropic') expect(b.containsKey(old), isFalse, reason: old);
        }
        if (id == 'anthropic') {
          expect(a.path, '/v1/messages');
          expect(a.head('x-api-key'), 'clave-secreta');
          expect(a.head('anthropic-version'), '2026-10-21');
          expect(b['max_tokens'], greaterThan(0));
          expect((b['messages'] as List).map((m) => m['role']), ['user', 'assistant', 'user']);
        } else if (id == 'chatgpt') {
          expect(a.path, '/v1/responses');
          expect(a.head('authorization'), 'Bearer permiso');
          expect(b['store'], isFalse);
          expect(b['model'], 'gpt-x');
        } else {
          expect(a.path, '/v1/chat/completions');
          expect(a.head('authorization'), 'Bearer clave-secreta');
          expect((b['messages'] as List).first['role'], 'system');
        }
      });
    }

    for (final id in compatible) {
      test('$id: todo junto, aunque se haya pedido poco a poco', () async {
        await serve(id, (a, _) => a.req.method == 'GET' ? a.json(200, {'data': []}) : a.json(200, {'choices': [{'message': {'content': 'Entera'}, 'finish_reason': 'stop'}]}));
        expect((await ask(stream: false)).$1, 'Entera');
        expect((await ask()).$1, 'Entera');
      });
    }

    test('Claude solo pide que otro conteste por él a los modelos que lo admiten', () async {
      for (final (model, on) in [('claude-opus-5-6', true), ('claude-sonnet-5-6', true), ('claude-fable-5-2', true), ('claude-haiku-5-5', false)]) {
        final seen = await serve('anthropic', (a, _) => talk(a, 'anthropic', ['ok']), model: model);
        await ask();
        expect(seen.single.body.containsKey('fallbacks'), on, reason: model);
        expect(seen.single.head('anthropic-beta') != null, on, reason: model);
      }
    });
  });

  group('cuando algo falla se entiende y se sabe qué hacer', () {
    Future<String> fails(String id, int code, Object body, {String? model}) async {
      await serve(id, (a, _) => a.req.method == 'GET' ? a.json(200, {'data': [], 'models': [{'slug': 'gpt-x'}]}) : a.json(code, body), model: model);
      final (out, trace, _) = await ask();
      expect(isAiNotice(out), isTrue, reason: out);
      expect(trace.error, out);
      expect(out, isNot(contains('clave-secreta')));
      return out;
    }

    Map oa(String msg, {String? code, String? type}) => {'error': {'message': msg, 'type': type, 'code': code}};

    test('clave mala', () async {
      expect(await fails('anthropic', 401, {'type': 'error', 'error': {'type': 'authentication_error', 'message': 'invalid x-api-key'}}), contains('no acepta la clave'));
      expect(await fails('openai', 401, oa('Incorrect API key provided: clave-secreta.', code: 'invalid_api_key')), contains('no acepta la clave'));
      expect(await fails('gemini', 400, [{'error': {'code': 400, 'message': 'API key not valid. Please pass a valid API key.', 'status': 'INVALID_ARGUMENT'}}]), contains('no acepta la clave'));
      for (final id in ['openrouter', 'groq', 'mistral', 'deepseek']) {
        expect(await fails(id, 401, oa('Unauthorized')), contains('no acepta la clave'));
      }
      expect(await fails('chatgpt', 401, {'detail': 'nope'}), contains('ha caducado'));
    });

    test('sin saldo no es lo mismo que ir demasiado deprisa', () async {
      expect(await fails('anthropic', 400, {'error': {'type': 'invalid_request_error', 'message': 'Your credit balance is too low to access the API.'}}), contains('saldo'));
      expect(await fails('anthropic', 402, {'error': {'type': 'billing_error', 'message': 'x'}}), contains('saldo'));
      expect(await fails('openai', 429, oa('You have no credits.', code: 'credit_balance_exhausted', type: 'insufficient_quota')), contains('saldo'));
      expect(await fails('deepseek', 402, oa('Insufficient Balance')), contains('saldo'));
      expect(await fails('openrouter', 402, {'error': {'code': 402, 'message': 'Insufficient credits'}}), contains('saldo'));
      expect(await fails('openai', 429, oa('Slow down', code: 'slow_down', type: 'rate_limit_error')), contains('Espera un minuto'));
      expect(await fails('groq', 429, oa('Rate limit reached for model')), contains('límite de hoy'));
      expect(await fails('gemini', 429, [{'error': {'code': 429, 'message': 'You exceeded your current quota, please check your plan and billing details.', 'status': 'RESOURCE_EXHAUSTED'}}]), contains('límite de hoy'));
      expect(await fails('chatgpt', 429, {'error': {'code': 'subscription_sharing_usage_limit_exceeded', 'message': 'x'}}), contains('chatgpt.com/settings/usage'));
      expect(await fails('chatgpt', 403, {'error': {'code': 'subscription_sharing_user_not_eligible', 'message': 'x'}}), contains('no permite usar el plan'));
    });

    test('modelo que no existe o retirado', () async {
      expect(await fails('openai', 404, oa('The model `x` does not exist', code: 'model_not_found'), model: 'x'), allOf(contains('«x»'), contains('Elige otro')));
      expect(await fails('groq', 400, oa('The model has been decommissioned', code: 'model_decommissioned')), contains('Elige otro'));
      expect(await fails('openrouter', 400, {'error': {'code': 400, 'message': 'x/y is not a valid model ID'}}), contains('Elige otro'));
      expect(await fails('anthropic', 404, {'error': {'type': 'not_found_error', 'message': 'model: claude-viejo'}}, model: 'claude-viejo'), contains('Elige otro'));
      expect(await fails('ollama', 404, oa('model "x" not found, try pulling it first'), model: 'x'), contains('Descárgalo'));
    });

    test('demasiado largo, país, saturado y una página en vez de una respuesta', () async {
      expect(await fails('openai', 400, oa('maximum context length is 8 tokens', code: 'context_length_exceeded')), contains('demasiado texto'));
      expect(await fails('groq', 413, oa('Request too large')), contains('demasiado texto'));
      expect(await fails('openai', 403, oa('Country, region, or territory not supported', code: 'unsupported_country_region_territory')), contains('tu país'));
      expect(await fails('anthropic', 529, {'error': {'type': 'overloaded_error', 'message': 'Overloaded'}}), contains('saturado'));
      await serve('mistral', (a, _) => a.req.response
        ..statusCode = 502
        ..write('<html><body>Bad gateway</body></html>'));
      expect((await ask()).$1, allOf(contains('saturado'), isNot(contains('<html'))));
      await serve('custom', (a, _) => a.req.response.write('<html>Router</html>'));
      expect((await ask()).$1, contains('no parece de una IA'));
    });

    test('sin red, o con el programa cerrado', () async {
      for (final (id, says) in [('openai', 'Error de conexión'), ('anthropic', 'Error de conexión'), ('ollama', 'Ábrelo'), ('lmstudio', 'Ábrelo')]) {
        await serve(id, (_, _) {});
        s.setSetting('aiBase:$id', 'http://127.0.0.1:1/v1');
        final (out, _, _) = await ask();
        expect(out, contains(says));
        expect(isAiNotice(out), isTrue);
      }
    });

    for (final id in ['anthropic', 'chatgpt', ...cloud, 'ollama', 'lmstudio']) {
      test('$id: un corte a medias se dice y lo escrito se queda', () async {
        await serve(id, (a, _) {
          if (a.req.method == 'GET') return a.json(200, {'data': [], 'models': [{'slug': 'gpt-x'}]});
          a.events([
            if (id == 'anthropic') {'type': 'content_block_delta', 'delta': {'type': 'text_delta', 'text': 'La célula'}} else if (id == 'chatgpt') {'type': 'response.output_text.delta', 'delta': 'La célula'} else bit('La célula'),
          ]);
        });
        final (_, trace, _) = await ask();
        expect(trace.said, 'La célula');
        expect(trace.error, contains('a medias'));
      });
    }

    test('un fallo con la respuesta ya empezada', () async {
      await serve('anthropic', (a, _) => a.events([
            {'type': 'content_block_delta', 'delta': {'type': 'text_delta', 'text': 'Media'}},
            {'type': 'error', 'error': {'type': 'overloaded_error', 'message': 'Overloaded'}},
          ]));
      var (_, trace, _) = await ask();
      expect(trace.said, 'Media');
      expect(trace.error, contains('saturado'));
      await serve('chatgpt', (a, _) => a.events([{'type': 'response.failed', 'response': {'error': {'code': 'subscription_sharing_usage_limit_exceeded', 'message': 'x'}}}]), model: 'g');
      (_, trace, _) = await ask();
      expect(trace.error, contains('límite de uso'));
      await serve('chatgpt', (a, _) => a.events([
            {'type': 'response.output_text.delta', 'delta': 'Hasta aquí'},
            {'type': 'response.incomplete', 'response': {'incomplete_details': {'reason': 'max_output_tokens'}}},
          ]), model: 'g');
      (_, trace, _) = await ask();
      expect((trace.said, trace.error, trace.cut), ('Hasta aquí', '', true));
    });

    test('una respuesta vacía no se queda en blanco', () async {
      await serve('openai', (a, _) => a.events([bit(null, 'stop'), 'data: [DONE]']));
      expect((await ask()).$1, contains('no ha contestado nada'));
    });
  });

  group('probar', () {
    test('hace una pregunta de verdad y cuenta con qué modelo', () async {
      for (final id in ['anthropic', 'chatgpt', ...compatible]) {
        final seen = await serve(id, (a, _) => a.req.method == 'GET' ? a.json(200, {'data': [{'id': 'm1'}, {'id': 'text-embedding-9'}], 'models': [{'slug': 'm1'}]}) : talk(a, id, ['hola']), model: 'm1');
        final r = await checkAi();
        expect(r.error, isNull, reason: id);
        expect(r.model, 'm1');
        expect(r.models, ['m1']);
        expect(jsonEncode(seen.lastWhere((x) => x.req.method == 'POST').body).length, lessThan(700));
      }
    });

    test('en OpenRouter la lista sale con cualquier clave: se mira aparte', () async {
      final seen = await serve('openrouter', (a, _) => a.path.endsWith('/key') ? a.json(401, {'error': {'code': 401, 'message': 'User not found.'}}) : a.json(a.req.method == 'GET' ? 200 : 401, {'data': [{'id': 'm1'}], 'error': {'message': 'x'}}));
      expect((await checkAi()).error, contains('no acepta la clave'));
      expect(seen.first.path, '/v1/key');
    });

    test('la lista sale bien pero no hay saldo: no dice que funciona', () async {
      await serve('openai', (a, _) => a.req.method == 'GET' ? a.json(200, {'data': [{'id': 'gpt-6-luna'}]}) : a.json(429, {'error': {'code': 'credit_balance_exhausted', 'message': 'x'}}));
      final r = await checkAi();
      expect(r.ok, isFalse);
      expect(r.error, contains('saldo'));
    });

    test('Ollama usa lo que hay descargado, y avisa si no hay nada', () async {
      await serve('ollama', (a, _) => a.req.method == 'GET' ? a.json(200, {'data': [{'id': 'qwen3:8b'}]}) : talk(a, 'ollama', ['hola']));
      expect((await checkAi()).model, 'qwen3:8b');
      expect(s.setting('aiModel:ollama', ''), 'qwen3:8b');
      await serve('ollama', (a, _) => a.json(200, {'data': []}));
      expect((await checkAi()).error, contains('no tiene modelos'));
    });

    test('la dirección vale con la barra final, con la ruta entera o sin http', () async {
      final seen = await serve('custom', (a, _) => a.req.method == 'GET' ? a.json(404, {}) : talk(a, 'custom', ['hola']));
      final base = s.setting('aiBase:custom', '');
      for (final x in ['$base/', '$base/chat/completions', base.replaceFirst('http://', '')]) {
        s.setSetting('aiBase:custom', x);
        expect((await checkAi()).error, isNull, reason: x);
        expect(seen.last.path, '/v1/chat/completions');
      }
    });
  });

  test('el modelo que eligió la persona no se toca; quien no eligió estrena el nuevo', () async {
    final seen = await serve('openai', (a, _) => talk(a, 'openai', ['ok']), model: 'gpt-4o-mini');
    await ask();
    expect(seen.last.body['model'], 'gpt-4o-mini');
    s.setSetting('aiModel:openai', null);
    await ask();
    expect(seen.last.body['model'], providerById('openai').model);
  });

  test('lo que cuesta se dice en preguntas, no en tokens', () {
    for (final p in providers) {
      expect(costText(p, p.model), isNotEmpty);
      expect(costText(p, p.model).toLowerCase(), isNot(contains('token')));
      if (knownModels[p.id] != null && p.id != 'gemini') {
        for (final m in knownModels[p.id]!) {
          expect(hundredQuestions(m), isNotNull, reason: m);
        }
      }
    }
  });
}
