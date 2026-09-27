import 'dart:convert';

import '../app/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../logic/csv.dart';
import '../logic/nlp.dart';
import '../logic/recurrence.dart';
import '../app/theme.dart' show accents, defaultAccent;
import 'models.dart';
import 'vault.dart';

part 'state/query.dart';
part 'state/tasks.dart';
part 'state/organize.dart';
part 'state/habits.dart';
part 'state/calendar.dart';
part 'state/io.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

enum SmartList { inbox, today, tomorrow, week, all, notes, completed, wontDo, trash }

const smartNames = {
  SmartList.inbox: 'Bandeja de entrada',
  SmartList.today: 'Hoy',
  SmartList.tomorrow: 'Mañana',
  SmartList.week: 'Próximos 7 días',
  SmartList.all: 'Todo',
  SmartList.notes: 'Notas',
  SmartList.completed: 'Completadas',
  SmartList.wontDo: 'No las haré',
  SmartList.trash: 'Papelera',
};

class Sel {
  const Sel.smart(SmartList s)
      : smart = s,
        listId = null,
        tag = null,
        filter = null;
  const Sel.list(String id)
      : smart = null,
        listId = id,
        tag = null,
        filter = null;
  const Sel.tag(String t)
      : smart = null,
        listId = null,
        tag = t,
        filter = null;
  const Sel.filter(String id)
      : smart = null,
        listId = null,
        tag = null,
        filter = id;

  final SmartList? smart;
  final String? listId;
  final String? tag;
  final String? filter;

  @override
  bool operator ==(Object other) =>
      other is Sel && other.smart == smart && other.listId == listId && other.tag == tag && other.filter == filter;

  @override
  int get hashCode => Object.hash(smart, listId, tag, filter);
}

enum SortBy { smart, date, priority, title, created, manual }

enum GroupBy { auto, list, date, priority, tag, none }

enum AppStyle { classic, minimal, express }

class _Snap {
  _Snap(this.box, this.id, this.before);
  final String box;
  final String id;
  final String? before;
}

class _Undo {
  _Undo(this.label, this.snaps);
  final String label;
  final List<_Snap> snaps;
}

class AppState extends ChangeNotifier {
  AppState._();

  static late AppState instance;

  late Box<String> _tasksBox;
  late Box<String> _listsBox;
  late Box<String> _habitsBox;
  late Box<String> _focusBox;
  late Box<String> _countdownBox;
  late Box<String> _filtersBox;
  late Box<String> _sourcesBox;
  late Box<String> _eventsBox;
  late Box<Uint8List> _filesBox;
  late Box _settings;

  final Map<String, Task> tasks = {};
  final Map<String, TaskList> lists = {};
  final Map<String, Habit> habits = {};
  final Map<String, FocusSession> sessions = {};
  final Map<String, Countdown> countdowns = {};
  final Map<String, SavedFilter> filters = {};
  final Map<String, CalSource> sources = {};
  final Map<String, CalEvent> events = {};

  final List<_Undo> _undo = [];
  List<_Snap>? _batch;
  DateTime _lastAction = DateTime(2000);

  static Future<AppState> load({String? path}) async {
    if (path != null) {
      Hive.init(path);
    } else if (kIsWeb) {
      await Hive.initFlutter();
    } else {
      final dir = await getApplicationSupportDirectory();
      Hive.init('${dir.path}/data');
    }
    final s = AppState._();
    s._tasksBox = await Hive.openBox<String>('tasks');
    s._listsBox = await Hive.openBox<String>('lists');
    s._habitsBox = await Hive.openBox<String>('habits');
    s._focusBox = await Hive.openBox<String>('focus');
    s._countdownBox = await Hive.openBox<String>('countdowns');
    s._filtersBox = await Hive.openBox<String>('filters');
    s._sourcesBox = await Hive.openBox<String>('calsources');
    s._eventsBox = await Hive.openBox<String>('calevents');
    s._filesBox = await Hive.openBox<Uint8List>('attachments');
    s._settings = await Hive.openBox('settings');
    s._readAll();
    if (s._settings.get('seeded') != true) s._seed();
    s._purgeOldTrash();
    instance = s;
    return s;
  }

  void _readAll() {
    void read<T>(Box<String> box, Map<String, T> into, T Function(Map) f, String Function(T) id) {
      into.clear();
      for (final v in box.values) {
        try {
          final x = f(jsonDecode(v) as Map);
          into[id(x)] = x;
        } catch (_) {}
      }
    }

    read(_tasksBox, tasks, Task.fromJson, (t) => t.id);
    read(_listsBox, lists, TaskList.fromJson, (t) => t.id);
    read(_habitsBox, habits, Habit.fromJson, (t) => t.id);
    read(_focusBox, sessions, FocusSession.fromJson, (t) => t.id);
    read(_countdownBox, countdowns, Countdown.fromJson, (t) => t.id);
    read(_filtersBox, filters, SavedFilter.fromJson, (t) => t.id);
    read(_sourcesBox, sources, CalSource.fromJson, (t) => t.id);
    read(_eventsBox, events, CalEvent.fromJson, (t) => t.id);
  }

  void _seed() {
    final now = DateTime.now();
    final personal = TaskList(id: newId(), name: 'Personal', color: 0xFF70A6F5, emoji: 'house', order: 0);
    final work = TaskList(
      id: newId(),
      name: 'Trabajo',
      color: 0xFFED756E,
      emoji: 'briefcase',
      order: 1,
      sections: [Section(id: newId(), name: 'Por hacer'), Section(id: newId(), name: 'En curso'), Section(id: newId(), name: 'Revisión')],
    );
    _put(_listsBox, personal.id, personal.toJson());
    _put(_listsBox, work.id, work.toJson());
    lists[personal.id] = personal;
    lists[work.id] = work;
    final samples = [
      'Bienvenido a Tiqo: escribe "Llamar a Ana mañana a las 17 #trabajo !alta"',
      'Desliza a la derecha para completar, a la izquierda para borrar',
      'Prueba la matriz y el Kanban arriba a la derecha',
    ];
    for (var i = 0; i < samples.length; i++) {
      final t = Task(
        id: newId(),
        title: samples[i],
        due: dateOnly(now),
        createdAt: now,
        updatedAt: now,
        order: i.toDouble(),
        priority: i == 0 ? Priority.high : Priority.none,
      );
      tasks[t.id] = t;
      _put(_tasksBox, t.id, t.toJson());
    }
    final h = Habit(id: newId(), name: 'Beber agua', emoji: 'drop', color: 0xFF70A6F5, goal: 8, unit: 'vasos', createdAt: now);
    habits[h.id] = h;
    _put(_habitsBox, h.id, h.toJson());
    _settings.put('seeded', true);
  }

  void _purgeOldTrash() {
    final limit = DateTime.now().subtract(const Duration(days: 30));
    for (final t in tasks.values.where((t) => t.deletedAt != null && t.deletedAt!.isBefore(limit)).toList()) {
      _dropFiles(t);
      tasks.remove(t.id);
      _tasksBox.delete(t.id);
    }
  }

  void _put(Box<String> box, String id, Map<String, dynamic> json) => box.put(id, jsonEncode(json));

  Box<String> _box(String name) => switch (name) {
        'tasks' => _tasksBox,
        'lists' => _listsBox,
        'habits' => _habitsBox,
        'focus' => _focusBox,
        'filters' => _filtersBox,
        'calsources' => _sourcesBox,
        'calevents' => _eventsBox,
        _ => _countdownBox,
      };

  void _snap(String box, String id) {
    final b = _batch;
    if (b == null) return;
    if (b.any((s) => s.box == box && s.id == id)) return;
    b.add(_Snap(box, id, _box(box).get(id)));
  }

  void _action(String label, void Function() change) {
    final outer = _batch != null;
    if (!outer) _batch = [];
    change();
    if (!outer) {
      final snaps = _batch!;
      _batch = null;
      final now = DateTime.now();
      final last = _undo.isEmpty ? null : _undo.last;
      final merge = last != null &&
          last.label == label &&
          now.difference(_lastAction).inMilliseconds < 2500 &&
          snaps.every((x) => last.snaps.any((y) => y.box == x.box && y.id == x.id));
      _lastAction = now;
      if (snaps.isNotEmpty && !merge) {
        _undo.add(_Undo(label, snaps));
        if (_undo.length > 100) _undo.removeAt(0);
      }
      notifyListeners();
    }
  }

  void _changed() => notifyListeners();

  String? get undoLabel => _undo.isEmpty ? null : _undo.last.label;

  bool undo() {
    if (_undo.isEmpty) return false;
    final u = _undo.removeLast();
    for (final s in u.snaps.reversed) {
      final box = _box(s.box);
      if (s.before == null) {
        box.delete(s.id);
      } else {
        box.put(s.id, s.before!);
      }
    }
    _readAll();
    notifyListeners();
    return true;
  }

  void _store(String box, String id, Map<String, dynamic> json) {
    _snap(box, id);
    _put(_box(box), id, json);
  }

  void _drop(String box, String id) {
    _snap(box, id);
    _box(box).delete(id);
  }

  void _saveTask(Task t) {
    t.updatedAt = DateTime.now();
    tasks[t.id] = t;
    _store('tasks', t.id, t.toJson());
  }

  void _saveList(TaskList l) {
    lists[l.id] = l;
    _store('lists', l.id, l.toJson());
  }

  void _saveHabit(Habit h) {
    habits[h.id] = h;
    _store('habits', h.id, h.toJson());
  }

  void _removeTask(String id) {
    final t = tasks.remove(id);
    if (t != null) _dropFiles(t);
    _drop('tasks', id);
  }

  T setting<T>(String key, T fallback) {
    final v = _settings.get(key);
    return v is T ? v : fallback;
  }

  void setSetting(String key, Object? value) {
    value == null ? _settings.delete(key) : _settings.put(key, value);
    notifyListeners();
  }

  Map<String, dynamic> get _settingsMap => {for (final k in _settings.keys) k.toString(): _settings.get(k)};

  ThemeMode get themeMode => ThemeMode.values[setting('themeMode', 2).clamp(0, 2)];
  Color get accent {
    final v = upColor(setting('accent', defaultAccent));
    return Color(accents.contains(v) ? v : defaultAccent);
  }
  AppStyle get style => AppStyle.classic;
  int get weekStart => setting('weekStart', 1);
  bool get showCompleted => setting('showCompleted', true);
  bool get showDetails => setting('showDetails', true);
  bool get reduceMotion => setting('reduceMotion', false);
  bool get weekNumbers => setting('weekNumbers', false);
  bool get use24h => setting('use24h', true);
  SortBy get sortBy => SortBy.values[setting('sortBy', 0).clamp(0, SortBy.values.length - 1)];
  GroupBy get groupBy => GroupBy.values[setting('groupBy', 0).clamp(0, GroupBy.values.length - 1)];
  List<String> get hiddenSmart => [for (final v in setting<List>('hiddenSmart', const [])) v as String];

  List<TaskList> get activeLists =>
      lists.values.where((l) => !l.archived && !l.template).toList()..sort((a, b) => a.order.compareTo(b.order));

  List<TaskList> get archivedLists => lists.values.where((l) => l.archived && !l.template).toList()..sort((a, b) => a.name.compareTo(b.name));

  List<String> get allTags {
    final s = <String>{};
    for (final t in tasks.values) {
      if (t.deletedAt == null && !t.template) s.addAll(t.tags);
    }
    return s.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  TaskList? listOf(Task t) => t.listId == null ? null : lists[t.listId];

  Color colorOf(Task t) => listOf(t)?.colorValue ?? accent;

  List<Task> subtasksOf(String id) =>
      tasks.values.where((t) => t.parentId == id && t.deletedAt == null).toList()..sort(_byOrder);

  bool isBlocked(Task t) => t.dependsOn.any((d) => tasks[d]?.isOpen ?? false);

  static int _byOrder(Task a, Task b) => a.order.compareTo(b.order);

  String titleOf(Sel s) {
    if (s.smart != null) return smartNames[s.smart]!;
    if (s.listId != null) return lists[s.listId]?.name ?? 'Lista';
    if (s.filter != null) return filters[s.filter]?.name ?? 'Filtro';
    return '#${s.tag}';
  }
}
