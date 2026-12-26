import 'dart:convert';

import '../app/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import 'sync_clock.dart';
import 'package:uuid/uuid.dart';

import 'models.dart' show calDays, dayKey;
import '../app/lang.dart';
import 'database.dart';
import 'project.dart';
import 'quiet.dart';
import '../logic/book_formats.dart' show isComicName;
import '../logic/note_inks.dart' show stripInk;

export 'database.dart';
export 'project.dart';

const _uuid = Uuid();

class Note {
  Note({required this.id, this.title = '', this.body = '', this.folder = '', DateTime? created, DateTime? updated, this.pinned = false, this.cover = 0, this.remindAt})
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

  DateTime? remindAt;

  static final linkRe = RegExp(r'\[\[([^\]\|]+)(\|[^\]]*)?\]\]');
  static final tagRe = RegExp(r'(?<![\w#]|(?:color|background): ?)#([\p{L}\d_/-]+)', unicode: true);

  static final _refRe = RegExp(r'\]\(tiqo-note:([^)#@\s]+)');

  Iterable<String> get links sync* {
    yield* linkRe.allMatches(body).map((m) => m.group(1)!.trim());
    if (!body.contains('](tiqo-note:')) return;
    for (final m in _refRe.allMatches(body)) {
      final t = Vault.instance.notes[m[1]]?.title.trim() ?? '';
      if (t.isNotEmpty) yield t;
    }
  }
  Iterable<String> get tags => tagRe.allMatches(body).map((m) => m.group(1)!);
  int get words => RegExp(r'\S+').allMatches(stripInk(body)).length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'folder': folder,
        'created': created.toIso8601String(),
        'updated': updated.toIso8601String(),
        'pinned': pinned,
        'cover': cover,
        if (remindAt != null) 'remindAt': remindAt!.toIso8601String(),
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
        remindAt: m['remindAt'] is String ? DateTime.tryParse(m['remindAt']) : null,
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
    return calDays(last!, now) >= reviewDays[status.clamp(0, 3)];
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
  Exam({required this.id, required this.title, required this.date, this.grade, this.topicIds = const [], this.kind = 'Examen', this.weight, this.note = '', this.term});
  final String id;
  String title;
  DateTime date;
  double? grade;
  List<String> topicIds;

  String kind;

  double? weight;
  String note;

  int? term;

  static const kinds = ['Examen', 'Parcial', 'Final', 'Práctica', 'Trabajo', 'Oral', 'Test'];

  static String label(String k) => Lang.es ? k : const {'Examen': 'Exam', 'Parcial': 'Midterm', 'Práctica': 'Lab', 'Trabajo': 'Assignment'}[k] ?? k;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': date.toIso8601String(),
        'grade': grade,
        'topics': topicIds,
        'kind': kind,
        if (weight != null) 'weight': weight,
        if (note.isNotEmpty) 'note': note,
        if (term != null) 'term': term,
      };
  factory Exam.fromJson(Map m) => Exam(
      id: m['id'],
      title: m['title'],
      date: DateTime.parse(m['date']),
      grade: (m['grade'] as num?)?.toDouble(),
      topicIds: [...(m['topics'] as List? ?? const []).cast<String>()],
      kind: m['kind'] ?? 'Examen',
      weight: (m['weight'] as num?)?.toDouble(),
      note: m['note'] ?? '',
      term: (m['term'] as num?)?.toInt());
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
      this.color = 0xFF4F90EC,
      this.emoji = '',
      this.icon = 'book',
      this.teacher = '',
      this.room = '',
      this.about = '',
      this.goal,
      this.cover = 2,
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
        final at = DateTime(d.year, d.month, d.day, 0, sl.start);
        if (DateTime(d.year, d.month, d.day, 0, sl.end).isBefore(now)) continue;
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
        'coverV': 2,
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
        color: upColor(m['color'] ?? 0xFF4F90EC),
        emoji: m['emoji'] ?? '',
        icon: m['icon'] ?? 'book',
        teacher: m['teacher'] ?? '',
        room: m['room'] ?? '',
        about: m['about'] ?? '',
        goal: (m['goal'] as num?)?.toDouble(),
        cover: m['coverV'] == 2 ? (m['cover'] ?? 2) : ((m['cover'] ?? 0) == 0 ? 2 : m['cover']),
        layout: m['layout'] ?? 'banner',
        topics: [for (final t in (m['topics'] as List? ?? const [])) Topic.fromJson(t)],
        exams: [for (final e in (m['exams'] as List? ?? const [])) Exam.fromJson(e)],
        items: [for (final e in (m['items'] as List? ?? const [])) StudyItem.fromJson(e)],
        slots: [for (final e in (m['slots'] as List? ?? const [])) StudySlot.fromJson(e)],
        log: {for (final e in ((m['log'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt()},
      );
}

class Sketch {
  Sketch({required this.id, String? title, List<Map<String, dynamic>>? elements, DateTime? updated, DateTime? created, this.scene, this.thumb, this.folder = '', this.pinned = false})
      : title = title ?? tr('Sketch', 'Lienzo'),
        elements = elements ?? [],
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
      title: m['title'] ?? tr('Sketch', 'Lienzo'),
      elements: [for (final e in (m['el'] as List? ?? const [])) Map<String, dynamic>.from(e)],
      scene: m['scene'] as String?,
      thumb: m['thumb'] as String?,
      folder: m['folder'] as String? ?? '',
      pinned: m['pinned'] == true,
      created: DateTime.tryParse(m['created'] ?? ''),
      updated: DateTime.tryParse(m['updated'] ?? ''));
}

enum BookStatus { toRead, reading, finished, dropped }

class Book {
  Book({
    required this.id,
    this.title = '',
    this.author = '',
    this.pages = 0,
    this.page = 0,
    this.year = 0,
    this.series = '',
    this.format = '',
    this.lent = '',
    this.ref = '',
    this.nudge = 0,
    this.file = '',
    this.fileName = '',
    this.place = '',
    this.view = '',
    this.way = '',
    this.readAt,
    List<Map<String, dynamic>>? marks,
    List<String>? tags,
    Map<String, int>? log,
    this.status = BookStatus.toRead,
    this.rating = 0,
    this.notes = '',
    this.noteId,
    this.started,
    this.finished,
    DateTime? added,
    DateTime? updated,
  })  : tags = tags ?? [],
        log = log ?? {},
        marks = marks ?? [],
        added = added ?? DateTime.now(),
        updated = updated ?? DateTime.now();
  final String id;
  String title;
  String author;

  int pages;
  int page;
  int year;
  BookStatus status;

  double rating;

  String series;
  String format;
  String lent;

  String ref;

  int nudge;

  String file;
  String fileName;

  String place;

  String view;

  String way;

  DateTime? readAt;
  List<Map<String, dynamic>> marks;
  List<String> tags;

  Map<String, int> log;

  String notes;

  String? noteId;
  DateTime? started;
  DateTime? finished;
  DateTime added;
  DateTime updated;

  String get coverKey => 'book:$id';

  bool get hasFile => fileName.isNotEmpty;
  bool get isPdf => fileName.toLowerCase().endsWith('.pdf');
  bool get isComic => isComicName(fileName);

  bool get bySheet => isPdf || isComic;

  double get progress => status == BookStatus.finished ? 1 : (pages <= 0 ? 0 : (page / pages).clamp(0, 1).toDouble());

  DateTime? get lastRead {
    if (log.isEmpty) return started;
    final last = DateTime.parse(log.keys.reduce((a, b) => a.compareTo(b) > 0 ? a : b));
    return started != null && started!.isAfter(last) ? started : last;
  }

  void readTo(int to, [DateTime? now]) {
    final next = to.clamp(0, pages > 0 ? pages : 99999);
    if (next > page) {
      readAt = now ?? DateTime.now();
      final k = dayKey(now ?? DateTime.now());
      log[k] = (log[k] ?? 0) + next - page;
    }
    page = next;
  }

  void readOn(DateTime day) {
    readAt = day;
    log.putIfAbsent(dayKey(day), () => 0);
  }

  DateTime? nudgeAfter(DateTime from, int minute) {
    final last = lastRead;
    if (nudge <= 0 || status != BookStatus.reading || last == null) return null;
    for (var i = 1; i < 400; i++) {
      final at = DateTime(last.year, last.month, last.day + nudge * i, 0, minute);
      if (at.isAfter(from)) return at;
    }
    return null;
  }

  int get left => pages <= 0 ? 0 : (pages - page).clamp(0, pages);

  int? daysLeft([DateTime? now]) {
    final s = started;
    if (status != BookStatus.reading || s == null || page <= 0 || left <= 0) return null;
    final days = (now ?? DateTime.now()).difference(s).inHours / 24;
    if (days < 1) return null;
    final n = (left / (page / days)).ceil();
    return n > 365 ? null : n;
  }

  void moveTo(BookStatus s, [DateTime? now]) {
    if (s == status) return;
    final at = now ?? DateTime.now();
    if (s == BookStatus.finished) {
      started ??= added.isAfter(at) ? at : added;
      finished ??= at;
      if (pages > 0) page = pages;
    } else {
      if (status == BookStatus.finished && s != BookStatus.dropped) {
        page = 0;
        place = '';
      }
      finished = null;
      if (s == BookStatus.reading) started ??= at;
    }
    status = s;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (author.isNotEmpty) 'author': author,
        if (pages > 0) 'pages': pages,
        if (page > 0) 'page': page,
        if (year != 0) 'year': year,
        'status': status.name,
        if (rating > 0) 'rating': rating == rating.roundToDouble() ? rating.toInt() : rating,
        if (series.isNotEmpty) 'series': series,
        if (format.isNotEmpty) 'format': format,
        if (lent.isNotEmpty) 'lent': lent,
        if (ref.isNotEmpty) 'ref': ref,
        if (nudge > 0) 'nudge': nudge,
        if (file.isNotEmpty) 'file': file,
        if (fileName.isNotEmpty) 'fileName': fileName,
        if (place.isNotEmpty) 'place': place,
        if (view.isNotEmpty) 'view': view,
        if (way.isNotEmpty) 'way': way,
        if (readAt != null) 'readAt': readAt!.toIso8601String(),
        if (marks.isNotEmpty) 'marks': marks,
        if (tags.isNotEmpty) 'tags': tags,
        if (log.isNotEmpty) 'log': log,
        if (notes.isNotEmpty) 'notes': notes,
        if (noteId != null) 'noteId': noteId,
        if (started != null) 'started': started!.toIso8601String(),
        if (finished != null) 'finished': finished!.toIso8601String(),
        'added': added.toIso8601String(),
        'updated': updated.toIso8601String(),
      };

  factory Book.fromJson(Map m) => Book(
        id: m['id'] as String,
        title: m['title'] as String? ?? '',
        author: m['author'] as String? ?? '',
        pages: (m['pages'] as num?)?.toInt() ?? 0,
        page: (m['page'] as num?)?.toInt() ?? 0,
        year: (m['year'] as num?)?.toInt() ?? 0,
        status: BookStatus.values.asNameMap()[m['status']] ?? BookStatus.toRead,
        rating: (((m['rating'] as num?) ?? 0) * 2).round().clamp(0, 10) / 2,
        series: m['series'] as String? ?? '',
        format: m['format'] as String? ?? '',
        lent: m['lent'] as String? ?? '',
        ref: m['ref'] as String? ?? '',
        nudge: (m['nudge'] as num?)?.toInt() ?? 0,
        file: m['file'] as String? ?? '',
        fileName: m['fileName'] as String? ?? '',
        place: m['place'] as String? ?? '',
        view: m['view'] as String? ?? '',
        way: m['way'] as String? ?? '',
        readAt: DateTime.tryParse(m['readAt'] as String? ?? ''),
        marks: [for (final e in (m['marks'] as List? ?? const [])) if (e is Map) Map<String, dynamic>.from(e)],
        tags: [for (final t in (m['tags'] as List? ?? const [])) '$t'],
        log: {for (final e in (m['log'] as Map? ?? const {}).entries) '${e.key}': (e.value as num).toInt()},
        notes: m['notes'] as String? ?? '',
        noteId: m['noteId'] as String?,
        started: DateTime.tryParse(m['started'] as String? ?? ''),
        finished: DateTime.tryParse(m['finished'] as String? ?? ''),
        added: DateTime.tryParse(m['added'] as String? ?? ''),
        updated: DateTime.tryParse(m['updated'] as String? ?? ''),
      );
}

class ChatFile {
  ChatFile({required this.name, this.mime = '', this.size = 0, this.text, this.blob, this.note = ''});
  final String name;
  final String mime;
  final int size;
  final String? text;
  final String? blob;

  final String note;

  bool get isImage => mime.startsWith('image/');

  Map<String, dynamic> toJson() => {'n': name, if (mime.isNotEmpty) 'm': mime, 's': size, 'x': ?text, 'b': ?blob, if (note.isNotEmpty) 'o': note};
  factory ChatFile.fromJson(Map m) => ChatFile(name: '${m['n'] ?? ''}', mime: '${m['m'] ?? ''}', size: (m['s'] as num?)?.toInt() ?? 0, text: m['x'] as String?, blob: m['b'] as String?, note: '${m['o'] ?? ''}');
}

class ChatView {
  const ChatView({required this.kind, required this.title, required this.text});
  final String kind, title, text;
  Map<String, dynamic> toJson() => {'k': kind, 't': title, 'x': text};
  factory ChatView.fromJson(Map m) => ChatView(kind: '${m['k'] ?? ''}', title: '${m['t'] ?? ''}', text: '${m['x'] ?? ''}');
}

class ChatStep {
  const ChatStep(this.kind, this.tool, this.text);
  final String kind, tool, text;
  Map<String, dynamic> toJson() => {'k': kind, 'n': tool, 't': text};
  factory ChatStep.fromJson(Map m) => ChatStep('${m['k'] ?? 'read'}', '${m['n'] ?? ''}', '${m['t'] ?? ''}');
}

class ChatMsg {
  ChatMsg(this.role, this.text, {DateTime? at, this.files = const [], this.view, this.steps = const [], this.mode = '', this.error = ''}) : at = at ?? DateTime.now();
  final String role;
  String text;
  final DateTime at;
  final List<ChatFile> files;
  final ChatView? view;
  final List<ChatStep> steps;

  final String mode;
  final String error;

  Map<String, dynamic> toJson() => {
        'r': role,
        't': text,
        'at': at.toIso8601String(),
        if (files.isNotEmpty) 'f': [for (final f in files) f.toJson()],
        if (view != null) 'v': view!.toJson(),
        if (steps.isNotEmpty) 's': [for (final x in steps) x.toJson()],
        if (mode.isNotEmpty) 'mo': mode,
        if (error.isNotEmpty) 'e': error,
      };
  factory ChatMsg.fromJson(Map m) => ChatMsg(
        m['r'],
        m['t'],
        at: DateTime.tryParse(m['at'] ?? ''),
        files: [for (final f in (m['f'] as List? ?? const [])) ChatFile.fromJson(f as Map)],
        view: m['v'] is Map ? ChatView.fromJson(m['v'] as Map) : null,
        steps: [for (final x in (m['s'] as List? ?? const [])) ChatStep.fromJson(x as Map)],
        mode: '${m['mo'] ?? ''}',
        error: '${m['e'] ?? ''}',
      );
}

class ChatThread {
  ChatThread({required this.id, this.name = '', this.project = '', this.pinned = false, List<ChatMsg>? msgs, DateTime? created, DateTime? updated})
      : msgs = msgs ?? [],
        created = created ?? DateTime.now(),
        updated = updated ?? DateTime.now();
  final String id;

  String name;

  String project;
  bool pinned;
  final List<ChatMsg> msgs;
  final DateTime created;
  DateTime updated;

  String get title => name.isNotEmpty ? name : chatTitle(msgs.where((m) => m.role == 'user').map((m) => m.text).firstOrNull ?? '');

  Map<String, dynamic> toJson() => {'id': id, if (name.isNotEmpty) 'name': name, if (project.isNotEmpty) 'project': project, if (pinned) 'pinned': true, 'created': created.toIso8601String(), 'updated': updated.toIso8601String(), 'msgs': [for (final m in msgs) m.toJson()]};
  factory ChatThread.fromJson(Map m) => ChatThread(
        id: m['id'] as String,
        name: '${m['name'] ?? ''}',
        project: '${m['project'] ?? ''}',
        pinned: m['pinned'] == true,
        created: DateTime.tryParse('${m['created'] ?? ''}'),
        updated: DateTime.tryParse('${m['updated'] ?? ''}'),
        msgs: [for (final e in (m['msgs'] as List? ?? const [])) if (_ok(() => ChatMsg.fromJson(e as Map)) case final ChatMsg x) x],
      );
}

String chatTitle(String first) {
  final parts = first.split(RegExp(r'\n\s*\n')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
  if (parts.isEmpty) return tr('New chat', 'Chat nuevo');
  final long = parts.length > 1 && parts.first.length > 80;
  final t = (long ? parts.last : parts.first).split('\n').first.replaceAll(RegExp(r'[#*_`>]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return tr('New chat', 'Chat nuevo');
  if (t.length <= 48) return t;
  final cut = t.substring(0, 48), sp = cut.lastIndexOf(' ');
  return '${(sp > 24 ? cut.substring(0, sp) : cut).replaceAll(RegExp(r'[,;:.]$'), '')}…';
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

class Vault extends ChangeNotifier with QuietNotify {
  Vault._();
  static final instance = Vault._();

  late Box<String> _notes, _subjects, _sketches, _boards, _books, _dbs, _misc, _chats;
  final Map<String, Note> notes = {};
  final Map<String, Subject> subjects = {};
  final Map<String, Sketch> sketches = {};
  final Map<String, Board> boards = {};
  final Map<String, Book> books = {};
  final Map<String, Database> dbs = {};
  List<Map<String, dynamic>> recentFiles = [];
  final Map<String, ChatThread> threads = {};
  final Map<String, Project> projects = {};
  ChatThread _thread = ChatThread(id: _uuid.v4());

  ChatThread get thread => _thread;
  List<ChatMsg> get chat => _thread.msgs;
  bool _ready = false;

  Future<void>? _opening;

  Future<void> open() => _opening ??= Future.wait([
        _open('notes').then((b) => _notes = b),
        _open('subjects').then((b) => _subjects = b),
        _open('sketches').then((b) => _sketches = b),
        _open('boards').then((b) => _boards = b),
        _open('books').then((b) => _books = b),
        _open('databases').then((b) => _dbs = b),
        _open('vaultMisc').then((b) => _misc = b),
        _open('chats').then((b) => _chats = b),
      ]);

  Future<void> load() async {
    if (_ready) return;
    await open();
    void read<T>(Box<String> box, Map<String, T> into, T Function(Map) f, String Function(T) id) {
      for (final v in box.values) {
        try {
          final x = f(jsonDecode(v) as Map);
          into[id(x)] = x;
        } catch (_) {}
      }
    }

    List<T> list<T>(String key, T Function(dynamic) f) {
      try {
        return [
          for (final e in (jsonDecode(_misc.get(key) ?? '[]') as List))
            if (_ok(() => f(e)) case final T x) x,
        ];
      } catch (_) {
        return [];
      }
    }

    read(_notes, notes, Note.fromJson, (n) => n.id);
    read(_subjects, subjects, Subject.fromJson, (s) => s.id);
    read(_sketches, sketches, Sketch.fromJson, (s) => s.id);
    read(_boards, boards, Board.fromJson, (b) => b.id);
    read(_books, books, Book.fromJson, (b) => b.id);
    read(_dbs, dbs, Database.fromJson, (d) => d.id);
    recentFiles = list('recent', (e) => Map<String, dynamic>.from(e as Map));
    _loadChats();
    if (_misc.get('seeded') == null) {
      if (notes.isEmpty) _seed();
      _misc.put('seeded', 'true');
    }
    _ready = true;
  }

  void reloadFromDisk() {
    if (!_ready) return;
    void read<T>(Box<String> box, Map<String, T> into, T Function(Map) f, String Function(T) id) {
      into.clear();
      for (final v in box.values) {
        try {
          final x = f(jsonDecode(v) as Map);
          into[id(x)] = x;
        } catch (_) {}
      }
    }

    read(_notes, notes, Note.fromJson, (n) => n.id);
    read(_subjects, subjects, Subject.fromJson, (s) => s.id);
    read(_sketches, sketches, Sketch.fromJson, (s) => s.id);
    read(_boards, boards, Board.fromJson, (b) => b.id);
    read(_books, books, Book.fromJson, (b) => b.id);
    read(_dbs, dbs, Database.fromJson, (d) => d.id);
    _homeCards = null;
    notifyListeners();
  }

  void _seed() {
    final a = newNote(title: tr('Welcome', 'Bienvenida'), folder: 'Tiqotiqo', body: tr('''# Welcome to your vault

This is real Markdown: **bold**, *italic*, `code`, lists and more.

- [ ] A checkbox inside a note
- [x] Link notes with [[Ideas]]

Type `[[` to link another note. Linked notes show up in the **graph**.

> Tags count too: #tiqo #start
''', '''# Bienvenida a tu bóveda

Esto es Markdown de verdad: **negrita**, *cursiva*, `código`, listas y más.

- [ ] Una casilla dentro de una nota
- [x] Enlazar notas con [[Ideas]]

Escribe `[[` para enlazar otra nota. Las notas enlazadas aparecen en el **grafo**.

> Las etiquetas también cuentan: #tiqo #empezar
'''), silent: true);
    newNote(title: 'Ideas', folder: 'Tiqotiqo', body: tr('# Ideas\n\nGo back to [[Welcome]].\n\n- Notes with a cover\n- A canvas for diagrams\n', '# Ideas\n\nVuelve a [[Bienvenida]].\n\n- Notas con portada\n- Lienzo para esquemas\n'), silent: true);
    a.pinned = true;
    _saveNote(a);
  }

  Note newNote({String title = '', String body = '', String folder = '', bool silent = false}) {
    final n = Note(id: _uuid.v4(), title: title, body: body, folder: folder, cover: -1);
    notes[n.id] = n;
    _saveNote(n);
    if (!silent) notifyListeners();
    return n;
  }

  void _saveNote(Note n) => _put(_notes, n.id, n.toJson());

  Future<void> flushDisk() async {
    for (final b in [_notes, _subjects, _sketches, _boards, _books, _dbs, _misc, _chats]) {
      if (b.isOpen) await b.flush();
    }
  }

  void _put(Box<String> box, String id, Object json) {
    final String raw;
    try {
      raw = jsonEncode(json);
    } catch (e) {
      debugPrint('Tiqo: no se pudo codificar $id: $e');
      return;
    }
    box.put(id, raw).catchError((Object e) => debugPrint('Tiqo: no se pudo guardar $id: $e'));
    SyncClock.put(box.name, id);
  }

  void _del(Box<String> box, String id) {
    box.delete(id).catchError((Object e) => debugPrint('Tiqo: no se pudo borrar $id: $e'));
    SyncClock.del(box.name, id);
  }

  void _mput(String k, String v) {
    _misc.put(k, v);
    SyncClock.put('vaultmisc', k);
  }

  void _mdel(String k) {
    _misc.delete(k);
    SyncClock.del('vaultmisc', k);
  }

  List _miscList(String key) {
    try {
      final v = jsonDecode(_misc.get(key) ?? '[]');
      return v is List ? v : const [];
    } catch (_) {
      return const [];
    }
  }

  void restoreNote(Note n) {
    notes[n.id] = n;
    _saveNote(n);
    notifyListeners();
  }

  void restoreSubject(Subject s) {
    subjects[s.id] = s;
    saveSubject(s);
  }

  void restoreSketch(Sketch s) {
    sketches[s.id] = s;
    _put(_sketches, s.id, s.toJson());
    notifyListeners();
  }

  void restoreBoard(Board b) {
    boards[b.id] = b;
    _put(_boards, b.id, b.toJson());
    notifyListeners();
  }

  void updateNote(Note n, void Function(Note) f) {
    f(n);
    n.updated = DateTime.now();
    _saveNote(n);
    notifyListeners();
  }

  void setNoteReminder(Note n, DateTime? at) {
    n.remindAt = at;
    _saveNote(n);
    notifyListeners();
  }

  void deleteNote(Note n) {
    notes.remove(n.id);
    _del(_notes, n.id);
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

  List<String> get noteFolders => [for (final e in _miscList('noteFolders')) if (e is String) e];

  void _saveNoteFolders(Iterable<String> l) => _mput('noteFolders', jsonEncode(l.toSet().toList()));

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

  Subject newSubject(String name, {int color = 0xFF4F90EC, String emoji = '', String icon = 'book'}) {
    final s = Subject(id: _uuid.v4(), name: name, color: color, emoji: emoji, icon: icon, cover: 2);
    subjects[s.id] = s;
    saveSubject(s);
    return s;
  }

  void saveSubject(Subject s) {
    _put(_subjects, s.id, s.toJson());
    notifyListeners();
  }

  void deleteSubject(Subject s) {
    subjects.remove(s.id);
    _del(_subjects, s.id);
    notifyListeners();
  }

  String newId() => _uuid.v4();

  Sketch newSketch({String folder = '', String? scene, String? title}) {
    final s = Sketch(id: _uuid.v4(), title: title ?? tr('Sketch ${sketches.length + 1}', 'Lienzo ${sketches.length + 1}'), folder: folder, scene: scene);
    sketches[s.id] = s;
    saveSketch(s);
    return s;
  }

  void saveSketch(Sketch s, {bool notify = true}) {
    s.updated = DateTime.now();
    _put(_sketches, s.id, s.toJson());
    if (notify) notifyListeners();
  }

  Sketch duplicateSketch(Sketch o) {
    final s = Sketch(id: _uuid.v4(), title: tr('${o.title} (copy)', '${o.title} (copia)'), folder: o.folder, scene: o.scene, thumb: o.thumb, elements: [...o.elements]);
    sketches[s.id] = s;
    saveSketch(s);
    return s;
  }

  List<String> get sketchFolders {
    final extra = [for (final e in _miscList('sketchFolders')) if (e is String) e];
    return {...extra, for (final s in sketches.values) if (s.folder.isNotEmpty) s.folder}.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  void setSketchFolders(List<String> f) {
    _mput('sketchFolders', jsonEncode(f));
    notifyListeners();
  }

  Board newBoard({String? title}) {
    final b = Board(id: _uuid.v4(), title: title ?? tr('Canvas ${boards.length + 1}', 'Tablero ${boards.length + 1}'));
    boards[b.id] = b;
    saveBoard(b);
    return b;
  }

  void saveBoard(Board b, {bool notify = true}) {
    b.updated = DateTime.now();
    _put(_boards, b.id, b.toJson());
    if (notify) notifyListeners();
  }

  void deleteBoard(Board b) {
    boards.remove(b.id);
    _del(_boards, b.id);
    notifyListeners();
  }

  Book newBook({String title = '', String author = '', BookStatus status = BookStatus.toRead}) {
    final b = Book(id: _uuid.v4(), title: title, author: author, status: status);
    if (status == BookStatus.reading) b.started = DateTime.now();
    books[b.id] = b;
    saveBook(b);
    return b;
  }

  void saveBook(Book b) {
    b.updated = DateTime.now();
    books[b.id] = b;
    _put(_books, b.id, b.toJson());
    notifyListeners();
  }

  void keepReading(Book b) {
    if (books.containsKey(b.id)) saveBook(b);
  }

  void readToday(String id) {
    final b = books[id];
    if (b == null || b.status == BookStatus.finished) return;
    b.readOn(DateTime.now());
    saveBook(b);
  }

  void deleteBook(Book b) {
    books.remove(b.id);
    _del(_books, b.id);
    if (blob(b.coverKey) != null) _mdel('blob:${b.coverKey}');
    notifyListeners();
  }

  void restoreBook(Book b, String? cover) {
    books[b.id] = b;
    _put(_books, b.id, b.toJson());
    if (cover != null) _mput('blob:${b.coverKey}', cover);
    notifyListeners();
  }

  Database newDb({String name = ''}) {
    final d = Database.blank(name: name);
    dbs[d.id] = d;
    saveDb(d);
    return d;
  }

  void saveDb(Database d) {
    d.updated = DateTime.now();
    dbs[d.id] = d;
    _put(_dbs, d.id, d.toJson());
    notifyListeners();
  }

  void keepDb(Database d) {
    if (dbs[d.id] == d) _put(_dbs, d.id, d.toJson());
  }

  void deleteDb(Database d) {
    dbs.remove(d.id);
    _del(_dbs, d.id);
    notifyListeners();
  }

  void restoreDb(Database d) {
    dbs[d.id] = d;
    _put(_dbs, d.id, d.toJson());
    notifyListeners();
  }

  void deleteSketch(Sketch s) {
    sketches.remove(s.id);
    _del(_sketches, s.id);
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

  void clearFiles() => putFiles(const []);

  void putFiles(List<Map<String, dynamic>> files) {
    recentFiles = [...files];
    _misc.put('recent', jsonEncode(recentFiles));
    notifyListeners();
  }

  String? blob(String k) => _misc.get('blob:$k');
  void setBlob(String k, String? v) {
    v == null ? _mdel('blob:$k') : _mput('blob:$k', v);
    notifyListeners();
  }

  String? memory(String id) => _misc.get('srs:$id');
  void setMemory(String id, String? v) {
    v == null ? _mdel('srs:$id') : _mput('srs:$id', v);
    notifyListeners();
  }

  Iterable<(String, String)> get memories sync* {
    for (final k in _misc.keys) {
      if (k is String && k.startsWith('srs:')) {
        if (_misc.get(k) case final String v) yield (k.substring(4), v);
      }
    }
  }

  List<Map<String, dynamic>> get homeCards {
    final c = _homeCards ??= [for (final e in _miscList('homeCards')) if (e is Map) Map<String, dynamic>.from(e)];
    return [for (final m in c) Map<String, dynamic>.from(m)];
  }

  List<Map<String, dynamic>>? _homeCards;

  void saveHomeCards(List<Map<String, dynamic>> cards) {
    _homeCards = null;
    _mput('homeCards', jsonEncode(cards));
    notifyListeners();
  }

  List<Map<String, dynamic>>? get homeLinks {
    final raw = _misc.get('homeLinks');
    return raw == null ? null : [for (final e in _miscList('homeLinks')) if (e is Map) Map<String, dynamic>.from(e)];
  }

  void saveHomeLinks(List<Map<String, dynamic>> links) {
    _mput('homeLinks', jsonEncode(links));
    notifyListeners();
  }

  bool get ready => _ready;

  Map<String, dynamic> exportMap() => {
        'notes': [for (final n in notes.values) n.toJson()],
        'subjects': [for (final s in subjects.values) s.toJson()],
        'sketches': [for (final s in sketches.values) s.toJson()],
        'boards': [for (final b in boards.values) b.toJson()],
        'books': [for (final b in books.values) b.toJson()],
        'databases': [for (final d in dbs.values) d.toJson()],
        'misc': {for (final k in _misc.keys) k.toString(): _misc.get(k)},
        'chats': {for (final k in _chats.keys) if (!'$k'.startsWith('draft:')) k.toString(): _chats.get(k)},
      };

  int importMap(Map j) {
    var n = 0;
    void each<T>(String key, T Function(Map<String, dynamic>) f, void Function(T) put) {
      for (final e in (j[key] is List ? j[key] as List : const [])) {
        try {
          put(f(Map<String, dynamic>.from(e as Map)));
          n++;
        } catch (_) {}
      }
    }

    each('notes', Note.fromJson, (Note x) {
      notes[x.id] = x;
      _saveNote(x);
    });
    each('subjects', Subject.fromJson, (Subject x) {
      subjects[x.id] = x;
      _put(_subjects, x.id, x.toJson());
    });
    each('sketches', Sketch.fromJson, (Sketch x) {
      sketches[x.id] = x;
      _put(_sketches, x.id, x.toJson());
    });
    each('boards', Board.fromJson, (Board x) {
      boards[x.id] = x;
      _put(_boards, x.id, x.toJson());
    });
    each('books', Book.fromJson, (Book x) {
      books[x.id] = x;
      _put(_books, x.id, x.toJson());
    });
    each('databases', Database.fromJson, (Database x) {
      dbs[x.id] = x;
      _put(_dbs, x.id, x.toJson());
    });
    final misc = j['misc'];
    if (misc is Map) {
      for (final e in misc.entries) {
        if (e.key is String && e.value is String) _mput(e.key as String, e.value as String);
      }
      _homeCards = null;
      recentFiles = [for (final e in _miscList('recent')) if (e is Map) Map<String, dynamic>.from(e)];
    }
    if (j['chats'] case final Map m) {
      for (final e in m.entries) {
        if (e.key is String && e.key != 'open' && !(e.key as String).startsWith('draft:') && e.value is String) _chats.put(e.key as String, e.value as String);
      }
    }
    _loadChats();
    notifyListeners();
    return n;
  }

  @visibleForTesting
  void reloadChats() => _loadChats();

  void _loadChats() {
    threads.clear();
    projects.clear();
    var allChats = true, allProjects = true;
    for (final k in _chats.keys) {
      if (k is String && k.startsWith('project:')) {
        final p = _ok(() => Project.fromJson(jsonDecode(_chats.get(k)!) as Map));
        p == null ? allProjects = false : projects[p.id] = p;
      }
      if (k is! String || !k.startsWith('chat:')) continue;
      final t = _ok(() => ChatThread.fromJson(jsonDecode(_chats.get(k)!) as Map));
      t == null ? allChats = false : threads[t.id] = t;
    }
    final old = [for (final e in _miscList('chat')) if (_ok(() => ChatMsg.fromJson(e as Map)) case final ChatMsg m) m];
    if (old.isNotEmpty) {
      final id = 'old-${old.first.at.microsecondsSinceEpoch}';
      if ((threads[id]?.msgs.length ?? 0) < old.length) {
        final t = threads[id] = ChatThread(id: id, msgs: old, created: old.first.at, updated: old.last.at);
        _chats.put('open', id);
        _chats.put('chat:$id', jsonEncode(t.toJson())).then((_) => _misc.delete('chat'));
      } else {
        _misc.delete('chat');
      }
    }
    _thread = threads[_chats.get('open')] ?? ChatThread(id: _uuid.v4());
    final used = {for (final t in threads.values) for (final m in t.msgs) for (final f in m.files) ?f.blob};
    for (final k in _chats.keys.toList()) {
      if (allChats && k is String && k.startsWith('file:') && !used.contains(k.substring(5))) _chats.delete(k);
    }
    final known = {for (final p in projects.values) for (final f in p.files) f.id};
    for (final k in _chats.keys.toList()) {
      if (k is! String) continue;
      if (allProjects && k.startsWith('know:') && !known.contains(k.substring(5))) _chats.delete(k);
      if (allChats && allProjects && k.startsWith('draft:') && !threads.containsKey(k.substring(6)) && !projects.containsKey(k.substring(6)) && k != 'draft:new') _chats.delete(k);
    }
  }

  List<ChatThread> get threadList => threads.values.where((t) => t.msgs.isNotEmpty).toList()..sort((a, b) => b.updated.compareTo(a.updated));

  void saveChat() => saveThread(_thread);

  void saveThread(ChatThread t) {
    if (t.msgs.isEmpty && !threads.containsKey(t.id)) return notifyListeners();
    t.updated = DateTime.now();
    _keepThread(t);
  }

  void _keepThread(ChatThread t) {
    threads[t.id] = t;
    _chats.put('chat:${t.id}', jsonEncode(t.toJson()));
    if (t == _thread) _chats.put('open', t.id);
    notifyListeners();
  }

  void newChat({String project = ''}) {
    if (_thread.msgs.isEmpty) {
      if (_thread.project == project) return;
      _thread.project = project;
      return notifyListeners();
    }
    _thread = ChatThread(id: _uuid.v4(), project: project);
    _chats.delete('open');
    notifyListeners();
  }

  void openChat(String id) {
    final t = threads[id];
    if (t == null || t == _thread) return;
    _thread = t;
    _chats.put('open', id);
    notifyListeners();
  }

  void renameChat(ChatThread t, String name) {
    t.name = name.trim();
    _keepThread(t);
  }

  void pinChat(ChatThread t, bool on) {
    t.pinned = on;
    _keepThread(t);
  }

  void moveChat(ChatThread t, String project) {
    t.project = project;
    t.msgs.isEmpty ? notifyListeners() : _keepThread(t);
  }

  Project? projectOf(ChatThread t) => projects[t.project];

  void saveProject(Project p, {bool touch = true}) {
    if (touch) p.updated = DateTime.now();
    projects[p.id] = p;
    _chats.put('project:${p.id}', jsonEncode(p.toJson()));
    notifyListeners();
  }

  void deleteProject(Project p) {
    projects.remove(p.id);
    _chats.delete('project:${p.id}');
    notifyListeners();
  }

  String? knowledge(String id) => _chats.get('know:$id');
  String putKnowledge(String data) {
    final id = _uuid.v4();
    _chats.put('know:$id', data);
    return id;
  }

  String draft(String key) => _chats.get('draft:$key') ?? '';
  void setDraft(String key, String text) => text.trim().isEmpty ? _chats.delete('draft:$key') : _chats.put('draft:$key', text);

  void deleteChat(ChatThread t) {
    threads.remove(t.id);
    _chats.delete('chat:${t.id}');
    if (t == _thread) {
      _thread = ChatThread(id: _uuid.v4());
      _chats.delete('open');
    }
    notifyListeners();
  }

  void restoreChat(ChatThread t, {bool open = false}) {
    if (open) _thread = t;
    _keepThread(t);
  }

  void clearChat() {
    chat.clear();
    saveChat();
  }

  String? chatBlob(String id) => _chats.get('file:$id');
  String putChatBlob(String b64) {
    final id = _uuid.v4();
    _chats.put('file:$id', b64);
    return id;
  }
}

Future<Box<String>> _open(String name) async {
  Object? last;
  for (var i = 0; i < 4; i++) {
    try {
      return await Hive.openBox<String>(name, crashRecovery: true);
    } catch (e) {
      last = e;
      debugPrint('Tiqo: no se pudo abrir la caja $name (intento ${i + 1}): $e');
      await Future<void>.delayed(Duration(milliseconds: 250 * (i + 1)));
    }
  }
  throw last!;
}

T? _ok<T>(T Function() f) {
  try {
    return f();
  } catch (_) {
    return null;
  }
}
