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
  if (cancel?.cancelled == true) c.close(force: true);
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

enum McpDoor { key, noKey, closed }

typedef McpHandle = Future<Map<String, dynamic>?> Function(Object? message, {McpDoor door, Map<String, String>? headers});

class McpHost {
  static HttpServer? _s;
  static Future<String?>? _starting;
  static bool get running => _s != null;
  static int get port => _s?.port ?? 0;

  static const _maxBody = 4 * 1024 * 1024;

  static Future<String?> start(int port, McpHandle handle, {required McpDoor Function(String? authorization) allow}) {
    if (_s != null) return Future.value(null);
    return _starting ??= _start(port, handle, allow).whenComplete(() => _starting = null);
  }

  static Future<String?> _start(int port, McpHandle handle, McpDoor Function(String?) allow) async {
    if (port < 0 || port > 65535) return tr('Port $port isn\'t valid.', 'Puerto $port no válido.');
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
      (req) => _serve(req, handle, allow),
      onError: (_) {},
      cancelOnError: false,
    );
    return null;
  }

  static bool _local(HttpRequest req) {
    final h = req.headers.value('host')?.toLowerCase();
    return h != null && const ['127.0.0.1', 'localhost', '[::1]'].any((x) => h == '$x:$port' || (port == 80 && h == x));
  }

  static Future<void> _serve(HttpRequest req, McpHandle handle, McpDoor Function(String?) allow) async {
    final res = req.response;
    void json(int code, Object body) {
      res.statusCode = code;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(body));
    }

    Future<void> answer() async {
      if (!_local(req) || req.headers.value('origin') != null) return json(403, _err(-32600, 'Forbidden'));
      if (req.uri.path != '/mcp' && req.uri.path != '/mcp/' && req.uri.path != '/') return json(404, _err(-32600, 'Not found'));
      if (req.method != 'POST') {
        res.headers.set('allow', 'POST');
        return json(405, _err(-32600, 'Use POST'));
      }
      final door = allow(req.headers.value('authorization'));
      if (door == McpDoor.closed) {
        res.headers.set('www-authenticate', 'Bearer realm="tiqo"');
        return json(401, _err(-32001, 'The key is missing or wrong. Copy the setup again from Tiqotiqo: Tiqo, Set up, Other apps.'));
      }
      if (req.headers.contentType?.mimeType != 'application/json') return json(415, _err(-32600, 'Content-Type must be application/json'));
      final version = req.headers.value('mcp-protocol-version');
      if (version != null && !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(version)) return json(400, _err(-32600, 'Unsupported protocol version'));
      var size = 0;
      final bytes = BytesBuilder(copy: false);
      await for (final part in req) {
        size += part.length;
        if (size > _maxBody * 16) break;
        if (size <= _maxBody) bytes.add(part);
      }
      if (size > _maxBody) return json(413, _err(-32600, 'Request too large'));
      final Object? msg;
      try {
        msg = jsonDecode(utf8.decode(bytes.takeBytes()));
      } on FormatException {
        return json(400, _err(-32700, 'Parse error'));
      }
      if (msg is List) {
        if (msg.isEmpty) return json(400, _err(-32600, 'Invalid Request'));
        final out = [for (final m in msg.take(50)) ?await handle(m, door: door)];
        if (out.isEmpty) {
          res.statusCode = 202;
        } else {
          json(200, out);
        }
        return;
      }
      final r = await handle(msg, door: door, headers: {for (final k in const ['mcp-protocol-version', 'mcp-method', 'mcp-name', 'user-agent']) k: ?req.headers.value(k)});
      if (r == null) {
        res.statusCode = 202;
      } else {
        final code = r['error'] is Map ? r['error']['code'] : null;
        json(code != null && (r['id'] == null || code == -32020 || code == -32022) ? 400 : (code == -32601 && req.headers.value('mcp-method') != null ? 404 : 200), r);
      }
    }

    try {
      await answer();
    } catch (_) {
      try {
        json(500, _err(-32603, 'Internal error'));
      } catch (_) {}
    }
    try {
      await res.close();
    } catch (_) {}
  }

  static Map<String, dynamic> _err(int code, String msg) => {'jsonrpc': '2.0', 'id': null, 'error': {'code': code, 'message': msg}};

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
