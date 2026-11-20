import 'dart:convert';
import 'dart:io';

bool get netSupported => true;

Future<(int, String)> postJson(String url, Map<String, String> headers, String body) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final req = await c.postUrl(Uri.parse(url));
    req.headers.contentType = ContentType.json;
    headers.forEach(req.headers.set);
    req.add(utf8.encode(body));
    final res = await req.close().timeout(const Duration(minutes: 5));
    final text = await res.transform(utf8.decoder).join();
    return (res.statusCode, text);
  } catch (e) {
    return (0, '$e');
  } finally {
    c.close();
  }
}

Future<(int, String)> getText(String url, {Map<String, String> headers = const {}}) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final u = Uri.parse(url.startsWith('webcal://') ? 'https://${url.substring(9)}' : url);
    final req = await c.getUrl(u);
    headers.forEach(req.headers.set);
    final res = await req.close().timeout(const Duration(minutes: 2));
    final text = await res.transform(utf8.decoder).join();
    return (res.statusCode, text);
  } catch (e) {
    return (0, '$e');
  } finally {
    c.close();
  }
}

class McpHost {
  static HttpServer? _s;
  static bool get running => _s != null;
  static int get port => _s?.port ?? 0;

  static Future<String?> start(int port, Future<Map<String, dynamic>> Function(Map<String, dynamic>) handle) async {
    if (_s != null) return null;
    try {
      _s = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } catch (e) {
      return 'No se pudo abrir el puerto $port: $e';
    }
    _s!.listen((req) async {
      final res = req.response;
      try {
        final ct = req.headers.contentType?.mimeType;
        if (req.headers.value('origin') != null || (req.method == 'POST' && ct != 'application/json')) {
          res.statusCode = 403;
          await res.close();
          return;
        }
        if (req.method == 'GET') {
          res.statusCode = 405;
        } else if (req.method == 'POST') {
          final body = await utf8.decoder.bind(req).join();
          final msg = jsonDecode(body);
          if (msg is List) {
            final out = [for (final m in msg) if (m['id'] != null) await handle(Map<String, dynamic>.from(m))];
            res.headers.contentType = ContentType.json;
            res.write(jsonEncode(out));
          } else if (msg['id'] == null) {
            await handle(Map<String, dynamic>.from(msg));
            res.statusCode = 202;
          } else {
            res.headers.contentType = ContentType.json;
            res.write(jsonEncode(await handle(Map<String, dynamic>.from(msg))));
          }
        } else {
          res.statusCode = 204;
        }
      } catch (e) {
        res.statusCode = 400;
        res.write(jsonEncode({'jsonrpc': '2.0', 'id': null, 'error': {'code': -32700, 'message': '$e'}}));
      }
      await res.close();
    });
    return null;
  }

  static Future<void> stop() async {
    await _s?.close(force: true);
    _s = null;
  }
}
