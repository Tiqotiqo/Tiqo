import '../app/tokens.dart';
import 'package:flutter/material.dart';

enum Priority { none, low, medium, high }

enum TaskStatus { open, done, wontDo }

enum RepeatFreq { daily, weekly, monthly, yearly, weekdays }

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

class Recurrence {
  const Recurrence({
    required this.freq,
    this.interval = 1,
    this.weekdays = const [],
    this.fromCompletion = false,
    this.until,
    this.count,
    this.monthDay,
    this.setPos,
    this.posWeekday,
  });

  final RepeatFreq freq;

  final int? monthDay;

  final int? setPos;
  final int? posWeekday;
  final int interval;
  final List<int> weekdays;
  final bool fromCompletion;
  final DateTime? until;
  final int? count;

  Recurrence copyWith({
    RepeatFreq? freq,
    int? interval,
    List<int>? weekdays,
    bool? fromCompletion,
    DateTime? until,
    bool clearUntil = false,
    int? count,
    bool clearCount = false,
    int? monthDay,
    int? setPos,
    int? posWeekday,
    bool clearMonthly = false,
  }) =>
      Recurrence(
        freq: freq ?? this.freq,
        interval: interval ?? this.interval,
        weekdays: weekdays ?? this.weekdays,
        fromCompletion: fromCompletion ?? this.fromCompletion,
        until: clearUntil ? null : (until ?? this.until),
        count: clearCount ? null : (count ?? this.count),
        monthDay: clearMonthly ? null : (monthDay ?? this.monthDay),
        setPos: clearMonthly ? null : (setPos ?? this.setPos),
        posWeekday: clearMonthly ? null : (posWeekday ?? this.posWeekday),
      );

  Map<String, dynamic> toJson() => {
        'freq': freq.name,
        'interval': interval,
        'weekdays': weekdays,
        'fromCompletion': fromCompletion,
        if (until != null) 'until': until!.toIso8601String(),
        if (count != null) 'count': count,
        if (monthDay != null) 'monthDay': monthDay,
        if (setPos != null) 'setPos': setPos,
        if (posWeekday != null) 'posWeekday': posWeekday,
      };

  static Recurrence? fromJson(Object? j) {
    if (j is! Map) return null;
    return Recurrence(
      freq: _enum(RepeatFreq.values, j['freq'], RepeatFreq.daily),
      interval: (j['interval'] as num?)?.toInt() ?? 1,
      weekdays: [for (final w in (j['weekdays'] as List? ?? const [])) (w as num).toInt()],
      fromCompletion: j['fromCompletion'] == true,
      until: _date(j['until']),
      count: (j['count'] as num?)?.toInt(),
      monthDay: (j['monthDay'] as num?)?.toInt(),
      setPos: (j['setPos'] as num?)?.toInt(),
      posWeekday: (j['posWeekday'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Recurrence &&
      other.freq == freq &&
      other.interval == interval &&
      other.fromCompletion == fromCompletion &&
      other.until == until &&
      other.count == count &&
      other.monthDay == monthDay &&
      other.setPos == setPos &&
      other.posWeekday == posWeekday &&
      other.weekdays.length == weekdays.length &&
      other.weekdays.every(weekdays.contains);

  @override
  int get hashCode => Object.hash(freq, interval, fromCompletion, until, count, weekdays.length, monthDay, setPos, posWeekday);
}

class ChecklistItem {
  ChecklistItem({required this.id, required this.title, this.done = false});

  final String id;
  String title;
  bool done;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};

  factory ChecklistItem.fromJson(Map j) =>
      ChecklistItem(id: j['id'] as String, title: j['title'] as String? ?? '', done: j['done'] == true);
}

class TaskComment {
  TaskComment({required this.id, required this.text, required this.at});

  final String id;
  String text;
  final DateTime at;

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'at': at.toIso8601String()};

  factory TaskComment.fromJson(Map j) =>
      TaskComment(id: j['id'] as String, text: j['text'] as String? ?? '', at: _date(j['at']) ?? DateTime.now());
}

class TaskEvent {
  TaskEvent(this.at, this.text);

  final DateTime at;
  final String text;

  Map<String, dynamic> toJson() => {'at': at.toIso8601String(), 'text': text};

  factory TaskEvent.fromJson(Map j) => TaskEvent(_date(j['at']) ?? DateTime.now(), j['text'] as String? ?? '');
}
