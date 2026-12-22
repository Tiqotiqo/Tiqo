import '../app/tokens.dart';
import 'package:flutter/material.dart';
import '../app/lang.dart';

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

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n, d.hour, d.minute, d.second, d.millisecond);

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

class Attachment {
  Attachment({required this.id, required this.name, required this.size, required this.added});

  final String id;
  final String name;
  final int size;
  final DateTime added;

  String get ext => name.contains('.') ? name.split('.').last.toLowerCase() : '';
  bool get isImage => const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'}.contains(ext);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'size': size, 'added': added.toIso8601String()};

  factory Attachment.fromJson(Map j) => Attachment(
        id: j['id'] as String,
        name: j['name'] as String? ?? 'archivo',
        size: (j['size'] as num?)?.toInt() ?? 0,
        added: _date(j['added']) ?? DateTime.now(),
      );
}

class Task {
  Task({
    required this.id,
    required this.title,
    this.notes = '',
    this.priority = Priority.none,
    this.status = TaskStatus.open,
    this.listId,
    this.sectionId,
    this.parentId,
    List<String>? tags,
    this.due,
    this.hasTime = false,
    this.duration,
    List<ChecklistItem>? checklist,
    this.recurrence,
    this.pinned = false,
    this.isNote = false,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.order = 0,
    this.estimate = 0,
    this.focusMinutes = 0,
    this.repeatDone = 0,
    List<String>? dependsOn,
    this.start,
    List<int>? reminders,
    List<TaskComment>? comments,
    List<TaskEvent>? history,
    List<Attachment>? attachments,
    this.habitId,
    this.bookId,
    this.template = false,
    this.started = false,
    this.held = false,
    this.column,
    this.milestone = false,
  })  : tags = tags ?? [],
        checklist = checklist ?? [],
        dependsOn = dependsOn ?? [],
        reminders = reminders ?? [],
        comments = comments ?? [],
        history = history ?? [],
        attachments = attachments ?? [];

  final String id;
  String title;
  String notes;
  Priority priority;
  TaskStatus status;
  String? listId;
  String? sectionId;
  String? parentId;
  List<String> tags;
  DateTime? due;
  bool hasTime;
  int? duration;
  List<ChecklistItem> checklist;
  Recurrence? recurrence;
  bool pinned;
  bool isNote;
  DateTime? deletedAt;
  DateTime createdAt;
  DateTime updatedAt;
  DateTime? completedAt;
  double order;
  int estimate;
  int focusMinutes;
  int repeatDone;
  List<String> dependsOn;

  DateTime? start;

  List<int> reminders;
  List<TaskComment> comments;
  List<TaskEvent> history;
  List<Attachment> attachments;

  String? habitId;
  String? bookId;
  bool template;

  bool started;

  /// Devuelta a «Por hacer» a mano: lo avanzado hasta entonces ya no la pone en curso.
  bool held;
  String? column;

  bool milestone;

  DateTime? get begin => start ?? due;

  bool get isDone => status == TaskStatus.done;
  bool get isOpen => status == TaskStatus.open && deletedAt == null;
  static const settle = Duration(milliseconds: 2500);
  bool get shownOpen => isOpen || (deletedAt == null && completedAt != null && DateTime.now().difference(completedAt!) < settle);
  bool get inTrash => deletedAt != null;

  bool get touched => started || !held && (focusMinutes > 0 || checklist.any((c) => c.done));

  int get stage => isDone ? 2 : (touched && isOpen ? 1 : 0);

  bool isOverdue(DateTime now) {
    if (due == null || !isOpen) return false;
    if (hasTime) return due!.isBefore(now);
    return dateOnly(due!).isBefore(dateOnly(now));
  }

  bool isLate(DateTime now) => isOverdue(now) && dateOnly(due!).isBefore(dateOnly(now));

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'notes': notes,
        'priority': priority.name,
        'status': status.name,
        'listId': listId,
        'sectionId': sectionId,
        'parentId': parentId,
        'tags': tags,
        'due': due?.toIso8601String(),
        'hasTime': hasTime,
        'duration': duration,
        'checklist': [for (final c in checklist) c.toJson()],
        'recurrence': recurrence?.toJson(),
        'pinned': pinned,
        'isNote': isNote,
        'deletedAt': deletedAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'order': order,
        'estimate': estimate,
        'focusMinutes': focusMinutes,
        'repeatDone': repeatDone,
        'dependsOn': dependsOn,
        'start': start?.toIso8601String(),
        'reminders': reminders,
        'comments': [for (final c in comments) c.toJson()],
        'history': [for (final h in history) h.toJson()],
        'attachments': [for (final a in attachments) a.toJson()],
        'habitId': habitId,
        if (bookId != null) 'bookId': bookId,
        'template': template,
        'started': started,
        if (held) 'held': true,
        if (column != null) 'col': column,
        if (milestone) 'milestone': true,
      };

  factory Task.fromJson(Map j) => Task(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        priority: _enum(Priority.values, j['priority'], Priority.none),
        status: _enum(TaskStatus.values, j['status'], TaskStatus.open),
        listId: j['listId'] as String?,
        sectionId: j['sectionId'] as String?,
        parentId: j['parentId'] as String?,
        tags: [for (final t in (j['tags'] as List? ?? const [])) t as String],
        due: _date(j['due']),
        hasTime: j['hasTime'] == true,
        duration: (j['duration'] as num?)?.toInt(),
        checklist: [for (final c in (j['checklist'] as List? ?? const [])) ChecklistItem.fromJson(c as Map)],
        recurrence: Recurrence.fromJson(j['recurrence']),
        pinned: j['pinned'] == true,
        isNote: j['isNote'] == true,
        deletedAt: _date(j['deletedAt']),
        createdAt: _date(j['createdAt']) ?? DateTime.now(),
        updatedAt: _date(j['updatedAt']) ?? DateTime.now(),
        completedAt: _date(j['completedAt']),
        order: (j['order'] as num?)?.toDouble() ?? 0,
        estimate: (j['estimate'] as num?)?.toInt() ?? 0,
        focusMinutes: (j['focusMinutes'] as num?)?.toInt() ?? 0,
        repeatDone: (j['repeatDone'] as num?)?.toInt() ?? 0,
        dependsOn: [for (final t in (j['dependsOn'] as List? ?? const [])) t as String],
        start: _date(j['start']),
        reminders: [for (final r in (j['reminders'] as List? ?? const [])) (r as num).toInt()],
        comments: [for (final c in (j['comments'] as List? ?? const [])) TaskComment.fromJson(c as Map)],
        history: [for (final h in (j['history'] as List? ?? const [])) TaskEvent.fromJson(h as Map)],
        attachments: [for (final a in (j['attachments'] as List? ?? const [])) Attachment.fromJson(a as Map)],
        habitId: j['habitId'] as String?,
        bookId: j['bookId'] as String?,
        template: j['template'] == true,
        started: j['started'] == true,
        held: j['held'] == true,
        column: j['col'] as String?,
        milestone: j['milestone'] == true,
      );

  Task copy() => Task.fromJson(toJson());
}

class Section {
  Section({required this.id, required this.name});

  final String id;
  String name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory Section.fromJson(Map j) => Section(id: j['id'] as String, name: j['name'] as String? ?? '');
}

class TaskList {
  TaskList({
    required this.id,
    required this.name,
    this.color = 0xFF3D8BFF,
    this.emoji = '',
    this.folder,
    this.archived = false,
    List<Section>? sections,
    this.order = 0,
    this.view = 'list',
    this.template = false,
  }) : sections = sections ?? [];

  final String id;
  String name;
  int color;
  String emoji;
  String? folder;
  bool archived;
  List<Section> sections;
  double order;
  String view;
  bool template;

  Color get colorValue => Color(color);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'emoji': emoji,
        'folder': folder,
        'archived': archived,
        'sections': [for (final s in sections) s.toJson()],
        'order': order,
        'view': view,
        'template': template,
      };

  factory TaskList.fromJson(Map j) => TaskList(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        color: upColor((j['color'] as num?)?.toInt() ?? 0xFF3D8BFF),
        emoji: j['emoji'] as String? ?? '',
        folder: j['folder'] as String?,
        archived: j['archived'] == true,
        sections: [for (final s in (j['sections'] as List? ?? const [])) Section.fromJson(s as Map)],
        order: (j['order'] as num?)?.toDouble() ?? 0,
        view: j['view'] as String? ?? 'list',
        template: j['template'] == true,
      );
}

enum HabitPart { any, morning, afternoon, evening }

int calDays(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

class Habit {
  Habit({
    required this.id,
    required this.name,
    this.emoji = '✨',
    this.color = 0xFF30D158,
    List<int>? weekdays,
    this.timesPerWeek = 0,
    this.goal = 1,
    this.unit = '',
    this.part = HabitPart.any,
    Map<String, int>? log,
    Map<String, String>? notes,
    this.archived = false,
    required this.createdAt,
    this.order = 0,
    this.targetDays = 0,
    this.everyDays = 0,
    this.reminder,
    Map<String, int>? mood,
    this.start,
    this.end,
    this.quit = false,
    this.limit = 0,
    this.why = '',
    this.area = '',
    List<int>? reminders,
    List<String>? skips,
    List<List<String>>? pauses,
    Map<String, int>? pastGoals,
  })  : weekdays = weekdays ?? [],
        log = log ?? {},
        notes = notes ?? {},
        mood = mood ?? {},
        reminders = reminders ?? [],
        skips = skips ?? [],
        pauses = pauses ?? [],
        pastGoals = pastGoals ?? {};

  final String id;
  String name;
  String emoji;
  int color;
  List<int> weekdays;
  int timesPerWeek;
  int goal;
  String unit;
  HabitPart part;
  Map<String, int> log;
  Map<String, String> notes;
  bool archived;
  DateTime createdAt;
  double order;
  int targetDays;

  int everyDays;

  int? reminder;

  Map<String, int> mood;
  DateTime? start;
  DateTime? end;

  bool quit;

  int limit;

  String why;

  String area;

  List<int> reminders;

  List<String> skips;

  List<List<String>> pauses;

  Map<String, int> pastGoals;

  Color get colorValue => Color(color);

  static int weekStart = 1;

  static DateTime weekOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - weekStart) % 7);

  bool get timed => const {'min', 'mins', 'minutos', 'minuto', 'minutes', 'm'}.contains(unit.trim().toLowerCase());

  List<int> get allReminders => {?reminder, ...reminders}.toList()..sort();

  bool restOn(DateTime d) {
    final k = dayKey(d);
    if (skips.contains(k)) return true;
    for (final p in pauses) {
      if (p.length == 2 && k.compareTo(p[0]) >= 0 && k.compareTo(p[1]) <= 0) return true;
    }
    return false;
  }

  int goalOn(DateTime d) {
    if (pastGoals.isEmpty) return goal;
    final k = dayKey(d);
    String? best;
    for (final until in pastGoals.keys) {
      if (k.compareTo(until) <= 0 && (best == null || until.compareTo(best) < 0)) best = until;
    }
    return best == null ? goal : pastGoals[best]!;
  }

  void setGoal(int value, DateTime today) {
    if (value == goal) return;
    if (log.isNotEmpty) pastGoals.putIfAbsent(dayKey(DateTime(today.year, today.month, today.day - 1)), () => goal);
    goal = value;
  }

  bool activeOn(DateTime d) {
    final x = dateOnly(d);
    if (start != null && x.isBefore(dateOnly(start!))) return false;
    if (end != null && x.isAfter(dateOnly(end!))) return false;
    return true;
  }

  bool scheduledOn(DateTime d) {
    if (!activeOn(d) || restOn(d)) return false;
    if (everyDays > 1) return calDays(dateOnly(start ?? createdAt), dateOnly(d)) % everyDays == 0;
    if (timesPerWeek > 0) return !weekGoalMet(d) || doneOn(d);
    return weekdays.isEmpty || weekdays.contains(d.weekday);
  }

  int doneInWeek(DateTime d) {
    final first = weekOf(d);
    final self = dateOnly(d);
    var n = 0;
    for (var i = 0; i < 7; i++) {
      final x = DateTime(first.year, first.month, first.day + i);
      if (x != self && doneOn(x)) n++;
    }
    return n;
  }

  bool weekGoalMet(DateTime d) => timesPerWeek > 0 && doneInWeek(d) >= timesPerWeek;

  int countOn(DateTime d) => log[dayKey(d)] ?? 0;

  bool doneOn(DateTime d) {
    if (quit) {
      final x = dateOnly(d);
      if (x.isAfter(dateOnly(DateTime.now())) || x.isBefore(firstDay) || !activeOn(x) || restOn(d)) return false;
      return countOn(d) <= limit;
    }
    return countOn(d) >= goalOn(d);
  }

  bool _weekFailed(DateTime d, DateTime today) {
    if (timesPerWeek <= 0) return true;
    final begin = weekOf(d);
    final last = DateTime(begin.year, begin.month, begin.day + 6);
    if (!last.isBefore(dateOnly(today))) return false;
    final first = firstDay;
    var n = 0;
    var open = 0;
    for (var i = 0; i < 7; i++) {
      final x = DateTime(begin.year, begin.month, begin.day + i);
      if (doneOn(x)) n++;
      if (!x.isBefore(first) && activeOn(x) && !restOn(x)) open++;
    }
    return n < (open < timesPerWeek ? open : timesPerWeek);
  }

  bool relapseOn(DateTime d) => quit && !restOn(d) && countOn(d) > limit;

  int currentStreak(DateTime today) {
    var d = dateOnly(today);
    if (relapseOn(d)) return 0;
    if (!doneOn(d)) d = DateTime(d.year, d.month, d.day - 1);
    var streak = 0;
    final start = firstDay;
    final failed = <DateTime, bool>{};
    while (!d.isBefore(start)) {
      if (doneOn(d)) {
        streak++;
      } else if (relapseOn(d)) {
        break;
      } else if (timesPerWeek > 0) {
        if (failed.putIfAbsent(weekOf(d), () => _weekFailed(d, today))) break;
      } else if (scheduledOn(d)) {
        break;
      }
      d = DateTime(d.year, d.month, d.day - 1);
      if (log.isEmpty && !quit) break;
    }
    return streak;
  }

  int bestStreak() {
    if (log.isEmpty && !quit) return 0;
    final keys = log.keys.toList()..sort();
    final today = dateOnly(DateTime.now());
    var d = quit ? firstDay : DateTime.parse(keys.first);
    final end = quit ? today : DateTime.parse(keys.last);
    var best = 0;
    var run = 0;
    final failed = <DateTime, bool>{};
    while (!d.isAfter(end)) {
      if (doneOn(d)) {
        run++;
        if (run > best) best = run;
      } else if (relapseOn(d) || (timesPerWeek > 0 ? failed.putIfAbsent(weekOf(d), () => _weekFailed(d, today)) : scheduledOn(d))) {
        run = 0;
      }
      d = DateTime(d.year, d.month, d.day + 1);
    }
    final now = currentStreak(today);
    return now > best ? now : best;
  }

  DateTime get firstDay {
    var f = dateOnly(start != null && start!.isBefore(createdAt) ? start! : createdAt);
    if (!quit) {
      for (final k in log.keys) {
        final d = DateTime.tryParse(k);
        if (d != null && d.isBefore(f)) f = d;
      }
    }
    return f;
  }

  double rate(DateTime today, {int days = 30}) {
    var scheduled = 0;
    var done = 0;
    final first = firstDay;
    for (var i = 0; i < days; i++) {
      final d = DateTime(today.year, today.month, today.day - i);
      if (d.isBefore(first)) break;
      if (i == 0 && !doneOn(d) && !relapseOn(d)) continue;
      if (scheduledOn(d)) {
        scheduled++;
        if (doneOn(d)) done++;
      }
    }
    return scheduled == 0 ? 0 : done / scheduled;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'color': color,
        'weekdays': weekdays,
        'timesPerWeek': timesPerWeek,
        'goal': goal,
        'unit': unit,
        'part': part.name,
        'log': log,
        'notes': notes,
        'archived': archived,
        'createdAt': createdAt.toIso8601String(),
        'order': order,
        'targetDays': targetDays,
        'everyDays': everyDays,
        'reminder': reminder,
        'mood': mood,
        'start': start?.toIso8601String(),
        'end': end?.toIso8601String(),
        if (quit) 'quit': true,
        if (limit != 0) 'limit': limit,
        if (why.isNotEmpty) 'why': why,
        if (area.isNotEmpty) 'area': area,
        if (reminders.isNotEmpty) 'reminders': reminders,
        if (skips.isNotEmpty) 'skips': skips,
        if (pauses.isNotEmpty) 'pauses': pauses,
        if (pastGoals.isNotEmpty) 'pastGoals': pastGoals,
      };

  factory Habit.fromJson(Map j) => Habit(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        emoji: j['emoji'] as String? ?? '✨',
        color: upColor((j['color'] as num?)?.toInt() ?? 0xFF30D158),
        weekdays: [for (final w in (j['weekdays'] as List? ?? const [])) (w as num).toInt()],
        timesPerWeek: (j['timesPerWeek'] as num?)?.toInt() ?? 0,
        goal: (j['goal'] as num?)?.toInt() ?? 1,
        unit: j['unit'] as String? ?? '',
        part: _enum(HabitPart.values, j['part'], HabitPart.any),
        log: {for (final e in (j['log'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt()},
        notes: {for (final e in (j['notes'] as Map? ?? const {}).entries) e.key as String: e.value as String},
        archived: j['archived'] == true,
        createdAt: _date(j['createdAt']) ?? DateTime.now(),
        order: (j['order'] as num?)?.toDouble() ?? 0,
        targetDays: (j['targetDays'] as num?)?.toInt() ?? 0,
        everyDays: (j['everyDays'] as num?)?.toInt() ?? 0,
        reminder: (j['reminder'] as num?)?.toInt(),
        mood: {for (final e in (j['mood'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt()},
        start: _date(j['start']),
        end: _date(j['end']),
        quit: j['quit'] == true,
        limit: (j['limit'] as num?)?.toInt() ?? 0,
        why: j['why'] as String? ?? '',
        area: j['area'] as String? ?? '',
        reminders: [for (final r in (j['reminders'] as List? ?? const [])) (r as num).toInt()],
        skips: [for (final k in (j['skips'] as List? ?? const [])) k as String],
        pauses: [for (final p in (j['pauses'] as List? ?? const [])) [for (final k in p as List) k as String]],
        pastGoals: {for (final e in (j['pastGoals'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt()},
      );
}

class SavedFilter {
  SavedFilter({
    required this.id,
    required this.name,
    List<String>? lists,
    List<String>? tags,
    List<int>? priorities,
    this.when = 'any',
    this.query = '',
    this.includeDone = false,
    this.kind = 'tasks',
  })  : lists = lists ?? [],
        tags = tags ?? [],
        priorities = priorities ?? [];

  final String id;
  String name;
  List<String> lists;
  List<String> tags;
  List<int> priorities;

  String when;
  String query;
  bool includeDone;

  String kind;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'lists': lists,
        'tags': tags,
        'priorities': priorities,
        'when': when,
        'query': query,
        'includeDone': includeDone,
        'kind': kind,
      };

  factory SavedFilter.fromJson(Map j) => SavedFilter(
        id: j['id'] as String,
        name: j['name'] as String? ?? tr('Filter', 'Filtro'),
        lists: [for (final x in (j['lists'] as List? ?? const [])) x as String],
        tags: [for (final x in (j['tags'] as List? ?? const [])) x as String],
        priorities: [for (final x in (j['priorities'] as List? ?? const [])) (x as num).toInt()],
        when: j['when'] as String? ?? 'any',
        query: j['query'] as String? ?? '',
        includeDone: j['includeDone'] == true,
        kind: j['kind'] as String? ?? 'tasks',
      );
}

class CalEvent {
  CalEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.calendar = '',
    this.location = '',
    this.notes = '',
    this.color = 0xFF3D8BFF,
  });

  final String id;
  String title;
  DateTime start;
  DateTime end;
  bool allDay;
  String calendar;
  String location;
  String notes;
  int color;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'allDay': allDay,
        'calendar': calendar,
        'location': location,
        'notes': notes,
        'color': color,
      };

  factory CalEvent.fromJson(Map j) => CalEvent(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        start: _date(j['start']) ?? DateTime.now(),
        end: _date(j['end']) ?? DateTime.now(),
        allDay: j['allDay'] == true,
        calendar: j['calendar'] as String? ?? '',
        location: j['location'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        color: upColor((j['color'] as num?)?.toInt() ?? 0xFF3D8BFF),
      );
}

class CalSource {
  CalSource({required this.id, required this.name, this.url = '', this.color = 0xFF3D8BFF, this.visible = true, this.synced});

  final String id;
  String name;
  String url;
  int color;
  bool visible;
  DateTime? synced;

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'url': url, 'color': color, 'visible': visible, 'synced': synced?.toIso8601String()};

  factory CalSource.fromJson(Map j) => CalSource(
        id: j['id'] as String,
        name: j['name'] as String? ?? tr('Calendar', 'Calendario'),
        url: j['url'] as String? ?? '',
        color: upColor((j['color'] as num?)?.toInt() ?? 0xFF3D8BFF),
        visible: j['visible'] != false,
        synced: _date(j['synced']),
      );
}

class FocusSession {
  FocusSession({required this.id, required this.start, required this.minutes, this.taskId, this.habitId, this.subjectId, this.topicId, this.note = '', this.counted = 0});

  final String id;
  DateTime start;
  int minutes;
  String? taskId;
  String? habitId;
  String? subjectId;
  String? topicId;
  String note;

  int counted;

  Map<String, dynamic> toJson() => {
        'id': id,
        'start': start.toIso8601String(),
        'minutes': minutes,
        'taskId': taskId,
        'habitId': habitId,
        if (subjectId != null) 'subjectId': subjectId,
        if (topicId != null) 'topicId': topicId,
        'note': note,
        if (counted != 0) 'counted': counted,
      };

  factory FocusSession.fromJson(Map j) => FocusSession(
        id: j['id'] as String,
        start: _date(j['start']) ?? DateTime.now(),
        minutes: (j['minutes'] as num?)?.toInt() ?? 0,
        taskId: j['taskId'] as String?,
        habitId: j['habitId'] as String?,
        subjectId: j['subjectId'] as String?,
        topicId: j['topicId'] as String?,
        note: j['note'] as String? ?? '',
        counted: (j['counted'] as num?)?.toInt() ?? 0,
      );
}

class Countdown {
  Countdown({
    required this.id,
    required this.title,
    required this.date,
    this.yearly = false,
    this.emoji = '🎉',
    this.color = 0xFFFF5A4E,
  });

  final String id;
  String title;
  DateTime date;
  bool yearly;
  String emoji;
  int color;

  DateTime nextDate(DateTime today) {
    final t = dateOnly(today);
    if (!yearly) return dateOnly(date);
    DateTime on(int y) {
      final last = DateTime(y, date.month + 1, 0).day;
      return DateTime(y, date.month, date.day > last ? last : date.day);
    }

    var d = on(t.year);
    if (d.isBefore(t)) d = on(t.year + 1);
    return d;
  }

  int daysFrom(DateTime today) => calDays(dateOnly(today), nextDate(today));

  bool get hasTime => date.hour != 0 || date.minute != 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': date.toIso8601String(),
        'yearly': yearly,
        'emoji': emoji,
        'color': color,
      };

  factory Countdown.fromJson(Map j) => Countdown(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        date: _date(j['date']) ?? DateTime.now(),
        yearly: j['yearly'] == true,
        emoji: j['emoji'] as String? ?? '🎉',
        color: upColor((j['color'] as num?)?.toInt() ?? 0xFFFF5A4E),
      );
}

int habitStep(int goal) {
  if (goal <= 12) return 1;
  final q = (goal / 4).ceil();
  return q <= 5 ? q : ((q + 4) ~/ 5) * 5;
}
