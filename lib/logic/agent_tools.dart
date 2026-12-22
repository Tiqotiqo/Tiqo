import 'dart:convert';

import '../app/lang.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/vault.dart';
import '../ui/focus/focus_view.dart' show FocusController, FocusPhase;
import 'flashcards.dart';
import 'nlp.dart';

const _priorities = ['alta', 'media', 'baja', 'ninguna', 'high', 'medium', 'low', 'none'];
const _statuses = ['sin ver', 'visto', 'repasado', 'dominado', 'not seen', 'seen', 'reviewed', 'mastered'];
const _bookStatus = ['to_read', 'reading', 'finished', 'dropped'];

Map<String, dynamic> _str(String d, {List<String>? of}) => {'type': 'string', 'description': d, 'enum': ?of};
Map<String, dynamic> _int(String d, {int? min, int? max}) => {'type': 'integer', 'description': d, 'minimum': ?min, 'maximum': ?max};
Map<String, dynamic> _num(String d, {num? min, num? max}) => {'type': 'number', 'description': d, 'minimum': ?min, 'maximum': ?max};
Map<String, dynamic> _list(String d, Map<String, dynamic> of, {int max = 100}) => {'type': 'array', 'description': d, 'items': of, 'minItems': 1, 'maxItems': max};
Map<String, dynamic> _obj(Map<String, dynamic> props, [List<String> req = const []]) => {'type': 'object', 'properties': props, if (req.isNotEmpty) 'required': req, 'additionalProperties': false};

enum ToolKind { read, write, delete }

class AgentTool {
  const AgentTool(this.name, this.title, this.description, this.props, {this.req = const [], this.kind = ToolKind.write});
  final String name, title, description;
  final Map<String, dynamic> props;
  final List<String> req;
  final ToolKind kind;

  bool get reads => kind == ToolKind.read;
  Map<String, dynamic> get schema => _obj(props, req);

  Map<String, dynamic> toMcp() => {
        'name': name,
        'title': title,
        'description': description,
        'inputSchema': schema,
        'annotations': {'title': title, 'readOnlyHint': reads, 'destructiveHint': kind == ToolKind.delete, 'openWorldHint': false},
      };

  /// La firma en una línea, para los modelos que reciben las herramientas como texto.
  String get line {
    String type(Map p) => switch (p['type']) {
          'array' => '[${type(p['items'] as Map)}]',
          'object' => p['properties'] == null ? '{column: value}' : '{${(p['properties'] as Map).entries.map((e) => '${e.key}${((p['required'] as List?) ?? const []).contains(e.key) ? '' : '?'}').join(', ')}}',
          'string' when p['enum'] != null => (p['enum'] as List).join('|'),
          _ => '${p['type']}',
        };
    return '$name(${props.entries.map((e) => '${e.key}${req.contains(e.key) ? '' : '?'}: ${type(e.value as Map)}').join(', ')}): $description';
  }
}

final _task = _str('Task id (first 8 characters) or its title');
final _due = _str('Date in natural language ("friday at 10") or YYYY-MM-DD[THH:MM]; "none" removes it');
final _subject = _str('Subject name');
final _note = _str('Note title');

final List<AgentTool> agentTools = [
  AgentTool('overview', tr('Look at what there is', 'Mirar qué hay'), 'What is in the app: lists, subjects, notes, books, databases and how many tasks. Use it first if you do not know where to start.', {}, kind: ToolKind.read),
  AgentTool('list_tasks', tr('Look at tasks', 'Mirar tareas'), 'Lists open tasks. Overdue ones are in filter "overdue".', {
    'filter': _str('Which ones, default today', of: ['today', 'tomorrow', 'week', 'overdue', 'inbox', 'all', 'done']),
    'list': _str('Only this list'),
  }, kind: ToolKind.read),
  AgentTool('search_tasks', tr('Search tasks', 'Buscar tareas'), 'Searches open tasks by text. Accepts #tag, ~list and !high|medium|low in the query.', {'query': _str('What to look for')}, req: ['query'], kind: ToolKind.read),
  AgentTool('get_task', tr('Open a task', 'Abrir una tarea'), 'Everything about one task: notes, checklist, subtasks and comments.', {'task': _task}, req: ['task'], kind: ToolKind.read),
  AgentTool('add_task', tr('Create a task', 'Crear una tarea'), 'Creates a task from natural language: "Call Ana tomorrow at 10 #work !high ~List".', {'text': _str('The task'), 'notes': _str('Longer description, in Markdown')}, req: ['text']),
  AgentTool('add_tasks', tr('Create several tasks', 'Crear varias tareas'), 'Creates many tasks at once. Each item is natural language, like add_task.', {'items': _list('The tasks', _str('A task')), 'list': _str('List to put them in')}, req: ['items']),
  AgentTool('update_task', tr('Change a task', 'Cambiar una tarea'), 'Changes only what you pass.', {
    'task': _task,
    'title': _str('New title'),
    'due': _due,
    'priority': _str('Priority', of: _priorities),
    'list': _str('List name; "inbox" for the inbox'),
    'notes': _str('Replaces the description'),
  }, req: ['task']),
  AgentTool('update_tasks', tr('Change several tasks', 'Cambiar varias tareas'), 'Same change on many tasks at once: pass tasks or filter. spread_days shares them out evenly from the due date.', {
    'tasks': _list('Ids or titles', _task),
    'filter': _str('Instead of tasks', of: ['overdue', 'today', 'tomorrow', 'week', 'inbox']),
    'due': _due,
    'spread_days': _int('Share them out over this many days', min: 1, max: 60),
    'priority': _str('Priority', of: _priorities),
    'list': _str('List name; "inbox" for the inbox'),
    'done': {'type': 'boolean', 'description': 'true marks them as done'},
  }),
  AgentTool('complete_task', tr('Complete a task', 'Completar una tarea'), 'Marks a task as done.', {'task': _task}, req: ['task']),
  AgentTool('reopen_task', tr('Reopen a task', 'Reabrir una tarea'), 'Opens a task that was done.', {'task': _task}, req: ['task']),
  AgentTool('delete_task', tr('Delete a task', 'Borrar una tarea'), 'Moves a task to the trash. It can be undone.', {'task': _task}, req: ['task'], kind: ToolKind.delete),
  AgentTool('add_subtask', tr('Add a subtask', 'Añadir una subtarea'), 'Adds a subtask, in natural language ("review topic 2 tomorrow").', {'task': _task, 'text': _str('The subtask')}, req: ['task', 'text']),
  AgentTool('comment_task', tr('Comment on a task', 'Comentar una tarea'), 'Adds a comment to a task.', {'task': _task, 'text': _str('The comment')}, req: ['task', 'text']),
  AgentTool('create_list', tr('Create a list', 'Crear una lista'), 'Creates a task list.', {'name': _str('List name')}, req: ['name']),
  AgentTool('list_filter', tr('Look at a saved filter', 'Mirar un filtro'), 'Tasks of a saved filter. Without a name, the filters that exist.', {'name': _str('Filter name')}, kind: ToolKind.read),
  AgentTool('plan_day', tr('Plan the day', 'Planificar el día'), 'Fits today\'s tasks without a time into free calendar slots.', {}),
  AgentTool('week_summary', tr('Sum up the week', 'Resumir la semana'), 'What is done and pending this week, in Markdown.', {}, kind: ToolKind.read),
  AgentTool('list_calendar', tr('Look at the calendar', 'Mirar el calendario'), 'Events, exams and dated tasks in a range.', {'from': _str('First day, default today'), 'days': _int('How many days, default 7', min: 1, max: 62)}, kind: ToolKind.read),
  AgentTool('free_time', tr('Look for free time', 'Buscar huecos'), 'Free slots between 9:00 and 21:00.', {'day': _str('Day, default today'), 'days': _int('How many days, default 1', min: 1, max: 14)}, kind: ToolKind.read),
  AgentTool('add_event', tr('Create an event', 'Crear un evento'), 'Creates a calendar event.', {'title': _str('Event title'), 'start': _str('When, in natural language or YYYY-MM-DDTHH:MM'), 'minutes': _int('Length, default 60', min: 5, max: 1440), 'all_day': {'type': 'boolean', 'description': 'It lasts the whole day'}, 'location': _str('Place')}, req: ['title', 'start']),
  AgentTool('update_event', tr('Change an event', 'Cambiar un evento'), 'Changes only what you pass. Not for subscribed calendars.', {'event': _str('Event title'), 'title': _str('New title'), 'start': _str('New start'), 'minutes': _int('New length', min: 5, max: 1440)}, req: ['event']),
  AgentTool('delete_event', tr('Delete an event', 'Borrar un evento'), 'Deletes a calendar event. It can be undone.', {'event': _str('Event title')}, req: ['event'], kind: ToolKind.delete),
  AgentTool('add_countdown', tr('Create a countdown', 'Crear una cuenta atrás'), 'Counts the days left until a date.', {'title': _str('What for'), 'date': _str('Date')}, req: ['title', 'date']),
  AgentTool('list_notes', tr('Look at notes', 'Mirar las notas'), 'Note titles and folders.', {'folder': _str('Only this folder')}, kind: ToolKind.read),
  AgentTool('search_notes', tr('Search notes', 'Buscar en las notas'), 'Searches text in notes; returns titles with a snippet.', {'query': _str('What to look for')}, req: ['query'], kind: ToolKind.read),
  AgentTool('read_note', tr('Read a note', 'Leer una nota'), 'A note\'s Markdown.', {'title': _note}, req: ['title'], kind: ToolKind.read),
  AgentTool('create_note', tr('Create a note', 'Crear una nota'), 'Creates a Markdown note. subject files it under that subject.', {'title': _note, 'body': _str('Markdown'), 'folder': _str('Folder, a/b for nested'), 'subject': _subject}, req: ['title', 'body']),
  AgentTool('append_note', tr('Add to a note', 'Añadir a una nota'), 'Adds text to the end of a note.', {'title': _note, 'text': _str('Markdown')}, req: ['title', 'text']),
  AgentTool('update_note', tr('Edit a note', 'Editar una nota'), 'Edits a note: find + replace for a small change, body to rewrite it all. It can be undone.', {'title': _note, 'new_title': _str('Rename it'), 'folder': _str('Move it'), 'find': _str('Exact text to change'), 'replace': _str('What to put there'), 'body': _str('The whole new text')}, req: ['title']),
  AgentTool('delete_note', tr('Delete a note', 'Borrar una nota'), 'Deletes a note. It can be undone.', {'title': _note}, req: ['title'], kind: ToolKind.delete),
  AgentTool('study_overview', tr('Look at your studies', 'Mirar los estudios'), 'Subjects, topics by status and next exams.', {}, kind: ToolKind.read),
  AgentTool('list_subjects', tr('Look at subjects', 'Mirar las asignaturas'), 'Subjects with topics, exams, grades, timetable and materials.', {'subject': _str('Just this one')}, kind: ToolKind.read),
  AgentTool('create_subject', tr('Create a subject', 'Crear una asignatura'), 'Creates a subject, with its topics if you have them.', {'name': _subject, 'teacher': _str('Teacher'), 'room': _str('Classroom'), 'goal': _num('Target grade', min: 0, max: 100), 'topics': _list('Topic names', _str('A topic'))}, req: ['name']),
  AgentTool('delete_subject', tr('Delete a subject', 'Borrar una asignatura'), 'Deletes a subject with its topics and exams; its notes stay. It can be undone.', {'subject': _subject}, req: ['subject'], kind: ToolKind.delete),
  AgentTool('add_class', tr('Add a class time', 'Añadir una clase'), 'Adds a weekly class to the timetable.', {'subject': _subject, 'day': _int('1 Monday to 7 Sunday', min: 1, max: 7), 'start': _str('HH:MM'), 'end': _str('HH:MM')}, req: ['subject', 'day', 'start', 'end']),
  AgentTool('add_topic', tr('Add topics', 'Añadir temas'), 'Adds topics to a subject.', {'subject': _subject, 'names': _str('One per line or separated by semicolons')}, req: ['subject', 'names']),
  AgentTool('set_topic_status', tr('Mark a topic', 'Marcar un tema'), 'How well a topic is known.', {'subject': _subject, 'topic': _str('Topic name'), 'status': _str('Status', of: _statuses)}, req: ['subject', 'topic', 'status']),
  AgentTool('add_exam', tr('Add an exam', 'Añadir un examen'), 'Adds an exam or assignment to a subject.', {'subject': _subject, 'title': _str('Title'), 'date': _str('Date'), 'kind': _str('Kind', of: _examKinds.keys.toList()), 'topics': _list('Topics it covers', _str('Topic name'))}, req: ['subject', 'date']),
  AgentTool('update_exam', tr('Change an exam', 'Cambiar un examen'), 'Changes an exam\'s date or title, or writes down its grade.', {'subject': _subject, 'exam': _str('Exam title; the next one if left out'), 'title': _str('New title'), 'date': _str('New date'), 'grade': _num('Grade', min: 0, max: 100)}, req: ['subject']),
  AgentTool('delete_exam', tr('Delete an exam', 'Borrar un examen'), 'Deletes an exam. It can be undone.', {'subject': _subject, 'exam': _str('Exam title')}, req: ['subject', 'exam'], kind: ToolKind.delete),
  AgentTool('make_study_plan', tr('Make a study plan', 'Hacer un plan de estudio'), 'Turns a subject\'s pending topics into dated tasks from tomorrow to its exam (or until), leaving the last day to review. Ask first if it is not clear.', {'subject': _subject, 'until': _str('Last day'), 'per_day': _int('Topics per day', min: 1, max: 10)}, req: ['subject']),
  AgentTool('list_cards', tr('Look at flashcards', 'Mirar las tarjetas'), 'Flashcards with what is due today.', {'subject': _str('Only this subject'), 'due': {'type': 'boolean', 'description': 'Only what is due today'}}, kind: ToolKind.read),
  AgentTool('add_cards', tr('Create flashcards', 'Crear tarjetas'), 'Creates review flashcards in a subject\'s deck or in a note. Short questions with one clear answer.', {'subject': _subject, 'note': _str('Put them in this note instead'), 'cards': _list('The cards', _obj({'question': _str('Front'), 'answer': _str('Back')}, ['question', 'answer']))}, req: ['cards']),
  AgentTool('start_focus', tr('Start focusing', 'Empezar a concentrarse'), 'Starts the Focus timer, for a task or a subject if you say so.', {'task': _task, 'subject': _subject}),
  AgentTool('stop_focus', tr('Stop focusing', 'Parar el foco'), 'Stops the Focus timer and saves the time.', {}),
  AgentTool('focus_stats', tr('Look at focus time', 'Mirar el tiempo de foco'), 'Whether the timer is running and the minutes of the last 7 days.', {}, kind: ToolKind.read),
  AgentTool('log_focus', tr('Log study time', 'Apuntar tiempo de estudio'), 'Writes down focused time already done.', {'minutes': _int('Minutes', min: 1, max: 720), 'task': _task, 'subject': _subject, 'note': _str('What it was about')}, req: ['minutes']),
  AgentTool('list_books', tr('Look at books', 'Mirar los libros'), 'Books with page, status and rating.', {'status': _str('Only these', of: _bookStatus)}, kind: ToolKind.read),
  AgentTool('add_book', tr('Add a book', 'Añadir un libro'), 'Adds a book to the library.', {'title': _str('Title'), 'author': _str('Author'), 'pages': _int('How many pages', min: 1, max: 20000), 'status': _str('Status', of: _bookStatus)}, req: ['title']),
  AgentTool('update_book', tr('Change a book', 'Cambiar un libro'), 'Page reached, status, rating or notes of a book.', {'book': _str('Book title'), 'page': _int('Page reached', min: 0, max: 20000), 'status': _str('Status', of: _bookStatus), 'rating': _num('Stars', min: 0, max: 5), 'notes': _str('Adds to its notes')}, req: ['book']),
  AgentTool('delete_book', tr('Delete a book', 'Borrar un libro'), 'Removes a book. It can be undone.', {'book': _str('Book title')}, req: ['book'], kind: ToolKind.delete),
  AgentTool('list_databases', tr('Look at databases', 'Mirar las bases de datos'), 'Databases with their columns.', {}, kind: ToolKind.read),
  AgentTool('read_database', tr('Read a database', 'Leer una base de datos'), 'Rows of a database.', {'database': _str('Database name'), 'query': _str('Only rows with this text'), 'limit': _int('Rows, default 50', min: 1, max: 200)}, req: ['database'], kind: ToolKind.read),
  AgentTool('create_database', tr('Create a database', 'Crear una base de datos'), 'Creates a database. The first column is always text.', {
    'name': _str('Name'),
    'columns': _list('Columns', _obj({'name': _str('Column name'), 'type': _str('Type', of: [for (final t in PropType.values) if (t != PropType.file) t.name]), 'options': _list('For select and multi', _str('Option'))}, ['name']), max: 30),
  }, req: ['name', 'columns']),
  AgentTool('add_rows', tr('Add rows', 'Añadir filas'), 'Adds rows to a database: one object per row, column name to value.', {'database': _str('Database name'), 'rows': _list('Rows', {'type': 'object', 'description': 'Column name to value'})}, req: ['database', 'rows']),
  AgentTool('update_row', tr('Change a row', 'Cambiar una fila'), 'Changes cells of one row.', {'database': _str('Database name'), 'row': _str('What the first column says'), 'values': {'type': 'object', 'description': 'Column name to value; "" empties it'}}, req: ['database', 'row', 'values']),
  AgentTool('delete_row', tr('Delete a row', 'Borrar una fila'), 'Deletes a row. It can be undone.', {'database': _str('Database name'), 'row': _str('What the first column says')}, req: ['database', 'row'], kind: ToolKind.delete),
  AgentTool('list_boards', tr('Look at boards', 'Mirar los tableros'), 'Boards (canvases) that exist.', {}, kind: ToolKind.read),
  AgentTool('read_board', tr('Read a board', 'Leer un tablero'), 'Cards and connections of a board.', {'board': _str('Board name')}, req: ['board'], kind: ToolKind.read),
  AgentTool('add_to_board', tr('Draw on a board', 'Dibujar en un tablero'), 'Adds cards and arrows to a board, creating it if it does not exist. Good for diagrams and concept maps.', {
    'board': _str('Board name'),
    'cards': _list('Cards, in Markdown', _str('A card'), max: 60),
    'links': _list('Arrows', _obj({'from': _str('Start of the card\'s text'), 'to': _str('Start of the card\'s text'), 'label': _str('Text on the arrow')}, ['from', 'to'])),
  }, req: ['board', 'cards']),
  AgentTool('list_habits', tr('Look at habits', 'Mirar los hábitos'), 'Habits and whether they are done today.', {}, kind: ToolKind.read),
  AgentTool('mark_habit', tr('Mark a habit', 'Marcar un hábito'), 'Marks a habit as done today.', {'habit': _str('Habit name')}, req: ['habit']),
];

final _byName = {for (final t in agentTools) t.name: t};
AgentTool? agentTool(String name) => _byName[name];
List<Map<String, dynamic>> get toolDefs => [for (final t in agentTools) t.toMcp()];

const _examKinds = {
  'Examen': 'Examen', 'Parcial': 'Parcial', 'Final': 'Final', 'Práctica': 'Práctica', 'Trabajo': 'Trabajo', 'Oral': 'Oral', 'Test': 'Test',
  'Exam': 'Examen', 'Midterm': 'Parcial', 'Lab': 'Práctica', 'Assignment': 'Trabajo',
};

class ToolError implements Exception {
  const ToolError(this.msg);
  final String msg;
}

/// Comprueba los argumentos contra el esquema. Solo perdona un número o un sí/no escrito como texto.
Object? _check(Object? v, Map schema, String at) {
  Never bad(String en, String es) => throw ToolError(tr('"$at" $en.', '«$at» $es.'));
  switch (schema['type']) {
    case 'string':
      if (v is! String && v is! num && v is! bool) bad('must be text', 'tiene que ser texto');
      final t = '$v'.trim(), of = schema['enum'] as List?;
      if (of == null) return t;
      return of.where((o) => '$o'.toLowerCase() == t.toLowerCase()).firstOrNull ?? bad('must be one of: ${of.join(', ')}', 'tiene que ser uno de: ${of.join(', ')}');
    case 'integer' || 'number':
      var n = v is num ? v : (v is String ? num.tryParse(v.trim().replaceAll(',', '.')) : null);
      if (n == null || !n.isFinite) bad('must be a number', 'tiene que ser un número');
      if (schema['type'] == 'integer') {
        if (n != n.roundToDouble()) bad('must be a whole number', 'tiene que ser un número entero');
        n = n.toInt();
      }
      final lo = schema['minimum'] as num?, hi = schema['maximum'] as num?;
      if ((lo != null && n < lo) || (hi != null && n > hi)) bad('must be between ${lo ?? '-'} and ${hi ?? '-'}', 'tiene que estar entre ${lo ?? '-'} y ${hi ?? '-'}');
      return n;
    case 'boolean':
      if (v is bool) return v;
      if (v == 'true' || v == 'false') return v == 'true';
      bad('must be true or false', 'tiene que ser true o false');
    case 'array':
      if (v is! List) bad('must be a list', 'tiene que ser una lista');
      final max = schema['maxItems'] as int? ?? 100;
      if (v.isEmpty) bad('is empty', 'está vacía');
      if (v.length > max) bad('has too many items (at most $max)', 'tiene demasiados elementos (como mucho $max)');
      return [for (final (i, x) in v.indexed) _check(x, schema['items'] as Map, '$at[$i]')];
    case 'object':
      if (v is! Map) bad('must be an object', 'tiene que ser un objeto');
      final props = schema['properties'] as Map?;
      final m = Map<String, dynamic>.from(v);
      if (props == null) return m;
      String path(String k) => at.isEmpty ? k : '$at.$k';
      for (final k in m.keys) {
        if (!props.containsKey(k)) throw ToolError(tr('"${path(k)}" isn\'t an argument here. Use: ${props.keys.join(', ')}.', '«${path(k)}» no es un argumento de aquí. Usa: ${props.keys.join(', ')}.'));
      }
      m.removeWhere((_, x) => x == null);
      for (final k in (schema['required'] as List? ?? const [])) {
        if (m[k] == null || (m[k] is String && (m[k] as String).trim().isEmpty && k != 'body')) throw ToolError(tr('"${path('$k')}" is missing.', 'Falta «${path('$k')}».'));
      }
      return {for (final e in m.entries) e.key: _check(e.value, props[e.key] as Map, path(e.key))};
  }
  return v;
}

/// Todo lo que hace falta para volver atrás: la pila de la app y lo que se guarda fuera de ella.
class ToolUndo {
  final Object? _mark = AppState.instance.undoMark;
  Object? _after;
  final _backs = <void Function()>[];
  bool _closed = false;

  void close() {
    _after = AppState.instance.undoMark;
    _closed = true;
  }

  bool get any => _backs.isNotEmpty || (_closed && _after != _mark);

  /// Si después se ha hecho otra cosa, volver atrás se la llevaría por delante.
  bool get ready => _closed && any && AppState.instance.undoMark == _after;

  bool run() {
    if (!ready || !AppState.instance.undoTo(_mark)) return false;
    for (final b in _backs.reversed) {
      b();
    }
    _backs.clear();
    _after = _mark;
    return true;
  }
}

ToolUndo? _undo;
void _back(void Function() f) => _undo?._backs.add(f);

Map _copy(Object json) => jsonDecode(jsonEncode(json)) as Map;

void _keepNote(Note n) {
  final was = Note.fromJson(_copy(n.toJson()));
  _back(() {
    final v = Vault.instance, cur = v.notes[n.id];
    if (cur == null) return v.restoreNote(was);
    v.updateNote(cur, (c) => c
      ..title = was.title
      ..body = was.body
      ..folder = was.folder
      ..pinned = was.pinned);
  });
}

void _madeNote(Note n) => _back(() {
      if (Vault.instance.notes[n.id] case final Note x) Vault.instance.deleteNote(x);
    });

void _keepSubject(Subject s) {
  final was = Subject.fromJson(_copy(s.toJson()));
  _back(() {
    final v = Vault.instance, cur = v.subjects[s.id];
    if (cur == null) return v.restoreSubject(was);
    void put<T>(List<T> into, List<T> from) => into
      ..clear()
      ..addAll(from);
    put(cur.topics, was.topics);
    put(cur.exams, was.exams);
    put(cur.items, was.items);
    put(cur.slots, was.slots);
    cur.log
      ..clear()
      ..addAll(was.log);
    v.saveSubject(cur);
  });
}

void _keepBook(Book b) {
  final json = _copy(b.toJson());
  final cover = Vault.instance.blob(b.coverKey);
  _back(() => Vault.instance.restoreBook(Book.fromJson(json), cover));
}

void _keepBoard(Board b) {
  final was = Board.fromJson(_copy(b.toJson()));
  _back(() {
    final cur = Vault.instance.boards[b.id];
    if (cur == null) return Vault.instance.restoreBoard(was);
    cur.canvas = was.canvas;
    Vault.instance.saveBoard(cur);
  });
}

void _onDb(Database d, void Function() change) {
  final snap = jsonEncode(d.toJson());
  try {
    change();
  } catch (_) {
    d.restore(snap);
    rethrow;
  }
  _back(() {
    if (!Vault.instance.dbs.containsKey(d.id)) return;
    d.restore(snap);
    Vault.instance.saveDb(d);
  });
  Vault.instance.saveDb(d);
}

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
String _hour(DateTime d) => d.toIso8601String().substring(11, 16);
String _stamp(DateTime d) => '${_iso(d)} ${_hour(d)}';

String _fmt(Task t) {
  final parts = <String>[t.title];
  if (t.due != null) parts.add('fecha ${t.due!.toIso8601String().substring(0, t.hasTime ? 16 : 10)}');
  if (t.priority != Priority.none) parts.add('prioridad ${t.priority.name}');
  if (t.tags.isNotEmpty) parts.add(t.tags.map((x) => '#$x').join(' '));
  final l = t.listId == null ? null : AppState.instance.lists[t.listId];
  if (l != null) parts.add('lista ${l.name}');
  return '[${t.id.length > 8 ? t.id.substring(0, 8) : t.id}] ${parts.join(' · ')}';
}

/// El que se llama igual y, si no, el único que lo contiene. Con dudas pregunta: nunca toca el que no es.
T _pick<T>(Iterable<T> all, String q, String Function(T) name, String en, String es) {
  final want = q.toLowerCase().trim();
  final list = all.toList();
  final same = list.where((x) => name(x).toLowerCase().trim() == want).firstOrNull;
  if (same != null) return same;
  final near = want.length < 3 ? <T>[] : list.where((x) => name(x).toLowerCase().contains(want)).toList();
  if (near.length == 1) return near.single;
  if (near.length > 1) throw ToolError(tr('Several $en match "$q": ${near.take(8).map(name).join(', ')}. Say which one.', 'Hay varias opciones para «$q»: ${near.take(8).map(name).join(', ')}. Di cuál.'));
  final some = list.take(20).map(name).where((x) => x.isNotEmpty).join(', ');
  throw ToolError(tr('Can\'t find "$q" among the $en.${some.isEmpty ? '' : ' There are: $some.'}', 'No encuentro «$q» entre $es.${some.isEmpty ? '' : ' Hay: $some.'}'));
}

Task _taskOf(String q, {bool done = false}) {
  final id = q.toLowerCase().trim();
  final all = AppState.instance.tasks.values.where((t) => !t.inTrash && !t.template);
  final open = all.where((t) => done ? !t.isOpen : t.isOpen).toList();
  if (RegExp(r'^[0-9a-f]{8}').hasMatch(id)) {
    if (all.where((t) => t.id.startsWith(id)).firstOrNull case final Task t) return t;
  }
  final same = open.where((t) => t.title.toLowerCase() == id).firstOrNull;
  if (same != null) return same;
  final near = id.length < 3 ? <Task>[] : open.where((t) => t.title.toLowerCase().contains(id)).toList();
  if (near.length == 1) return near.single;
  if (near.length > 1) throw ToolError(tr('Several tasks match "$q". Use the id:\n${near.take(8).map(_fmt).join('\n')}', 'Hay varias tareas que encajan con «$q». Usa el id:\n${near.take(8).map(_fmt).join('\n')}'));
  throw ToolError(tr('Can\'t find that task.', 'No encuentro esa tarea.'));
}

Subject _subjectOf(String q) => _pick(Vault.instance.subjects.values, q, (s) => s.name, 'subjects', 'las asignaturas');
Note _noteOf(String q) => _pick(Vault.instance.notes.values, q, (n) => n.title, 'notes', 'las notas');
Book _bookOf(String q) => _pick(Vault.instance.books.values, q, (b) => b.title, 'books', 'los libros');
Database _dbOf(String q) => _pick(Vault.instance.dbs.values, q, (d) => d.name, 'databases', 'las bases de datos');
Topic _topicOf(Subject s, String q) => _pick(s.topics, q, (t) => t.name, 'topics', 'los temas');
CalEvent _eventOf(String q) {
  final now = dateOnly(DateTime.now());
  final mine = AppState.instance.events.values.where((e) => !AppState.instance.sources.containsKey(e.calendar)).toList()..sort((a, b) => a.start.compareTo(b.start));
  final next = mine.where((e) => !e.end.isBefore(now)).toList();
  final same = next.where((e) => e.title.toLowerCase() == q.toLowerCase()).firstOrNull;
  return same ?? _pick(next.isEmpty ? mine : next, q, (e) => e.title, 'events', 'los eventos');
}

DateTime? _when(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final iso = DateTime.tryParse(text.trim());
  if (iso != null) return iso.isUtc ? iso.toLocal() : iso;
  return parseQuick(text, DateTime.now()).due;
}

DateTime _day(String text) => _when(text) ?? (throw ToolError(tr('I don\'t understand the date "$text".', 'No entiendo la fecha «$text».')));

int _clock(String t) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(t);
  final h = int.tryParse(m?[1] ?? '') ?? 99, min = int.tryParse(m?[2] ?? '') ?? 99;
  if (h > 23 || min > 59) throw ToolError(tr('"$t" isn\'t a time: use HH:MM.', '«$t» no es una hora: usa HH:MM.'));
  return h * 60 + min;
}

Priority? _priority(String? p) => switch (p) {
      null => null,
      'alta' || 'high' => Priority.high,
      'media' || 'medium' => Priority.medium,
      'baja' || 'low' => Priority.low,
      _ => Priority.none,
    };

/// La lista de destino. `(false, null)` es no cambiarla; `(true, null)`, la bandeja.
(bool, String?) _listOf(String? name) {
  if (name == null) return (false, null);
  if (const {'', 'bandeja', 'bandeja de entrada', 'inbox'}.contains(name.toLowerCase())) return (true, null);
  return (true, _pick(AppState.instance.activeLists, name, (l) => l.name, 'lists', 'las listas').id);
}

const _noDate = {'', 'ninguna', 'sin fecha', 'none', 'null'};

void Function(Task) _dueChange(String? due) {
  if (due == null) return (_) {};
  if (_noDate.contains(due.toLowerCase())) {
    return (t) => t
      ..due = null
      ..hasTime = false;
  }
  final iso = DateTime.tryParse(due);
  final p = iso != null ? null : parseQuick(due, DateTime.now());
  final at = iso == null ? p!.due : (iso.isUtc ? iso.toLocal() : iso);
  if (at == null) throw ToolError(tr('I don\'t understand the date "$due".', 'No entiendo la fecha «$due».'));
  final timed = p?.hasTime ?? due.length > 10;
  return (t) => t
    ..due = at
    ..hasTime = timed;
}

void _toList(Task t, String? id) {
  if (t.listId == id) return;
  t
    ..listId = id
    ..sectionId = null;
}

const _topicStates = ['sin ver', 'visto', 'repasado', 'dominado'];

String _subjectText(Subject sub) {
  final b = StringBuffer('## ${sub.name}\n');
  if (sub.teacher.isNotEmpty) b.writeln(tr('Teacher: ${sub.teacher}', 'Profesor: ${sub.teacher}'));
  if (sub.about.isNotEmpty) b.writeln(sub.about);
  if (sub.goal != null) b.writeln(tr('Target grade: ${sub.goal}', 'Nota que quiere: ${sub.goal}'));
  if (sub.average != null) b.writeln(tr('Average so far: ${sub.average!.toStringAsFixed(2)}', 'Media hasta ahora: ${sub.average!.toStringAsFixed(2)}'));
  b.writeln(tr('Topics:', 'Temas:'));
  for (final t in sub.topics) {
    b.writeln('- ${t.name}: ${_topicStates[t.status.clamp(0, 3)]}');
  }
  if (sub.topics.isEmpty) b.writeln(tr('- (no topics)', '- (sin temas)'));
  final exams = [...sub.exams]..sort((x, y) => x.date.compareTo(y.date));
  if (exams.isNotEmpty) {
    b.writeln(tr('Exams:', 'Exámenes:'));
    for (final e in exams) {
      b.writeln(tr('- ${Exam.label(e.kind)} "${e.title}" on ${_iso(e.date)}${e.grade == null ? '' : ', grade ${e.grade}'}', '- ${e.kind} «${e.title}» el ${_iso(e.date)}${e.grade == null ? '' : ', nota ${e.grade}'}'));
    }
  }
  if (sub.slots.isNotEmpty) {
    String two(int n) => '$n'.padLeft(2, '0');
    b.writeln(tr('Timetable (1 = Monday): ', 'Horario (1 = lunes): ') + sub.slots.map((x) => '${x.day} ${two(x.start ~/ 60)}:${two(x.start % 60)}-${two(x.end ~/ 60)}:${two(x.end % 60)}').join('; '));
  }
  final notes = [for (final i in sub.items) if (i.kind == 'note') ?Vault.instance.notes[i.ref]?.title];
  if (notes.isNotEmpty) b.writeln(tr('Notes: ${notes.join(', ')}', 'Apuntes: ${notes.join(', ')}'));
  final files = sub.items.where((i) => i.kind == 'file').map((i) => i.title).toList();
  if (files.isNotEmpty) b.writeln(tr('Files: ${files.join(', ')}', 'Archivos: ${files.join(', ')}'));
  return b.toString();
}

String subjectText(Subject s) => _subjectText(s);

String runTool(String name, Map<String, dynamic> a) => runToolChecked(name, a).$1;

(String, bool) runToolChecked(String name, Map<String, dynamic> a, {ToolUndo? undo}) {
  final outer = _undo;
  _undo = undo ?? outer;
  try {
    final tool = _byName[name];
    if (tool == null) throw ToolError(tr('Unknown tool: $name', 'Herramienta desconocida: $name'));
    return (_runTool(name, _check(a, tool.schema, '') as Map<String, dynamic>), false);
  } on ToolError catch (e) {
    return (e.msg, true);
  } catch (e) {
    return (tr('Error in $name: $e', 'Error en $name: $e'), true);
  } finally {
    _undo = outer;
  }
}

String _runTool(String name, Map<String, dynamic> a) {
  final s = AppState.instance;
  final v = Vault.instance;
  final now = DateTime.now(), today = dateOnly(now);
  String? arg(String k) => a[k] as String?;
  List<String> strings(String k) => [for (final x in (a[k] as List? ?? const [])) '$x'];
  List<Task> pickTasks(String f) => (f == 'overdue'
          ? s.overdueTasks()
          : s.tasksFor(Sel.smart(switch (f) {
              'tomorrow' => SmartList.tomorrow,
              'week' => SmartList.week,
              'inbox' => SmartList.inbox,
              'all' => SmartList.all,
              _ => SmartList.today,
            })))
      .where((t) => t.isOpen)
      .toList();

  switch (name) {
    case 'overview':
      final open = s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && !t.inTrash).length;
      final row = [
        (tr('Open tasks', 'Tareas abiertas'), '$open'),
        (tr('Lists', 'Listas'), s.activeLists.map((l) => l.name).join(', ')),
        (tr('Subjects', 'Asignaturas'), v.subjects.values.map((x) => x.name).join(', ')),
        (tr('Notes', 'Notas'), '${v.notes.length}'),
        (tr('Books', 'Libros'), v.books.values.map((b) => b.title).take(30).join(', ')),
        (tr('Databases', 'Bases de datos'), v.dbs.values.map((d) => d.name).join(', ')),
        (tr('Boards', 'Tableros'), v.boards.values.map((b) => b.title).join(', ')),
        (tr('Habits', 'Hábitos'), s.habits.values.where((h) => !h.archived).map((h) => h.name).join(', ')),
        (tr('Countdowns', 'Cuentas atrás'), s.countdowns.values.map((c) => c.title).join(', ')),
      ];
      return row.map((r) => '${r.$1}: ${r.$2.isEmpty ? '-' : r.$2}').join('\n');

    case 'list_tasks':
      final f = arg('filter') ?? (arg('list') == null ? 'today' : 'all');
      final (only, listId) = _listOf(arg('list'));
      final found = f == 'done' ? (s.tasks.values.where((t) => t.isDone && !t.inTrash && !t.template).toList()..sort((x, y) => (y.completedAt ?? y.updatedAt).compareTo(x.completedAt ?? x.updatedAt))) : pickTasks(f);
      final list = found.where((t) => !only || t.listId == listId).toList();
      if (list.isEmpty) return tr('No tasks ($f).', 'No hay tareas ($f).');
      return list.take(80).map(_fmt).join('\n') + (list.length > 80 ? tr('\n(and ${list.length - 80} more)', '\n(y ${list.length - 80} más)') : '');

    case 'search_tasks':
      final r = s.search(arg('query')!, includeDone: false);
      return r.isEmpty ? tr('Nothing found.', 'Nada encontrado.') : r.take(60).map(_fmt).join('\n');

    case 'get_task':
      final t = _taskOf(arg('task')!);
      final subs = s.subtasksOf(t.id);
      return [
        _fmt(t),
        if (t.notes.isNotEmpty) t.notes,
        for (final c in t.checklist) '- [${c.done ? 'x' : ' '}] ${c.title}',
        if (subs.isNotEmpty) tr('Subtasks:\n', 'Subtareas:\n') + subs.map((x) => '- ${x.isDone ? '✓ ' : ''}${_fmt(x)}').join('\n'),
        for (final c in t.comments) '> ${c.text}',
      ].join('\n');

    case 'add_task':
      final p = parseQuick(arg('text')!, now, listNames: [for (final l in s.activeLists) l.name]);
      final t = s.addParsed(p);
      if (arg('notes') case final String n when n.isNotEmpty) s.update(t, (t) => t.notes = n);
      return 'Creada: ${_fmt(t)}';

    case 'add_tasks':
      final (has, listId) = _listOf(arg('list'));
      final made = <Task>[];
      var order = s.tasks.values.fold(0.0, (m, t) => t.order > m ? t.order : m);
      for (final x in strings('items')) {
        final p = parseQuick(x, now, listNames: [for (final l in s.activeLists) l.name]);
        made.add(Task(
          id: newId(),
          title: p.title.isEmpty ? x : p.title,
          due: p.due,
          hasTime: p.hasTime,
          priority: p.priority ?? Priority.none,
          tags: [...p.tags],
          listId: has ? listId : (p.listName == null ? null : s.activeLists.where((l) => l.name.toLowerCase() == p.listName!.toLowerCase()).firstOrNull?.id),
          recurrence: p.recurrence,
          duration: p.duration,
          reminders: p.reminders.isNotEmpty ? [...p.reminders] : (p.hasTime ? [...s.defaultReminders] : []),
          createdAt: now,
          updatedAt: now,
          order: ++order,
        ));
      }
      s.batch(tr('Create tasks', 'Crear tareas'), made, (_) {});
      return tr('Created ${made.length} tasks:\n${made.map(_fmt).join('\n')}', 'Creadas ${made.length} tareas:\n${made.map(_fmt).join('\n')}');

    case 'complete_task':
      final t = _taskOf(arg('task')!);
      s.complete(t);
      return 'Hecha: ${t.title}';

    case 'reopen_task':
      final t = _taskOf(arg('task')!, done: true);
      if (!t.isOpen) s.toggle(t);
      return tr('Reopened: ${t.title}', 'Reabierta: ${t.title}');

    case 'update_task':
      final t = _taskOf(arg('task')!);
      if (a.length < 2) throw ToolError(tr('You didn\'t say what to change.', 'No has dicho qué cambiar.'));
      final due = _dueChange(arg('due'));
      final prio = _priority(arg('priority'));
      final (move, listId) = _listOf(arg('list'));
      s.update(t, (t) {
        if (arg('title') case final String x when x.isNotEmpty) t.title = x;
        if (arg('notes') case final String x) t.notes = x;
        due(t);
        if (prio != null) t.priority = prio;
        if (move) _toList(t, listId);
      });
      return 'Cambiada: ${_fmt(t)}';

    case 'update_tasks':
      if ((a['tasks'] == null) == (a['filter'] == null)) throw ToolError(tr('Pass either tasks or filter.', 'Pasa tasks o filter, uno de los dos.'));
      final list = a['tasks'] != null ? {for (final x in strings('tasks')) _taskOf(x)}.toList() : pickTasks(arg('filter')!);
      if (list.isEmpty) return tr('There are no tasks to change.', 'No hay tareas que cambiar.');
      if (a.keys.every(const {'tasks', 'filter'}.contains)) throw ToolError(tr('You didn\'t say what to change.', 'No has dicho qué cambiar.'));
      final spread = a['spread_days'] as int?;
      final first = spread == null ? null : dateOnly(arg('due') == null ? now : _day(arg('due')!));
      final due = spread == null ? _dueChange(arg('due')) : (Task _) {};
      final prio = _priority(arg('priority'));
      final (move, listId) = _listOf(arg('list'));
      if (a.keys.any(const {'due', 'spread_days', 'priority', 'list'}.contains)) {
        var i = 0;
        s.batch(tr('Change tasks', 'Cambiar tareas'), list, (t) {
          due(t);
          if (first != null) {
            final d = addDays(first, i++ * spread! ~/ list.length);
            t.due = t.hasTime && t.due != null ? DateTime(d.year, d.month, d.day, t.due!.hour, t.due!.minute) : d;
          }
          if (prio != null) t.priority = prio;
          if (move) _toList(t, listId);
        });
      }
      if (a['done'] == true) list.forEach(s.complete);
      return tr('Changed ${list.length} tasks:\n${list.map(_fmt).join('\n')}', 'Cambiadas ${list.length} tareas:\n${list.map(_fmt).join('\n')}');

    case 'delete_task':
      final t = _taskOf(arg('task')!);
      s.trash([t]);
      return tr('Moved to trash: ${t.title}', 'A la papelera: ${t.title}');

    case 'add_subtask':
      final parent = _taskOf(arg('task')!);
      final t = s.addParsed(parseQuick(arg('text')!, now, listNames: [for (final l in s.activeLists) l.name]), parentId: parent.id);
      return tr('Subtask of "${parent.title}": ${_fmt(t)}', 'Subtarea de «${parent.title}»: ${_fmt(t)}');

    case 'comment_task':
      final t = _taskOf(arg('task')!);
      s.addComment(t, arg('text')!);
      return 'Comentado: ${t.title}';

    case 'create_list':
      final n = arg('name')!;
      if (s.activeLists.any((l) => l.name.toLowerCase() == n.toLowerCase())) throw ToolError(tr('The list "$n" already exists.', 'Ya existe la lista «$n».'));
      s.addList(n);
      return tr('List created: $n', 'Lista creada: $n');

    case 'list_filter':
      final q = (arg('name') ?? '').toLowerCase();
      if (q.isEmpty) return s.filterList.isEmpty ? tr('No saved filters.', 'No hay filtros guardados.') : s.filterList.map((f) => f.name).join('\n');
      final f = _pick(s.filterList, q, (f) => f.name, 'filters', 'los filtros');
      final list = s.tasksFor(Sel.filter(f.id));
      return list.isEmpty ? tr('The filter is empty.', 'El filtro está vacío.') : list.take(80).map(_fmt).join('\n');

    case 'plan_day':
      final n = s.autoSchedule(now);
      final timed = s.tasksFor(const Sel.smart(SmartList.today)).where((t) => t.isOpen && t.hasTime).toList()..sort((x, y) => x.due!.compareTo(y.due!));
      return tr('Placed: $n.\n${timed.map(_fmt).join('\n')}', 'Colocadas: $n.\n${timed.map(_fmt).join('\n')}');

    case 'week_summary':
      return s.summary(addDays(today, -((today.weekday - s.weekStart) % 7)), addDays(today, 1));

    case 'list_calendar':
      final from = dateOnly(arg('from') == null ? now : _day(arg('from')!));
      final b = StringBuffer();
      for (var i = 0; i < (a['days'] as int? ?? 7); i++) {
        final d = addDays(from, i);
        final items = <String>[
          for (final e in s.eventsOn(d)) '  - ${e.allDay ? tr('all day', 'todo el día') : '${_hour(e.start)}-${_hour(e.end)}'} ${e.title}${e.location.isEmpty ? '' : ' (${e.location})'} ${tr('(event)', '(evento)')}',
          for (final t in s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.inTrash && !t.template && t.due != null && dateOnly(t.due!) == d)) '  - ${t.hasTime ? _hour(t.due!) : tr('no time', 'sin hora')} ${_fmt(t)}',
        ];
        if (items.isEmpty) continue;
        b
          ..writeln(_iso(d))
          ..writeln(items.join('\n'));
      }
      return b.isEmpty ? tr('Nothing on those days.', 'Nada en esos días.') : b.toString();

    case 'free_time':
      final from = dateOnly(arg('day') == null ? now : _day(arg('day')!));
      return [
        for (var i = 0; i < (a['days'] as int? ?? 1); i++)
          '${_iso(addDays(from, i))}: ${s.freeSlots(addDays(from, i)).map((x) => '${_hour(x.$1)}-${_hour(x.$2)}').join(', ').ifEmpty(tr('no free time', 'sin huecos'))}',
      ].join('\n');

    case 'add_event':
      final start = _day(arg('start')!);
      final allDay = a['all_day'] == true;
      final e = s.saveEvent(CalEvent(
        id: newId(),
        title: arg('title')!,
        start: allDay ? dateOnly(start) : start,
        end: allDay ? addDays(dateOnly(start), 1) : start.add(Duration(minutes: a['minutes'] as int? ?? 60)),
        allDay: allDay,
        location: arg('location') ?? '',
      ));
      return tr('Event created: ${e.title} on ${allDay ? _iso(e.start) : _stamp(e.start)}', 'Evento creado: ${e.title} el ${allDay ? _iso(e.start) : _stamp(e.start)}');

    case 'update_event':
      final e = _eventOf(arg('event')!);
      if (a.length < 2) throw ToolError(tr('You didn\'t say what to change.', 'No has dicho qué cambiar.'));
      final start = arg('start') == null ? e.start : _day(arg('start')!);
      final mins = a['minutes'] as int? ?? e.end.difference(e.start).inMinutes;
      final n = CalEvent.fromJson(_copy(e.toJson()))
        ..title = arg('title') ?? e.title
        ..start = start
        ..end = start.add(Duration(minutes: mins));
      s.saveEvent(n);
      return tr('Event changed: ${n.title} on ${_stamp(n.start)}', 'Evento cambiado: ${n.title} el ${_stamp(n.start)}');

    case 'delete_event':
      final e = _eventOf(arg('event')!);
      s.deleteEvent(e);
      return tr('Event deleted: ${e.title}', 'Evento borrado: ${e.title}');

    case 'add_countdown':
      final d = dateOnly(_day(arg('date')!));
      s.saveCountdown(Countdown(id: newId(), title: arg('title')!, date: d));
      return tr('Countdown created: ${arg('title')} on ${_iso(d)}', 'Cuenta atrás creada: ${arg('title')} el ${_iso(d)}');

    case 'list_notes':
      final f = arg('folder')?.toLowerCase();
      final list = v.notes.values.where((n) => f == null || n.folder.toLowerCase() == f || n.folder.toLowerCase().startsWith('$f/')).toList()..sort((x, y) => y.updated.compareTo(x.updated));
      if (list.isEmpty) return tr('No notes.', 'No hay notas.');
      return list.take(200).map((n) => '${n.title}${n.folder.isEmpty ? '' : ' (${n.folder})'}').join('\n') + (list.length > 200 ? tr('\n(and ${list.length - 200} more)', '\n(y ${list.length - 200} más)') : '');

    case 'search_notes':
      final q = arg('query')!.toLowerCase();
      final hits = <String>[];
      for (final n in v.notes.values) {
        final i = n.body.toLowerCase().indexOf(q);
        if (i < 0 && !n.title.toLowerCase().contains(q)) continue;
        final from = (i < 0 ? 0 : i - 40).clamp(0, n.body.length);
        hits.add('${n.title}: …${n.body.substring(from, (from + 160).clamp(0, n.body.length)).replaceAll('\n', ' ')}…');
        if (hits.length >= 20) break;
      }
      return hits.isEmpty ? tr('Nothing in the notes.', 'Nada en las notas.') : hits.join('\n');

    case 'read_note':
      final n = _noteOf(arg('title')!);
      if (n.body.trim().isEmpty) return tr('(empty note)', '(nota vacía)');
      return n.body.length <= 40000 ? n.body : '${n.body.substring(0, 40000)}\n${tr('(cut: 40,000 of ${n.body.length} characters)', '(cortada: 40 000 de ${n.body.length} caracteres)')}';

    case 'create_note':
      final sub = arg('subject') == null ? null : _subjectOf(arg('subject')!);
      final n = v.newNote(title: arg('title')!, body: arg('body') ?? '', folder: arg('folder') ?? (sub == null ? '' : 'Estudios/${sub.name}'));
      _madeNote(n);
      if (sub != null) {
        _keepSubject(sub);
        sub.items.add(StudyItem(id: v.newId(), kind: 'note', title: n.title, ref: n.id));
        v.saveSubject(sub);
      }
      return tr('Note created: ${n.title}', 'Nota creada: ${n.title}');

    case 'append_note':
      final n = _noteOf(arg('title')!);
      final text = arg('text')!;
      _keepNote(n);
      v.updateNote(n, (n) => n.body = n.body.trimRight().isEmpty ? text : '${n.body.trimRight()}\n\n$text');
      return tr('Added to ${n.title}', 'Añadido a ${n.title}');

    case 'update_note':
      final n = _noteOf(arg('title')!);
      if (a.length < 2) throw ToolError(tr('You didn\'t say what to change.', 'No has dicho qué cambiar.'));
      final find = arg('find');
      if (find != null && a['body'] != null) throw ToolError(tr('Use find or body, not both.', 'Usa find o body, no los dos.'));
      if (find != null && (find.isEmpty || !n.body.contains(find))) throw ToolError(tr('That text isn\'t in the note.', 'Ese texto no está en la nota.'));
      _keepNote(n);
      final was = n.title;
      v.updateNote(n, (n) {
        if (find != null) n.body = n.body.replaceAll(find, arg('replace') ?? '');
        if (arg('body') case final String x) n.body = x;
        if (arg('folder') case final String x) n.folder = x;
        if (arg('new_title') case final String x when x.isNotEmpty) n.title = x;
      });
      if (n.title != was) {
        for (final o in v.notes.values.where((o) => o.links.any((l) => l.toLowerCase() == was.toLowerCase())).toList()) {
          _keepNote(o);
        }
        v.renameLinks(was, n.title);
      }
      return tr('Note changed: ${n.title}', 'Nota cambiada: ${n.title}');

    case 'delete_note':
      final n = _noteOf(arg('title')!);
      _back(() => v.restoreNote(n));
      v.deleteNote(n);
      return tr('Note deleted: ${n.title}', 'Nota borrada: ${n.title}');

    case 'study_overview':
      final b = StringBuffer();
      for (final sub in v.subjects.values) {
        final c = List.filled(4, 0);
        for (final t in sub.topics) {
          c[t.status.clamp(0, 3)]++;
        }
        b.writeln(tr('${sub.name}: ${sub.topics.length} topics (not seen ${c[0]}, seen ${c[1]}, reviewed ${c[2]}, mastered ${c[3]})${sub.nextExam == null ? '' : ', exam ${sub.nextExam!.title} on ${_iso(sub.nextExam!.date)}'}',
            '${sub.name}: ${sub.topics.length} temas (sin ver ${c[0]}, visto ${c[1]}, repasado ${c[2]}, dominado ${c[3]})${sub.nextExam == null ? '' : ', examen ${sub.nextExam!.title} el ${_iso(sub.nextExam!.date)}'}'));
        for (final t in sub.topics.where((t) => t.status < 2)) {
          b.writeln(tr('  - pending: ${t.name}', '  - pendiente: ${t.name}'));
        }
      }
      return b.isEmpty ? tr('No subjects.', 'Sin asignaturas.') : b.toString();

    case 'list_subjects':
      if (arg('subject') case final String q when q.isNotEmpty) return _subjectText(_subjectOf(q));
      return v.subjects.isEmpty ? tr('No subjects.', 'Sin asignaturas.') : v.subjects.values.map(_subjectText).join('\n');

    case 'create_subject':
      final n = arg('name')!;
      if (v.subjects.values.any((x) => x.name.toLowerCase() == n.toLowerCase())) throw ToolError(tr('The subject "$n" already exists.', 'Ya existe la asignatura «$n».'));
      final sub = v.newSubject(n, color: _freeColor())
        ..teacher = arg('teacher') ?? ''
        ..room = arg('room') ?? ''
        ..goal = (a['goal'] as num?)?.toDouble();
      sub.topics.addAll([for (final t in strings('topics')) Topic(id: v.newId(), name: t)]);
      v.saveSubject(sub);
      _back(() {
        if (v.subjects[sub.id] case final Subject x) v.deleteSubject(x);
      });
      return tr('Subject created: $n${sub.topics.isEmpty ? '' : ' with ${sub.topics.length} topics'}', 'Asignatura creada: $n${sub.topics.isEmpty ? '' : ' con ${sub.topics.length} temas'}');

    case 'delete_subject':
      final sub = _subjectOf(arg('subject')!);
      _back(() => v.restoreSubject(sub));
      v.deleteSubject(sub);
      return tr('Subject deleted: ${sub.name}', 'Asignatura borrada: ${sub.name}');

    case 'add_class':
      final sub = _subjectOf(arg('subject')!);
      final from = _clock(arg('start')!), to = _clock(arg('end')!);
      if (to <= from) throw ToolError(tr('The class ends before it starts.', 'La clase acaba antes de empezar.'));
      _keepSubject(sub);
      sub.slots.add(StudySlot(a['day'] as int, from, to));
      v.saveSubject(sub);
      return tr('Class added to ${sub.name}: ${arg('start')}-${arg('end')}', 'Clase añadida a ${sub.name}: ${arg('start')}-${arg('end')}');

    case 'add_topic':
      final sub = _subjectOf(arg('subject')!);
      final names = arg('names')!.split(RegExp(r'[\n;]')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
      _keepSubject(sub);
      for (final n in names) {
        if (!sub.topics.any((t) => t.name.toLowerCase() == n.toLowerCase())) sub.topics.add(Topic(id: v.newId(), name: n));
      }
      v.saveSubject(sub);
      return tr('Topics in ${sub.name}: ${names.join(', ')}', 'Temas en ${sub.name}: ${names.join(', ')}');

    case 'set_topic_status':
      final sub = _subjectOf(arg('subject')!);
      final topic = _topicOf(sub, arg('topic')!);
      _keepSubject(sub);
      topic
        ..status = _statuses.indexOf(arg('status')!) % 4
        ..last = now;
      v.saveSubject(sub);
      return '${topic.name}: ${_statuses[topic.status + (Lang.es ? 0 : 4)]}';

    case 'add_exam':
      final sub = _subjectOf(arg('subject')!);
      final date = dateOnly(_day(arg('date')!));
      final kind = _examKinds[arg('kind') ?? 'Examen']!;
      final topics = [for (final t in strings('topics')) _topicOf(sub, t).id];
      _keepSubject(sub);
      sub.exams.add(Exam(id: v.newId(), title: (arg('title') ?? '').ifEmpty(Exam.label(kind)), date: date, kind: kind, topicIds: topics));
      v.saveSubject(sub);
      return tr('${sub.name}: ${Exam.label(kind)} on ${_iso(date)}', '$kind de ${sub.name} el ${_iso(date)}');

    case 'update_exam':
      final sub = _subjectOf(arg('subject')!);
      final e = arg('exam') == null ? (sub.nextExam ?? (throw ToolError(tr('${sub.name} has no exam ahead.', '${sub.name} no tiene ningún examen pendiente.')))) : _pick(sub.exams, arg('exam')!, (e) => e.title, 'exams', 'los exámenes');
      final date = arg('date') == null ? null : dateOnly(_day(arg('date')!));
      _keepSubject(sub);
      if (arg('title') case final String x when x.isNotEmpty) e.title = x;
      if (date != null) e.date = date;
      if (a['grade'] case final num g) e.grade = g.toDouble();
      v.saveSubject(sub);
      return tr('${sub.name}, ${e.title}: ${_iso(e.date)}${e.grade == null ? '' : ', grade ${e.grade}'}', '${sub.name}, ${e.title}: ${_iso(e.date)}${e.grade == null ? '' : ', nota ${e.grade}'}');

    case 'delete_exam':
      final sub = _subjectOf(arg('subject')!);
      final e = _pick(sub.exams, arg('exam')!, (e) => e.title, 'exams', 'los exámenes');
      _keepSubject(sub);
      sub.exams.remove(e);
      v.saveSubject(sub);
      return tr('Exam deleted: ${e.title}, ${sub.name}', 'Examen borrado: ${e.title}, ${sub.name}');

    case 'make_study_plan':
      return _studyPlan(_subjectOf(arg('subject')!), arg('until'), a['per_day'] as int?);

    case 'list_cards':
      final sub = arg('subject') == null ? null : _subjectOf(arg('subject')!);
      final all = Deck.all(v).where((c) => sub == null || c.subject?.id == sub.id).toList();
      final list = a['due'] == true ? Deck.today(all, now) : all;
      if (list.isEmpty) return tr('No cards.', 'No hay tarjetas.');
      return tr('${all.length} cards, ${Deck.today(all, now).length} for today\n', '${all.length} tarjetas, ${Deck.today(all, now).length} para hoy\n') + list.take(60).map((c) => '- ${c.card.question} → ${c.card.answer} (${c.subject?.name ?? c.note.title})').join('\n');

    case 'add_cards':
      final cards = [for (final c in a['cards'] as List) (c['question'] as String, c['answer'] as String)];
      final Note n;
      if (arg('note') case final String q when q.isNotEmpty) {
        n = _noteOf(q);
        _keepNote(n);
      } else if (arg('subject') case final String q when q.isNotEmpty) {
        final sub = _subjectOf(q);
        final deck = [for (final i in sub.items) if (i.kind == 'note' && i.topicId == null) ?v.notes[i.ref]].where((n) => Deck.of(n).isNotEmpty).firstOrNull;
        if (deck != null) {
          n = deck;
          _keepNote(n);
        } else {
          _keepSubject(sub);
          n = v.newNote(title: tr('${sub.name} cards', 'Tarjetas de ${sub.name}'), folder: 'Estudios/${sub.name}', body: '#${subjectSlug(sub)}\n');
          _madeNote(n);
          sub.items.add(StudyItem(id: v.newId(), kind: 'note', title: n.title, ref: n.id));
          v.saveSubject(sub);
        }
      } else {
        final title = tr('Tiqo\'s cards', 'Tarjetas de Tiqo');
        final old = v.byTitle(title);
        n = old ?? v.newNote(title: title);
        old == null ? _madeNote(n) : _keepNote(n);
      }
      v.updateNote(n, (n) {
        for (final (q, r) in cards) {
          n.body = appendCard(n.body, q, r);
        }
      });
      return tr('${cards.length} cards added to "${n.title}"', '${cards.length} tarjetas añadidas a «${n.title}»');

    case 'start_focus':
      final f = FocusController.instance;
      final t = arg('task') == null ? null : _taskOf(arg('task')!);
      final sub = arg('subject') == null ? null : _subjectOf(arg('subject')!);
      if (f.running) return tr('The timer was already running.', 'El reloj ya estaba en marcha.');
      if (t != null) f.setTask(t.id);
      if (sub != null) f.subjectId = sub.id;
      f.start();
      return f.stopwatch ? tr('Focus started', 'Foco en marcha') : tr('Focus started: ${f.remaining ~/ 60} min', 'Foco en marcha: ${f.remaining ~/ 60} min');

    case 'stop_focus':
      final f = FocusController.instance;
      if (!f.running && f.elapsed == 0) return tr('The timer wasn\'t running.', 'El reloj no estaba en marcha.');
      f.stop();
      return tr('Focus stopped', 'Foco parado');

    case 'focus_stats':
      final f = FocusController.instance;
      return [
        f.running ? tr('Running, ${f.phase == FocusPhase.work ? 'focus' : 'break'}, ${f.stopwatch ? '${f.elapsed ~/ 60} min so far' : '${f.remaining ~/ 60} min left'}', 'En marcha, ${f.phase == FocusPhase.work ? 'foco' : 'descanso'}, ${f.stopwatch ? 'lleva ${f.elapsed ~/ 60} min' : 'quedan ${f.remaining ~/ 60} min'}') : tr('Not running', 'Parado'),
        for (var i = 6; i >= 0; i--) '${_iso(addDays(today, -i))}: ${s.focusMinutesOn(addDays(today, -i))} min',
      ].join('\n');

    case 'log_focus':
      final m = a['minutes'] as int;
      final t = arg('task') == null ? null : _taskOf(arg('task')!);
      final sub = arg('subject') == null ? null : _subjectOf(arg('subject')!);
      s.addSession(FocusSession(id: newId(), start: now.subtract(Duration(minutes: m)), minutes: m, taskId: t?.id, note: arg('note') ?? ''));
      if (sub != null) {
        _keepSubject(sub);
        final k = dayKey(now);
        sub.log[k] = (sub.log[k] ?? 0) + m;
        v.saveSubject(sub);
      }
      return tr('Logged: $m min${sub == null ? '' : ' of ${sub.name}'}', 'Apuntado: $m min${sub == null ? '' : ' de ${sub.name}'}');

    case 'list_books':
      final st = arg('status');
      final list = v.books.values.where((b) => st == null || _bookStatus[b.status.index] == st).toList();
      if (list.isEmpty) return tr('No books.', 'No hay libros.');
      return list.take(150).map((b) => '${b.title}${b.author.isEmpty ? '' : ', ${b.author}'} · ${_bookStatus[b.status.index]}${b.pages > 0 ? ' · ${b.page}/${b.pages}' : ''}${b.rating > 0 ? ' · ${b.rating}/5' : ''}').join('\n');

    case 'add_book':
      final b = v.newBook(title: arg('title')!, author: arg('author') ?? '', status: _status(arg('status')) ?? BookStatus.toRead)..pages = a['pages'] as int? ?? 0;
      v.saveBook(b);
      _back(() {
        if (v.books[b.id] case final Book x) v.deleteBook(x);
      });
      return tr('Book added: ${b.title}', 'Libro añadido: ${b.title}');

    case 'update_book':
      final b = _bookOf(arg('book')!);
      if (a.length < 2) throw ToolError(tr('You didn\'t say what to change.', 'No has dicho qué cambiar.'));
      final page = a['page'] as int?;
      if (page != null && b.pages > 0 && page > b.pages) throw ToolError(tr('"${b.title}" has ${b.pages} pages.', '«${b.title}» tiene ${b.pages} páginas.'));
      _keepBook(b);
      if (_status(arg('status')) case final BookStatus x) b.moveTo(x, now);
      if (page != null) {
        if (b.status == BookStatus.toRead) b.moveTo(BookStatus.reading, now);
        b.readTo(page, now);
      }
      if (a['rating'] case final num r) b.rating = (r * 2).round() / 2;
      if (arg('notes') case final String x when x.isNotEmpty) b.notes = b.notes.isEmpty ? x : '${b.notes}\n\n$x';
      v.saveBook(b);
      return tr('Book changed: ${b.title}${b.pages > 0 ? ' · page ${b.page} of ${b.pages}' : ''}', 'Libro cambiado: ${b.title}${b.pages > 0 ? ' · página ${b.page} de ${b.pages}' : ''}');

    case 'delete_book':
      final b = _bookOf(arg('book')!);
      _keepBook(b);
      v.deleteBook(b);
      return tr('Book deleted: ${b.title}', 'Libro borrado: ${b.title}');

    case 'list_databases':
      return v.dbs.isEmpty ? tr('No databases.', 'No hay bases de datos.') : v.dbs.values.map((d) => '${d.name} (${tr('${d.rows.length} rows', '${d.rows.length} filas')}): ${d.props.map((p) => '${p.name} [${p.type.name}${p.options.isEmpty ? '' : ': ${p.options.map((o) => o.name).join('|')}'}]').join(', ')}').join('\n');

    case 'read_database':
      final d = _dbOf(arg('database')!);
      final q = (arg('query') ?? '').toLowerCase();
      final rows = d.rows.where((r) => q.isEmpty || d.props.any((p) => cellText(p, r.cells[p.id]).toLowerCase().contains(q))).toList();
      if (rows.isEmpty) return tr('No rows.', 'No hay filas.');
      final limit = a['limit'] as int? ?? 50;
      String cell(String x) => x.replaceAll('|', '/').replaceAll('\n', ' ');
      return [
        '| ${d.props.map((p) => cell(p.name)).join(' | ')} |',
        for (final r in rows.take(limit)) '| ${d.props.map((p) => cell(cellText(p, r.cells[p.id]))).join(' | ')} |',
        if (rows.length > limit) tr('(and ${rows.length - limit} more)', '(y ${rows.length - limit} más)'),
      ].join('\n');

    case 'create_database':
      final cols = (a['columns'] as List).cast<Map>();
      final n = arg('name')!;
      if (v.dbs.values.any((d) => d.name.toLowerCase() == n.toLowerCase())) throw ToolError(tr('The database "$n" already exists.', 'Ya existe la base de datos «$n».'));
      final d = Database(id: dbId(), name: n, views: [DbView(id: dbId(), name: tr('Table', 'Tabla'))]);
      for (final (i, c) in cols.indexed) {
        final p = DbProp(id: dbId(), name: c['name'] as String, type: i == 0 ? PropType.text : PropType.values.byName(c['type'] as String? ?? 'text'));
        for (final o in (c['options'] as List? ?? const [])) {
          optionFor(p, '$o');
        }
        d.props.add(p);
      }
      v.saveDb(d);
      _back(() {
        if (v.dbs[d.id] case final Database x) v.deleteDb(x);
      });
      return tr('Database created: $n (${d.props.map((p) => p.name).join(', ')})', 'Base de datos creada: $n (${d.props.map((p) => p.name).join(', ')})');

    case 'add_rows':
      final d = _dbOf(arg('database')!);
      final rows = (a['rows'] as List).cast<Map>();
      _onDb(d, () {
        for (final r in rows) {
          _fill(d, d.addRow(), r);
        }
      });
      return tr('${rows.length} rows added to ${d.name}', '${rows.length} filas añadidas a ${d.name}');

    case 'update_row':
      final d = _dbOf(arg('database')!);
      final r = _pick(d.rows, arg('row')!, d.rowTitle, 'rows', 'las filas');
      _onDb(d, () => _fill(d, r, a['values'] as Map));
      return tr('Row changed in ${d.name}: ${d.rowTitle(r)}', 'Fila cambiada en ${d.name}: ${d.rowTitle(r)}');

    case 'delete_row':
      final d = _dbOf(arg('database')!);
      final r = _pick(d.rows, arg('row')!, d.rowTitle, 'rows', 'las filas');
      final title = d.rowTitle(r);
      _onDb(d, () => d.rows.remove(r));
      return tr('Row deleted from ${d.name}: $title', 'Fila borrada de ${d.name}: $title');

    case 'list_boards':
      return v.boards.isEmpty ? tr('No boards.', 'No hay tableros.') : v.boards.values.map((b) => '${b.title} (${tr('${b.nodes.length} cards', '${b.nodes.length} tarjetas')})').join('\n');

    case 'read_board':
      final b = _pick(v.boards.values, arg('board')!, (b) => b.title, 'boards', 'los tableros');
      final names = {for (final n in b.nodes) '${n['id']}': '${n['text'] ?? n['file'] ?? n['url'] ?? n['label'] ?? ''}'.trim()};
      if (names.isEmpty) return tr('The board is empty.', 'El tablero está vacío.');
      String short(Object? id) => (names['$id'] ?? '?').split('\n').first;
      return [...names.values.map((x) => '- $x'), for (final e in b.edges) '${short(e['fromNode'])} → ${short(e['toNode'])}${'${e['label'] ?? ''}'.isEmpty ? '' : ' (${e['label']})'}'].join('\n');

    case 'add_to_board':
      return _toBoard(arg('board')!, strings('cards'), (a['links'] as List? ?? const []).cast<Map>());

    case 'list_habits':
      return s.habits.values.where((h) => !h.archived).map((h) => '${h.name}: ${h.doneOn(now) ? tr('done today', 'hecho hoy') : tr('pending', 'pendiente')}').join('\n').ifEmpty(tr('No habits.', 'No hay hábitos.'));

    case 'mark_habit':
      final h = _pick(s.habits.values.where((h) => !h.archived), arg('habit')!, (h) => h.name, 'habits', 'los hábitos');
      s.habitTap(h, now, set: h.goal);
      return 'Hecho: ${h.name}';
  }
  throw ToolError(tr('Unknown tool: $name', 'Herramienta desconocida: $name'));
}

BookStatus? _status(String? s) => s == null ? null : BookStatus.values[_bookStatus.indexOf(s)];

int _freeColor() {
  final used = {for (final s in Vault.instance.subjects.values) s.color};
  return optionColors.where((c) => !used.contains(c)).firstOrNull ?? optionColors[used.length % optionColors.length];
}

void _fill(Database d, DbRow r, Map values) {
  for (final e in values.entries) {
    final p = d.props.where((p) => p.name.toLowerCase() == '${e.key}'.toLowerCase()).firstOrNull;
    if (p == null) throw ToolError(tr('There\'s no column "${e.key}". Columns: ${d.props.map((p) => p.name).join(', ')}.', 'No hay columna «${e.key}». Columnas: ${d.props.map((p) => p.name).join(', ')}.'));
    if (p.type == PropType.file) throw ToolError(tr('"${p.name}" is for files: it can only be filled in the app.', '«${p.name}» es para archivos: solo se rellena desde la app.'));
    final v = e.value;
    if (v is Map) throw ToolError(tr('"${p.name}" must be text or a number.', '«${p.name}» tiene que ser texto o un número.'));
    final text = v == null ? '' : (v is List ? v.join(', ') : '$v').trim();
    if (text.isEmpty) {
      r.cells.remove(p.id);
      continue;
    }
    final cell = p.type == PropType.date ? _iso(_day(text)) : convertCell(text, p.type, p);
    if (cell == null) throw ToolError(tr('"$text" doesn\'t fit in the column "${p.name}" (${p.type.name}).', '«$text» no vale para la columna «${p.name}» (${p.type.name}).'));
    r.cells[p.id] = cell;
  }
  r.updated = DateTime.now();
}

String _studyPlan(Subject sub, String? until, int? each) {
  final s = AppState.instance;
  final today = dateOnly(DateTime.now());
  final end = dateOnly(until == null ? (sub.nextExam?.date ?? addDays(today, 14)) : _day(until));
  final pending = sub.topics.where((t) => t.status < 2).toList();
  if (pending.isEmpty) return tr('All topics in ${sub.name} are reviewed or mastered.', 'Todos los temas de ${sub.name} están repasados o dominados.');
  final studyDays = calDays(today, end) - 1;
  if (studyDays < 1) throw ToolError(tr('There are no days between tomorrow and the end date.', 'No hay días entre mañana y la fecha final.'));
  final perDay = each ?? (pending.length / studyDays).ceil().clamp(1, 10);
  final list = s.activeLists.where((l) => const {'estudio', 'study'}.contains(l.name.toLowerCase())).firstOrNull ?? s.addList(tr('Study', 'Estudio'));
  final now = DateTime.now();
  final made = <Task>[];
  void add(String title, DateTime d, {Priority priority = Priority.none}) => made.add(Task(
        id: newId(),
        title: title,
        due: d,
        listId: list.id,
        tags: [tr('study', 'estudio')],
        priority: priority,
        createdAt: now,
        updatedAt: now,
        order: s.tasks.length + made.length.toDouble(),
      ));
  final review = addDays(end, -1);
  var d = addDays(today, 1);
  for (var i = 0; i < pending.length; i += perDay) {
    if (!d.isBefore(end)) d = review;
    for (final t in pending.skip(i).take(perDay)) {
      add('${sub.name}: ${t.status == 0 ? tr('study', 'estudiar') : tr('review', 'repasar')} ${t.name}', d);
    }
    d = addDays(d, 1);
  }
  add(tr('${sub.name}: general review', '${sub.name}: repaso general'), review, priority: Priority.high);
  s.batch(tr('Study plan', 'Plan de estudio'), made, (_) {});
  final lines = made.map((t) => '${_iso(t.due!)}: ${t.title}').join('\n');
  return tr('${sub.name} plan until ${_iso(end)} (${list.name} list):\n$lines', 'Plan de ${sub.name} hasta ${_iso(end)} (lista ${list.name}):\n$lines');
}

String _toBoard(String title, List<String> cards, List<Map> links) {
  final v = Vault.instance;
  final old = v.boards.values.where((b) => b.title.toLowerCase() == title.toLowerCase()).firstOrNull;
  final nodes = [...?old?.nodes], edges = [...?old?.edges];
  String id() => v.newId().substring(0, 8);
  num bottom = 0;
  for (final n in nodes) {
    final y = ((n['y'] as num?) ?? 0) + ((n['height'] as num?) ?? 0);
    if (y > bottom) bottom = y;
  }
  final top = nodes.isEmpty ? 0 : bottom + 60;
  final cols = cards.length <= 3 ? cards.length : (cards.length <= 8 ? 3 : 4);
  for (final (i, c) in cards.indexed) {
    nodes.add({'id': id(), 'type': 'text', 'text': c, 'x': i % cols * 320, 'y': top + i ~/ cols * 220, 'width': 260, 'height': 140});
  }
  String find(String q) => '${_pick(nodes.where((n) => n['type'] != 'group'), q, (n) => '${n['text'] ?? n['file'] ?? n['url'] ?? ''}', 'cards', 'las tarjetas')['id']}';
  for (final l in links) {
    final from = find(l['from'] as String), to = find(l['to'] as String);
    final a = nodes.firstWhere((n) => n['id'] == from), b = nodes.firstWhere((n) => n['id'] == to);
    final down = (a['y'] as num) < (b['y'] as num), up = (a['y'] as num) > (b['y'] as num), left = (a['x'] as num) > (b['x'] as num);
    edges.add({'id': id(), 'fromNode': from, 'fromSide': down ? 'bottom' : (up ? 'top' : (left ? 'left' : 'right')), 'toNode': to, 'toSide': down ? 'top' : (up ? 'bottom' : (left ? 'right' : 'left')), if ('${l['label'] ?? ''}'.isNotEmpty) 'label': '${l['label']}'});
  }
  final Board b;
  if (old != null) {
    _keepBoard(old);
    b = old;
  } else {
    b = v.newBoard(title: title);
    _back(() {
      if (v.boards[b.id] case final Board x) v.deleteBoard(x);
    });
  }
  b.canvas = {...b.canvas, 'nodes': nodes, 'edges': edges};
  v.saveBoard(b);
  return tr('${cards.length} cards on the board "${b.title}"', '${cards.length} tarjetas en el tablero «${b.title}»');
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
