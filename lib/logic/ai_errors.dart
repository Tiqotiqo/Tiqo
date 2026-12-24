import 'dart:convert';

import '../app/lang.dart';
import 'assistant.dart';

String blindModel(String model) => tr('Error: ${modelName(model)} can\'t see images. Pick a model with vision, or remove the image.', 'Error: ${modelName(model)} no ve imágenes. Elige un modelo con visión o quita la imagen.');

String get cutHalfway => tr('Connection error: the answer was cut off halfway. Ask again.', 'Error de conexión: la respuesta se ha cortado a medias. Vuelve a pedírsela.');

(String, String) serviceSays(String body) {
  try {
    var j = jsonDecode(body);
    if (j is List && j.isNotEmpty) j = j.first;
    if (j is! Map) return ('', '');
    final e = j['error'];
    if (e is Map) return ('${e['message'] ?? ''}', [e['code'], e['type'], e['status'], if (e['metadata'] case final Map m) m['error_type']].whereType<String>().join(' '));
    return ('${e ?? j['detail'] ?? j['message'] ?? ''}', '');
  } catch (_) {
    return ('', '');
  }
}

String httpError(int code, String body, AiProvider p, {bool images = false, String model = ''}) {
  bool has(String t, String re) => RegExp(re, caseSensitive: false).hasMatch(t);
  if (images && const {400, 404, 415, 422, 500}.contains(code) && has(body, r'image|vision|multimodal|modalit|content.*(string|type)')) return blindModel(model);
  if (code == 0) {
    if (const {'Cancelado', 'Canceled'}.contains(body)) return body;
    if (!p.local) return tr('Connection error: $body', 'Error de conexión: $body');
    if (has(body, 'too long to respond|tarda demasiado')) {
      return tr('Connection error: ${p.name} is taking too long. If the model is big, wait for it to load or pick a smaller one.', 'Error de conexión: ${p.name} tarda demasiado. Si el modelo es grande, espera a que cargue o elige uno más pequeño.');
    }
    return tr('Connection error: ${p.name} isn\'t responding. Open it and try again.', 'Error de conexión: no responde ${p.name}. Ábrelo y vuelve a probar.');
  }
  final (msg, kind) = serviceSays(body);
  final all = '$kind $msg';
  final name = p.name, m = model.isEmpty ? tr('that model', 'ese modelo') : '«${modelName(model)}»';
  final badKey = code == 401 || (code == 400 || code == 403) && has(all, r'api[ _]key (is )?(not valid|invalid)|invalid[ _]api[ _]key|API_KEY_INVALID|incorrect api key');
  final noModel = code == 404 || (code == 400 || code == 403) && has(all, r'model_not_found|model_decommissioned|decommissioned|not a valid model|model.{0,60}(not found|not exist|no longer)');
  final broke = code == 402 || (code == 429 && p.id != 'gemini' || code == 400 || code == 403) && has(all, r'insufficient_quota|credit_balance|credit balance|insufficient (balance|credit|funds)|spend.?limit|usage_limit_exceeded|key_limit|key limit|billing');
  final tooLong = code == 413 || code == 400 && has(all, r'context_length|context length|context window|maximum context|too long|too many tokens|exceeds? .{0,30}context');

  final why = badKey
      ? p.needsKey
          ? tr('$name doesn\'t accept the key. Copy it again whole, or make a new one.', '$name no acepta la clave. Cópiala otra vez entera o crea una nueva.')
          : tr('$name asks for a valid key. Put it in the setup.', '$name pide una clave válida. Ponla en la configuración.')
      : broke
          ? tr('there\'s no credit left, or you\'ve reached your spending limit in $name. Top up on its website, or choose another AI.', 'no queda saldo o has llegado a tu límite de gasto en $name. Recarga en su web o elige otra IA.')
          : noModel
              ? p.local
                  ? tr('$name doesn\'t have $m. Download it there or pick another in the setup.', '$name no tiene $m. Descárgalo ahí o elige otro en la configuración.')
                  : tr('$name doesn\'t offer $m, or has retired it. Pick another in the setup, under Model.', '$name no ofrece $m o lo ha retirado. Elige otro en la configuración, en Modelo.')
              : tooLong
                  ? tr('too much text at once for $m. Start a new chat or attach less.', 'es demasiado texto de una vez para $m. Empieza un chat nuevo o adjunta menos.')
                  : switch (code) {
                      403 when has(all, 'country|region|location') => tr('$name isn\'t available in your country. Choose another AI.', '$name no está disponible en tu país. Elige otra IA.'),
                      403 => tr('$name won\'t allow this with your key. Check its permissions on their website.', '$name no lo permite con tu clave. Revisa sus permisos en su web.'),
                      429 when p.id == 'gemini' || p.id == 'groq' => tr('you\'ve used up what $name allows for now. Wait a minute; if it goes on, you\'ve reached today\'s limit.', 'has gastado lo que $name deja por ahora. Espera un minuto; si sigue igual, es el límite de hoy.'),
                      429 => tr('too many questions in a row for $name. Wait a minute and ask again.', 'demasiadas preguntas seguidas para $name. Espera un minuto y vuelve a preguntar.'),
                      408 || 504 => tr('$name took too long. Try again.', '$name ha tardado demasiado. Prueba otra vez.'),
                      >= 500 => tr('$name is overloaded or down. It\'s not your setup: try again in a moment.', '$name está saturado o caído. No es cosa tuya: prueba en un momento.'),
                      _ => '',
                    };
  final plain = body.trimLeft().startsWith('<') ? '' : body;
  var detail = (msg.isEmpty && why.isEmpty ? plain : msg).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (detail.length > 160) detail = '${detail.substring(0, 160)}…';
  if (why.isNotEmpty) return 'Error $code: $why${detail.isEmpty ? '' : ' ($detail)'}';
  return 'Error $code: ${detail.isEmpty ? tr('$name rejected the request without saying why.', '$name rechazó la petición sin explicar por qué.') : detail}';
}

String? chatgptError(int code, String kind, String said) {
  final all = '$kind $said';
  bool has(String t) => all.contains(t);
  if (has('usage_limit')) return tr('Error: you\'ve reached your ChatGPT plan\'s usage limit. See when it comes back at chatgpt.com/settings/usage.', 'Error: has llegado al límite de uso de tu plan de ChatGPT. Mira cuándo vuelve en chatgpt.com/settings/usage.');
  if (has('not_eligible')) return tr('Error: your ChatGPT account doesn\'t allow using the plan in other apps. Choose another AI.', 'Error: tu cuenta de ChatGPT no permite usar el plan en otras apps. Elige otra IA.');
  if (has('usage_unavailable') || has('user_unavailable') || code == 503) return tr('Error: ChatGPT can\'t check your plan right now. Try again in a moment.', 'Error: ChatGPT no puede comprobar tu plan ahora mismo. Prueba en un momento.');
  if (code == 401 || has('invalid_user') || has('scope_not_authorized') || has('authorization_context')) return tr('Error: your ChatGPT session expired. Sign in again in the setup.', 'Error: tu sesión de ChatGPT ha caducado. Vuelve a entrar en la configuración.');
  return null;
}
