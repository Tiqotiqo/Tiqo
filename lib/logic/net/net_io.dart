import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../../app/lang.dart';

bool get netSupported => true;

class NetCancel {
  HttpClient? _c;
  bool _cancelled = false;
  bool get cancelled => _cancelled;

  void cancel() {
    _cancelled = true;
    _c?.close(force: true);
  }
}

String netError(Object e) {
  if (e is TimeoutException) return tr('The server is taking too long to respond.', 'El servidor tarda demasiado en responder.');
  if (e is HandshakeException || e is TlsException) return tr('Secure connection (TLS) failed. Check your computer\'s date or proxy.', 'Fallo de conexión segura (TLS). Revisa la fecha del equipo o el proxy.');
  if (e is SocketException) {
    final m = e.osError?.message.toLowerCase() ?? e.message.toLowerCase();
    if (m.contains('refused') || m.contains('rechaz') || e.osError?.errorCode == 10061 || e.osError?.errorCode == 111) {
      return tr('Nothing is listening at that address.', 'No hay nada escuchando en esa dirección.');
    }
    if (m.contains('host') || m.contains('lookup') || m.contains('nombre')) return tr('No internet, or the address doesn\'t exist.', 'Sin internet o la dirección no existe.');
    return tr('Can\'t reach the server.', 'Sin conexión con el servidor.');
  }
  if (e is FormatException) return tr('The address isn\'t valid.', 'La dirección no es válida.');
  if (e is HttpException) return tr('The connection dropped.', 'La conexión se cortó.');
  return '$e';
}

HttpClient _client(NetCancel? cancel) {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  cancel?._c = c;
  return c;
}

Future<(int, String)> postJson(String url, Map<String, String> headers, String body, {NetCancel? cancel}) async {
  final c = _client(cancel);
  try {
    final req = await c.postUrl(Uri.parse(url));
    req.headers.contentType = ContentType.json;
    headers.forEach(req.headers.set);
    req.add(utf8.encode(body));
    final res = await req.close().timeout(const Duration(minutes: 5));
    final text = await res.transform(utf8.decoder).join();
    return (res.statusCode, text);
  } catch (e) {
    return (0, cancel?.cancelled == true ? tr('Canceled', 'Cancelado') : netError(e));
  } finally {
    c.close();
  }
}

Future<(int, String)> postMultipart(String url, Map<String, String> headers, Map<String, String> fields, String fileField, String filename, Uint8List bytes,
    {String mime = 'application/octet-stream', NetCancel? cancel}) async {
  final c = _client(cancel);
  final boundary = '----tiqo${DateTime.now().microsecondsSinceEpoch}';
  try {
    final req = await c.postUrl(Uri.parse(url));
    req.headers.set('content-type', 'multipart/form-data; boundary=$boundary');
    headers.forEach(req.headers.set);
    final b = BytesBuilder(copy: false);
    void line(String t) => b.add(utf8.encode('$t\r\n'));
    fields.forEach((k, v) {
      line('--$boundary');
      line('Content-Disposition: form-data; name="$k"');
      line('');
      line(v);
    });
    line('--$boundary');
    line('Content-Disposition: form-data; name="$fileField"; filename="$filename"');
    line('Content-Type: $mime');
    line('');
    b.add(bytes);
    b.add(utf8.encode('\r\n--$boundary--\r\n'));
    final body = b.takeBytes();
    req.contentLength = body.length;
    req.add(body);
    final res = await req.close().timeout(const Duration(minutes: 5));
    return (res.statusCode, await res.transform(utf8.decoder).join());
  } catch (e) {
    return (0, cancel?.cancelled == true ? tr('Canceled', 'Cancelado') : netError(e));
  } finally {
    c.close();
  }
}

Future<(int, String)> postStream(String url, Map<String, String> headers, String body, void Function(String line) onLine,
    {NetCancel? cancel}) async {
  final c = _client(cancel);
  try {
    final req = await c.postUrl(Uri.parse(url));
    req.headers.contentType = ContentType.json;
    req.headers.set('accept', 'text/event-stream');
    headers.forEach(req.headers.set);
    req.add(utf8.encode(body));
    final res = await req.close().timeout(const Duration(minutes: 2));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return (res.statusCode, await res.transform(utf8.decoder).join());
    }
    await for (final line in res.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(minutes: 2))) {
      if (cancel?.cancelled == true) break;
      onLine(line);
    }
    return (res.statusCode, '');
  } catch (e) {
    return (0, cancel?.cancelled == true ? tr('Canceled', 'Cancelado') : netError(e));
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
    return (0, netError(e));
  } finally {
    c.close();
  }
}

class McpHost {
  static HttpServer? _s;
  static Future<String?>? _starting;
  static bool get running => _s != null;
  static int get port => _s?.port ?? 0;

  static Future<String?> start(int port, Future<Map<String, dynamic>> Function(Map<String, dynamic>) handle) {
    if (_s != null) return Future.value(null);
    return _starting ??= _start(port, handle).whenComplete(() => _starting = null);
  }

  static Future<String?> _start(int port, Future<Map<String, dynamic>> Function(Map<String, dynamic>) handle) async {
    if (port < 1 || port > 65535) return tr('Port $port isn\'t valid.', 'Puerto $port no válido.');
    try {
      _s = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } on SocketException catch (e) {
      final code = e.osError?.errorCode;
      if (code == 10048 || code == 98 || code == 48 || '${e.osError?.message}'.toLowerCase().contains('in use')) {
        return tr('Port $port is in use by another app. Close it or change the port.', 'El puerto $port está ocupado por otra app. Ciérrala o cambia el puerto.');
      }
      return tr('Couldn\'t open port $port: ${netError(e)}', 'No se pudo abrir el puerto $port: ${netError(e)}');
    } catch (e) {
      return tr('Couldn\'t open port $port: $e', 'No se pudo abrir el puerto $port: $e');
    }
    _s!.listen(
      (req) => _serve(req, handle),
      onError: (_) {},
      cancelOnError: false,
    );
    return null;
  }

  static Future<void> _serve(HttpRequest req, Future<Map<String, dynamic>> Function(Map<String, dynamic>) handle) async {
    final res = req.response;
    try {
      final ct = req.headers.contentType?.mimeType;
      if (req.headers.value('origin') != null || (req.method == 'POST' && ct != 'application/json')) {
        res.statusCode = 403;
      } else if (req.method == 'GET') {
        res.statusCode = 405;
      } else if (req.method == 'POST') {
        final body = await utf8.decoder.bind(req).join();
        final msg = jsonDecode(body);
        Future<Map<String, dynamic>> one(Object? m) {
          if (m is! Map) return Future.value(_err(null, -32600, tr('Invalid request', 'Petición no válida')));
          return handle(Map<String, dynamic>.from(m));
        }

        if (msg is List) {
          final out = <Map<String, dynamic>>[];
          for (final m in msg) {
            final r = await one(m);
            if (m is! Map || m['id'] != null) out.add(r);
          }
          if (out.isEmpty) {
            res.statusCode = 202;
          } else {
            res.headers.contentType = ContentType.json;
            res.write(jsonEncode(out));
          }
        } else if (msg is Map && msg['id'] == null) {
          await one(msg);
          res.statusCode = 202;
        } else {
          res.headers.contentType = ContentType.json;
          res.write(jsonEncode(await one(msg)));
        }
      } else {
        res.statusCode = 204;
      }
    } on FormatException catch (e) {
      res.statusCode = 400;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(_err(null, -32700, tr('Invalid JSON: ${e.message}', 'JSON no válido: ${e.message}'))));
    } catch (e) {
      try {
        res.statusCode = 500;
        res.write(jsonEncode(_err(null, -32603, '$e')));
      } catch (_) {}
    }
    try {
      await res.close();
    } catch (_) {}
  }

  static Map<String, dynamic> _err(Object? id, int code, String msg) => {'jsonrpc': '2.0', 'id': id, 'error': {'code': code, 'message': msg}};

  static Future<void> stop() async {
    final s = _s;
    _s = null;
    try {
      await s?.close(force: true);
    } catch (_) {}
  }
}

Future<(int, Uint8List?)> davRequest(String method, String url, {String user = '', String pass = '', Uint8List? body, Map<String, String> headers = const {}}) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final req = await c.openUrl(method, Uri.parse(url)).timeout(const Duration(seconds: 30));
    if (user.isNotEmpty || pass.isNotEmpty) req.headers.set(HttpHeaders.authorizationHeader, 'Basic ${base64Encode(utf8.encode('$user:$pass'))}');
    headers.forEach(req.headers.set);
    if (body != null) {
      req.contentLength = body.length;
      req.add(body);
    }
    final res = await req.close().timeout(const Duration(minutes: 2));
    final b = BytesBuilder(copy: false);
    await for (final part in res) {
      b.add(part);
    }
    return (res.statusCode, b.takeBytes());
  } catch (e) {
    return (0, Uint8List.fromList(utf8.encode(netError(e))));
  } finally {
    c.close();
  }
}
