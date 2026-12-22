part of '../app_state.dart';

extension Queries on AppState {
  /// La única regla de «en curso»: abierta y empezada a mano, con algún paso hecho o con minutos de foco.
  bool inProgress(Task t) => t.isOpen && (t.touched || !t.held && _hasDoneSub(t));

  int stageOf(Task t) => t.isDone ? 2 : (inProgress(t) ? 1 : 0);

  bool _hasDoneSub(Task t) {
    final ids = _queryCache.putIfAbsent('doneSubs', () => {
          for (final x in tasks.values)
            if (x.parentId != null && x.isDone && x.deletedAt == null) x.parentId!,
        }) as Set<String>;
    return ids.contains(t.id);
  }

  List<Task> get inProgressTasks => tasks.values.where((t) => !t.template && !t.isNote && inProgress(t)).toList()..sort(compareFor(SortBy.smart));

  bool _matches(Sel s, Task t, DateTime now) {
    if (t.template) return false;
    final today = dateOnly(now);
    if (s.smart == SmartList.trash) return t.deletedAt != null && t.parentId == null;
    if (t.deletedAt != null) return false;
    if (s.smart == SmartList.completed) return t.status == TaskStatus.done;
    if (s.smart == SmartList.wontDo) return t.status == TaskStatus.wontDo;
    if (s.smart == SmartList.notes) return t.isNote;
    if (t.parentId != null && tasks.containsKey(t.parentId) && tasks[t.parentId]?.deletedAt == null) return false;
    if (s.listId != null) return t.listId == s.listId;
    if (s.tag != null) return t.tags.any((x) => x == s.tag || x.startsWith('${s.tag}/'));
    if (s.filter != null) {
      final f = filters[s.filter];
      return f != null && matchesFilter(f, t, now);
    }
    if (t.isNote) return false;
    final due = t.due == null ? null : dateOnly(t.due!);
    final doneToday = t.completedAt != null && dateOnly(t.completedAt!) == today;
    switch (s.smart!) {
      case SmartList.inbox:
        return t.listId == null || !lists.containsKey(t.listId);
      case SmartList.today:
        final started = t.start != null && !dateOnly(t.start!).isAfter(today) && (due == null || !due.isBefore(today));
        if (t.isOpen) return (due != null && !due.isAfter(today)) || started;
        return doneToday && ((due != null && !due.isAfter(today)) || started);
      case SmartList.tomorrow:
        return due == DateTime(today.year, today.month, today.day + 1) && (t.isOpen || doneToday);
      case SmartList.week:
        if (due == null) return false;
        return !due.isAfter(DateTime(today.year, today.month, today.day + 7)) && (t.isOpen || doneToday);
      case SmartList.all:
        return t.isOpen || doneToday;
      default:
        return false;
    }
  }

  bool matchesFilter(SavedFilter f, Task t, DateTime now) {
    if (t.deletedAt != null || t.template) return false;
    if (f.kind == 'tasks' && t.isNote) return false;
    if (f.kind == 'notes' && !t.isNote) return false;
    if (!f.includeDone && !t.isOpen) return false;
    if (f.lists.isNotEmpty && !f.lists.contains(t.listId ?? '')) return false;
    if (f.tags.isNotEmpty && !t.tags.any((x) => f.tags.any((y) => x == y || x.startsWith('$y/')))) return false;
    if (f.priorities.isNotEmpty && !f.priorities.contains(t.priority.index)) return false;
    if (f.query.trim().isNotEmpty) {
      final q = f.query.trim().toLowerCase();
      if (!t.title.toLowerCase().contains(q) && !t.notes.toLowerCase().contains(q)) return false;
    }
    final today = dateOnly(now);
    final due = t.due == null ? null : dateOnly(t.due!);
    return switch (f.when) {
      'overdue' => t.isOverdue(now),
      'today' => due != null && !due.isAfter(today),
      'tomorrow' => due == addDays(today, 1),
      'week' => due != null && !due.isAfter(addDays(today, 7)),
      'month' => due != null && !due.isAfter(DateTime(today.year, today.month + 1, today.day)),
      'nodate' => due == null,
      'dated' => due != null,
      _ => true,
    };
  }

  List<Task> tasksFor(Sel s, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final key = now == null && s.filter == null ? ('for', s, dayKey(n), sortBy) : null;
    if (key != null) {
      final hit = _queryCache[key];
      if (hit is List<Task>) return [...hit];
    }
    final r = tasks.values.where((t) => _matches(s, t, n)).toList();
    r.sort(compareFor(s.smart == SmartList.completed || s.smart == SmartList.trash ? SortBy.created : sortBy));
    if (s.smart == SmartList.completed) {
      r.sort((a, b) => (b.completedAt ?? b.updatedAt).compareTo(a.completedAt ?? a.updatedAt));
    }
    if (s.smart == SmartList.trash) r.sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
    if (key != null) _queryCache[key] = [...r];
    return r;
  }

  int Function(Task, Task) compareFor(SortBy by) {
    int prio(Task a, Task b) => b.priority.index.compareTo(a.priority.index);
    int date(Task a, Task b) {
      if (a.due == null && b.due == null) return 0;
      if (a.due == null) return 1;
      if (b.due == null) return -1;
      final c = dateOnly(a.due!).compareTo(dateOnly(b.due!));
      if (c != 0) return c;
      if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
      return a.due!.compareTo(b.due!);
    }

    return (a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      int c;
      switch (by) {
        case SortBy.smart:
          c = date(a, b);
          if (c == 0) c = prio(a, b);
          if (c == 0) c = a.order.compareTo(b.order);
        case SortBy.date:
          c = date(a, b);
        case SortBy.priority:
          c = prio(a, b);
          if (c == 0) c = date(a, b);
        case SortBy.title:
          c = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case SortBy.created:
          c = b.createdAt.compareTo(a.createdAt);
        case SortBy.manual:
          c = a.order.compareTo(b.order);
      }
      return c != 0 ? c : a.createdAt.compareTo(b.createdAt);
    };
  }

  int countFor(Sel s) {
    final now = DateTime.now();
    final key = s.filter == null ? ('count', s, dayKey(now)) : null;
    if (key != null) {
      if (_queryCache[key] case final int n) return n;
    }
    final n = tasks.values.where((t) => t.isOpen && !t.isNote && _matches(s, t, now)).length;
    if (key != null) _queryCache[key] = n;
    return n;
  }

  List<Task> overdueTasks({DateTime? now}) {
    final n = now ?? DateTime.now();
    final key = now == null ? ('overdue', n.millisecondsSinceEpoch ~/ 60000) : null;
    if (key != null) {
      if (_queryCache[key] case final List<Task> hit) return [...hit];
    }
    final r = tasks.values.where((t) => !t.template && !t.isNote && t.isOpen && t.isOverdue(n)).toList()..sort(compareFor(SortBy.date));
    if (key != null) _queryCache[key] = [...r];
    return r;
  }

  List<Task> tasksInList(String listId, {bool includeDone = false}) {
    final key = ('inList', listId, includeDone);
    if (_queryCache[key] case final List<Task> hit) return [...hit];
    final r = tasks.values.where((t) => t.listId == listId && t.deletedAt == null && !t.template && (includeDone || t.isOpen)).toList()..sort(AppState._byOrder);
    _queryCache[key] = [...r];
    return r;
  }

  List<Task> search(String q, {bool includeDone = true}) {
    var text = q.trim().toLowerCase();
    if (text.isEmpty) return [];
    String? tag;
    String? list;
    Priority? prio;
    final words = <String>[];
    for (final w in text.split(RegExp(r'\s+'))) {
      if (w.startsWith('#') && w.length > 1) {
        tag = w.substring(1);
      } else if (w.startsWith('~') && w.length > 1) {
        list = w.substring(1);
      } else if (w.startsWith('!') && w.length > 1) {
        prio = switch (w.substring(1)) {
          'alta' || 'high' || '3' => Priority.high,
          'media' || 'medium' || '2' => Priority.medium,
          'baja' || 'low' || '1' => Priority.low,
          _ => null,
        };
      } else {
        words.add(w);
      }
    }
    text = words.join(' ');
    bool hit(Task t) {
      if (t.deletedAt != null || t.template) return false;
      if (!includeDone && !t.isOpen) return false;
      if (tag != null && !t.tags.any((x) => x.toLowerCase() == tag || x.toLowerCase().startsWith('$tag/'))) return false;
      if (list != null && !(listOf(t)?.name.toLowerCase().contains(list) ?? false)) return false;
      if (prio != null && t.priority != prio) return false;
      if (text.isEmpty) return true;
      return t.title.toLowerCase().contains(text) ||
          t.notes.toLowerCase().contains(text) ||
          t.tags.any((x) => x.toLowerCase().contains(text)) ||
          t.checklist.any((c) => c.title.toLowerCase().contains(text)) ||
          t.comments.any((c) => c.text.toLowerCase().contains(text)) ||
          t.attachments.any((a) => a.name.toLowerCase().contains(text));
    }

    return tasks.values.where(hit).toList()
      ..sort((a, b) {
        if (a.isOpen != b.isOpen) return a.isOpen ? -1 : 1;
        final ta = a.title.toLowerCase().startsWith(text);
        final tb = b.title.toLowerCase().startsWith(text);
        if (ta != tb) return ta ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
  }

  List<(String, String, List<Task>)> groupTasks(List<Task> items, GroupBy by, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final today = dateOnly(n);
    final out = <String, (String, List<Task>)>{};
    void add(String key, String title, Task t) => out.putIfAbsent(key, () => (title, [])).$2.add(t);
    for (final t in items) {
      switch (by) {
        case GroupBy.list:
          final l = listOf(t);
          add('l:${l?.id ?? ''}', l?.name ?? tr('Inbox', 'Bandeja de entrada'), t);
        case GroupBy.priority:
          add('p:${3 - t.priority.index}', [tr('No priority', 'Sin prioridad'), tr('Low', 'Baja'), tr('Medium', 'Media'), tr('High', 'Alta')][t.priority.index], t);
        case GroupBy.tag:
          if (t.tags.isEmpty) {
            add('t:~', tr('No tag', 'Sin etiqueta'), t);
          } else {
            add('t:${t.tags.first}', '#${t.tags.first}', t);
          }
        case GroupBy.none:
          add('all', '', t);
        case GroupBy.date:
        case GroupBy.auto:
          final d = t.due == null ? null : dateOnly(t.due!);
          if (d == null) {
            add('d:9', tr('No date', 'Sin fecha'), t);
          } else if (d.isBefore(today)) {
            add('d:0', tr('Overdue', 'Vencidas'), t);
          } else if (d == today) {
            add('d:1', tr('Today', 'Hoy'), t);
          } else if (t.start != null && !dateOnly(t.start!).isAfter(today)) {
            add('d:15', tr('Dates open', 'En plazo'), t);
          } else if (d == addDays(today, 1)) {
            add('d:2', tr('Tomorrow', 'Mañana'), t);
          } else if (!d.isAfter(addDays(today, 7))) {
            add('d:3', tr('Next 7 days', 'Próximos 7 días'), t);
          } else {
            add('d:4', tr('Later', 'Más adelante'), t);
          }
      }
    }
    final keys = out.keys.toList()..sort();
    return [for (final k in keys) (k, out[k]!.$1, out[k]!.$2)];
  }

  int plannedMinutes(DateTime day) {
    final d = dateOnly(day);
    var m = 0;
    for (final t in tasks.values) {
      if (!t.isOpen || t.isNote || t.template || t.due == null || dateOnly(t.due!) != d) continue;
      m += t.duration ?? (t.estimate > 0 ? t.estimate * 25 : 0);
    }
    return m;
  }

  List<Task> get templates => tasks.values.where((t) => t.template && t.deletedAt == null).toList()..sort((a, b) => a.title.compareTo(b.title));
}
