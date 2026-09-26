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
