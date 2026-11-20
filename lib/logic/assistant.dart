import 'dart:convert';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/vault.dart';
import 'net/net.dart';
import 'nlp.dart';

class AiProvider {
  const AiProvider(this.id, this.name, this.base, this.model, {this.kind = 'openai', this.needsKey = true, this.keyUrl, this.local = false});
  final String id;
  final String name;
  final String base;
  final String model;
  final String kind;
  final bool needsKey;

  final String? keyUrl;

  final bool local;
}

const providers = [
  AiProvider('anthropic', 'Claude', 'https://api.anthropic.com/v1', 'claude-opus-5-5', kind: 'anthropic', keyUrl: 'https://console.anthropic.com/settings/keys'),
  AiProvider('openai', 'OpenAI (GPT)', 'https://api.openai.com/v1', 'gpt-4o-mini', keyUrl: 'https://platform.openai.com/api-keys'),
  AiProvider('gemini', 'Google Gemini', 'https://generativelanguage.googleapis.com/v1beta/openai', 'gemini-2.0-flash', keyUrl: 'https://aistudio.google.com/apikey'),
  AiProvider('openrouter', 'OpenRouter', 'https://openrouter.ai/api/v1', 'openrouter/auto', keyUrl: 'https://openrouter.ai/keys'),
  AiProvider('groq', 'Groq', 'https://api.groq.com/openai/v1', 'llama-3.3-70b-versatile', keyUrl: 'https://console.groq.com/keys'),
  AiProvider('mistral', 'Mistral', 'https://api.mistral.ai/v1', 'mistral-small-latest', keyUrl: 'https://console.mistral.ai/api-keys'),
  AiProvider('deepseek', 'DeepSeek', 'https://api.deepseek.com/v1', 'deepseek-chat', keyUrl: 'https://platform.deepseek.com/api_keys'),
  AiProvider('ollama', 'Ollama', 'http://localhost:11434/v1', 'llama3.2', needsKey: false, local: true, keyUrl: 'https://ollama.com/download'),
  AiProvider('lmstudio', 'LM Studio', 'http://localhost:1234/v1', 'local-model', needsKey: false, local: true, keyUrl: 'https://lmstudio.ai'),
  AiProvider('custom', 'Otro (compatible con OpenAI)', 'http://localhost:8080/v1', 'model', needsKey: false, local: true),
];

AiProvider providerById(String id) => providers.firstWhere((p) => p.id == id, orElse: () => providers.first);

Future<(List<String>, String?)> listModels() async {
  final s = AppState.instance;
  final p = providerById(s.setting('aiProvider', 'anthropic'));
  final key = s.setting<String>('aiKey:${p.id}', '');
  final base = s.setting<String>('aiBase:${p.id}', p.base);
  if (p.needsKey && key.isEmpty) return (<String>[], 'Pega primero tu clave.');
  final headers = p.kind == 'anthropic'
      ? {'x-api-key': key, 'anthropic-version': '2026-10-21'}
      : {if (key.isNotEmpty) 'Authorization': 'Bearer $key'};
  final (code, body) = await getText('$base/models${p.kind == 'anthropic' ? '?limit=100' : ''}', headers: headers);
  if (code == 0) {
    return (<String>[], p.local ? 'No responde ${p.name} en $base. ¿Está abierto?' : 'Sin conexión: $body');
  }
  if (code == 401 || code == 403) return (<String>[], 'La clave no es válida o no tiene permiso.');
  if (code < 200 || code >= 300) return (<String>[], 'Error $code del proveedor.');
  try {
    final j = jsonDecode(body);
    final data = (j is Map ? j['data'] : j) as List? ?? const [];
    final ids = [for (final m in data) if (m is Map && m['id'] != null) '${m['id']}'.replaceFirst('models/', '')]..sort();
    return (ids, null);
  } catch (_) {
    return (<String>[], null);
  }
}

String _fmt(Task t) {
  final parts = <String>[t.title];
  if (t.due != null) parts.add('fecha ${t.due!.toIso8601String().substring(0, t.hasTime ? 16 : 10)}');
  if (t.priority != Priority.none) parts.add('prioridad ${t.priority.name}');
  if (t.tags.isNotEmpty) parts.add(t.tags.map((x) => '#$x').join(' '));
  final l = t.listId == null ? null : AppState.instance.lists[t.listId];
  if (l != null) parts.add('lista ${l.name}');
  return '[${t.id.substring(0, 8)}] ${parts.join(' · ')}';
}

Task? _find(String idOrTitle) {
  final s = AppState.instance;
  final q = idOrTitle.toLowerCase().trim();
  for (final t in s.tasks.values) {
    if (t.inTrash) continue;
    if (t.id.startsWith(q)) return t;
  }
  for (final t in s.tasks.values) {
    if (t.isOpen && t.title.toLowerCase() == q) return t;
  }
  for (final t in s.tasks.values) {
    if (t.isOpen && t.title.toLowerCase().contains(q)) return t;
  }
  return null;
}

const toolDefs = [
  {
    'name': 'list_tasks',
    'description': 'Lista tareas de Tiqo. filter: today, tomorrow, week, inbox, all.',
    'inputSchema': {
      'type': 'object',
      'properties': {'filter': {'type': 'string', 'enum': ['today', 'tomorrow', 'week', 'inbox', 'all']}},
    },
  },
  {
    'name': 'add_task',
    'description': 'Crea una tarea. Admite lenguaje natural: "Llamar a Ana mañana a las 10 #trabajo !alta ~Lista".',
    'inputSchema': {
      'type': 'object',
      'properties': {'text': {'type': 'string'}},
      'required': ['text'],
    },
  },
  {
    'name': 'complete_task',
    'description': 'Marca como hecha una tarea por su id (8 primeros caracteres) o por su título.',
    'inputSchema': {
      'type': 'object',
      'properties': {'task': {'type': 'string'}},
      'required': ['task'],
    },
  },
  {
    'name': 'list_notes',
    'description': 'Lista las notas de la bóveda (título y carpeta).',
    'inputSchema': {'type': 'object', 'properties': {}},
  },
  {
    'name': 'read_note',
    'description': 'Devuelve el Markdown de una nota por su título.',
    'inputSchema': {
      'type': 'object',
      'properties': {'title': {'type': 'string'}},
      'required': ['title'],
    },
  },
  {
    'name': 'create_note',
    'description': 'Crea una nota en Markdown en la bóveda.',
    'inputSchema': {
      'type': 'object',
      'properties': {'title': {'type': 'string'}, 'body': {'type': 'string'}, 'folder': {'type': 'string'}},
      'required': ['title', 'body'],
    },
  },
  {
    'name': 'list_habits',
    'description': 'Lista los hábitos y si están hechos hoy.',
    'inputSchema': {'type': 'object', 'properties': {}},
  },
  {
    'name': 'study_overview',
    'description': 'Resumen de estudios: asignaturas, temas por estado y próximos exámenes.',
    'inputSchema': {'type': 'object', 'properties': {}},
  },
  {
    'name': 'search_tasks',
    'description': 'Busca tareas por texto. Admite #etiqueta, ~lista y !alta|media|baja dentro de la consulta.',
    'inputSchema': {
      'type': 'object',
      'properties': {'query': {'type': 'string'}},
      'required': ['query'],
    },
  },
  {
    'name': 'plan_day',
    'description': 'Coloca las tareas de hoy sin hora en los huecos libres del calendario y devuelve el plan.',
    'inputSchema': {'type': 'object', 'properties': {}},
  },
  {
    'name': 'mark_habit',
    'description': 'Marca un hábito como hecho hoy, por su nombre.',
    'inputSchema': {
      'type': 'object',
      'properties': {'habit': {'type': 'string'}},
      'required': ['habit'],
    },
  },
  {
    'name': 'comment_task',
    'description': 'Añade un comentario a una tarea (por id o título).',
    'inputSchema': {
      'type': 'object',
      'properties': {'task': {'type': 'string'}, 'text': {'type': 'string'}},
      'required': ['task', 'text'],
    },
  },
  {
    'name': 'list_filter',
    'description': 'Lista las tareas de un filtro guardado por su nombre. Sin nombre, devuelve los filtros que hay.',
    'inputSchema': {'type': 'object', 'properties': {'name': {'type': 'string'}}},
  },
  {
    'name': 'week_summary',
    'description': 'Resumen en Markdown de lo hecho y lo pendiente esta semana.',
    'inputSchema': {'type': 'object', 'properties': {}},
  },
];

String runTool(String name, Map<String, dynamic> a) {
  final s = AppState.instance;
  final v = Vault.instance;
  switch (name) {
    case 'list_tasks':
      final f = a['filter'] ?? 'today';
      final sm = switch (f) {
        'tomorrow' => SmartList.tomorrow,
        'week' => SmartList.week,
        'inbox' => SmartList.inbox,
        'all' => SmartList.all,
        _ => SmartList.today,
      };
      final list = s.tasksFor(Sel.smart(sm)).where((t) => t.isOpen).toList();
      return list.isEmpty ? 'No hay tareas ($f).' : list.take(80).map(_fmt).join('\n');
    case 'add_task':
      final p = parseQuick('${a['text']}', DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
      final t = s.addParsed(p);
      return 'Creada: ${_fmt(t)}';
    case 'complete_task':
      final t = _find('${a['task']}');
      if (t == null) return 'No encuentro esa tarea.';
      s.complete(t);
      return 'Hecha: ${t.title}';
    case 'list_notes':
      return v.notes.values.map((n) => '${n.title}${n.folder.isEmpty ? '' : ' (${n.folder})'}').join('\n');
    case 'read_note':
      final n = v.byTitle('${a['title']}');
      return n == null ? 'No existe esa nota.' : n.body;
    case 'create_note':
      final n = v.newNote(title: '${a['title']}', body: '${a['body']}', folder: '${a['folder'] ?? ''}');
      return 'Nota creada: ${n.title}';
    case 'list_habits':
      final now = DateTime.now();
      return s.habits.values.where((h) => !h.archived).map((h) => '${h.name}: ${h.doneOn(now) ? 'hecho hoy' : 'pendiente'}').join('\n');
    case 'search_tasks':
      final r = s.search('${a['query']}', includeDone: false);
      return r.isEmpty ? 'Nada encontrado.' : r.take(60).map(_fmt).join('\n');
    case 'plan_day':
      final today = DateTime.now();
      final n = s.autoSchedule(today);
      final timed = s.tasksFor(const Sel.smart(SmartList.today)).where((t) => t.isOpen && t.hasTime).toList()..sort((x, y) => x.due!.compareTo(y.due!));
      return 'Colocadas: $n.\n${timed.map(_fmt).join('\n')}';
    case 'mark_habit':
      final q = '${a['habit']}'.toLowerCase();
      final h = s.habits.values.where((h) => !h.archived && h.name.toLowerCase().contains(q)).firstOrNull;
      if (h == null) return 'No encuentro ese hábito.';
      s.habitTap(h, DateTime.now(), set: h.goal);
      return 'Hecho: ${h.name}';
    case 'comment_task':
      final t = _find('${a['task']}');
      if (t == null) return 'No encuentro esa tarea.';
      s.addComment(t, '${a['text']}');
      return 'Comentado: ${t.title}';
    case 'list_filter':
      final name = '${a['name'] ?? ''}'.toLowerCase();
      if (name.isEmpty) return s.filterList.isEmpty ? 'No hay filtros guardados.' : s.filterList.map((f) => f.name).join('\n');
      final f = s.filterList.where((f) => f.name.toLowerCase().contains(name)).firstOrNull;
      if (f == null) return 'No existe ese filtro.';
      final list = s.tasksFor(Sel.filter(f.id));
      return list.isEmpty ? 'El filtro está vacío.' : list.take(80).map(_fmt).join('\n');
    case 'week_summary':
      final today = dateOnly(DateTime.now());
      final from = addDays(today, -((today.weekday - s.weekStart) % 7));
      return s.summary(from, addDays(today, 1));
    case 'study_overview':
      final b = StringBuffer();
      for (final sub in v.subjects.values) {
        final c = List.filled(4, 0);
        for (final t in sub.topics) {
          c[t.status]++;
        }
        b.writeln('${sub.name}: ${sub.topics.length} temas (sin ver ${c[0]}, visto ${c[1]}, repasado ${c[2]}, dominado ${c[3]})'
            '${sub.nextExam == null ? '' : ', examen ${sub.nextExam!.title} el ${sub.nextExam!.date.toIso8601String().substring(0, 10)}'}');
        for (final t in sub.topics.where((t) => t.status < 2)) {
          b.writeln('  - pendiente: ${t.name}');
        }
      }
      return b.isEmpty ? 'Sin asignaturas.' : b.toString();
  }
  return 'Herramienta desconocida: $name';
}

String _system() {
  final now = DateTime.now();
  return 'Eres el asistente de Tiqo, una app de productividad. Responde en castellano, corto y claro. '
      'Hoy es ${now.toIso8601String().substring(0, 16)}.\n'
      'Para actuar sobre la app, escribe al final una o varias líneas exactamente así:\n'
      '<tiqo>{"tool":"add_task","args":{"text":"..."}}</tiqo>\n'
      'Herramientas: ${toolDefs.map((t) => '${t['name']} (${t['description']})').join('; ')}.\n'
      'Solo usa herramientas si el usuario lo pide o es claramente útil. Tareas de hoy:\n${runTool('list_tasks', {'filter': 'today'})}';
}

final _actRe = RegExp(r'<tiqo>(.*?)</tiqo>', dotAll: true);

Future<(String, List<String>)> askAssistant(List<ChatMsg> history) async {
  final s = AppState.instance;
  final p = providerById(s.setting('aiProvider', 'anthropic'));
  final key = s.setting<String>('aiKey:${p.id}', '');
  final model = s.setting<String>('aiModel:${p.id}', p.model);
  final base = s.setting<String>('aiBase:${p.id}', p.base);
  if (p.needsKey && key.isEmpty) return ('Añade tu clave de ${p.name} en la configuración (arriba a la derecha).', <String>[]);
  final msgs = [for (final m in history.length > 30 ? history.sublist(history.length - 30) : history) {'role': m.role, 'content': m.text}];
  late final (int, String) r;
  if (p.kind == 'anthropic') {
    r = await postJson(
      '$base/messages',
      {
        'x-api-key': key,
        'anthropic-version': '2026-10-21',
        'anthropic-beta': 'server-side-fallback-2026-07-01',
      },
      jsonEncode({'model': model, 'max_tokens': 16000, 'system': _system(), 'messages': msgs, 'fallbacks': 'default'}),
    );
  } else {
    r = await postJson(
      '$base/chat/completions',
      {if (key.isNotEmpty) 'Authorization': 'Bearer $key'},
      jsonEncode({
        'model': model,
        'messages': [
          {'role': 'system', 'content': _system()},
          ...msgs,
        ],
      }),
    );
  }
  final (code, body) = r;
  if (code < 200 || code >= 300) {
    var msg = body;
    try {
      final j = jsonDecode(body);
      msg = j['error']?['message'] ?? body;
    } catch (_) {}
    return ('Error ${code == 0 ? 'de conexión' : code}: $msg', <String>[]);
  }
  String text;
  try {
    final j = jsonDecode(body);
    if (p.kind == 'anthropic') {
      if (j['stop_reason'] == 'refusal') return ('El modelo ha rechazado esta petición.', <String>[]);
      text = [for (final b in (j['content'] as List)) if (b['type'] == 'text') b['text']].join('\n');
    } else {
      text = j['choices'][0]['message']['content'] ?? '';
    }
  } catch (e) {
    return ('Respuesta rara del proveedor: $e', <String>[]);
  }
  final done = <String>[];
  for (final m in _actRe.allMatches(text)) {
    try {
      final a = jsonDecode(m.group(1)!.trim());
      done.add(runTool(a['tool'], Map<String, dynamic>.from(a['args'] ?? {})));
    } catch (_) {}
  }
  return (text.replaceAll(_actRe, '').trim(), done);
}

Future<Map<String, dynamic>> mcpHandle(Map<String, dynamic> m) async {
  final id = m['id'];
  Map<String, dynamic> ok(Object r) => {'jsonrpc': '2.0', 'id': id, 'result': r};
  switch (m['method']) {
    case 'initialize':
      return ok({
        'protocolVersion': (m['params']?['protocolVersion'] as String?) ?? '2025-06-18',
        'capabilities': {'tools': {}},
        'serverInfo': {'name': 'tiqo', 'version': '0.8.0'},
      });
    case 'ping':
      return ok({});
    case 'tools/list':
      return ok({'tools': toolDefs});
    case 'tools/call':
      final name = m['params']?['name'] as String? ?? '';
      final args = Map<String, dynamic>.from(m['params']?['arguments'] ?? {});
      final out = runTool(name, args);
      return ok({
        'content': [
          {'type': 'text', 'text': out},
        ],
        'isError': out.startsWith('Herramienta desconocida'),
      });
    default:
      return {'jsonrpc': '2.0', 'id': id, 'error': {'code': -32601, 'message': 'Método no encontrado'}};
  }
}

Future<String?> startMcp() => McpHost.start(AppState.instance.setting('mcpPort', 7341), mcpHandle);
