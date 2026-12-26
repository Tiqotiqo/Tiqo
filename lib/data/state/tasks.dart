part of '../app_state.dart';

extension TaskOps on AppState {
  double _nextOrder() {
    var m = 0.0;
    for (final t in tasks.values) {
      if (t.order > m) m = t.order;
    }
    return m + 1;
  }

  void _log(Task t, String text) {
    final now = DateTime.now();
    final last = t.history.isEmpty ? null : t.history.last;
    if (last != null && last.text == text && now.difference(last.at).inMinutes < 10) return;
    t.history.add(TaskEvent(now, text));
    if (t.history.length > 60) t.history.removeAt(0);
  }

  Task addParsed(ParsedTask p, {Sel? context, String? sectionId, String? parentId, bool asNote = false, DateTime? day}) {
    final now = DateTime.now();
    String? listId;
    if (p.listName != null) {
      final name = p.listName!.toLowerCase();
      listId = lists.values.where((l) => !l.template && l.name.toLowerCase() == name).firstOrNull?.id;
    }
    listId ??= context?.listId;
    final f = context?.filter == null ? null : filters[context!.filter];
    if (listId == null && f != null && f.lists.isNotEmpty && f.lists.first.isNotEmpty) listId = f.lists.first;
    if (listId == null && parentId != null) listId = tasks[parentId]?.listId;
    var due = p.due;
    final tags = [...p.tags];
    if (context?.tag != null && !tags.contains(context!.tag)) tags.add(context.tag!);
    if (f != null && f.tags.isNotEmpty && !tags.any((x) => f.tags.any((y) => x == y || x.startsWith('$y/')))) tags.add(f.tags.first);
    var prio = p.priority;
    if (prio == null && f != null && f.priorities.isNotEmpty) prio = Priority.values[f.priorities.first];
    if (due == null && parentId == null && !asNote) {
      final today = dateOnly(now);
      if (day != null) due = dateOnly(day);
      if (context?.smart == SmartList.today || context?.smart == SmartList.week) due = today;
      if (context?.smart == SmartList.tomorrow) due = addDays(today, 1);
      if (f != null) {
        due ??= switch (f.when) {
          'today' || 'week' || 'month' => today,
          'tomorrow' => addDays(today, 1),
          _ => null,
        };
      }
    }
    final t = Task(
      id: newId(),
      title: p.title.isEmpty ? tr('Untitled', 'Sin título') : p.title,
      due: due,
      hasTime: p.hasTime,
      priority: prio ?? Priority.none,
      tags: tags,
      listId: listId,
      sectionId: sectionId,
      parentId: parentId,
      recurrence: p.recurrence,
      duration: p.duration,
      isNote: asNote || context?.smart == SmartList.notes,
      createdAt: now,
      updatedAt: now,
      order: _nextOrder(),
      reminders: p.reminders.isNotEmpty ? [...p.reminders] : (p.hasTime ? [...defaultReminders] : []),
    );
    _log(t, tr('Created', 'Creada'));
    _action(tr('Create task', 'Crear tarea'), () => _saveTask(t));
    return t;
  }

  List<int> get defaultReminders => [for (final v in setting<List>('defaultReminders', const [0])) (v as num).toInt()];

  Task addTask(Task t) {
    if (t.history.isEmpty) _log(t, tr('Created', 'Creada'));
    _action(tr('Create task', 'Crear tarea'), () => _saveTask(t));
    return t;
  }

  void update(Task t, void Function(Task t) change, {String? label}) {
    _action((label ?? tr('Edit task', 'Editar tarea')), () {
      final before = _stepsDone(t);
      change(t);
      if (_stepsDone(t) > before) t.held = false;
      _log(t, label == null || label == tr('Edit task', 'Editar tarea') ? tr('Edited', 'Editada') : label);
      _saveTask(t);
    });
  }

  int _stepsDone(Task t) => t.checklist.where((c) => c.done).length;

  void _wakeParent(Task t) {
    final p = t.parentId == null ? null : tasks[t.parentId];
    if (p == null || !p.held) return;
    p.held = false;
    _saveTask(p);
  }

  bool toggle(Task t) {
    if (t.status == TaskStatus.open) {
      complete(t);
      return true;
    }
    if (undoOnly(Task.kept[t.id], clean: true)) return false;
    _action(tr('Reopen task', 'Reabrir tarea'), () {
      final day = t.completedAt ?? DateTime.now();
      final wasDone = t.status == TaskStatus.done;
      t.status = TaskStatus.open;
      t.completedAt = null;
      _log(t, tr('Reopened', 'Reabierta'));
      _saveTask(t);
      if (wasDone) _habitStep(t, -1, day);
    });
    return false;
  }

  void _habitStep(Task t, int delta, DateTime day) {
    final h = t.habitId == null ? null : habits[t.habitId];
    if (h == null || h.quit) return;
    final k = dayKey(day);
    final v = (h.log[k] ?? 0) + delta;
    v <= 0 ? h.log.remove(k) : h.log[k] = v;
    _saveHabit(h);
  }

  void complete(Task t, {bool keep = true}) {
    if (!t.isOpen) return;
    if (t.bookId != null) Vault.instance.readToday(t.bookId!);
    String? copyId;
    _action(tr('Complete task', 'Completar tarea'), () {
      final now = DateTime.now();
      final r = t.recurrence;
      if (r != null && t.due != null && r.monthDay == null && r.setPos == null && (r.freq == RepeatFreq.monthly || r.freq == RepeatFreq.yearly)) {
        t.recurrence = r.copyWith(monthDay: t.due!.day);
      }
      final next = advance(t, now, done: t.repeatDone);
      if (t.recurrence != null && next != null) {
        final copy = Task.fromJson({...t.toJson(), 'id': newId(), 'recurrence': null, 'reminders': <int>[], 'attachments': <Map>[]});
        copy.status = TaskStatus.done;
        copy.completedAt = now;
        copyId = copy.id;
        if (keep) Task.kept[copy.id] = null;
        _log(copy, tr('Completed', 'Completada'));
        _saveTask(copy);
        _moveTo(t, next);
        t.repeatDone += 1;
        t.started = false;
        t.held = true;
        for (final c in t.checklist) {
          c.done = false;
        }
        for (final sub in subtasksOf(t.id)) {
          if (!sub.isOpen && sub.deletedAt == null) {
            sub.status = TaskStatus.open;
            sub.completedAt = null;
            _saveTask(sub);
          }
        }
        _log(t, tr('Repeat completed', 'Repetición completada'));
      } else {
        t.status = TaskStatus.done;
        t.completedAt = now;
        keep ? Task.kept[t.id] = null : Task.kept.remove(t.id);
        _log(t, tr('Completed', 'Completada'));
        for (final s in subtasksOf(t.id)) {
          if (s.isOpen) {
            s.status = TaskStatus.done;
            s.completedAt = now;
            if (keep) Task.kept[s.id] = null;
            _saveTask(s);
          }
        }
      }
      _saveTask(t);
      _wakeParent(t);
      _habitStep(t, 1, now);
    });
    if (keep && copyId != null) Task.kept[copyId!] = undoMark;
  }

  void setStage(Task t, int stage) {
    if (stageOf(t) == stage) return;
    if (stage == 2) {
      complete(t, keep: false);
      return;
    }
    _action(stage == 1 ? tr('Start', 'Empezar') : tr('To do', 'Por hacer'), () {
      if (t.status != TaskStatus.open) {
        final day = t.completedAt ?? DateTime.now();
        final wasDone = t.status == TaskStatus.done;
        t.status = TaskStatus.open;
        t.completedAt = null;
        if (wasDone) _habitStep(t, -1, day);
      }
      t.started = stage == 1;
      t.held = stage == 0;
      _log(t, stage == 1 ? tr('In progress', 'En curso') : tr('To do', 'Por hacer'));
      _saveTask(t);
    });
  }

  void _moveTo(Task t, DateTime next) {
    final shift = t.start != null && t.due != null ? calDays(t.start!, t.due!) : null;
    t.due = next;
    if (shift != null) t.start = dateOnly(addDays(next, -shift));
  }

  void skipOccurrence(Task t) {
    final next = advance(t, DateTime.now(), done: t.repeatDone);
    update(t, (t) {
      if (next != null) _moveTo(t, next);
    }, label: tr('Skip repeat', 'Saltar repetición'));
  }

  void wontDo(Task t) {
    if (t.recurrence != null && advance(t, DateTime.now(), done: t.repeatDone) != null) {
      skipOccurrence(t);
      return;
    }
    update(t, (t) {
      t.status = TaskStatus.wontDo;
      t.completedAt = DateTime.now();
      Task.kept[t.id] = null;
    }, label: tr('Won\'t do', 'No la haré'));
  }

  void trash(Iterable<Task> list) {
    _action(tr('Move to trash', 'Mover a la papelera'), () {
      final now = DateTime.now();
      for (final t in list.toList()) {
        for (final s in familyOf(t).skip(1)) {
          s.deletedAt = now;
          _saveTask(s);
        }
        t.deletedAt = now;
        _log(t, tr('Moved to trash', 'A la papelera'));
        _saveTask(t);
      }
    });
  }

  List<Task> familyOf(Task t) {
    final out = <String, Task>{t.id: t};
    void down(String id) {
      for (final s in subtasksOf(id)) {
        if (out.containsKey(s.id)) continue;
        out[s.id] = s;
        down(s.id);
      }
    }

    down(t.id);
    return [...out.values];
  }

  void restore(Task t) => _action(tr('Restore', 'Restaurar'), () {
        final at = t.deletedAt;
        void up(String id) {
          for (final s in tasks.values.where((x) => x.parentId == id && x.deletedAt != null && x.deletedAt == at).toList()) {
            s.deletedAt = null;
            _saveTask(s);
            up(s.id);
          }
        }

        t.deletedAt = null;
        if (t.listId != null && !lists.containsKey(t.listId)) t.listId = null;
        _log(t, tr('Restored', 'Restaurada'));
        _saveTask(t);
        up(t.id);
      });

  void purge(Task t) => _action(tr('Delete forever', 'Borrar para siempre'), () {
        for (final s in tasks.values.where((x) => x.parentId == t.id).toList()) {
          _removeTask(s.id);
        }
        _removeTask(t.id);
      });

  void emptyTrash() => _action(tr('Empty trash', 'Vaciar papelera'), () {
        for (final t in tasks.values.where((t) => t.deletedAt != null).toList()) {
          _removeTask(t.id);
        }
      });

  Task duplicate(Task t, {String? suffix}) {
    final now = DateTime.now();
    final c = _clone(t, now);
    c.title = '${t.title}${suffix ?? tr(' (copy)', ' (copia)')}';
    c.order = t.order + 0.01;
    _action(tr('Duplicate', 'Duplicar'), () {
      _saveTask(c);
      _cloneSubtasks(t.id, c.id, now);
    });
    return c;
  }

  Task _clone(Task t, DateTime now) {
    final c = Task.fromJson({
      ...t.toJson(),
      'id': newId(),
      'createdAt': now.toIso8601String(),
      'comments': <Map>[],
      'history': <Map>[],
      'attachments': <Map>[],
    });
    c.status = TaskStatus.open;
    c.completedAt = null;
    c.deletedAt = null;
    c.focusMinutes = 0;
    c.repeatDone = 0;
    c.started = false;
    c.held = false;
    c.template = false;
    for (final i in c.checklist) {
      i.done = false;
    }
    _log(c, tr('Created', 'Creada'));
    return c;
  }

  void _cloneSubtasks(String from, String to, DateTime now) {
    for (final s in subtasksOf(from)) {
      final sc = _clone(s, now)..parentId = to;
      _saveTask(sc);
      _cloneSubtasks(s.id, sc.id, now);
    }
  }

  void group(String label, void Function() change) => _action(label, change);

  void batch(String label, Iterable<Task> list, void Function(Task t) change) {
    _action(label, () {
      for (final t in list.toList()) {
        change(t);
        _log(t, label);
        _saveTask(t);
      }
    });
  }

  void checklistToSubtasks(Task t) => _action(tr('Convert to subtasks', 'Convertir en subtareas'), () {
        final now = DateTime.now();
        var o = 0.0;
        for (final c in t.checklist) {
          _saveTask(Task(
            id: newId(),
            title: c.title,
            parentId: t.id,
            listId: t.listId,
            status: c.done ? TaskStatus.done : TaskStatus.open,
            completedAt: c.done ? now : null,
            createdAt: now,
            updatedAt: now,
            order: o++,
          ));
        }
        t.checklist = [];
        _saveTask(t);
      });

  void subtasksToChecklist(Task t) => _action(tr('Convert to checklist', 'Convertir en checklist'), () {
        for (final s in subtasksOf(t.id)) {
          t.checklist.add(ChecklistItem(id: newId(), title: s.title, done: s.isDone));
          _removeTask(s.id);
        }
        _saveTask(t);
      });

  void reorderTask(Task t, double order) => update(t, (t) => t.order = order, label: tr('Move task', 'Mover tarea'));

  void moveBefore(Task t, Task? before, List<Task> siblings) {
    final rest = siblings.where((x) => x.id != t.id).toList();
    var i = before == null ? rest.length : rest.indexWhere((x) => x.id == before.id);
    if (i < 0) i = rest.length;
    final double order;
    if (rest.isEmpty) {
      order = 0;
    } else if (i == 0) {
      order = rest.first.order - 1;
    } else if (i == rest.length) {
      order = rest.last.order + 1;
    } else {
      order = (rest[i - 1].order + rest[i].order) / 2;
    }
    reorderTask(t, order);
  }

  void setParent(Task child, Task? parent) {
    if (parent != null) {
      for (Task? p = parent; p != null; p = p.parentId == null ? null : tasks[p.parentId]) {
        if (p.id == child.id) return;
      }
    }
    update(child, (t) {
      t.parentId = parent?.id;
      if (parent != null) t.listId = parent.listId;
    }, label: parent == null ? tr('Remove from task', 'Sacar de la tarea') : tr('Convert to subtask', 'Convertir en subtarea'));
  }

  void addComment(Task t, String text) {
    if (text.trim().isEmpty) return;
    update(t, (t) => t.comments.add(TaskComment(id: newId(), text: text.trim(), at: DateTime.now())), label: tr('Comment', 'Comentario'));
  }

  void deleteComment(Task t, String id) => update(t, (t) => t.comments.removeWhere((c) => c.id == id), label: tr('Delete comment', 'Borrar comentario'));

  void attach(Task t, String name, Uint8List bytes) {
    final a = Attachment(id: newId(), name: name, size: bytes.length, added: DateTime.now());
    _filesBox.put(a.id, bytes);
    update(t, (t) => t.attachments.add(a), label: tr('Attach', 'Adjuntar'));
  }

  Uint8List? fileBytes(String id) => _filesBox.get(id);

  void detach(Task t, Attachment a) => update(t, (t) => t.attachments.removeWhere((x) => x.id == a.id), label: tr('Remove attachment', 'Quitar adjunto'));

  int cleanOrphanFiles() {
    final used = {for (final t in tasks.values) for (final a in t.attachments) a.id};
    final orphans = [for (final k in _filesBox.keys) if (!used.contains(k.toString())) k];
    _filesBox.deleteAll(orphans);
    return orphans.length;
  }

  Task saveAsTemplate(Task t) {
    final now = DateTime.now();
    final c = _clone(t, now)
      ..template = true
      ..due = null
      ..start = null
      ..parentId = null;
    _action(tr('Save template', 'Guardar plantilla'), () {
      _saveTask(c);
      _cloneSubtasks(t.id, c.id, now);
    });
    return c;
  }

  Task fromTemplate(Task tpl, {DateTime? due, String? listId}) {
    final now = DateTime.now();
    final c = _clone(tpl, now)
      ..due = due
      ..hasTime = false;
    if (listId != null) c.listId = listId;
    c.order = _nextOrder();
    _action(tr('Use template', 'Usar plantilla'), () {
      _saveTask(c);
      _cloneSubtasks(tpl.id, c.id, now);
    });
    return c;
  }

  void deleteTemplate(Task tpl) => purge(tpl);

  void convertNote(Task t) => update(t, (t) {
        t.isNote = !t.isNote;
        if (t.isNote) {
          t.due = null;
          t.recurrence = null;
          t.reminders = [];
        }
      }, label: t.isNote ? tr('Convert to task', 'Convertir en tarea') : tr('Convert to note', 'Convertir en nota'));
}
