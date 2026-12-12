part of '../app_state.dart';

extension Organize on AppState {
  TaskList addList(String name, {int color = 0xFF3D8BFF, String emoji = '', String? folder, String view = 'list'}) {
    var m = 0.0;
    for (final l in lists.values) {
      if (l.order >= m) m = l.order + 1;
    }
    final l = TaskList(id: newId(), name: name, color: color, emoji: emoji, folder: folder, order: m, view: view);
    _action(tr('Create list', 'Crear lista'), () => _saveList(l));
    return l;
  }

  void updateList(TaskList l, void Function(TaskList l) change) => _action(tr('Edit list', 'Editar lista'), () {
        change(l);
        _saveList(l);
      });

  void deleteList(TaskList l) => _action(tr('Delete list', 'Borrar lista'), () {
        final now = DateTime.now();
        for (final t in tasks.values.where((t) => t.listId == l.id && t.deletedAt == null).toList()) {
          t.deletedAt = now;
          _saveTask(t);
        }
        lists.remove(l.id);
        _drop('lists', l.id);
      });

  void reorderLists(List<TaskList> ordered) => _action(tr('Reorder lists', 'Ordenar listas'), () {
        for (var i = 0; i < ordered.length; i++) {
          ordered[i].order = i.toDouble();
          _saveList(ordered[i]);
        }
      });

  List<String> get listFolders => {for (final l in activeLists) l.folder ?? ''}.where((f) => f.isNotEmpty).toList()..sort();

  void renameFolder(String from, String to) => _action(tr('Rename folder', 'Renombrar carpeta'), () {
        for (final l in lists.values.where((l) => l.folder == from || (l.folder ?? '').startsWith('$from/')).toList()) {
          l.folder = to.isEmpty ? null : '$to${l.folder!.substring(from.length)}';
          _saveList(l);
        }
      });

  String selKey(Sel s) => s.smart?.name ?? (s.listId != null ? 'l:${s.listId}' : (s.filter != null ? 'f:${s.filter}' : 't:${s.tag}'));

  String viewOf(Sel s) {
    if (s.listId != null) return lists[s.listId]?.view ?? 'list';
    return setting('view:${selKey(s)}', 'list');
  }

  void setView(Sel s, String view) {
    final l = s.listId == null ? null : lists[s.listId];
    if (l != null) {
      updateList(l, (l) => l.view = view);
    } else {
      setSetting('view:${selKey(s)}', view);
    }
  }

  void addSection(TaskList l, String name) => updateList(l, (l) => l.sections.add(Section(id: newId(), name: name)));

  void renameSection(TaskList l, String id, String name) => updateList(l, (l) {
        for (final s in l.sections) {
          if (s.id == id) s.name = name;
        }
      });

  void deleteSection(TaskList l, String id) => _action(tr('Delete section', 'Borrar sección'), () {
        l.sections.removeWhere((s) => s.id == id);
        _saveList(l);
        for (final t in tasks.values.where((t) => t.sectionId == id).toList()) {
          t.sectionId = null;
          _saveTask(t);
        }
      });

  void moveSection(TaskList l, int from, int to) => updateList(l, (l) {
        final s = l.sections.removeAt(from);
        l.sections.insert(to.clamp(0, l.sections.length), s);
      });

  TaskList saveListTemplate(TaskList l) {
    final tpl = TaskList.fromJson({...l.toJson(), 'id': newId(), 'template': true, 'archived': false});
    final secMap = <String, String>{};
    tpl.sections = [
      for (final s in l.sections) Section(id: secMap.putIfAbsent(s.id, newId), name: s.name),
    ];
    _action(tr('Save list template', 'Guardar plantilla de lista'), () {
      _saveList(tpl);
      final now = DateTime.now();
      for (final t in tasks.values.where((t) => t.listId == l.id && t.parentId == null && t.deletedAt == null && t.isOpen).toList()) {
        final c = _clone(t, now)
          ..listId = tpl.id
          ..sectionId = t.sectionId == null ? null : secMap[t.sectionId]
          ..due = null
          ..template = true;
        _saveTask(c);
        _cloneSubtasks(t.id, c.id, now);
      }
    });
    return tpl;
  }

  List<TaskList> get listTemplates => lists.values.where((l) => l.template).toList()..sort((a, b) => a.name.compareTo(b.name));

  TaskList listFromTemplate(TaskList tpl, String name) {
    final l = TaskList.fromJson({...tpl.toJson(), 'id': newId(), 'name': name, 'template': false});
    final secMap = <String, String>{};
    l.sections = [for (final s in tpl.sections) Section(id: secMap.putIfAbsent(s.id, newId), name: s.name)];
    var m = 0.0;
    for (final x in lists.values) {
      if (x.order >= m) m = x.order + 1;
    }
    l.order = m;
    _action(tr('List from template', 'Lista desde plantilla'), () {
      _saveList(l);
      final now = DateTime.now();
      for (final t in tasks.values.where((t) => t.listId == tpl.id && t.parentId == null && t.deletedAt == null).toList()) {
        final c = _clone(t, now)
          ..listId = l.id
          ..sectionId = t.sectionId == null ? null : secMap[t.sectionId];
        _saveTask(c);
        _cloneSubtasks(t.id, c.id, now);
      }
    });
    return l;
  }

  void deleteListTemplate(TaskList tpl) => _action(tr('Delete template', 'Borrar plantilla'), () {
        for (final t in tasks.values.where((t) => t.listId == tpl.id).toList()) {
          _removeTask(t.id);
        }
        lists.remove(tpl.id);
        _drop('lists', tpl.id);
      });

  void renameTag(String from, String to) {
    final clean = to.trim().replaceAll('#', '').replaceAll(' ', '-');
    if (clean.isEmpty || clean == from) return;
    batch(tr('Rename tag', 'Renombrar etiqueta'), tasks.values.where((t) => t.tags.any((x) => x == from || x.startsWith('$from/'))), (t) {
      t.tags = {for (final x in t.tags) x == from ? clean : (x.startsWith('$from/') ? '$clean${x.substring(from.length)}' : x)}.toList();
    });
    final c = setting<int?>('tagColor:${from.split('/').first.toLowerCase()}', null);
    if (c != null && !from.contains('/')) setSetting('tagColor:${clean.toLowerCase()}', c);
  }

  void deleteTag(String tag) => batch(tr('Delete tag', 'Borrar etiqueta'), tasks.values.where((t) => t.tags.any((x) => x == tag || x.startsWith('$tag/'))), (t) {
        t.tags = t.tags.where((x) => x != tag && !x.startsWith('$tag/')).toList();
      });

  void mergeTags(String from, String into) => renameTag(from, into);

  SavedFilter saveFilter(SavedFilter f) {
    _action(tr('Save filter', 'Guardar filtro'), () {
      filters[f.id] = f;
      _store('filters', f.id, f.toJson());
    });
    return f;
  }

  void deleteFilter(SavedFilter f) => _action(tr('Delete filter', 'Borrar filtro'), () {
        filters.remove(f.id);
        _drop('filters', f.id);
      });

  List<SavedFilter> get filterList => filters.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}
