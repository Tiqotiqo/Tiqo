import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/glyph.dart';
import '../ui/common.dart';
import '../ui/focus/focus_view.dart';
import '../ui/lists/list_dialogs.dart';
import '../ui/search/command_palette.dart';
import '../ui/kit.dart';
import 'nav.dart';
import 'shell.dart';
import 'theme.dart';
import 'wallpaper.dart' show wpVeil;
import 'icons.dart';
import 'lang.dart';

const smartIcons = {
  SmartList.inbox: Ic.inbox,
  SmartList.today: Ic.sun,
  SmartList.tomorrow: Ic.sunrise,
  SmartList.week: Ic.calendarRange,
  SmartList.all: Ic.squareCheck,
  SmartList.notes: Ic.stickyNote,
  SmartList.completed: Ic.circleCheck,
  SmartList.wontDo: Ic.ban,
  SmartList.trash: Ic.trash2,
};

final destIcons = {
  Dest.home: (Ic.house, tr('Home', 'Inicio')),
  Dest.today: (Ic.sun, tr('Today', 'Hoy')),
  Dest.upcoming: (Ic.calendarRange, tr('Upcoming', 'Próximos')),
  Dest.calendar: (Ic.calendarDays, tr('Calendar', 'Calendario')),
  Dest.tasks: (Ic.squareCheck, tr('Tasks', 'Tareas')),
  Dest.habits: (Ic.flame, tr('Habits', 'Hábitos')),
  Dest.board: (Ic.board, tr('Canvas', 'Tablero')),
  Dest.focus: (Ic.timer, 'Focus'),
  Dest.matrix: (Ic.layoutGrid, tr('Matrix', 'Matriz')),
  Dest.countdowns: (Ic.hourglass, tr('Countdowns', 'Cuentas atrás')),
  Dest.stats: (Ic.chartColumn, tr('Stats', 'Estadísticas')),
  Dest.settings: (Ic.settings, tr('Settings', 'Ajustes')),
  Dest.personalize: (Ic.palette, tr('Customize', 'Personalizar')),
  Dest.notes: (Ic.notebook, tr('Vault', 'Bóveda')),
  Dest.canvas: (Ic.sketch, tr('Sketch', 'Lienzo')),
  Dest.study: (Ic.student, tr('Studies', 'Estudios')),
  Dest.files: (Ic.files, tr('Files', 'Archivos')),
  Dest.ai: (Ic.chatAi, 'Tiqo'),
  Dest.library: (Ic.book2, tr('Library', 'Biblioteca')),
  Dest.data: (Ic.database, tr('Databases', 'Bases de datos')),
};

class Essential {
  const Essential(this.id, this.icon, this.label, this.dest, {this.sel});
  final String id;
  final IconData icon;
  final String label;
  final Dest dest;
  final Sel? sel;
}

final allEssentials = [
  Essential('today', Ic.sun, tr('Today', 'Hoy'), Dest.today),
  Essential('upcoming', Ic.calendarRange, tr('Upcoming', 'Próximos'), Dest.upcoming),
  Essential('calendar', Ic.calendarDays, tr('Calendar', 'Calendario'), Dest.calendar),
  Essential('inbox', Ic.inbox, tr('Inbox', 'Bandeja'), Dest.tasks, sel: Sel.smart(SmartList.inbox)),
  Essential('habits', Ic.flame, tr('Habits', 'Hábitos'), Dest.habits),
  Essential('focus', Ic.timer, 'Focus', Dest.focus),
  Essential('all', Ic.squareCheck, tr('All', 'Todas'), Dest.tasks, sel: Sel.smart(SmartList.all)),
  Essential('matrix', Ic.layoutGrid, tr('Matrix', 'Matriz'), Dest.matrix),
  Essential('countdowns', Ic.hourglass, tr('Countdowns', 'Cuentas'), Dest.countdowns),
  Essential('stats', Ic.chartColumn, tr('Stats', 'Estadísticas'), Dest.stats),
];

List<Essential> get _essentials {
  final ids = AppState.instance.setting<List>('essentials', const ['today', 'upcoming', 'calendar', 'inbox', 'habits', 'focus']).cast<String>();
  return [for (final id in ids) ...allEssentials.where((e) => e.id == id)];
}

bool _isOn(Nav nav, Essential e) => nav.dest == e.dest && (e.sel == null || nav.sel == e.sel);

void _go(Nav nav, Essential e) => e.sel != null ? nav.select(e.sel!) : nav.go(e.dest);

List<SmartList> panelViews(AppState s) => [
      SmartList.tomorrow,
      SmartList.week,
      SmartList.all,
      SmartList.notes,
      if (s.setting('layout', 'studio') != 'studio') SmartList.completed,
      SmartList.wontDo,
      SmartList.trash,
    ];

int? _count(AppState s, Essential e, PanelCounts c) => !s.setting('sideCounts', true) ? null : switch (e.dest) {
      Dest.today => s.countFor(const Sel.smart(SmartList.today)),
      Dest.tasks => e.sel?.smart == SmartList.inbox || e.sel == null ? c.inbox : s.countFor(e.sel!),
      Dest.habits => c.habitsDue,
      _ => null,
    };

class PanelCounts {
  PanelCounts(AppState s) : day = dateOnly(DateTime.now()) {
    final now = DateTime.now();
    for (final t in s.tasks.values) {
      if (t.template || t.deletedAt != null) continue;
      if (t.isDone && t.completedAt != null && dateOnly(t.completedAt!) == day) doneToday++;
      if (!t.isOpen || t.isNote) continue;
      final p = t.parentId;
      if (p != null && s.tasks[p] != null && s.tasks[p]!.deletedAt == null) continue;
      final l = t.listId;
      if (l == null || !s.lists.containsKey(l)) {
        inbox++;
      } else {
        lists[l] = (lists[l] ?? 0) + 1;
      }
      if (t.tags.isNotEmpty) {
        for (final r in {for (final x in t.tags) x.split('/').first}) {
          tags[r] = (tags[r] ?? 0) + 1;
        }
      }
    }
    for (final h in s.habits.values) {
      if (!h.archived && h.scheduledOn(now) && !h.doneOn(now)) habitsDue++;
    }
  }

  final DateTime day;
  final Map<String, int> lists = {};
  final Map<String, int> tags = {};
  int inbox = 0;
  int doneToday = 0;
  int habitsDue = 0;

  int list(String id) => lists[id] ?? 0;
  int tag(String t) => tags[t] ?? 0;
  bool get stale => dateOnly(DateTime.now()) != day;
}

class ListDragData {
  const ListDragData(this.id);
  final String id;
}

void dropList(String id, {String? before, String? folder}) {
  final s = AppState.instance;
  final l = s.lists[id];
  if (l == null || before == id) return;
  final f = (folder == null || folder.isEmpty) ? null : folder;
  if (l.folder != f) s.updateList(l, (l) => l.folder = f);
  final ordered = s.activeLists..removeWhere((x) => x.id == id);
  final i = before == null ? -1 : ordered.indexWhere((x) => x.id == before);
  ordered.insert(i < 0 ? ordered.length : i, l);
  s.reorderLists(ordered);
  haptic(true);
}

class ListDraggable extends StatefulWidget {
  const ListDraggable({super.key, required this.id, required this.label, required this.child, this.lead, this.onMenu});
  final String id;
  final String label;
  final Widget child;
  final Widget? lead;
  final VoidCallback? onMenu;

  @override
  State<ListDraggable> createState() => _ListDraggableState();
}

class _ListDraggableState extends State<ListDraggable> {
  Offset? _start;

  @override
  Widget build(BuildContext context) {
    final feedback = Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
        decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(R.sm), border: Border.all(color: C.line), boxShadow: kDepth),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (widget.lead != null) ...[SizedBox(width: 18, child: widget.lead), const SizedBox(width: Sp.sm)],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text)),
          ),
        ]),
      ),
    );
    final ghost = Opacity(opacity: .35, child: widget.child);
    final data = ListDragData(widget.id);
    if (!touchUI(context)) {
      return Draggable<ListDragData>(data: data, feedback: feedback, childWhenDragging: ghost, child: widget.child);
    }
    return LongPressDraggable<ListDragData>(
      data: data,
      feedback: feedback,
      childWhenDragging: ghost,
      onDragStarted: () {
        final b = context.findRenderObject();
        _start = b is RenderBox && b.hasSize ? b.localToGlobal(Offset.zero) : null;
      },
      onDraggableCanceled: (_, o) {
        final st = _start;
        _start = null;
        if (st != null && (o - st).distance < 14 && mounted) widget.onMenu?.call();
      },
      child: widget.child,
    );
  }
}

class Sidebar extends StatefulWidget {
  const Sidebar({super.key, this.onPicked});
  final VoidCallback? onPicked;

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  final Set<String> _closed = {'views', 'archived'};
  PanelCounts? _counts;
  void _dirty() => _counts = null;

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_dirty);
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_dirty);
    super.dispose();
  }

  void _toggle(String k) => setState(() => _closed.contains(k) ? _closed.remove(k) : _closed.add(k));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final nav = context.watch<Nav>();
    final tq = Tq.of(context);
    final touch = touchUI(context);
    final cn = (_counts == null || _counts!.stale) ? (_counts = PanelCounts(s)) : _counts!;
    final lists = s.activeLists;
    final spaces = <String>{for (final l in lists) if (l.folder != null) l.folder!}.toList()..sort();
    final space = s.setting<String>('space', '');
    final folders = <String?, List<TaskList>>{};
    for (final l in lists) {
      if (space.isNotEmpty && l.folder != space) continue;
      folders.putIfAbsent(space.isNotEmpty ? null : l.folder, () => []).add(l);
    }
    final archived = s.lists.values.where((l) => l.archived).toList();
    final tags = s.allTags.where((t) => !t.contains('/')).toList();

    void pick(VoidCallback f) {
      f();
      widget.onPicked?.call();
    }

    Widget row({
      IconData? icon,
      String? emoji,
      Widget? lead,
      required String label,
      required bool on,
      required VoidCallback onTap,
      int? count,
      void Function(String id)? onDrop,
      VoidCallback? onMenu,
      bool dim = false,
      TaskList? drag,
      String? folder,
    }) {
      final dragOn = drag != null && !drag.archived;
      final r0 = GestureDetector(
        onSecondaryTap: onMenu,
        onLongPress: dragOn && touch ? null : onMenu,
        child: Pressable(
          scale: .98,
          onTap: () => pick(onTap),
          child: AnimatedContainer(
            duration: springMs,
            curve: spring,
            margin: const EdgeInsets.symmetric(vertical: 1),
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: touch ? 11 : 8),
            decoration: BoxDecoration(
              color: on ? tq.chromeItem : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: on ? tq.chromeText.withValues(alpha: .08) : Colors.transparent),
            ),
            child: Row(children: [
              SizedBox(
                width: 20,
                child: lead ??
                    (emoji != null && emoji.isNotEmpty
                        ? Glyph(emoji, size: 16, color: on ? tq.chromeText : tq.chromeMuted)
                        : Icon(icon, size: 16, color: on ? tq.chromeText : tq.chromeMuted)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fs.sm,
                      fontWeight: on ? FontWeight.w500 : FontWeight.w500,
                      letterSpacing: -.1,
                      color: dim ? tq.chromeMuted : tq.chromeText.withValues(alpha: on ? 1 : .86),
                    )),
              ),
              if (count != null && count > 0)
                Text('$count', style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], color: tq.chromeMuted, fontSize: Fs.xxs)),
            ]),
          ),
        ),
      );
      final r = dragOn ? ListDraggable(id: drag.id, label: label, lead: lead, onMenu: onMenu, child: r0) : r0;
      final takesLists = dragOn || folder != null;
      if (onDrop == null && !takesLists) return r;
      return DragTarget<Object>(
        onWillAcceptWithDetails: (d) => d.data is String ? onDrop != null : (takesLists && d.data is ListDragData && (d.data as ListDragData).id != drag?.id),
        onAcceptWithDetails: (d) {
          final v = d.data;
          if (v is String) {
            onDrop?.call(v);
          } else if (v is ListDragData) {
            dropList(v.id, before: dragOn ? drag.id : null, folder: dragOn ? drag.folder : folder);
          }
        },
        builder: (_, cand, __) => AnimatedScale(scale: cand.isNotEmpty ? 1.04 : 1, duration: springMs, curve: springBouncy, child: r),
      );
    }

    final hints = {
      'lists': tr('Folders to keep tasks by topic (Work, Home…). Drag a task onto one to move it.', 'Carpetas para guardar tareas por tema (Trabajo, Casa…). Arrastra una tarea encima para moverla.'),
      'views': tr('Ready-made filters: tomorrow, this week, all, completed… plus the Matrix and Countdowns.', 'Filtros ya hechos: mañana, esta semana, todas, completadas… y la Matriz o las Cuentas atrás.'),
      'tags': tr('Words with # that cut across lists. Type #something when creating a task and it shows up here.', 'Palabras con # que cruzan listas. Escribe #algo al crear una tarea y aparece aquí.'),
    };
    Widget header(String title, String key, {VoidCallback? onAdd}) => Padding(
          padding: const EdgeInsets.fromLTRB(10, 14, 2, 2),
          child: Row(children: [
            Tooltip(
              message: hints[key] ?? '',
              waitDuration: const Duration(milliseconds: 500),
              child: GestureDetector(
              onTap: () => _toggle(key),
              behavior: HitTestBehavior.opaque,
              child: Row(children: [
                Text(title, style: TextStyle(color: tq.chromeMuted, fontSize: Fs.xs, fontWeight: FontWeight.w500, letterSpacing: .1)),
                const SizedBox(width: 2),
                AnimatedRotation(
                  turns: _closed.contains(key) ? -.25 : 0,
                  duration: springMs,
                  curve: spring,
                  child: Icon(Ic.mExpandMoreRounded, size: 14, color: tq.chromeMuted),
                ),
              ]),
            ),
            ),
            const Spacer(),
            if (onAdd != null)
              SizedBox(
                width: touch ? 40 : 28,
                height: touch ? 40 : 28,
                child: IconButton(padding: EdgeInsets.zero, onPressed: onAdd, icon: Icon(Ic.plus, size: 15, color: tq.chromeMuted)),
              ),
          ]),
        );

    Widget collapsible(String key, List<Widget> children) => AnimatedSize(
          duration: springMs,
          curve: spring,
          alignment: Alignment.topCenter,
          child: _closed.contains(key) ? const SizedBox(width: double.infinity) : Column(children: children),
        );

    void dropToList(String? listId, String taskId) {
      final t = s.tasks[taskId];
      if (t == null) return;
      haptic(true);
      s.update(t, (t) {
        t.listId = listId;
        t.sectionId = null;
      }, label: tr('Move to list', 'Mover a lista'));
    }

    void dropToDay(int days, String id) {
      final t = s.tasks[id];
      if (t == null) return;
      final d = addDays(dateOnly(DateTime.now()), days);
      haptic(true);
      s.update(t, (t) {
        final old = t.due;
        t.due = old != null && t.hasTime ? DateTime(d.year, d.month, d.day, old.hour, old.minute) : d;
      }, label: tr('Change date', 'Cambiar fecha'));
    }

    final views = [SmartList.all, SmartList.tomorrow, SmartList.week, SmartList.notes, SmartList.completed, SmartList.wontDo, SmartList.trash]
        .where((x) => !s.hiddenSmart.contains(x.name));

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tq.glass ? null : tq.chrome,
        gradient: tq.glass && !tq.sysGlass
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [wpVeil(.5), wpVeil(.34), wpVeil(.55)],
              )
            : null,
      ),
      child: Stack(children: [
        if (tq.glass)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 180,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: C.light ? [Lt.s2.withValues(alpha: 0), Lt.s2.withValues(alpha: .5), Lt.s2.withValues(alpha: .8)] : [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: .55), Colors.black.withValues(alpha: .85)],
                    stops: const [0, .55, 1],
                  ),
                ),
              ),
            ),
          ),
        SafeArea(
        right: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DragArea(
            child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 8),
            child: Row(children: [
              const WindowDots(),
              const Spacer(),
              _PillGroup(children: [
                _PillIcon(
                  icon: Ic.squarePen,
                  tip: tr('New task (N)', 'Nueva tarea (N)'),
                  onTap: () {
                    widget.onPicked?.call();
                    if (nav.dest != Dest.today && nav.dest != Dest.tasks) nav.go(Dest.today);
                    WidgetsBinding.instance.addPostFrameCallback((_) => nav.quickAddFocus.requestFocus());
                  },
                ),
              ]),
            ]),
          ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Pressable(
              scale: .99,
              onTap: () {
                widget.onPicked?.call();
                showCommandPalette(context);
              },
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  color: tq.chromeItem,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: tq.chromeText.withValues(alpha: .06)),
                ),
                child: Row(children: [
                  Icon(Ic.search, size: 15, color: tq.chromeMuted),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tr('Search or create…', 'Buscar o crear…'), style: TextStyle(color: tq.chromeMuted, fontSize: Fs.sm))),
                  Text('Ctrl K', style: TextStyle(color: tq.chromeMuted, fontSize: Fs.xs)),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
            child: GridView.count(
              crossAxisCount: s.setting('essCols', 3),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: switch (s.setting('essCols', 3)) { 2 => 2.0, 4 => 1.0, _ => 1.32 },
              children: [
                for (final e in _essentials)
                  _EssentialTile(
                    e: e,
                    on: _isOn(nav, e),
                    count: _count(s, e, cn),
                    onTap: () => pick(() => _go(nav, e)),
                    onDrop: e.dest == Dest.today
                        ? (id) => dropToDay(0, id)
                        : e.sel?.smart == SmartList.inbox
                            ? (id) => dropToList(null, id)
                            : null,
                  ),
              ],
            ),
          ),
          Expanded(
            child: EdgeFade(
              top: 10,
              bottom: 36,
              child: ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 24), children: [
                header(tr('Lists', 'Listas'), 'lists', onAdd: () => newListDialog(context)),
                collapsible('lists', [
                  for (final entry in folders.entries) ...[
                    if (entry.key != null)
                      row(
                        lead: Icon(_closed.contains('f:${entry.key}') ? Ic.folder : Ic.folderOpen, size: 16, color: tq.chromeMuted),
                        label: entry.key!,
                        on: false,
                        folder: entry.key,
                        onTap: () => _toggle('f:${entry.key}'),
                      ),
                    collapsible('f:${entry.key}', [
                      for (final l in entry.value)
                        Padding(
                          padding: EdgeInsets.only(left: entry.key == null ? 0 : 12),
                          child: row(
                            emoji: l.emoji,
                            lead: l.emoji.isEmpty
                                ? Center(child: Container(width: 9, height: 9, decoration: BoxDecoration(color: l.colorValue, borderRadius: BorderRadius.circular(3))))
                                : null,
                            label: l.name,
                            on: nav.dest == Dest.tasks && nav.sel == Sel.list(l.id),
                            count: s.setting('sideCounts', true) ? cn.list(l.id) : null,
                            onTap: () => nav.select(Sel.list(l.id)),
                            onDrop: (id) => dropToList(l.id, id),
                            onMenu: () => editListDialog(context, l),
                            drag: l,
                          ),
                        ),
                    ]),
                  ],
                  row(icon: Ic.plus, label: tr('New list', 'Nueva lista'), on: false, dim: true, onTap: () => newListDialog(context)),
                ]),
                header(tr('Views', 'Vistas'), 'views'),
                collapsible('views', [
                  for (final sm in views)
                    row(
                      icon: smartIcons[sm],
                      label: smartNames[sm]!,
                      on: nav.dest == Dest.tasks && nav.sel == Sel.smart(sm),
                      count: !s.setting('sideCounts', true) ? null : sm == SmartList.tomorrow || sm == SmartList.week || sm == SmartList.all ? s.countFor(Sel.smart(sm)) : null,
                      onTap: () => nav.select(Sel.smart(sm)),
                      onDrop: sm == SmartList.tomorrow
                          ? (id) => dropToDay(1, id)
                          : sm == SmartList.trash
                              ? (id) {
                                  final t = s.tasks[id];
                                  if (t != null) s.trash([t]);
                                }
                              : null,
                    ),
                  for (final d in [Dest.matrix, Dest.countdowns, Dest.stats].where(destOn))
                    row(icon: destIcons[d]!.$1, label: destIcons[d]!.$2, on: nav.dest == d, onTap: () => nav.go(d)),
                  if (archived.isNotEmpty)
                    row(icon: Ic.archive, label: tr('Archived (${archived.length})', 'Archivadas (${archived.length})'), on: false, onTap: () => _toggle('archived')),
                  collapsible('archived', [
                    for (final l in archived)
                      row(emoji: l.emoji, icon: Ic.list, label: l.name, on: nav.sel == Sel.list(l.id), onTap: () => nav.select(Sel.list(l.id))),
                  ]),
                ]),
                if (tags.isNotEmpty) ...[
                  header(tr('Tags', 'Etiquetas'), 'tags'),
                  collapsible('tags', [
                    for (final tag in tags)
                      row(
                        lead: Center(child: Container(width: 8, height: 8, decoration: BoxDecoration(color: tagColor(tag), shape: BoxShape.circle))),
                        label: tag,
                        on: nav.dest == Dest.tasks && nav.sel == Sel.tag(tag),
                        count: s.setting('sideCounts', true) ? cn.tag(tag) : null,
                        onTap: () => nav.select(Sel.tag(tag)),
                        onMenu: () => _tagColor(context, tag),
                      ),
                  ]),
                ],
              ]),
            ),
          ),
          _Footer(
            onPicked: widget.onPicked,
            extra: spaces.isEmpty
                ? null
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Row(children: [
                      _Space(label: tr('All', 'Todo'), on: space.isEmpty, onTap: () => s.setSetting('space', '')),
                      for (final sp in spaces) _Space(label: sp, on: space == sp, onTap: () => s.setSetting('space', sp)),
                    ]),
                  ),
          ),
        ]),
      ),
      ]),
    );
  }

  Future<void> _tagColor(BuildContext context, String tag) async {
    final r = await showSqDialog<int>(
      context,
      width: 400,
      builder: (ctx) => SqAlert(
        title: tr('Color of #$tag', 'Color de #$tag'),
        child: ColorDots(value: tagColor(tag).toARGB32(), colors: tagPalette, onChanged: (c) => Navigator.pop(ctx, c)),
      ),
    );
    if (r != null) AppState.instance.setSetting('tagColor:${tag.toLowerCase()}', r);
  }
}

class _EssentialTile extends StatelessWidget {
  const _EssentialTile({required this.e, required this.on, required this.count, required this.onTap, this.onDrop});
  final Essential e;
  final bool on;
  final int? count;
  final VoidCallback onTap;
  final void Function(String id)? onDrop;

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    Widget tile(bool hot) => Pressable(
          onTap: onTap,
          scale: .95,
          child: AnimatedContainer(
            duration: springMs,
            curve: spring,
            decoration: BoxDecoration(
              color: hot ? tq.accent.withValues(alpha: .25) : (on ? tq.chromeText.withValues(alpha: .14) : tq.chromeItem),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? tq.chromeText.withValues(alpha: .22) : tq.chromeText.withValues(alpha: .04)),
            ),
            child: Stack(children: [
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(e.icon, size: 18, color: on ? (e.dest == Dest.today ? tq.accent : tq.chromeText) : tq.chromeText.withValues(alpha: .75)),
                  const SizedBox(height: 4),
                  Text(e.label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: TextStyle(fontSize: Fs.xxs, fontWeight: on ? FontWeight.w500 : FontWeight.w500, color: on ? tq.chromeText : tq.chromeMuted)),
                ]),
              ),
              if (count != null && count! > 0)
                Positioned(
                  top: 5,
                  right: 7,
                  child: Text('$count', style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], fontSize: Fs.micro, color: tq.chromeMuted)),
                ),
            ]),
          ),
        );
    if (onDrop == null) return tile(false);
    return DragTarget<String>(onAcceptWithDetails: (d) => onDrop!(d.data), builder: (_, c, __) => tile(c.isNotEmpty));
  }
}

class _PillGroup extends StatelessWidget {
  const _PillGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: tq.chromeItem,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tq.chromeText.withValues(alpha: .06)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _PillIcon extends StatelessWidget {
  const _PillIcon({required this.icon, required this.tip, required this.onTap});
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    return Tooltip(
      message: tip,
      child: Pressable(
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 16, color: onTap == null ? tq.chromeMuted.withValues(alpha: .4) : tq.chromeText.withValues(alpha: .85)),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({this.onPicked, this.extra});
  final VoidCallback? onPicked;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final f = context.watch<FocusController>();
    final tq = Tq.of(context);
    final side = touchUI(context) ? 40.0 : 32.0;
    Widget btn(IconData icon, String tip, VoidCallback onTap, {bool on = false}) => Tooltip(
          message: tip,
          child: Pressable(
            onTap: () {
              onTap();
              onPicked?.call();
            },
            child: AnimatedContainer(
              duration: springMs,
              width: side,
              height: side,
              decoration: BoxDecoration(color: on ? tq.chromeItem : Colors.transparent, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 16, color: on ? tq.chromeText : tq.chromeMuted),
            ),
          ),
        );
    final started = f.running || f.elapsed > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Row(children: [
        btn(Ic.settings, tr('Settings', 'Ajustes'), () => nav.go(Dest.settings), on: nav.dest == Dest.settings),
        btn(Ic.chartColumn, tr('Stats', 'Estadísticas'), () => nav.go(Dest.stats), on: nav.dest == Dest.stats),
        const SizedBox(width: 8),
        if (extra != null) Expanded(child: Align(alignment: Alignment.centerRight, child: extra)) else const Spacer(),
        AnimatedSwitcher(
          duration: springMs,
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SizeTransition(sizeFactor: a, axis: Axis.horizontal, child: c)),
          child: !started
              ? const SizedBox.shrink()
              : Pressable(
                  key: const ValueKey('timer'),
                  onTap: () => nav.go(Dest.focus),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: tq.chromeItem, borderRadius: BorderRadius.circular(12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: f.running ? C.green : tq.chromeMuted, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        _mmss(f.stopwatch ? f.elapsed : f.remaining),
                        style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], fontSize: Fs.xs, color: tq.chromeText, fontWeight: FontWeight.w500),
                      ),
                    ]),
                  ),
                ),
        ),
      ]),
    );
  }
}

String _mmss(int secs) => '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';

class SideRail extends StatelessWidget {
  const SideRail({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    Widget icon(IconData i, String tip, bool on, VoidCallback onTap, {Color? color}) => Tooltip(
          message: tip,
          preferBelow: false,
          child: Pressable(
            onTap: onTap,
            child: AnimatedContainer(
              duration: springMs,
              curve: spring,
              width: 42,
              height: 42,
              margin: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(color: on ? tq.chromeItem : Colors.transparent, borderRadius: BorderRadius.circular(13)),
              child: Icon(i, size: 19, color: color ?? (on ? tq.chromeText : tq.chromeMuted)),
            ),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(color: tq.glass ? (tq.sysGlass ? null : wpVeil(.45)) : tq.chrome),
      child: SafeArea(
        right: false,
        child: Column(children: [
          const SizedBox(height: 10),
          icon(Ic.panelLeftOpen, tr('Expand', 'Expandir'), false, nav.toggleSidebar),
          icon(Ic.search, tr('Search', 'Buscar'), false, () => showCommandPalette(context)),
          const SizedBox(height: 6),
          for (final e in _essentials) icon(e.icon, e.label, _isOn(nav, e), () => _go(nav, e)),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: SizedBox(width: 22, child: Divider(color: tq.chromeText.withValues(alpha: .12)))),
          Expanded(
            child: ListView(children: [
              for (final l in s.activeLists)
                Center(
                  child: Tooltip(
                    message: l.name,
                    child: Pressable(
                      onTap: () => nav.select(Sel.list(l.id)),
                      child: AnimatedContainer(
                        duration: springMs,
                        width: 42,
                        height: 38,
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: nav.dest == Dest.tasks && nav.sel == Sel.list(l.id) ? tq.chromeItem : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: l.emoji.isNotEmpty
                            ? Glyph(l.emoji, size: 16, color: C.tone(l.colorValue))
                            : Container(width: 10, height: 10, decoration: BoxDecoration(color: l.colorValue, borderRadius: BorderRadius.circular(3))),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          icon(Ic.settings, tr('Settings', 'Ajustes'), nav.dest == Dest.settings, () => nav.go(Dest.settings)),
          const SizedBox(height: 10),
        ]),
      ),
    );
  }
}

class _Space extends StatelessWidget {
  const _Space({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: springMs,
        curve: spring,
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: on ? tq.chromeText.withValues(alpha: .16) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: on ? tq.chromeText.withValues(alpha: .2) : tq.chromeText.withValues(alpha: .08)),
        ),
        child: Text(label, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: on ? tq.chromeText : tq.chromeMuted)),
      ),
    );
  }
}
