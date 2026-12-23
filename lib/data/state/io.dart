part of '../app_state.dart';

bool _secret(String k) => k.startsWith('aiKey:') || k.startsWith('sttKey:') || k.startsWith('sync') || k == 'aiAccounts' || k == 'mcpToken' || k == 'pinHash' || k == 'pinSalt';
bool _volatile(String k) => k == 'focusState' || k == 'uiScale' || k == 'firedReminders' || k.startsWith('snooze:');

extension ImportExport on AppState {
  String exportJson({bool full = true}) {
    final vault = Vault.instance;
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'tiqo',
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'lists': [for (final l in lists.values) l.toJson()],
      'tasks': [for (final t in tasks.values) t.toJson()],
      'habits': [for (final h in habits.values) h.toJson()],
      'focus': [for (final s in sessions.values) s.toJson()],
      'countdowns': [for (final c in countdowns.values) c.toJson()],
      'filters': [for (final f in filters.values) f.toJson()],
      'calsources': [for (final c in sources.values) c.toJson()],
      'calevents': [for (final e in events.values) e.toJson()],
      'postits': [for (final p in postIts.values) p.toJson()],
      if (full && vault.ready) 'vault': vault.exportMap(),
      if (full)
        'settings': {
          for (final e in _settingsMap.entries)
            if ((e.value is num || e.value is String || e.value is bool || e.value is List) && !_secret(e.key)) e.key: e.value,
        },
      if (full) 'files': {for (final k in _filesBox.keys) k.toString(): base64Encode(_filesBox.get(k)!)},
    });
  }

  int importJson(String raw) {
    final j = jsonDecode(raw) as Map;
    if (j['app'] != 'tiqo') throw FormatException(tr('This isn\'t a Tiqotiqo backup', 'No es una copia de Tiqotiqo'));
    var n = 0;
    _action(tr('Import', 'Importar'), () {
      void each(String key, Map<String, dynamic> Function(Map) norm) {
        for (final e in (j[key] is List ? j[key] as List : const [])) {
          try {
            final m = norm(e as Map);
            final id = m['id'];
            if (id is! String || id.isEmpty) continue;
            _store(key, id, m);
            n++;
          } catch (_) {}
        }
      }

      each('lists', (m) => TaskList.fromJson(m).toJson());
      each('tasks', (m) => Task.fromJson(m).toJson());
      each('habits', (m) => Habit.fromJson(m).toJson());
      each('focus', (m) => FocusSession.fromJson(m).toJson());
      each('countdowns', (m) => Countdown.fromJson(m).toJson());
      each('filters', (m) => SavedFilter.fromJson(m).toJson());
      each('calsources', (m) => CalSource.fromJson(m).toJson());
      each('calevents', (m) => CalEvent.fromJson(m).toJson());
      each('postits', (m) => PostIt.fromJson(m).toJson());
      _readAll();
    });
    final files = j['files'];
    if (files is Map) {
      for (final e in files.entries) {
        try {
          _filesBox.put(e.key as String, base64Decode(e.value as String));
        } catch (_) {}
      }
    }
    final settings = j['settings'];
    if (settings is Map) {
      for (final e in settings.entries) {
        if (e.key != 'seeded' && !_secret('${e.key}') && !_volatile('${e.key}')) _settings.put(e.key, e.value);
      }
    }
    Habit.weekStart = weekStart;
    final vault = j['vault'];
    if (vault is Map && Vault.instance.ready) n += Vault.instance.importMap(vault);
    _changed();
    return n;
  }

  String exportCsv() {
    String d(DateTime? x) => x == null ? '' : x.toIso8601String();
    final rows = <List<Object?>>[
      ['id', 'title', 'notes', 'list', 'folder', 'section', 'tags', 'priority', 'status', 'start', 'due', 'all_day', 'repeat', 'parent', 'created', 'completed', 'estimate_pomodoros', 'focus_minutes'],
      for (final t in tasks.values.where((t) => t.deletedAt == null && !t.template))
        [
          t.id,
          t.title,
          t.notes,
          listOf(t)?.name ?? '',
          listOf(t)?.folder ?? '',
          listOf(t)?.sections.where((s) => s.id == t.sectionId).firstOrNull?.name ?? '',
          t.tags.join(' '),
          t.priority.name,
          t.isNote ? 'note' : t.status.name,
          d(t.start),
          d(t.due),
          t.due != null && !t.hasTime,
          t.recurrence == null ? '' : describeRecurrence(t.recurrence!),
          t.parentId ?? '',
          d(t.createdAt),
          d(t.completedAt),
          t.estimate,
          t.focusMinutes,
        ],
    ];
    return toCsv(rows);
  }

  int importCsv(String raw) {
    final recs = csvRecords(raw, headerHints: const ['title', 'content', 'name', 'task', 'subject', 'título', 'tarea']);
    if (recs.isEmpty) return 0;
    String pick(Map<String, String> r, List<String> keys) {
      for (final k in keys) {
        final v = r[k];
        if (v != null && v.isNotEmpty) return v;
      }
      return '';
    }

    DateTime? date(String v) {
      if (v.isEmpty) return null;
      final iso = DateTime.tryParse(v.replaceFirst(' ', 'T').replaceAll(RegExp(r'\+0000$'), 'Z'));
      if (iso != null) return iso.isUtc ? iso.toLocal() : iso;
      final m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})').firstMatch(v);
      if (m != null) {
        final y = int.parse(m[3]!);
        return DateTime(y < 100 ? 2000 + y : y, int.parse(m[2]!), int.parse(m[1]!));
      }
      return parseQuick(v, DateTime.now()).due;
    }

    final byName = {for (final l in lists.values.where((l) => !l.template)) l.name.toLowerCase(): l};
    final idMap = <String, String>{};
    final parents = <String, String>{};
    var n = 0;
    final now = DateTime.now();
    final todoistIndent = <int, String>{};
    _action(tr('Import CSV', 'Importar CSV'), () {
      for (final r in recs) {
        final type = pick(r, ['type', 'kind']).toLowerCase();
        if (type == 'section' || type == 'note' && r.containsKey('content') && r.containsKey('indent')) continue;
        final title = pick(r, ['title', 'content', 'name', 'task', 'subject', 'título', 'tarea']);
        if (title.isEmpty) continue;
        final listName = pick(r, ['list name', 'list', 'project', 'lista', 'folder']);
        TaskList? list;
        if (listName.isNotEmpty && listName.toLowerCase() != 'inbox') {
          list = byName[listName.toLowerCase()];
          if (list == null) {
            var m = 0.0;
            for (final l in lists.values) {
              if (l.order >= m) m = l.order + 1;
            }
            list = TaskList(id: newId(), name: listName, order: m, folder: pick(r, ['folder name']).isEmpty ? null : pick(r, ['folder name']));
            byName[listName.toLowerCase()] = list;
            _saveList(list);
          }
        }
        final section = pick(r, ['column name', 'section', 'sección']);
        String? sectionId;
        if (list != null && section.isNotEmpty) {
          sectionId = list.sections.where((s) => s.name == section).firstOrNull?.id;
          if (sectionId == null) {
            final s = Section(id: newId(), name: section);
            list.sections.add(s);
            sectionId = s.id;
            _saveList(list);
          }
        }
        final prioRaw = pick(r, ['priority', 'prioridad']).toLowerCase();
        final isTodoist = r.containsKey('indent');
        final prio = switch (prioRaw) {
          '5' || 'high' || 'alta' => Priority.high,
          '3' || 'medium' || 'media' => Priority.medium,
          '1' || 'low' || 'baja' => isTodoist && prioRaw == '1' ? Priority.high : Priority.low,
          '4' => isTodoist ? Priority.none : Priority.high,
          '2' => isTodoist ? Priority.medium : Priority.low,
          _ => Priority.none,
        };
        final dueRaw = pick(r, ['due date', 'due', 'date', 'fecha', 'vencimiento']);
        final due = date(dueRaw);
        final allDay = pick(r, ['is all day', 'all_day']).toLowerCase();
        final hasTime = due != null && (allDay == 'false' || (allDay.isEmpty && (due.hour != 0 || due.minute != 0)));
        final status = pick(r, ['status', 'estado']).toLowerCase();
        final done = status == '2' || status == 'completed' || status == 'done' || status == 'hecha';
        final tagsRaw = pick(r, ['tags', 'labels', 'etiquetas']);
        final t = Task(
          id: newId(),
          title: title,
          notes: pick(r, ['content', 'description', 'notes', 'notas']) == title ? pick(r, ['description', 'notes', 'notas']) : pick(r, ['content', 'description', 'notes', 'notas']),
          listId: list?.id,
          sectionId: sectionId,
          priority: prio,
          due: hasTime ? due : (due == null ? null : dateOnly(due)),
          hasTime: hasTime,
          start: date(pick(r, ['start date', 'start'])),
          tags: [for (final x in tagsRaw.split(RegExp(r'[,\s]+'))) if (x.trim().isNotEmpty) x.trim().replaceAll('#', '').replaceAll('@', '')],
          status: done ? TaskStatus.done : (status == '-1' || status == 'wontdo' ? TaskStatus.wontDo : TaskStatus.open),
          completedAt: done ? (date(pick(r, ['completed time', 'completed'])) ?? now) : null,
          createdAt: date(pick(r, ['created time', 'created'])) ?? now,
          updatedAt: now,
          order: _nextOrder(),
          isNote: type == 'note' || status == 'note',
        );
        if (title.startsWith('- [ ] ') || title.startsWith('- [x] ')) t.title = title.substring(6);
        final ext = pick(r, ['taskid', 'id']);
        if (ext.isNotEmpty) idMap[ext] = t.id;
        final parent = pick(r, ['parentid', 'parent']);
        if (parent.isNotEmpty) parents[t.id] = parent;
        if (isTodoist) {
          final indent = int.tryParse(r['indent'] ?? '') ?? 1;
          todoistIndent[indent] = t.id;
          if (indent > 1 && todoistIndent[indent - 1] != null) t.parentId = todoistIndent[indent - 1];
        }
        _log(t, tr('Imported', 'Importada'));
        _saveTask(t);
        n++;
      }
      for (final e in parents.entries) {
        final t = tasks[e.key];
        final p = idMap[e.value] ?? (tasks.containsKey(e.value) ? e.value : null);
        if (t != null && p != null && p != t.id) {
          t.parentId = p;
          _saveTask(t);
        }
      }
    });
    return n;
  }

  String summary(DateTime from, DateTime to) {
    final done = tasks.values
        .where((t) => t.completedAt != null && t.status == TaskStatus.done && !t.completedAt!.isBefore(from) && t.completedAt!.isBefore(to))
        .toList()
      ..sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
    final pending = tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && t.due != null && t.due!.isBefore(to)).toList();
    final b = StringBuffer(tr('# Summary ${from.month}/${from.day} - ${addDays(to, -1).month}/${addDays(to, -1).day}\n\n', '# Resumen ${from.day}/${from.month} - ${addDays(to, -1).day}/${addDays(to, -1).month}\n\n'));
    final byList = <String, List<Task>>{};
    for (final t in done) {
      byList.putIfAbsent(listOf(t)?.name ?? tr('Inbox', 'Bandeja de entrada'), () => []).add(t);
    }
    b.writeln(tr('## Done (${done.length})', '## Hecho (${done.length})'));
    for (final e in byList.entries) {
      b.writeln('\n### ${e.key}');
      for (final t in e.value) {
        b.writeln('- [x] ${t.title}');
      }
    }
    if (pending.isNotEmpty) {
      b.writeln(tr('\n## Pending (${pending.length})', '\n## Pendiente (${pending.length})'));
      for (final t in pending) {
        b.writeln('- [ ] ${t.title}');
      }
    }
    final focus = focusMinutesBetween(from, to);
    if (focus > 0) b.writeln('\nFocus: ${focus ~/ 60} h ${focus % 60} min');
    return b.toString();
  }
}
