bool get netSupported => false;

Future<(int, String)> postJson(String url, Map<String, String> headers, String body) async =>
    (0, 'El chat de IA todavía no funciona en la versión web.');

Future<(int, String)> getText(String url, {Map<String, String> headers = const {}}) async => (0, 'No disponible en la versión web.');

class McpHost {
  static bool get running => false;
  static int get port => 0;
  static Future<String?> start(int port, Future<Map<String, dynamic>> Function(Map<String, dynamic>) handle) async => 'No disponible en web';
  static Future<void> stop() async {}
}
