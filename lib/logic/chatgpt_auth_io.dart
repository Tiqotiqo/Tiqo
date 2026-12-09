import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../app/native/win_native.dart' show openExternal;
import '../data/app_state.dart';
import '../app/lang.dart';

abstract final class ChatgptAuth {
  static const _authorize = 'https://auth.openai.com/api/accounts/authorize';
  static const _token = 'https://auth.openai.com/api/accounts/oauth/token';
  static const _resource = 'https://api.openai.com/v1';
  static const _scope = 'openid profile email offline_access resource.invoke chatgpt.tokens.use.direct';
  static const _key = 'aiKey:chatgpt-session';
  static const usageUrl = 'https://chatgpt.com/settings/usage';

  static bool get supported => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  static HttpServer? _server;
  static Completer<String?>? _refreshing;

  static Map<String, dynamic>? get session {
    final raw = AppState.instance.setting<String>(_key, '');
    if (raw.isEmpty) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static bool get signedIn => session?['refresh_token'] != null;

  static String? get email => session?['email'] as String?;

  static void _save(Map<String, dynamic> s) => AppState.instance.setSetting(_key, jsonEncode(s));

  static String _rand(int n) {
    final r = Random.secure();
    return base64Url.encode(List<int>.generate(n, (_) => r.nextInt(256))).replaceAll('=', '');
  }

  static String _hostId() {
    final s = AppState.instance;
    var id = s.setting<String>('aiChatgptHost', '');
    if (id.isEmpty) {
      id = 'urn:uuid:${const Uuid().v4()}';
      s.setSettingQuiet('aiChatgptHost', id);
    }
    return id;
  }

  static Map<String, dynamic> _claims(String? jwt) {
    if (jwt == null) return {};
    final parts = jwt.split('.');
    if (parts.length < 2) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))) as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<HttpServer> _listen() async {
    try {
      return await HttpServer.bind(InternetAddress.loopbackIPv4, 1455);
    } catch (_) {
      return HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
  }

  static Future<String?> signIn() async {
    if (!supported) return tr('Desktop only.', 'Solo en el ordenador.');
    await _server?.close(force: true);
    final server = _server = await _listen();
    final redirect = 'http://127.0.0.1:${server.port}/auth/callback';
    final verifier = _rand(48);
    final challenge = base64Url.encode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
    final state = _rand(24);
    final nonce = _rand(24);
    final old = session;
    final issued = old?['client_id'] as String?;
    final q = {
      'response_type': 'code',
      'client_id': issued ?? 'dynamic_agent_client',
      if (issued == null) 'agent_name_hint': 'Tiqotiqo',
      'ext_agent_host_id': _hostId(),
      'redirect_uri': redirect,
      'scope': _scope,
      'resource': _resource,
      'state': state,
      'nonce': nonce,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      if (old?['id_token'] != null) 'id_token_hint': old!['id_token'] as String,
    };
    final url = Uri.parse(_authorize).replace(queryParameters: q).toString();
    final got = Completer<Map<String, String>>();
    server.listen((req) async {
      if (req.uri.path != '/auth/callback') {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final p = req.uri.queryParameters;
      req.response.headers.contentType = ContentType.html;
      req.response.write('<!doctype html><meta charset="utf-8"><title>Tiqotiqo</title>'
          '<body style="background:#161616;color:#ECECEC;font-family:system-ui;display:grid;place-items:center;height:100vh;margin:0">');
      req.response.write(tr('<div style="text-align:center"><h2>${p['error'] == null ? 'Done' : 'Couldn\'t sign in'}</h2>', '<div style="text-align:center"><h2>${p['error'] == null ? 'Listo' : 'No se pudo entrar'}</h2>'));
      req.response.write(tr('<p style="color:#A3A3A3">You can close this tab and go back to Tiqotiqo.</p></div></body>', '<p style="color:#A3A3A3">Puedes cerrar esta pestaña y volver a Tiqotiqo.</p></div></body>'));
      await req.response.close();
      if (!got.isCompleted) got.complete(p);
    });
    if (!await openExternal(url)) {
      await server.close(force: true);
      return tr('Couldn\'t open the browser.', 'No se pudo abrir el navegador.');
    }
    Map<String, String> p;
    try {
      p = await got.future.timeout(const Duration(minutes: 5));
    } on TimeoutException {
      await server.close(force: true);
      return tr('Sign-in timed out. Try again.', 'Se acabó el tiempo para entrar. Vuelve a intentarlo.');
    }
    await server.close(force: true);
    _server = null;
    if (p['error'] != null) return p['error'] == 'access_denied' ? tr('You canceled sign-in.', 'Has cancelado el acceso.') : tr('ChatGPT said: ${p['error_description'] ?? p['error']}', 'ChatGPT dijo: ${p['error_description'] ?? p['error']}');
    if (p['state'] != state || p['code'] == null) return tr('The response doesn\'t match. Try again.', 'La respuesta no coincide. Vuelve a intentarlo.');
    final clientId = p['client_id'] ?? issued;
    if (clientId == null) return tr('ChatGPT didn\'t return the app identifier.', 'ChatGPT no devolvió el identificador de la app.');
    final (code, body) = await _post({
      'grant_type': 'authorization_code',
      'client_id': clientId,
      'code': p['code']!,
      'code_verifier': verifier,
      'redirect_uri': redirect,
      'resource': _resource,
    });
    if (code != 200) return tr('Couldn\'t complete sign-in (${code == 0 ? body : 'error $code'}).', 'No se pudo completar la entrada (${code == 0 ? body : 'error $code'}).');
    final t = Map<String, dynamic>.from(jsonDecode(body) as Map);
    final scopes = '${t['scope'] ?? ''}';
    if (scopes.isNotEmpty && !scopes.contains('chatgpt.tokens.use.direct')) return tr('Your account doesn\'t allow using the plan in other apps.', 'Tu cuenta no permitió usar el plan en otras apps.');
    final id = _claims(t['id_token'] as String?);
    if (id['nonce'] != null && id['nonce'] != nonce) return tr('The response doesn\'t match. Try again.', 'La respuesta no coincide. Vuelve a intentarlo.');
    _save({
      'client_id': clientId,
      'access_token': t['access_token'],
      'refresh_token': t['refresh_token'],
      'id_token': t['id_token'],
      'expires_at': DateTime.now().add(Duration(seconds: (t['expires_in'] as num?)?.toInt() ?? 3600)).millisecondsSinceEpoch,
      'email': id['email'],
    });
    return null;
  }

  static Future<(int, String)> _post(Map<String, String> form) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await c.postUrl(Uri.parse(_token));
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      req.write(Uri(queryParameters: form).query);
      final res = await req.close().timeout(const Duration(seconds: 40));
      return (res.statusCode, await res.transform(utf8.decoder).join());
    } catch (e) {
      return (0, '$e');
    } finally {
      c.close();
    }
  }

  static Future<String?> token() async {
    final s = session;
    if (s == null || s['refresh_token'] == null) return null;
    final exp = (s['expires_at'] as num?)?.toInt() ?? 0;
    if (DateTime.now().millisecondsSinceEpoch < exp - 120000) return s['access_token'] as String?;
    final running = _refreshing;
    if (running != null) return running.future;
    final done = _refreshing = Completer<String?>();
    try {
      final (code, body) = await _post({
        'grant_type': 'refresh_token',
        'client_id': s['client_id'] as String,
        'refresh_token': s['refresh_token'] as String,
        'resource': _resource,
      });
      if (code != 200) {
        if (code == 400 || code == 401) signOut(revoke: false);
        done.complete(null);
        return null;
      }
      final t = Map<String, dynamic>.from(jsonDecode(body) as Map);
      final next = {
        ...s,
        'access_token': t['access_token'],
        'refresh_token': t['refresh_token'] ?? s['refresh_token'],
        if (t['id_token'] != null) 'id_token': t['id_token'],
        'expires_at': DateTime.now().add(Duration(seconds: (t['expires_in'] as num?)?.toInt() ?? 3600)).millisecondsSinceEpoch,
      };
      _save(next);
      done.complete(next['access_token'] as String?);
      return next['access_token'] as String?;
    } catch (_) {
      done.complete(null);
      return null;
    } finally {
      _refreshing = null;
    }
  }

  static void signOut({bool revoke = true}) {
    final s = session;
    if (s == null) return;
    final keep = {'client_id': s['client_id']};
    AppState.instance.setSetting(_key, jsonEncode(keep));
    if (!revoke || s['refresh_token'] == null) return;
    unawaited(() async {
      final c = HttpClient();
      try {
        final cfg = await (await c.getUrl(Uri.parse('https://auth.openai.com/.well-known/openid-configuration'))).close();
        final j = jsonDecode(await cfg.transform(utf8.decoder).join()) as Map;
        final url = j['revocation_endpoint'] as String?;
        if (url == null) return;
        final req = await c.postUrl(Uri.parse(url));
        req.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
        req.write(Uri(queryParameters: {'token': '${s['refresh_token']}', 'token_type_hint': 'refresh_token', 'client_id': '${s['client_id']}'}).query);
        await req.close();
      } catch (_) {
      } finally {
        c.close();
      }
    }());
  }
}
