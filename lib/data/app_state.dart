import 'dart:convert';

import '../app/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'sync_clock.dart';

import '../logic/csv.dart';
import '../logic/nlp.dart';
import '../logic/plain.dart';
import '../logic/recurrence.dart';
import '../app/theme.dart' show accents, defaultAccent;
import 'models.dart';
import 'postit.dart';
import 'quiet.dart';
import 'vault.dart';
import '../app/lang.dart';

export 'postit.dart';

part 'state/query.dart';
part 'state/tasks.dart';
part 'state/organize.dart';
part 'state/habits.dart';
part 'state/calendar.dart';
part 'state/io.dart';
part 'state/postits.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

Future<Box<T>> openBoxSafe<T>(String name) async {
  Object? last;
  for (var i = 0; i < 4; i++) {
    try {
      return await Hive.openBox<T>(name, crashRecovery: true);
    } catch (e) {
      last = e;
      debugPrint('Tiqo: no se pudo abrir la caja $name (intento ${i + 1}): $e');
      await Future<void>.delayed(Duration(milliseconds: 250 * (i + 1)));
    }
  }
  throw last!;
}

enum SmartList { inbox, today, tomorrow, week, all, notes, completed, wontDo, trash }

final smartNames = {
  SmartList.inbox: tr('Inbox', 'Bandeja de entrada'),
  SmartList.today: tr('Today', 'Hoy'),
  SmartList.tomorrow: tr('Tomorrow', 'Mañana'),
  SmartList.week: tr('Next 7 days', 'Próximos 7 días'),
  SmartList.all: tr('All', 'Todas'),
  SmartList.notes: tr('Notes', 'Notas'),
  SmartList.completed: tr('Completed', 'Completadas'),
  SmartList.wontDo: tr('Won\'t do', 'No las haré'),
  SmartList.trash: tr('Trash', 'Papelera'),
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

class AppState extends ChangeNotifier with QuietNotify {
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
  late Box<String> _postItsBox;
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
  final Map<String, PostIt> postIts = {};

  final List<_Undo> _undo = [];

  final List<_Undo> _redo = [];
  List<_Snap>? _batch;
  final Set<String> _batchKeys = {};
  DateTime _lastAction = DateTime(2000);

  static String? dataDir;

  static Future<AppState> load({String? path, Future<void> Function()? alongside}) async {
    if (path != null) {
      Hive.init(path);
      dataDir = '$path/data';
    } else if (kIsWeb) {
      await Hive.initFlutter();
    } else {
      final dir = await getApplicationSupportDirectory();
      Hive.init('${dir.path}/data');
      dataDir = '${dir.path}/data';
    }
    final s = AppState._();
    await Future.wait([
      openBoxSafe<String>('tasks').then((b) => s._tasksBox = b),
      openBoxSafe<String>('lists').then((b) => s._listsBox = b),
      openBoxSafe<String>('habits').then((b) => s._habitsBox = b),
      openBoxSafe<String>('focus').then((b) => s._focusBox = b),
      openBoxSafe<String>('countdowns').then((b) => s._countdownBox = b),
      openBoxSafe<String>('filters').then((b) => s._filtersBox = b),
      openBoxSafe<String>('calsources').then((b) => s._sourcesBox = b),
      openBoxSafe<String>('calevents').then((b) => s._eventsBox = b),
      openBoxSafe<String>('postits').then((b) => s._postItsBox = b),
      openBoxSafe<Uint8List>('attachments').then((b) => s._filesBox = b),
      openBoxSafe<dynamic>('settings').then((b) => s._settings = b),
      SyncClock.open(openBoxSafe<int>),
      if (alongside != null) alongside(),
    ]);
    s._readAll();
    Habit.weekStart = s.weekStart;
    if (s._settings.get('seeded') != true) s._seed();
    s._purgeOldTrash();
    s.cleanOrphanFiles();
    instance = s;
    return s;
  }

  void reloadFromDisk() {
    _readAll();
    Habit.weekStart = weekStart;
    _changed();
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
    read(_postItsBox, postIts, PostIt.fromJson, (t) => t.id);
  }

  void _seed() {
    final now = DateTime.now();
    final personal = TaskList(id: newId(), name: 'Personal', color: 0xFF4F90EC, emoji: 'house', order: 0);
    final work = TaskList(
      id: newId(),
      name: tr('Work', 'Trabajo'),
      color: 0xFFF2675A,
      emoji: 'briefcase',
      order: 1,
      sections: [Section(id: newId(), name: tr('To do', 'Por hacer')), Section(id: newId(), name: tr('In progress', 'En curso')), Section(id: newId(), name: tr('Review', 'Revisión'))],
    );
    _put(_listsBox, personal.id, personal.toJson());
    _put(_listsBox, work.id, work.toJson());
    lists[personal.id] = personal;
    lists[work.id] = work;
    final desktop = !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux);
    final samples = [
      tr('Welcome to Tiqotiqo: type "Call Ana tomorrow 5pm !high #work"', 'Bienvenido a Tiqotiqo: escribe "Llamar a Ana mañana a las 17 !alta #trabajo"'),
      if (desktop) tr('Press N to create a task and Ctrl+K to search or do anything', 'Pulsa N para crear una tarea y Ctrl+K para buscar o hacer cualquier cosa') else tr('Swipe right to complete, left to delete', 'Desliza a la derecha para completar, a la izquierda para borrar'),
      if (desktop) tr('Ctrl+/ shows all keyboard shortcuts', 'Ctrl+/ enseña todos los atajos de teclado') else tr('Long-press a task to move it or select several', 'Mantén pulsada una tarea para moverla o elegir varias'),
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
    final h = Habit(id: newId(), name: tr('Drink water', 'Beber agua'), emoji: 'drop', color: 0xFF4F90EC, goal: 8, unit: 'vasos', createdAt: now);
    habits[h.id] = h;
    _put(_habitsBox, h.id, h.toJson());
    _settings.put('seeded', true);
  }

  void _purgeOldTrash() {
    final limit = addDays(DateTime.now(), -30);
    for (final t in tasks.values.where((t) => t.deletedAt != null && t.deletedAt!.isBefore(limit)).toList()) {
      tasks.remove(t.id);
      _tasksBox.delete(t.id);
      SyncClock.del('tasks', t.id);
    }
  }

  void _put(Box<String> box, String id, Map<String, dynamic> json) {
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

  final Map<Object, Object> _queryCache = {};

  @override
  void notifyListeners() {
    _queryCache.clear();
    super.notifyListeners();
  }

  Box<String> _box(String name) => switch (name) {
        'tasks' => _tasksBox,
        'lists' => _listsBox,
        'habits' => _habitsBox,
        'focus' => _focusBox,
        'filters' => _filtersBox,
        'calsources' => _sourcesBox,
        'calevents' => _eventsBox,
        'postits' => _postItsBox,
        _ => _countdownBox,
      };

  void _snap(String box, String id) {
    final b = _batch;
    if (b == null) return;
    if (!_batchKeys.add('$box|$id')) return;
    b.add(_Snap(box, id, _box(box).get(id)));
  }

  void _action(String label, void Function() change) {
    final outer = _batch != null;
    if (!outer) {
      _batch = [];
      _batchKeys.clear();
    }
    try {
      change();
    } finally {
      if (!outer) _closeBatch(label);
    }
  }

  void _closeBatch(String label) {
    {
      final snaps = _batch!;
      _batch = null;
      _batchKeys.clear();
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
      if (snaps.isNotEmpty) _redo.clear();
      notifyListeners();
    }
  }

  void _changed() => notifyListeners();

  String? get undoLabel => _undo.isEmpty ? null : _undo.last.label;

  String? get redoLabel => _redo.isEmpty ? null : _redo.last.label;
  bool get canUndo => _undo.isNotEmpty;

  int get undoDepth => _undo.length;

  Object? get undoMark => _undo.lastOrNull;

  bool undoTo(Object? mark) {
    if (mark != null && !_undo.contains(mark)) return false;
    while (_undo.lastOrNull != mark) {
      undo();
    }
    return true;
  }
  bool get canRedo => _redo.isNotEmpty;

  _Undo _apply(_Undo u) {
    final back = <_Snap>[];
    for (final s in u.snaps.reversed) {
      final box = _box(s.box);
      back.add(_Snap(s.box, s.id, box.get(s.id)));
      if (s.before == null) {
        box.delete(s.id);
        SyncClock.del(box.name, s.id);
      } else {
        box.put(s.id, s.before!);
        SyncClock.put(box.name, s.id);
      }
    }
    _readAll();
    _lastAction = DateTime(2000);
    notifyListeners();
    return _Undo(u.label, back.reversed.toList());
  }

  static VoidCallback? beforeUndo;

  bool undoOnly(Object? mark, {bool clean = false}) {
    final i = _undo.indexWhere((u) => identical(u, mark));
    if (i < 0) return false;
    final mine = {for (final x in _undo[i].snaps) '${x.box}|${x.id}'};
    if (clean && _undo.skip(i + 1).any((u) => u.snaps.any((x) => mine.contains('${x.box}|${x.id}')))) return false;
    _redo.add(_apply(_undo.removeAt(i)));
    return true;
  }

  bool undo() {
    beforeUndo?.call();
    if (_undo.isEmpty) return false;
    _redo.add(_apply(_undo.removeLast()));
    return true;
  }

  bool redo() {
    if (_redo.isEmpty) return false;
    _undo.add(_apply(_redo.removeLast()));
    return true;
  }

  void _store(String box, String id, Map<String, dynamic> json) {
    _snap(box, id);
    _put(_box(box), id, json);
  }

  void _drop(String box, String id) {
    _snap(box, id);
    _box(box).delete(id).catchError((Object e) => debugPrint('Tiqo: no se pudo borrar $id: $e'));
    SyncClock.del(box, id);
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
    tasks.remove(id);
    _drop('tasks', id);
  }

  Future<void> flushDisk() async {
    for (final b in <Box>[_tasksBox, _listsBox, _habitsBox, _focusBox, _countdownBox, _filtersBox, _sourcesBox, _eventsBox, _postItsBox, _filesBox, _settings]) {
      if (b.isOpen) await b.flush();
    }
  }

  T setting<T>(String key, T fallback) {
    final v = _settings.get(key);
    return v is T ? v : fallback;
  }

  void setSettingQuiet(String key, Object? value) => value == null ? _settings.delete(key) : _settings.put(key, value);

  void setSetting(String key, Object? value) {
    value == null ? _settings.delete(key) : _settings.put(key, value);
    if (key == 'weekStart') Habit.weekStart = weekStart;
    if (key == 'showCompleted') Task.kept.clear();
    notifyListeners();
  }

  Map<String, dynamic> get _settingsMap => {for (final k in _settings.keys) k.toString(): _settings.get(k)};

  Color? liveAccent;

  Color get accent {
    if (liveAccent case final live?) return live;
    final v = upColor(setting('accent', defaultAccent));
    return Color(accents.contains(v) || setting('accentOwn', false) ? v : defaultAccent);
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
    if (s.listId != null) return lists[s.listId]?.name ?? tr('List', 'Lista');
    if (s.filter != null) return filters[s.filter]?.name ?? tr('Filter', 'Filtro');
    return '#${s.tag}';
  }
}
