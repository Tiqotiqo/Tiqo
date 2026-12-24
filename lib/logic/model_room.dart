import 'dart:convert';

import '../data/app_state.dart';
import 'assistant.dart';

enum RoomFrom { user, service, guess }

class ModelRoom {
  const ModelRoom(this.tokens, this.from);
  final int tokens;
  final RoomFrom from;

  static const perToken = 2.5;

  int get chars => (tokens * perToken).round();

  int get answer => ((tokens ~/ 4).clamp(0, 8000) * perToken).round();

  bool get tiny => tokens < 12000;
  bool get small => tokens < 24000;

  static Map<String, dynamic> _known(AppState s) {
    try {
      return Map<String, dynamic>.from(jsonDecode(s.setting<String>('aiWindows', '{}')) as Map);
    } catch (_) {
      return {};
    }
  }

  static ModelRoom of(AppState s, AiProvider p, String model) {
    final mine = s.setting<num>('aiContext:${p.id}', 0).toInt();
    if (mine > 0) return ModelRoom(mine, RoomFrom.user);
    if (p.id == 'groq' ? null : _known(s)['${p.id}/$model'] case final num n when n >= 1000) return ModelRoom(n.toInt(), RoomFrom.service);
    return ModelRoom(
      switch (p.id) {
        'ollama' => 4096,
        'lmstudio' => 8192,
        'groq' => 8000,
        'custom' => 16384,
        'anthropic' => 200000,
        _ => 100000,
      },
      RoomFrom.guess,
    );
  }

  static ModelRoom get now {
    final s = AppState.instance, p = providerById(s.setting('aiProvider', 'anthropic'));
    return of(s, p, s.setting<String>('aiModel:${p.id}', p.model));
  }

  static void learn(AppState s, String provider, Iterable<dynamic> list) {
    final got = <String, int>{};
    for (final m in list) {
      if (m is! Map) continue;
      final id = '${m['id'] ?? m['slug'] ?? m['model'] ?? m['name'] ?? ''}'.replaceFirst('models/', '');
      for (final k in const ['max_input_tokens', 'loaded_context_length', 'context_length', 'context_window', 'max_context_length']) {
        if (m[k] case final num n when n >= 1000 && id.isNotEmpty) {
          got['$provider/$id'] = n.toInt();
          if (id.endsWith(':latest')) got['$provider/${id.substring(0, id.length - 7)}'] = n.toInt();
          break;
        }
      }
    }
    if (got.isEmpty) return;
    final all = _known(s), before = jsonEncode(all);
    final next = jsonEncode(all..addAll(got));
    if (next != before) s.setSetting('aiWindows', next);
  }
}
