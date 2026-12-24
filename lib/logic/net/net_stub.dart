import 'dart:typed_data';
import '../../app/lang.dart';

bool get netSupported => false;

class NetCancel {
  bool _cancelled = false;
  bool get cancelled => _cancelled;
  void cancel() => _cancelled = true;
}

String netError(Object e) => '$e';

Future<(int, String)> postJson(String url, Map<String, String> headers, String body, {NetCancel? cancel}) async =>
    (0, tr('The AI chat doesn\'t work in the web version yet.', 'El chat de IA todavía no funciona en la versión web.'));

Future<(int, String)> postMultipart(String url, Map<String, String> headers, Map<String, String> fields, String fileField, String filename, Uint8List bytes,
        {String mime = 'application/octet-stream', NetCancel? cancel}) async =>
    (0, tr('Not available in the web version.', 'No disponible en la versión web.'));

Future<(int, String)> postStream(String url, Map<String, String> headers, String body, void Function(String line) onLine,
        {NetCancel? cancel}) async =>
    (0, tr('The AI chat doesn\'t work in the web version yet.', 'El chat de IA todavía no funciona en la versión web.'));

Future<(int, String)> getText(String url, {Map<String, String> headers = const {}}) async => (0, tr('Not available in the web version.', 'No disponible en la versión web.'));

enum McpDoor { key, noKey, closed }

typedef McpHandle = Future<Map<String, dynamic>?> Function(Object? message, {McpDoor door, Map<String, String>? headers});

class McpHost {
  static bool get running => false;
  static int get port => 0;
  static Future<String?> start(int port, McpHandle handle, {required McpDoor Function(String? authorization) allow}) async => tr('Not available on web', 'No disponible en web');
  static Future<void> stop() async {}
}

Future<(int, Uint8List?)> davRequest(String method, String url, {String user = '', String pass = '', Uint8List? body, Map<String, String> headers = const {}}) async =>
    (0, null);
