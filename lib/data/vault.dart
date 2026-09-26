import 'dart:convert';

import '../app/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class Note {
  Note({required this.id, this.title = '', this.body = '', this.folder = '', DateTime? created, DateTime? updated, this.pinned = false, this.cover = 0})
      : created = created ?? DateTime.now(),
        updated = updated ?? DateTime.now();
  final String id;
  String title;
  String body;
  String folder;
  DateTime created;
  DateTime updated;
  bool pinned;
  int cover;

  static final linkRe = RegExp(r'\[\[([^\]\|]+)(\|[^\]]*)?\]\]');
  static final tagRe = RegExp(r'(?<![\w#])#([\p{L}\d_/-]+)', unicode: true);

  Iterable<String> get links => linkRe.allMatches(body).map((m) => m.group(1)!.trim());
  Iterable<String> get tags => tagRe.allMatches(body).map((m) => m.group(1)!);
  int get words => body.trim().isEmpty ? 0 : body.trim().split(RegExp(r'\s+')).length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'folder': folder,
        'created': created.toIso8601String(),
        'updated': updated.toIso8601String(),
        'pinned': pinned,
        'cover': cover,
      };

  factory Note.fromJson(Map m) => Note(
        id: m['id'],
        title: m['title'] ?? '',
        body: m['body'] ?? '',
        folder: m['folder'] ?? '',
        created: DateTime.tryParse(m['created'] ?? ''),
        updated: DateTime.tryParse(m['updated'] ?? ''),
        pinned: m['pinned'] ?? false,
        cover: m['cover'] ?? 0,
      );
}

class Topic {
  Topic({required this.id, required this.name, this.status = 0, this.last, this.exercises = 0, this.exercisesOk = 0, this.note = ''});
  final String id;
  String name;

  String note;
  int status;
  DateTime? last;
  int exercises;
  int exercisesOk;

  static const reviewDays = [0, 2, 5, 14];

  bool dueForReview(DateTime now) {
    if (status == 0 || last == null) return false;
    return now.difference(last!).inDays >= reviewDays[status.clamp(0, 3)];
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'status': status, 'last': last?.toIso8601String(), 'ex': exercises, 'exOk': exercisesOk, if (note.isNotEmpty) 'note': note};
  factory Topic.fromJson(Map m) => Topic(
      id: m['id'],
      name: m['name'],
      status: m['status'] ?? 0,
      last: DateTime.tryParse(m['last'] ?? ''),
      exercises: m['ex'] ?? 0,
      exercisesOk: m['exOk'] ?? 0,
      note: m['note'] ?? '');
}

class Exam {
  Exam({required this.id, required this.title, required this.date, this.grade, this.topicIds = const [], this.kind = 'Examen', this.weight, this.note = ''});
  final String id;
  String title;
  DateTime date;
  double? grade;
  List<String> topicIds;

  String kind;

  double? weight;
  String note;

  static const kinds = ['Examen', 'Parcial', 'Final', 'Práctica', 'Trabajo', 'Oral', 'Test'];

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': date.toIso8601String(),
        'grade': grade,
        'topics': topicIds,
        'kind': kind,
        if (weight != null) 'weight': weight,
        if (note.isNotEmpty) 'note': note,
      };
  factory Exam.fromJson(Map m) => Exam(
      id: m['id'],
      title: m['title'],
      date: DateTime.parse(m['date']),
      grade: (m['grade'] as num?)?.toDouble(),
      topicIds: [...(m['topics'] as List? ?? const []).cast<String>()],
      kind: m['kind'] ?? 'Examen',
      weight: (m['weight'] as num?)?.toDouble(),
      note: m['note'] ?? '');
}

class StudyItem {
  StudyItem({required this.id, required this.kind, required this.title, this.ref = '', this.topicId, this.size = 0, DateTime? added})
      : added = added ?? DateTime.now();
  final String id;

  final String kind;
  String title;

  String ref;
  String? topicId;
  int size;
  final DateTime added;

  Map<String, dynamic> toJson() => {
        'id': id,
        'k': kind,
        't': title,
        'r': ref,
        if (topicId != null) 'topic': topicId,
        if (size > 0) 'size': size,
        'at': added.toIso8601String(),
      };
  factory StudyItem.fromJson(Map m) => StudyItem(
      id: m['id'], kind: m['k'] ?? 'link', title: m['t'] ?? '', ref: m['r'] ?? '', topicId: m['topic'], size: m['size'] ?? 0, added: DateTime.tryParse(m['at'] ?? ''));
}

class StudySlot {
  StudySlot(this.day, this.start, this.end);
  int day;
  int start;
  int end;
  Map<String, dynamic> toJson() => {'d': day, 's': start, 'e': end};
  factory StudySlot.fromJson(Map m) => StudySlot(m['d'] ?? 1, m['s'] ?? 540, m['e'] ?? 600);
}

class Subject {
  Subject(
      {required this.id,
      required this.name,
      this.color = 0xFF70A6F5,
      this.emoji = '',
      this.icon = 'book',
      this.teacher = '',
      this.room = '',
      this.about = '',
      this.goal,
      this.cover = 0,
      this.layout = 'banner',
      List<Topic>? topics,
      List<Exam>? exams,
      List<StudyItem>? items,
      List<StudySlot>? slots,
      Map<String, int>? log})
      : topics = topics ?? [],
        exams = exams ?? [],
        items = items ?? [],
        slots = slots ?? [],
        log = log ?? {};
  final String id;
  String name;
  int color;
  String emoji;

  String icon;
  String teacher;
  String room;
  String about;

  double? goal;

  int cover;

  String layout;
  final List<Topic> topics;
  final List<Exam> exams;
  final List<StudyItem> items;
  final List<StudySlot> slots;

  final Map<String, int> log;

  double get progress => topics.isEmpty ? 0 : topics.fold<int>(0, (a, t) => a + t.status) / (topics.length * 3);

  double? get average {
    final g = [for (final e in exams) if (e.grade != null) e];
    if (g.isEmpty) return null;
    final weighted = g.every((e) => e.weight != null && e.weight! > 0);
    if (weighted) {
      final w = g.fold<double>(0, (a, e) => a + e.weight!);
      return g.fold<double>(0, (a, e) => a + e.grade! * e.weight!) / w;
    }
    return g.fold<double>(0, (a, e) => a + e.grade!) / g.length;
  }

  (DateTime, StudySlot)? nextClass(DateTime now) {
    (DateTime, StudySlot)? best;
    for (final sl in slots) {
      for (var i = 0; i < 8; i++) {
        final d = DateTime(now.year, now.month, now.day + i);
        if (d.weekday != sl.day) continue;
        final at = d.add(Duration(minutes: sl.start));
        if (d.add(Duration(minutes: sl.end)).isBefore(now)) continue;
        if (best == null || at.isBefore(best.$1)) best = (at, sl);
        break;
      }
    }
    return best;
  }

  List<Topic> dueForReview(DateTime now) => topics.where((t) => t.dueForReview(now)).toList();
  int get minutes => log.values.fold(0, (a, b) => a + b);
  Exam? get nextExam {
    final now = DateTime.now();
    final up = exams.where((e) => e.date.isAfter(now.subtract(const Duration(days: 1)))).toList()..sort((a, b) => a.date.compareTo(b.date));
    return up.isEmpty ? null : up.first;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'emoji': emoji,
        'icon': icon,
        if (teacher.isNotEmpty) 'teacher': teacher,
        if (room.isNotEmpty) 'room': room,
        if (about.isNotEmpty) 'about': about,
        if (goal != null) 'goal': goal,
        'cover': cover,
        'layout': layout,
        'topics': [for (final t in topics) t.toJson()],
        'exams': [for (final e in exams) e.toJson()],
        'items': [for (final e in items) e.toJson()],
        'slots': [for (final e in slots) e.toJson()],
        'log': log,
      };
  factory Subject.fromJson(Map m) => Subject(
        id: m['id'],
        name: m['name'],
        color: upColor(m['color'] ?? 0xFF70A6F5),
        emoji: m['emoji'] ?? '',
        icon: m['icon'] ?? 'book',
        teacher: m['teacher'] ?? '',
        room: m['room'] ?? '',
        about: m['about'] ?? '',
        goal: (m['goal'] as num?)?.toDouble(),
        cover: m['cover'] ?? 0,
        layout: m['layout'] ?? 'banner',
        topics: [for (final t in (m['topics'] as List? ?? const [])) Topic.fromJson(t)],
        exams: [for (final e in (m['exams'] as List? ?? const [])) Exam.fromJson(e)],
        items: [for (final e in (m['items'] as List? ?? const [])) StudyItem.fromJson(e)],
        slots: [for (final e in (m['slots'] as List? ?? const [])) StudySlot.fromJson(e)],
        log: {for (final e in ((m['log'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt()},
      );
}

class Sketch {
  Sketch({required this.id, this.title = 'Lienzo', List<Map<String, dynamic>>? elements, DateTime? updated, DateTime? created, this.scene, this.thumb, this.folder = '', this.pinned = false})
      : elements = elements ?? [],
        updated = updated ?? DateTime.now(),
        created = created ?? updated ?? DateTime.now();
  final String id;
  String title;

  String folder;
  bool pinned;
  DateTime created;

  final List<Map<String, dynamic>> elements;

  String? scene;

  String? thumb;
  DateTime updated;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (scene == null) 'el': elements,
        if (scene != null) 'scene': scene,
        if (thumb != null) 'thumb': thumb,
        if (folder.isNotEmpty) 'folder': folder,
        if (pinned) 'pinned': true,
        'created': created.toIso8601String(),
        'updated': updated.toIso8601String(),
      };
  factory Sketch.fromJson(Map m) => Sketch(
      id: m['id'],
      title: m['title'] ?? 'Lienzo',
      elements: [for (final e in (m['el'] as List? ?? const [])) Map<String, dynamic>.from(e)],
      scene: m['scene'] as String?,
      thumb: m['thumb'] as String?,
      folder: m['folder'] as String? ?? '',
      pinned: m['pinned'] == true,
      created: DateTime.tryParse(m['created'] ?? ''),
      updated: DateTime.tryParse(m['updated'] ?? ''));
}

class ChatMsg {
  ChatMsg(this.role, this.text, {DateTime? at}) : at = at ?? DateTime.now();
  final String role;
  String text;
  final DateTime at;
  Map<String, dynamic> toJson() => {'r': role, 't': text, 'at': at.toIso8601String()};
  factory ChatMsg.fromJson(Map m) => ChatMsg(m['r'], m['t'], at: DateTime.tryParse(m['at'] ?? ''));
}

class Board {
  Board({required this.id, this.title = 'Canvas', Map<String, dynamic>? canvas, DateTime? updated, this.pinned = false})
      : canvas = canvas ?? {'nodes': <dynamic>[], 'edges': <dynamic>[]},
        updated = updated ?? DateTime.now();
  final String id;
  String title;
  bool pinned;
  DateTime updated;

  Map<String, dynamic> canvas;

  List<Map<String, dynamic>> get nodes => [for (final n in (canvas['nodes'] as List? ?? const [])) Map<String, dynamic>.from(n as Map)];
  List<Map<String, dynamic>> get edges => [for (final e in (canvas['edges'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'canvas': canvas, 'updated': updated.toIso8601String(), if (pinned) 'pinned': true};

  factory Board.fromJson(Map m) => Board(
        id: m['id'] as String,
        title: m['title'] as String? ?? 'Canvas',
        canvas: m['canvas'] is Map ? Map<String, dynamic>.from(m['canvas'] as Map) : null,
        updated: DateTime.tryParse(m['updated'] as String? ?? ''),
        pinned: m['pinned'] == true,
      );
}

class Vault extends ChangeNotifier {
  Vault._();
  static final instance = Vault._();

  late Box<String> _notes, _subjects, _sketches, _boards, _misc;
  final Map<String, Note> notes = {};
  final Map<String, Subject> subjects = {};
  final Map<String, Sketch> sketches = {};
  final Map<String, Board> boards = {};
  List<Map<String, dynamic>> recentFiles = [];
  List<ChatMsg> chat = [];
  bool _ready = false;

  Future<void> load() async {
    if (_ready) return;
    _notes = await Hive.openBox<String>('notes');
    _subjects = await Hive.openBox<String>('subjects');
    _sketches = await Hive.openBox<String>('sketches');
    _boards = await Hive.openBox<String>('boards');
    _misc = await Hive.openBox<String>('vaultMisc');
    for (final v in _notes.values) {
      final n = Note.fromJson(jsonDecode(v));
      notes[n.id] = n;
    }
    for (final v in _subjects.values) {
      final s = Subject.fromJson(jsonDecode(v));
      subjects[s.id] = s;
    }
    for (final v in _sketches.values) {
      final s = Sketch.fromJson(jsonDecode(v));
      sketches[s.id] = s;
    }
    for (final v in _boards.values) {
      final b = Board.fromJson(jsonDecode(v));
      boards[b.id] = b;
    }
    recentFiles = [for (final e in (jsonDecode(_misc.get('recent') ?? '[]') as List)) Map<String, dynamic>.from(e)];
    chat = [for (final e in (jsonDecode(_misc.get('chat') ?? '[]') as List)) ChatMsg.fromJson(e)];
    if (notes.isEmpty) _seed();
    _ready = true;
  }

  void _seed() {
    final a = newNote(title: 'Bienvenida', folder: 'Tiqo', body: '''# Bienvenida a tu bóveda

Esto es Markdown de verdad: **negrita**, *cursiva*, `código`, listas y más.

- [ ] Una casilla dentro de una nota
- [x] Enlazar notas con [[Ideas]]

Escribe `[[` para enlazar otra nota. Las notas enlazadas aparecen en el **grafo**.

> Las etiquetas también cuentan: #tiqo #empezar
''', silent: true);
    newNote(title: 'Ideas', folder: 'Tiqo', body: '# Ideas\n\nVuelve a [[Bienvenida]].\n\n- Notas con portada\n- Lienzo para esquemas\n', silent: true);
    a.pinned = true;
    _saveNote(a);
  }

  Note newNote({String title = '', String body = '', String folder = '', bool silent = false}) {
    final n = Note(id: _uuid.v4(), title: title, body: body, folder: folder, cover: notes.length % 6);
    notes[n.id] = n;
    _saveNote(n);
    if (!silent) notifyListeners();
    return n;
  }

  void _saveNote(Note n) => _notes.put(n.id, jsonEncode(n.toJson()));

  void updateNote(Note n, void Function(Note) f) {
    f(n);
    n.updated = DateTime.now();
    _saveNote(n);
    notifyListeners();
  }

  void deleteNote(Note n) {
    notes.remove(n.id);
    _notes.delete(n.id);
    notifyListeners();
  }

  int renameLinks(String from, String to) {
    if (from.trim().isEmpty || to.trim().isEmpty) return 0;
    final re = RegExp(r'\[\[' + RegExp.escape(from.trim()) + r'(\|[^\]]*)?\]\]', caseSensitive: false);
    var n = 0;
    for (final note in notes.values) {
      if (!re.hasMatch(note.body)) continue;
      note.body = note.body.replaceAllMapped(re, (m) => '[[${to.trim()}${m[1] ?? ''}]]');
      _saveNote(note);
      n++;
    }
    if (n > 0) notifyListeners();
    return n;
  }

  Note? byTitle(String title) {
    final t = title.toLowerCase().trim();
    for (final n in notes.values) {
      if (n.title.toLowerCase().trim() == t) return n;
    }
    return null;
  }

  List<Note> backlinks(Note n) =>
      notes.values.where((o) => o.id != n.id && o.links.any((l) => l.toLowerCase() == n.title.toLowerCase())).toList();

  List<String> get folders => {...noteFolders, for (final n in notes.values) n.folder}.where((f) => f.isNotEmpty).toList()..sort();

  List<String> get noteFolders => [for (final e in (jsonDecode(_misc.get('noteFolders') ?? '[]') as List)) e as String];

  void _saveNoteFolders(Iterable<String> l) => _misc.put('noteFolders', jsonEncode(l.toSet().toList()));

  void addNoteFolder(String path) {
    final p = path.split('/').map((x) => x.trim()).where((x) => x.isNotEmpty).join('/');
    if (p.isEmpty) return;
    _saveNoteFolders([...noteFolders, p]);
    notifyListeners();
  }

  void renameNoteFolder(String from, String to) {
    final t = to.split('/').map((x) => x.trim()).where((x) => x.isNotEmpty).join('/');
    if (t.isEmpty || t == from) return;
    String move(String f) => f == from ? t : (f.startsWith('$from/') ? '$t${f.substring(from.length)}' : f);
    for (final n in notes.values) {
      final nf = move(n.folder);
      if (nf != n.folder) {
        n.folder = nf;
        _saveNote(n);
      }
    }
    _saveNoteFolders(noteFolders.map(move));
    notifyListeners();
  }

  void deleteNoteFolder(String path) {
    final parent = path.contains('/') ? path.substring(0, path.lastIndexOf('/')) : '';
    for (final n in notes.values) {
      if (n.folder == path || n.folder.startsWith('$path/')) {
        n.folder = n.folder == path ? parent : '$parent${parent.isEmpty ? '' : '/'}${n.folder.substring(path.length + 1)}';
        _saveNote(n);
      }
    }
    _saveNoteFolders(noteFolders.where((f) => f != path && !f.startsWith('$path/')));
    notifyListeners();
  }

  Subject newSubject(String name, {int color = 0xFF70A6F5, String emoji = '', String icon = 'book'}) {
    final s = Subject(id: _uuid.v4(), name: name, color: color, emoji: emoji, icon: icon);
    subjects[s.id] = s;
    saveSubject(s);
    return s;
  }

  void saveSubject(Subject s) {
    _subjects.put(s.id, jsonEncode(s.toJson()));
    notifyListeners();
  }

  void deleteSubject(Subject s) {
    subjects.remove(s.id);
    _subjects.delete(s.id);
    notifyListeners();
  }

  String newId() => _uuid.v4();

  Sketch newSketch({String folder = '', String? scene, String? title}) {
    final s = Sketch(id: _uuid.v4(), title: title ?? 'Lienzo ${sketches.length + 1}', folder: folder, scene: scene);
    sketches[s.id] = s;
    saveSketch(s);
    return s;
  }

  void saveSketch(Sketch s, {bool notify = true}) {
    s.updated = DateTime.now();
    _sketches.put(s.id, jsonEncode(s.toJson()));
    if (notify) notifyListeners();
  }

  Sketch duplicateSketch(Sketch o) {
    final s = Sketch(id: _uuid.v4(), title: '${o.title} (copia)', folder: o.folder, scene: o.scene, thumb: o.thumb, elements: [...o.elements]);
    sketches[s.id] = s;
    saveSketch(s);
    return s;
  }

  List<String> get sketchFolders {
    final extra = [for (final e in (jsonDecode(_misc.get('sketchFolders') ?? '[]') as List)) e as String];
    return {...extra, for (final s in sketches.values) if (s.folder.isNotEmpty) s.folder}.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  void setSketchFolders(List<String> f) {
    _misc.put('sketchFolders', jsonEncode(f));
    notifyListeners();
  }

  Board newBoard({String? title}) {
    final b = Board(id: _uuid.v4(), title: title ?? 'Canvas ${boards.length + 1}');
    boards[b.id] = b;
    saveBoard(b);
    return b;
  }

  void saveBoard(Board b, {bool notify = true}) {
    b.updated = DateTime.now();
    _boards.put(b.id, jsonEncode(b.toJson()));
    if (notify) notifyListeners();
  }

  void deleteBoard(Board b) {
    boards.remove(b.id);
    _boards.delete(b.id);
    notifyListeners();
  }

  void deleteSketch(Sketch s) {
    sketches.remove(s.id);
    _sketches.delete(s.id);
    notifyListeners();
  }

  void openedFile(String name, String? path, int size) {
    recentFiles.removeWhere((e) => e['name'] == name && e['path'] == path);
    recentFiles.insert(0, {'name': name, 'path': path, 'size': size, 'at': DateTime.now().toIso8601String()});
    if (recentFiles.length > 40) recentFiles = recentFiles.sublist(0, 40);
    _misc.put('recent', jsonEncode(recentFiles));
    notifyListeners();
  }

  void forgetFile(Map<String, dynamic> e) {
    recentFiles.removeWhere((x) => x['name'] == e['name'] && x['path'] == e['path']);
    _misc.put('recent', jsonEncode(recentFiles));
    notifyListeners();
  }

  void clearFiles() {
    recentFiles = [];
    _misc.put('recent', '[]');
    notifyListeners();
  }

  String? blob(String k) => _misc.get('blob:$k');
  void setBlob(String k, String? v) {
    v == null ? _misc.delete('blob:$k') : _misc.put('blob:$k', v);
    notifyListeners();
  }

  List<Map<String, dynamic>> get homeCards => [for (final e in (jsonDecode(_misc.get('homeCards') ?? '[]') as List)) Map<String, dynamic>.from(e)];
  void saveHomeCards(List<Map<String, dynamic>> cards) {
    _misc.put('homeCards', jsonEncode(cards));
    notifyListeners();
  }

  List<Map<String, dynamic>>? get homeLinks {
    final raw = _misc.get('homeLinks');
    return raw == null ? null : [for (final e in (jsonDecode(raw) as List)) Map<String, dynamic>.from(e)];
  }

  void saveHomeLinks(List<Map<String, dynamic>> links) {
    _misc.put('homeLinks', jsonEncode(links));
    notifyListeners();
  }

  bool get ready => _ready;

  Map<String, dynamic> exportMap() => {
        'notes': [for (final n in notes.values) n.toJson()],
        'subjects': [for (final s in subjects.values) s.toJson()],
        'sketches': [for (final s in sketches.values) s.toJson()],
        'boards': [for (final b in boards.values) b.toJson()],
        'misc': {for (final k in _misc.keys) k.toString(): _misc.get(k)},
      };

  int importMap(Map j) {
    var n = 0;
    for (final e in (j['notes'] as List? ?? const [])) {
      final x = Note.fromJson(Map<String, dynamic>.from(e as Map));
      notes[x.id] = x;
      _saveNote(x);
      n++;
    }
    for (final e in (j['subjects'] as List? ?? const [])) {
      final x = Subject.fromJson(Map<String, dynamic>.from(e as Map));
      subjects[x.id] = x;
      _subjects.put(x.id, jsonEncode(x.toJson()));
      n++;
    }
    for (final e in (j['sketches'] as List? ?? const [])) {
      final x = Sketch.fromJson(Map<String, dynamic>.from(e as Map));
      sketches[x.id] = x;
      _sketches.put(x.id, jsonEncode(x.toJson()));
      n++;
    }
    for (final e in (j['boards'] as List? ?? const [])) {
      final x = Board.fromJson(Map<String, dynamic>.from(e as Map));
      boards[x.id] = x;
      _boards.put(x.id, jsonEncode(x.toJson()));
      n++;
    }
    final misc = j['misc'];
    if (misc is Map) {
      for (final e in misc.entries) {
        if (e.value is String) _misc.put(e.key as String, e.value as String);
      }
      recentFiles = [for (final e in (jsonDecode(_misc.get('recent') ?? '[]') as List)) Map<String, dynamic>.from(e)];
      chat = [for (final e in (jsonDecode(_misc.get('chat') ?? '[]') as List)) ChatMsg.fromJson(e)];
    }
    notifyListeners();
    return n;
  }

  void saveChat() {
    _misc.put('chat', jsonEncode([for (final m in chat.length > 200 ? chat.sublist(chat.length - 200) : chat) m.toJson()]));
    notifyListeners();
  }

  void clearChat() {
    chat.clear();
    saveChat();
  }
}
