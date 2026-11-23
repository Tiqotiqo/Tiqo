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
  if (q.isEmpty || q == 'null') return null;
  if (q.length >= 4) {
    for (final t in s.tasks.values) {
      if (t.inTrash) continue;
      if (t.id.startsWith(q)) return t;
    }
  }
  for (final t in s.tasks.values) {
    if (t.isOpen && t.title.toLowerCase() == q) return t;
  }
  if (q.length < 3) return null;
  for (final t in s.tasks.values) {
    if (t.isOpen && t.title.toLowerCase().contains(q)) return t;
  }
  return null;
}

class _ToolError implements Exception {
  const _ToolError(this.msg);
  final String msg;
}

String? _arg(Map<String, dynamic> a, String key, {bool required = false, int max = 20000}) {
  final v = a[key];
  final t = v == null ? null : (v is String ? v : '$v').trim();
  if (required && (t == null || t.isEmpty)) throw _ToolError('Falta «$key».');
  if (t != null && t.length > max) throw _ToolError('«$key» es demasiado largo.');
  return t;
}

Task _needTask(Map<String, dynamic> a) {
  final t = _find(_arg(a, 'task', required: true)!);
  if (t == null) throw const _ToolError('No encuentro esa tarea.');
  return t;
}

const toolDefs = [
  {
    'name': 'update_task',
    'description': 'Cambia una tarea (por id o título). Solo lo que se pase: title, due (lenguaje natural, "mañana a las 10"; "ninguna" la quita), '
        'priority (alta, media, baja, ninguna), list (nombre de la lista; "bandeja" para la bandeja de entrada).',
    'inputSchema': {
      'type': 'object',
      'properties': {
        'task': {'type': 'string'},
        'title': {'type': 'string'},
        'due': {'type': 'string'},
        'priority': {'type': 'string', 'enum': ['alta', 'media', 'baja', 'ninguna']},
        'list': {'type': 'string'},
      },
      'required': ['task'],
    },
  },
  {
    'name': 'delete_task',
    'description': 'Mueve una tarea a la papelera (por id o título). Se puede deshacer.',
    'inputSchema': {
      'type': 'object',
      'properties': {'task': {'type': 'string'}},
      'required': ['task'],
    },
  },
  {
    'name': 'append_note',
    'description': 'Añade texto al final de una nota de la bóveda por su título.',
    'inputSchema': {
      'type': 'object',
      'properties': {'title': {'type': 'string'}, 'text': {'type': 'string'}},
      'required': ['title', 'text'],
    },
  },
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
  {
    'name': 'overview',
    'description': 'Qué hay en Tiqo: listas, asignaturas, hábitos, notas y cuántas tareas. Úsalo primero si no sabes por dónde empezar.',
    'inputSchema': {'type': 'object', 'properties': {}},
  },
  {
    'name': 'create_list',
    'description': 'Crea una lista de tareas nueva.',
    'inputSchema': {
      'type': 'object',
      'properties': {'name': {'type': 'string'}},
      'required': ['name'],
    },
  },
  {
    'name': 'add_subtask',
    'description': 'Añade una subtarea a una tarea (por id o título). text admite lenguaje natural ("repasar tema 2 mañana").',
    'inputSchema': {
      'type': 'object',
      'properties': {'task': {'type': 'string'}, 'text': {'type': 'string'}},
      'required': ['task', 'text'],
    },
  },
  {
    'name': 'list_calendar',
    'description': 'Eventos y tareas con fecha de un rango. from: fecha (lenguaje natural o AAAA-MM-DD, por defecto hoy); days: 1-31 (por defecto 7).',
    'inputSchema': {
      'type': 'object',
      'properties': {'from': {'type': 'string'}, 'days': {'type': 'integer'}},
    },
  },
  {
    'name': 'add_event',
    'description': 'Crea un evento en el calendario. start en lenguaje natural ("viernes a las 17:00"); minutes: duración (por defecto 60).',
    'inputSchema': {
      'type': 'object',
      'properties': {'title': {'type': 'string'}, 'start': {'type': 'string'}, 'minutes': {'type': 'integer'}},
      'required': ['title', 'start'],
    },
  },
  {
    'name': 'search_notes',
    'description': 'Busca texto en las notas de la bóveda y devuelve títulos con un trozo.',
    'inputSchema': {
      'type': 'object',
      'properties': {'query': {'type': 'string'}},
      'required': ['query'],
    },
  },
  {
    'name': 'list_subjects',
    'description': 'Asignaturas con sus temas (estado), exámenes y materiales. subject: nombre para ver solo una.',
    'inputSchema': {'type': 'object', 'properties': {'subject': {'type': 'string'}}},
  },
  {
    'name': 'add_topic',
    'description': 'Añade uno o varios temas a una asignatura. names: temas separados por saltos de línea o punto y coma.',
    'inputSchema': {
      'type': 'object',
      'properties': {'subject': {'type': 'string'}, 'names': {'type': 'string'}},
      'required': ['subject', 'names'],
    },
  },
  {
    'name': 'set_topic_status',
    'description': 'Cambia el estado de un tema: sin ver, visto, repasado o dominado.',
    'inputSchema': {
      'type': 'object',
      'properties': {
        'subject': {'type': 'string'},
        'topic': {'type': 'string'},
        'status': {'type': 'string', 'enum': ['sin ver', 'visto', 'repasado', 'dominado']},
      },
      'required': ['subject', 'topic', 'status'],
    },
  },
  {
    'name': 'add_exam',
    'description': 'Añade un examen a una asignatura. date en lenguaje natural o AAAA-MM-DD; kind: Examen, Parcial, Final, Práctica, Trabajo, Oral.',
    'inputSchema': {
      'type': 'object',
      'properties': {'subject': {'type': 'string'}, 'title': {'type': 'string'}, 'date': {'type': 'string'}, 'kind': {'type': 'string'}},
      'required': ['subject', 'date'],
    },
  },
  {
    'name': 'make_study_plan',
    'description': 'Crea un plan de estudio como tareas con fecha en la lista «Estudio»: reparte los temas pendientes de una asignatura '
        'desde mañana hasta el examen (o until), deja el último día para repasar todo. per_day: temas por día (por defecto, lo justo). '
        'Devuelve el plan. Pídeselo antes al usuario si no está claro.',
    'inputSchema': {
      'type': 'object',
      'properties': {'subject': {'type': 'string'}, 'until': {'type': 'string'}, 'per_day': {'type': 'integer'}},
      'required': ['subject'],
    },
  },
];

DateTime? _when(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final iso = DateTime.tryParse(text.trim());
  if (iso != null) return iso;
  return parseQuick(text, DateTime.now()).due;
}

Subject _needSubject(Map<String, dynamic> a) {
  final q = _arg(a, 'subject', required: true)!.toLowerCase();
  final all = Vault.instance.subjects.values;
  final s = all.where((s) => s.name.toLowerCase() == q).firstOrNull ?? all.where((s) => s.name.toLowerCase().contains(q)).firstOrNull;
  if (s == null) throw _ToolError('No existe la asignatura «$q». Asignaturas: ${all.map((s) => s.name).join(', ')}');
  return s;
}

const _topicStates = ['sin ver', 'visto', 'repasado', 'dominado'];

String _subjectText(Subject sub) {
  final b = StringBuffer('## ${sub.name}\n');
  if (sub.teacher.isNotEmpty) b.writeln('Profesor: ${sub.teacher}');
  b.writeln('Temas:');
  for (final t in sub.topics) {
    b.writeln('- ${t.name}: ${_topicStates[t.status.clamp(0, 3)]}');
  }
  if (sub.topics.isEmpty) b.writeln('- (sin temas)');
  final exams = [...sub.exams]..sort((x, y) => x.date.compareTo(y.date));
  if (exams.isNotEmpty) {
    b.writeln('Exámenes:');
    for (final e in exams) {
      b.writeln('- ${e.kind} «${e.title}» el ${e.date.toIso8601String().substring(0, 10)}${e.grade == null ? '' : ', nota ${e.grade}'}');
    }
  }
  final files = sub.items.where((i) => i.kind == 'file').map((i) => i.title).toList();
  if (files.isNotEmpty) b.writeln('Archivos: ${files.join(', ')}');
  return b.toString();
}

String runTool(String name, Map<String, dynamic> a) => runToolChecked(name, a).$1;

(String, bool) runToolChecked(String name, Map<String, dynamic> a) {
  try {
    return (_runTool(name, a), false);
  } on _ToolError catch (e) {
    return (e.msg, true);
  } catch (e) {
    return ('Error en $name: $e', true);
  }
}

String _runTool(String name, Map<String, dynamic> a) {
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
      final p = parseQuick(_arg(a, 'text', required: true, max: 2000)!, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
      final t = s.addParsed(p);
      return 'Creada: ${_fmt(t)}';
    case 'complete_task':
      final t = _needTask(a);
      s.complete(t);
      return 'Hecha: ${t.title}';
    case 'update_task':
      final t = _needTask(a);
      final title = _arg(a, 'title', max: 500) ?? '';
      final due = _arg(a, 'due', max: 200);
      final prio = _arg(a, 'priority')?.toLowerCase();
      final listName = _arg(a, 'list', max: 200);
      if (title.isEmpty && due == null && prio == null && listName == null) throw const _ToolError('No has dicho qué cambiar.');
      ParsedTask? when;
      final clearDue = due != null && const {'', 'ninguna', 'sin fecha', 'none', 'null'}.contains(due.toLowerCase());
      if (due != null && !clearDue) {
        when = parseQuick(due, DateTime.now());
        if (when.due == null) throw _ToolError('No entiendo la fecha «$due».');
      }
      final Priority? p = prio == null
          ? null
          : switch (prio) {
              'alta' || 'high' || '3' => Priority.high,
              'media' || 'medium' || '2' => Priority.medium,
              'baja' || 'low' || '1' => Priority.low,
              'ninguna' || 'none' || 'sin' || '' || '0' => Priority.none,
              _ => throw _ToolError('Prioridad «$prio» no válida: alta, media, baja o ninguna.'),
            };
      String? listId;
      final toInbox = listName != null && const {'', 'bandeja', 'bandeja de entrada', 'inbox'}.contains(listName.toLowerCase());
      if (listName != null && !toInbox) {
        listId = s.activeLists.where((l) => l.name.toLowerCase() == listName.toLowerCase()).firstOrNull?.id ??
            s.activeLists.where((l) => l.name.toLowerCase().contains(listName.toLowerCase())).firstOrNull?.id;
        if (listId == null) throw _ToolError('No existe la lista «$listName».');
      }
      s.update(t, (t) {
        if (title.isNotEmpty) t.title = title;
        if (clearDue) {
          t.due = null;
          t.hasTime = false;
        } else if (when != null) {
          t.due = when.due;
          t.hasTime = when.hasTime;
        }
        if (p != null) t.priority = p;
        if (toInbox) {
          t.listId = null;
          t.sectionId = null;
        } else if (listId != null && listId != t.listId) {
          t.listId = listId;
          t.sectionId = null;
        }
      });
      return 'Cambiada: ${_fmt(t)}';
    case 'delete_task':
      final t = _needTask(a);
      s.trash([t]);
      return 'A la papelera: ${t.title}';
    case 'append_note':
      final text = _arg(a, 'text', required: true)!;
      final n = v.byTitle(_arg(a, 'title', required: true)!);
      if (n == null) throw const _ToolError('No existe esa nota.');
      v.updateNote(n, (n) => n.body = n.body.trimRight().isEmpty ? text : '${n.body.trimRight()}\n\n$text');
      return 'Añadido a ${n.title}';
    case 'list_notes':
      return v.notes.values.map((n) => '${n.title}${n.folder.isEmpty ? '' : ' (${n.folder})'}').join('\n');
    case 'read_note':
      final n = v.byTitle(_arg(a, 'title', required: true)!);
      if (n == null) throw const _ToolError('No existe esa nota.');
      return n.body;
    case 'create_note':
      final n = v.newNote(title: _arg(a, 'title', required: true, max: 300)!, body: _arg(a, 'body') ?? '', folder: _arg(a, 'folder', max: 300) ?? '');
      return 'Nota creada: ${n.title}';
    case 'list_habits':
      final now = DateTime.now();
      return s.habits.values.where((h) => !h.archived).map((h) => '${h.name}: ${h.doneOn(now) ? 'hecho hoy' : 'pendiente'}').join('\n');
    case 'search_tasks':
      final r = s.search(_arg(a, 'query', required: true, max: 500)!, includeDone: false);
      return r.isEmpty ? 'Nada encontrado.' : r.take(60).map(_fmt).join('\n');
    case 'plan_day':
      final today = DateTime.now();
      final n = s.autoSchedule(today);
      final timed = s.tasksFor(const Sel.smart(SmartList.today)).where((t) => t.isOpen && t.hasTime).toList()..sort((x, y) => x.due!.compareTo(y.due!));
      return 'Colocadas: $n.\n${timed.map(_fmt).join('\n')}';
    case 'mark_habit':
      final q = _arg(a, 'habit', required: true)!.toLowerCase();
      final h = s.habits.values.where((h) => !h.archived && h.name.toLowerCase() == q).firstOrNull ??
          s.habits.values.where((h) => !h.archived && h.name.toLowerCase().contains(q)).firstOrNull;
      if (h == null) throw const _ToolError('No encuentro ese hábito.');
      s.habitTap(h, DateTime.now(), set: h.goal);
      return 'Hecho: ${h.name}';
    case 'comment_task':
      final text = _arg(a, 'text', required: true, max: 5000)!;
      final t = _needTask(a);
      s.addComment(t, text);
      return 'Comentado: ${t.title}';
    case 'list_filter':
      final name = (_arg(a, 'name') ?? '').toLowerCase();
      if (name.isEmpty) return s.filterList.isEmpty ? 'No hay filtros guardados.' : s.filterList.map((f) => f.name).join('\n');
      final f = s.filterList.where((f) => f.name.toLowerCase().contains(name)).firstOrNull;
      if (f == null) return 'No existe ese filtro.';
      final list = s.tasksFor(Sel.filter(f.id));
      return list.isEmpty ? 'El filtro está vacío.' : list.take(80).map(_fmt).join('\n');
    case 'week_summary':
      final today = dateOnly(DateTime.now());
      final from = addDays(today, -((today.weekday - s.weekStart) % 7));
      return s.summary(from, addDays(today, 1));
    case 'overview':
      final open = s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && !t.inTrash).length;
      return 'Tareas abiertas: $open\n'
          'Listas: ${s.activeLists.map((l) => l.name).join(', ').ifEmpty('ninguna')}\n'
          'Asignaturas: ${v.subjects.values.map((x) => x.name).join(', ').ifEmpty('ninguna')}\n'
          'Hábitos: ${s.habits.values.where((h) => !h.archived).map((h) => h.name).join(', ').ifEmpty('ninguno')}\n'
          'Notas: ${v.notes.length}\n'
          'Cuentas atrás: ${s.countdowns.values.map((c) => c.title).join(', ').ifEmpty('ninguna')}';
    case 'create_list':
      final name = _arg(a, 'name', required: true, max: 120)!;
      if (s.activeLists.any((l) => l.name.toLowerCase() == name.toLowerCase())) return 'Ya existe la lista «$name».';
      s.addList(name);
      return 'Lista creada: $name';
    case 'add_subtask':
      final parent = _needTask(a);
      final p = parseQuick(_arg(a, 'text', required: true, max: 2000)!, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
      final t = s.addParsed(p, parentId: parent.id);
      return 'Subtarea de «${parent.title}»: ${_fmt(t)}';
    case 'list_calendar':
      final from = dateOnly(_when(_arg(a, 'from')) ?? DateTime.now());
      final days = ((a['days'] is num) ? (a['days'] as num).toInt() : 7).clamp(1, 31);
      final b = StringBuffer();
      for (var i = 0; i < days; i++) {
        final d = addDays(from, i);
        final items = <String>[
          for (final e in s.eventsOn(d)) '  - ${e.allDay ? 'todo el día' : '${e.start.toIso8601String().substring(11, 16)}-${e.end.toIso8601String().substring(11, 16)}'} ${e.title} (evento)',
          for (final t in s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.inTrash && t.due != null && dateOnly(t.due!) == d)) '  - ${t.hasTime ? t.due!.toIso8601String().substring(11, 16) : 'sin hora'} ${_fmt(t)}',
        ];
        if (items.isEmpty) continue;
        b
          ..writeln(d.toIso8601String().substring(0, 10))
          ..writeln(items.join('\n'));
      }
      return b.isEmpty ? 'Nada en esos días.' : b.toString();
    case 'add_event':
      final title = _arg(a, 'title', required: true, max: 300)!;
      final start = _when(_arg(a, 'start', required: true));
      if (start == null) throw const _ToolError('No entiendo cuándo empieza.');
      final mins = ((a['minutes'] is num) ? (a['minutes'] as num).toInt() : 60).clamp(5, 24 * 60);
      final e = s.saveEvent(CalEvent(id: newId(), title: title, start: start, end: start.add(Duration(minutes: mins))));
      return 'Evento creado: ${e.title} el ${e.start.toIso8601String().substring(0, 16).replaceFirst('T', ' ')}';
    case 'search_notes':
      final q = _arg(a, 'query', required: true, max: 300)!.toLowerCase();
      final hits = <String>[];
      for (final n in v.notes.values) {
        final i = n.body.toLowerCase().indexOf(q);
        if (i < 0 && !n.title.toLowerCase().contains(q)) continue;
        final from = (i < 0 ? 0 : i - 40).clamp(0, n.body.length);
        final to = (from + 140).clamp(0, n.body.length);
        hits.add('${n.title}: …${n.body.substring(from, to).replaceAll('\n', ' ')}…');
        if (hits.length >= 20) break;
      }
      return hits.isEmpty ? 'Nada en las notas.' : hits.join('\n');
    case 'list_subjects':
      final q = _arg(a, 'subject');
      if (q != null && q.isNotEmpty) return _subjectText(_needSubject(a));
      return v.subjects.isEmpty ? 'Sin asignaturas.' : v.subjects.values.map(_subjectText).join('\n');
    case 'add_topic':
      final sub = _needSubject(a);
      final names = _arg(a, 'names', required: true)!.split(RegExp(r'[\n;]')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
      for (final n in names) {
        if (!sub.topics.any((t) => t.name.toLowerCase() == n.toLowerCase())) sub.topics.add(Topic(id: v.newId(), name: n));
      }
      v.saveSubject(sub);
      return 'Temas en ${sub.name}: ${names.join(', ')}';
    case 'set_topic_status':
      final sub = _needSubject(a);
      final tq = _arg(a, 'topic', required: true)!.toLowerCase();
      final topic = sub.topics.where((t) => t.name.toLowerCase() == tq).firstOrNull ?? sub.topics.where((t) => t.name.toLowerCase().contains(tq)).firstOrNull;
      if (topic == null) throw _ToolError('No existe el tema «$tq» en ${sub.name}.');
      final st = _topicStates.indexOf(_arg(a, 'status', required: true)!.toLowerCase());
      if (st < 0) throw const _ToolError('Estado no válido: sin ver, visto, repasado o dominado.');
      topic.status = st;
      topic.last = DateTime.now();
      v.saveSubject(sub);
      return '${topic.name}: ${_topicStates[st]}';
    case 'add_exam':
      final sub = _needSubject(a);
      final date = _when(_arg(a, 'date', required: true));
      if (date == null) throw const _ToolError('No entiendo la fecha.');
      final kind = _arg(a, 'kind', max: 40) ?? 'Examen';
      final title = _arg(a, 'title', max: 200) ?? kind;
      sub.exams.add(Exam(id: v.newId(), title: title.isEmpty ? kind : title, date: dateOnly(date), kind: kind.isEmpty ? 'Examen' : kind));
      v.saveSubject(sub);
      return '$kind de ${sub.name} el ${date.toIso8601String().substring(0, 10)}';
    case 'make_study_plan':
      final sub = _needSubject(a);
      final today = dateOnly(DateTime.now());
      final end = dateOnly(_when(_arg(a, 'until')) ?? sub.nextExam?.date ?? addDays(today, 14));
      final pending = sub.topics.where((t) => t.status < 2).toList();
      if (pending.isEmpty) return 'Todos los temas de ${sub.name} están repasados o dominados.';
      final studyDays = end.difference(today).inDays - 1;
      if (studyDays < 1) throw const _ToolError('No hay días entre mañana y la fecha final.');
      final perDay = (a['per_day'] is num) ? (a['per_day'] as num).toInt().clamp(1, 10) : (pending.length / studyDays).ceil().clamp(1, 10);
      final list = s.activeLists.where((l) => l.name.toLowerCase() == 'estudio').firstOrNull ?? s.addList('Estudio');
      final lines = <String>[];
      var d = addDays(today, 1);
      for (var i = 0; i < pending.length; i += perDay) {
        if (!d.isBefore(end)) d = addDays(end, -1);
        for (final t in pending.skip(i).take(perDay)) {
          final task = s.addParsed(parseQuick('${sub.name}: ${t.status == 0 ? 'estudiar' : 'repasar'} ${t.name}', DateTime.now()), day: d);
          s.update(task, (x) {
            x.listId = list.id;
            x.due = d;
            x.hasTime = false;
            x.tags = {...x.tags, 'estudio'}.toList();
          });
          lines.add('${d.toIso8601String().substring(0, 10)}: ${task.title}');
        }
        d = addDays(d, 1);
      }
      final review = addDays(end, -1);
      if (review.isAfter(today)) {
        final r = s.addParsed(parseQuick('${sub.name}: repaso general', DateTime.now()), day: review);
        s.update(r, (x) {
          x.listId = list.id;
          x.due = review;
          x.hasTime = false;
          x.priority = Priority.high;
        });
        lines.add('${review.toIso8601String().substring(0, 10)}: ${r.title}');
      }
      return 'Plan de ${sub.name} hasta ${end.toIso8601String().substring(0, 10)} (lista Estudio):\n${lines.join('\n')}';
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
  throw _ToolError('Herramienta desconocida: $name');
}

String _system() {
  final now = DateTime.now();
  return 'Eres el asistente de Tiqo, una app de productividad y estudio. Responde en castellano, corto y claro. '
      'Hoy es ${now.toIso8601String().substring(0, 16)} (${const ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'][now.weekday - 1]}).\n'
      'Cómo es Tiqo: tareas (con fecha, hora, prioridad, etiquetas #, lista y subtareas), listas, calendario con eventos, '
      'hábitos, notas en Markdown con [[enlaces]] en una bóveda, asignaturas con temas (sin ver, visto, repasado, dominado), '
      'exámenes y archivos, cuentas atrás y Focus. Para un plan de estudio: mira la asignatura con list_subjects, '
      'añade temas o el examen si faltan y usa make_study_plan. Antes de crear muchas cosas, di qué vas a hacer.\n'
      'Para actuar sobre la app, escribe al final una o varias líneas exactamente así:\n'
      '<tiqo>{"tool":"add_task","args":{"text":"..."}}</tiqo>\n'
      'Herramientas: ${toolDefs.map((t) => '${t['name']} (${t['description']})').join('; ')}.\n'
      'Solo usa herramientas si el usuario lo pide o es claramente útil. Tareas de hoy:\n${runTool('list_tasks', {'filter': 'today'})}';
}

final _actRe = RegExp(r'<tiqo>(.*?)</tiqo>', dotAll: true);

String visibleReply(String text) {
  var t = text.replaceAll(_actRe, '');
  final open = t.lastIndexOf('<tiqo');
  if (open >= 0) t = t.substring(0, open);
  final lt = t.lastIndexOf('<');
  if (lt >= 0 && lt > t.length - 6 && '<tiqo>'.startsWith(t.substring(lt))) t = t.substring(0, lt);
  return t.trim();
}

bool _isAppNotice(ChatMsg m) =>
    m.role == 'assistant' && (m.text.startsWith('Añade tu clave') || m.text.startsWith('Error') || m.text.startsWith('Respuesta rara'));

List<Map<String, String>> _cleanHistory(List<ChatMsg> history) {
  final out = <Map<String, String>>[];
  for (final m in history.length > 30 ? history.sublist(history.length - 30) : history) {
    final text = m.text.trim();
    if (text.isEmpty || _isAppNotice(m) || (m.role != 'user' && m.role != 'assistant')) continue;
    if (out.isEmpty && m.role != 'user') continue;
    if (out.isNotEmpty && out.last['role'] == m.role) {
      out.last['content'] = '${out.last['content']}\n\n$text';
    } else {
      out.add({'role': m.role, 'content': text});
    }
  }
  return out;
}

String _httpError(int code, String body, AiProvider p) {
  if (code == 0) return body == 'Cancelado' ? body : 'Error de conexión: ${p.local ? 'no responde ${p.name}. ¿Está abierto?' : body}';
  var msg = '';
  try {
    final j = jsonDecode(body);
    final e = j is Map ? j['error'] : null;
    msg = '${e is Map ? e['message'] ?? '' : e ?? ''}';
  } catch (_) {}
  final why = switch (code) {
    401 || 403 => 'la clave no es válida o no tiene permiso.',
    404 => 'no existe ese modelo o esa dirección.',
    413 => 'la conversación es demasiado larga. Vacía el chat.',
    429 => 'demasiadas peticiones o sin saldo. Espera un poco.',
    500 || 502 || 503 || 529 => '${p.name} está saturado. Prueba en un momento.',
    _ => '',
  };
  final detail = msg.isEmpty ? (body.length > 160 ? '${body.substring(0, 160)}…' : body) : msg;
  return 'Error $code: ${why.isEmpty ? detail : '$why${msg.isEmpty ? '' : ' ($msg)'}'}';
}

Future<(String, List<String>)> askAssistant(List<ChatMsg> history, {void Function(String text)? onDelta, NetCancel? cancel}) async {
  final s = AppState.instance;
  final p = providerById(s.setting('aiProvider', 'anthropic'));
  final key = s.setting<String>('aiKey:${p.id}', '');
  final model = s.setting<String>('aiModel:${p.id}', p.model);
  final base = s.setting<String>('aiBase:${p.id}', p.base);
  if (p.needsKey && key.isEmpty) return ('Añade tu clave de ${p.name} en la configuración (arriba a la derecha).', <String>[]);
  final msgs = _cleanHistory(history);
  if (msgs.isEmpty) return ('', <String>[]);
  final anthropic = p.kind == 'anthropic';
  final stream = onDelta != null;
  final url = anthropic ? '$base/messages' : '$base/chat/completions';
  final headers = anthropic
      ? {'x-api-key': key, 'anthropic-version': '2026-10-21', 'anthropic-beta': 'server-side-fallback-2026-07-01'}
      : {if (key.isNotEmpty) 'Authorization': 'Bearer $key'};
  final body = jsonEncode(anthropic
      ? {'model': model, 'max_tokens': stream ? 64000 : 16000, 'system': _system(), 'messages': msgs, 'fallbacks': 'default', if (stream) 'stream': true}
      : {
          'model': model,
          'messages': [
            {'role': 'system', 'content': _system()},
            ...msgs,
          ],
          if (stream) 'stream': true,
        });

  String text;
  if (stream) {
    final b = StringBuffer();
    String? stop, streamErr;
    var shown = '';
    final (code, err) = await postStream(url, headers, body, (line) {
      if (!line.startsWith('data:')) return;
      final data = line.substring(5).trim();
      if (data.isEmpty || data == '[DONE]') return;
      try {
        final j = jsonDecode(data);
        if (j is! Map) return;
        String? piece;
        if (anthropic) {
          switch (j['type']) {
            case 'content_block_delta':
              if (j['delta']?['type'] == 'text_delta') piece = j['delta']['text'] as String?;
            case 'message_delta':
              stop = j['delta']?['stop_reason'] as String? ?? stop;
            case 'error':
              streamErr = '${j['error']?['message'] ?? 'error'}';
          }
        } else {
          if (j['error'] != null) streamErr = '${j['error']?['message'] ?? j['error']}';
          final ch = (j['choices'] as List?)?.firstOrNull;
          if (ch is Map) piece = ch['delta']?['content'] as String?;
        }
        if (piece != null && piece.isNotEmpty) {
          b.write(piece);
          final v = visibleReply(b.toString());
          if (v != shown) {
            shown = v;
            onDelta(v);
          }
        }
      } catch (_) {}
    }, cancel: cancel);
    text = b.toString();
    if (cancel?.cancelled == true) return (visibleReply(text), <String>[]);
    if (code < 200 || code >= 300) return (_httpError(code, err, p), <String>[]);
    if (streamErr != null && text.isEmpty) return ('Error del proveedor: $streamErr', <String>[]);
    if (stop == 'refusal' && text.trim().isEmpty) return ('El modelo ha rechazado esta petición.', <String>[]);
  } else {
    final (code, res) = await postJson(url, headers, body, cancel: cancel);
    if (cancel?.cancelled == true) return ('', <String>[]);
    if (code < 200 || code >= 300) return (_httpError(code, res, p), <String>[]);
    try {
      final j = jsonDecode(res);
      if (anthropic) {
        if (j['stop_reason'] == 'refusal') return ('El modelo ha rechazado esta petición.', <String>[]);
        text = [for (final b in (j['content'] as List)) if (b['type'] == 'text') b['text']].join('\n');
      } else {
        text = j['choices'][0]['message']['content'] ?? '';
      }
    } catch (e) {
      return ('Respuesta rara del proveedor: $e', <String>[]);
    }
  }
  return _finish(text);
}

(String, List<String>) _finish(String text) {
  final done = <String>[];
  for (final m in _actRe.allMatches(text)) {
    try {
      final a = jsonDecode(m.group(1)!.trim());
      final args = a['args'];
      done.add(runTool('${a['tool']}', args is Map ? Map<String, dynamic>.from(args) : <String, dynamic>{}));
    } catch (_) {
      done.add('No entendí una acción del asistente.');
    }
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
      final raw = m['params']?['arguments'];
      final args = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      final (out, isError) = runToolChecked(name, args);
      return ok({
        'content': [
          {'type': 'text', 'text': out},
        ],
        'isError': isError,
      });
    default:
      return {'jsonrpc': '2.0', 'id': id, 'error': {'code': -32601, 'message': 'Método no encontrado'}};
  }
}

Future<String?> startMcp() => McpHost.start(AppState.instance.setting('mcpPort', 7341), mcpHandle);

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
