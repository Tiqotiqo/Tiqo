import 'dart:math' show min;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'wallpaper.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart';
import '../ui/focus/focus_view.dart';
import '../ui/lists/filter_dialog.dart';
import '../ui/lists/list_dialogs.dart';
import '../ui/search/command_palette.dart';
import 'nav.dart';
import 'native/drag_zone.dart';
import 'shell.dart';
import 'sidebar.dart';
import 'theme.dart';
import 'icons.dart';
import '../ui/kit.dart';
import '../ui/notes/notes_view.dart';
import '../ui/glyph.dart';
import '../ui/mascot.dart';
import 'lang.dart';

const panelColor = kPanel;
const panelItem = C.s6;

class _RailItem {
  const _RailItem(this.dest, this.icon, this.iconOn, this.label, {this.sel, this.motion = IconMotion.pop});
  final Dest dest;
  final IconMotion motion;
  final IconData icon;
  final IconData iconOn;
  final String label;
  final Sel? sel;
}

final _groups = [
  [
    _RailItem(Dest.home, Ic.house, IcF.house, tr('Home', 'Inicio'), motion: IconMotion.lift),
    _RailItem(Dest.today, Ic.sun, IcF.sun, tr('Today', 'Hoy'), motion: IconMotion.spin),
    _RailItem(Dest.upcoming, Ic.calendarRange, IcF.calendarRange, tr('Upcoming', 'Próximos'), motion: IconMotion.lift),
    _RailItem(Dest.calendar, Ic.calendar, IcF.calendar, tr('Calendar', 'Calendario'), motion: IconMotion.swing),
    _RailItem(Dest.tasks, Ic.squareCheckBig, IcF.squareCheckBig, tr('Tasks', 'Tareas'), sel: Sel.smart(SmartList.all)),
  ],
  [
    _RailItem(Dest.notes, Ic.notebook, IcF.notebook, tr('Vault', 'Bóveda'), motion: IconMotion.tilt),
    _RailItem(Dest.canvas, Ic.pencilLine, IcF.pencilLine, tr('Sketch', 'Lienzo'), motion: IconMotion.tilt),
    _RailItem(Dest.board, Ic.board, IcF.board, tr('Canvas', 'Tablero'), motion: IconMotion.pop),
    _RailItem(Dest.study, Ic.student, IcF.student, tr('Studies', 'Estudios'), motion: IconMotion.lift),
    _RailItem(Dest.files, Ic.file, IcF.file, tr('Files', 'Archivos'), motion: IconMotion.lift),
    _RailItem(Dest.library, Ic.book2, IcF.book2, tr('Library', 'Biblioteca'), motion: IconMotion.tilt),
    _RailItem(Dest.data, Ic.database, IcF.database, tr('Databases', 'Bases de datos'), motion: IconMotion.tilt),
  ],
  [
    _RailItem(Dest.habits, Ic.flame, IcF.flame, tr('Habits', 'Hábitos'), motion: IconMotion.rise),
    _RailItem(Dest.focus, Ic.timer, IcF.timer, 'Focus', motion: IconMotion.swing),
    _RailItem(Dest.matrix, Ic.squaresFour, IcF.squaresFour, tr('Matrix', 'Matriz')),
    _RailItem(Dest.countdowns, Ic.hourglass, IcF.hourglass, tr('Countdowns', 'Cuentas atrás'), motion: IconMotion.spin),
  ],
];

final _bottom = [
  _RailItem(Dest.stats, Ic.chartColumn, IcF.chartColumn, tr('Stats', 'Estadísticas'), motion: IconMotion.rise),
];

Future<void> _railMenu(BuildContext context, Dest d, Offset at) async {
  final nav = Nav.instance;
  final r = await menuAt<String>(context, at, [
    if (nav.split == d) MenuOpt('close', tr('Close the side view', 'Cerrar la vista de al lado'), icon: Ic.x)
    else if (nav.dest != d) MenuOpt('side', tr('Open on the side', 'Abrir al lado'), icon: Ic.columns3),
    MenuOpt('tab', tr('Open in a new tab', 'Abrir en otra pestaña'), icon: Ic.tabs),
  ]);
  switch (r) {
    case 'side':
      nav.openSplit(d);
    case 'close':
      nav.closeSplit();
    case 'tab':
      nav.newTab(d);
  }
}

class Rail extends StatelessWidget {
  const Rail({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final focusRunning = context.select<FocusController, bool>((f) => f.running);
    final (badgesOn, todayDot, habitDot, frame, _) = context.select<AppState, (bool, bool, bool, String, String)>((s) {
      final on = s.setting('railBadges', true);
      final now = DateTime.now();
      return (
        on,
        on && s.countFor(const Sel.smart(SmartList.today)) > 0,
        on && s.habits.values.any((h) => !h.archived && h.scheduledOn(now) && !h.doneOn(now)),
        s.setting('frame', 'cards').toString(),
        s.setting<String>('offDests', ''),
      );
    });

    Widget btn(_RailItem it, [double h = 42]) {
      final on = nav.dest == it.dest;
      final badge = badgesOn && switch (it.dest) {
        Dest.today => todayDot,
        Dest.habits => habitDot,
        Dest.focus => focusRunning,
        _ => false,
      };
      return _RailButton(
        icon: it.icon,
        iconOn: it.iconOn,
        label: it.label,
        on: on,
        badge: badge,
        height: h,
        badgeColor: it.dest == Dest.focus ? C.green : C.text2,
        motion: it.motion,
        onTap: () => it.sel != null ? nav.select(it.sel!) : nav.go(it.dest),
        onMenu: Nav.noSplit.contains(it.dest) ? null : (at) => _railMenu(context, it.dest, at),
      );
    }

    Widget sep() => const SizedBox(height: Sp.md);

    final flat = frame == 'flat' && !context.select<Wallpaper, bool>((w) => w.active);
    List<Widget> middle(double h) => [
      for (final (g, items) in [for (final grp in _groups) [for (final it in grp) if (destOn(it.dest)) it]].where((x) => x.isNotEmpty).indexed) ...[
        if (g > 0) sep(),
        for (final it in items) btn(it, h),
      ],
    ];
    final bottom = [
      for (final it in _bottom) if (destOn(it.dest)) btn(it),
      sep(),
      _RailButton(icon: Ic.settings, iconOn: IcF.settings, label: tr('Settings', 'Ajustes'), motion: IconMotion.spin, on: nav.dest == Dest.settings || nav.dest == Dest.personalize, onTap: () => nav.go(Dest.settings)),
      const SizedBox(height: Sp.md),
    ];
    const noBars = ScrollBehavior();
    return Container(
      width: 64,
      color: flat ? C.s3 : kBackdrop,
      child: LayoutBuilder(builder: (context, c) {
        final top = [
          const DragZone(child: SizedBox(height: 10, width: double.infinity)),
          const SizedBox(height: 48, child: Center(child: MascotBadge(size: 46))),
          const SizedBox(height: 4),
          _RailButton(icon: Ic.search, label: tr('Search  Ctrl K', 'Buscar  Ctrl K'), on: false, motion: IconMotion.tilt, onTap: () => showCommandPalette(context)),
          sep(),
        ];
        final fixedH = 62.0 + 42 + Sp.md * 2 + 42.0 * (bottom.length - 2) + Sp.md;
        if (c.maxHeight < fixedH + 42 * 3) {
          return ScrollConfiguration(
            behavior: noBars.copyWith(scrollbars: false),
            child: SingleChildScrollView(child: Column(children: [...top, ...middle(42), ...bottom])),
          );
        }
        return Column(children: [
          ...top,
          Expanded(
            child: LayoutBuilder(builder: (context, m) {
              final shown = [for (final g in _groups) g.where((it) => destOn(it.dest)).length].where((n) => n > 0);
              final count = shown.fold(0, (a, b) => a + b);
              final room = m.maxHeight - Sp.md * (shown.length - 1);
              final fit = count == 0 ? 42.0 : (room / count).floorToDouble();
              return EdgeFade(
                top: 44,
                bottom: 60,
                child: ScrollConfiguration(
                  behavior: noBars.copyWith(scrollbars: false),
                  child: SingleChildScrollView(child: Column(children: middle(fit >= 37 ? fit.clamp(37, 42) : 42))),
                ),
              );
            }),
          ),
          ...bottom,
        ]);
      }),
    );
  }
}

class _RailButton extends StatefulWidget {
  const _RailButton({required this.icon, this.iconOn, required this.label, required this.on, required this.onTap, this.badge = false, this.height = 42, this.badgeColor, this.motion = IconMotion.pop, this.onMenu});
  final IconData icon;

  final void Function(Offset at)? onMenu;
  final IconData? iconOn;
  final String label;
  final bool on;
  final bool badge;
  final double height;
  final Color? badgeColor;
  final VoidCallback onTap;
  final IconMotion motion;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton> {
  bool _hover = false;
  bool _down = false;
  final _tag = OverlayPortalController();
  final _link = LayerLink();

  void _point(bool on) {
    setState(() => _hover = on);
    on ? _tag.show() : _tag.hide();
  }

  @override
  void initState() {
    super.initState();
    if (widget.on) _reveal();
  }

  @override
  void didUpdateWidget(_RailButton old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final sc = mounted ? Scrollable.maybeOf(context) : null;
        final box = mounted ? context.findRenderObject() : null;
        if (sc == null || box == null || sc.position.maxScrollExtent <= 0) return;
        sc.position.ensureVisible(box, alignment: .5, duration: reduceMotion ? Duration.zero : Mo.panel, curve: Mo.enter);
      });

  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    return OverlayPortal(
      controller: _tag,
      overlayChildBuilder: (_) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.centerRight,
          followerAnchor: Alignment.centerLeft,
          offset: const Offset(-4, 0),
          child: IgnorePointer(child: _RailTag(widget.label)),
        ),
      ),
      child: Semantics(
        button: true,
        label: widget.label,
        child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _point(true),
        onExit: (_) => _point(false),
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapUp: widget.onMenu == null ? null : (d) {
            _tag.hide();
            widget.onMenu!(d.globalPosition);
          },
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: CompositedTransformTarget(
            link: _link,
            child: SizedBox(
            width: 64,
            height: widget.height,
            child: Center(
              child: AnimatedScale(
                scale: _down ? .94 : 1,
                duration: const Duration(milliseconds: 110),
                curve: Mo.enter,
                child: AnimatedContainer(
                  duration: Mo.fast,
                  curve: Mo.ease,
                  width: min(38, widget.height - 2),
                  height: min(38, widget.height - 2),
                  decoration: BoxDecoration(
                    color: on ? C.s6 : (_hover ? C.hover : Colors.transparent),
                    borderRadius: BorderRadius.circular(R.md - 2),
                    border: Border.all(color: on ? C.line : (_hover ? C.lineSoft : Colors.transparent)),
                  ),
                  child: Stack(alignment: Alignment.center, children: [
                    MotionIcon(on ? (widget.iconOn ?? widget.icon) : widget.icon,
                        hovered: _hover, motion: widget.motion, size: 20, color: on ? C.text : (_hover ? C.text2 : C.faint)),
                    if (widget.badge)
                      Positioned(
                        top: 7,
                        right: 7,
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(color: widget.badgeColor, shape: BoxShape.circle, border: Border.all(color: kBackdrop, width: 1.2)),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
          ),
        ),
        ),
      ),
    );
  }
}

/// El nombre de un icono: sale de él, al instante. Lo que va tras dos espacios es su atajo.
class _RailTag extends StatelessWidget {
  const _RailTag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final parts = label.split('  ');
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
      duration: Mo.fast,
      curve: Mo.enter,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(R.pill),
          child: Align(alignment: Alignment.centerRight, widthFactor: .5 + v / 2, child: child),
        ),
      ),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        decoration: BoxDecoration(color: C.picked, borderRadius: BorderRadius.circular(R.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(parts.first, style: const TextStyle(fontSize: Fs.sm, height: 1.2, fontWeight: FontWeight.w600, color: C.text, decoration: TextDecoration.none)),
          if (parts.length > 1) ...[
            const SizedBox(width: 8),
            Text(parts.last, style: const TextStyle(fontSize: Fs.xs, height: 1.2, fontWeight: FontWeight.w500, color: C.text2, decoration: TextDecoration.none)),
          ],
        ]),
      ),
    );
  }
}

class ListsPanel extends StatefulWidget {
  const ListsPanel({super.key, this.onPicked});
  final VoidCallback? onPicked;

  @override
  State<ListsPanel> createState() => _ListsPanelState();
}

class _ListsPanelState extends State<ListsPanel> {
  final Set<String> _closed = {};
  String _tab = 'lists';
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

  Future<void> _renameFolder(BuildContext context, String path) async {
    final c = TextEditingController(text: path);
    final v = await showSqDialog<String>(
      context,
      width: 400,
      scroll: true,
      builder: (ctx) => SqAlert(
        title: tr('Rename folder', 'Renombrar carpeta'),
        extra: [Btn(tr('Remove folder', 'Quitar carpeta'), icon: Ic.folder, ghost: true, dense: true, onTap: () => Navigator.pop(ctx, ''))],
        actions: dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, c.text)),
        child: Field(controller: c, autofocus: true, hint: tr('Use / to nest', 'Usa / para anidar'), onSubmit: (v) => Navigator.pop(ctx, v)),
      ),
    );
    Future.delayed(Mo.slow + const Duration(milliseconds: 200), c.dispose);
    if (v == null) return;
    AppState.instance.renameFolder(path, v.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  void _toggle(String k) => setState(() => _closed.contains(k) ? _closed.remove(k) : _closed.add(k));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final nav = context.watch<Nav>();
    if (nav.dest == Dest.notes) return VaultPanel(onPicked: widget.onPicked);
    final lists = s.activeLists;
    final tags = s.allTags.where((t) => !t.contains('/')).toList();
    final cn = (_counts == null || _counts!.stale) ? (_counts = PanelCounts(s)) : _counts!;
    final doneToday = cn.doneToday;
    final touch = touchUI(context);

    void pick(VoidCallback f) {
      f();
      widget.onPicked?.call();
    }

    void dropTo(String? listId, String id) {
      final t = s.tasks[id];
      if (t == null) return;
      s.update(t, (t) {
        t.listId = listId;
        t.sectionId = null;
      }, label: tr('Move to list', 'Mover a lista'));
    }

    Widget row({
      required Widget lead,
      required String label,
      required bool on,
      required VoidCallback onTap,
      int depth = 0,
      int? count,
      bool? open,
      VoidCallback? onChevron,
      VoidCallback? onMenu,
      void Function(String)? onDrop,
      Set<int> pass = const {},
      bool last = true,
      TaskList? drag,
      String? folder,
    }) {
      final dragOn = drag != null && !drag.archived;
      final w0 = _PanelRow(
        lead: lead,
        label: label,
        on: on,
        depth: depth,
        pass: pass,
        last: last,
        count: count,
        open: open,
        onChevron: onChevron,
        onTap: () => pick(onTap),
        onMenu: onMenu,
        longPressMenu: !(dragOn && touch),
      );
      final w = dragOn ? ListDraggable(id: drag.id, label: label, lead: lead, onMenu: onMenu, child: w0) : w0;
      final takesLists = dragOn || folder != null;
      if (onDrop == null && !takesLists) return w;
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
        builder: (_, c, __) {
          final reorder = dragOn && c.isNotEmpty && c.first is ListDragData;
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: reorder ? null : BorderRadius.circular(9),
              border: reorder
                  ? const Border(top: BorderSide(color: C.lineStrong, width: 2))
                  : Border.all(color: c.isNotEmpty ? C.lineStrong : Colors.transparent),
            ),
            child: w,
          );
        },
      );
    }

    final hints = {
      'lists': tr('Folders to keep tasks by topic (Work, Home…). Drag a task onto one to move it.', 'Carpetas para guardar tareas por tema (Trabajo, Casa…). Arrastra una tarea encima para moverla.'),
      'filters': tr('Saved searches, for example "high priority in Work due this week".', 'Búsquedas guardadas: por ejemplo «prioridad alta de Trabajo que vence esta semana».'),
      'views': tr('Ready-made filters: tomorrow, next 7 days, all, notes, trash…', 'Filtros ya hechos: mañana, los próximos 7 días, todo, notas, papelera…'),
    };
    Widget sectionHead(String title, String key, {VoidCallback? onAdd}) => Padding(
          padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.lg + 2, Sp.xs + 2, Sp.xs),
          child: Row(children: [
            GestureDetector(
              onTap: () => _toggle(key),
              child: Tooltip(
                message: hints[key] ?? '',
                waitDuration: const Duration(milliseconds: 500),
                child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(title, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                  const SizedBox(width: 3),
                  AnimatedRotation(
                    turns: _closed.contains(key) ? -.25 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: const Icon(Ic.mExpandMoreRounded, size: 14, color: C.faint),
                  ),
                ]),
              ),
              ),
            ),
            const Spacer(),
            if (onAdd != null) IconBtn(Ic.plus, size: touch ? 40 : 24, iconSize: 13, tip: tr('New', 'Nueva'), onTap: onAdd),
          ]),
        );

    Widget section(String title, String key, {VoidCallback? onAdd}) => key != 'lists'
        ? sectionHead(title, key, onAdd: onAdd)
        : DragTarget<ListDragData>(
            onAcceptWithDetails: (d) => dropList(d.data.id),
            builder: (_, c, __) => DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: c.isNotEmpty ? C.lineStrong : Colors.transparent),
              ),
              child: sectionHead(title, key, onAdd: onAdd),
            ),
          );

    Widget dot(Color c) => Center(child: Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)));
    Widget listLead(TaskList l) => l.emoji.isEmpty ? dot(l.colorValue) : Glyph(l.emoji, color: l.colorValue, size: 15);

    final rows = <Widget>[];
    if (_tab == 'lists') {
      rows.add(row(
        lead: const Icon(Ic.inbox, size: 15, color: kMuted),
        label: tr('Inbox', 'Bandeja de entrada'),
        count: cn.inbox,
        on: nav.dest == Dest.tasks && nav.sel == const Sel.smart(SmartList.inbox),
        onTap: () => nav.select(const Sel.smart(SmartList.inbox)),
        onDrop: (id) => dropTo(null, id),
      ));
      rows.add(section(tr('Lists', 'Listas'), 'lists', onAdd: () => newListDialog(context)));
      final tree = <(int, Widget Function(Set<int>, bool))>[];
      Widget listRow(TaskList l, int depth, [Set<int> pass = const {}, bool last = true]) => row(
            depth: depth,
            pass: pass,
            last: last,
            lead: listLead(l),
            label: l.name,
            count: cn.list(l.id),
            on: nav.dest == Dest.tasks && nav.sel == Sel.list(l.id),
            onTap: () => nav.select(Sel.list(l.id)),
            onMenu: () => editListDialog(context, l),
            onDrop: (id) => dropTo(l.id, id),
            drag: l,
          );
      int folderCount(String path) =>
          lists.where((l) => l.folder == path || (l.folder ?? '').startsWith('$path/')).fold<int>(0, (a, l) => a + cn.list(l.id));
      void folderRows(String parent, int depth) {
        final prefix = parent.isEmpty ? '' : '$parent/';
        final subs = <String>{};
        for (final l in lists) {
          final f = l.folder ?? '';
          if (f.isEmpty || !f.startsWith(prefix) || f == parent) continue;
          subs.add(prefix + f.substring(prefix.length).split('/').first);
        }
        for (final path in subs.toList()..sort()) {
          final k = 'f:$path';
          final open = !_closed.contains(k);
          tree.add((depth, (p, la) => row(
            depth: depth,
            pass: p,
            last: la,
            lead: Icon(open ? Ic.folderOpen : Ic.folder, size: 16, color: kMuted),
            label: path.split('/').last,
            count: folderCount(path),
            folder: path,
            on: false,
            open: open,
            onChevron: () => _toggle(k),
            onTap: () => _toggle(k),
            onMenu: () => _renameFolder(context, path),
          )));
          if (open) {
            folderRows(path, depth + 1);
            for (final l in lists.where((l) => l.folder == path)) {
              tree.add((depth + 1, (p, la) => listRow(l, depth + 1, p, la)));
            }
          }
        }
      }

      if (!_closed.contains('lists')) {
        folderRows('', 0);
        for (final l in lists.where((l) => (l.folder ?? '').isEmpty)) {
          tree.add((0, (p, la) => listRow(l, 0, p, la)));
        }
        for (var i = 0; i < tree.length; i++) {
          final d = tree[i].$1;
          bool continues(int level) {
            for (var j = i + 1; j < tree.length; j++) {
              if (tree[j].$1 < level) return false;
              if (tree[j].$1 == level) return true;
            }
            return false;
          }

          rows.add(tree[i].$2({for (var l = 1; l < d; l++) if (continues(l)) l}, !continues(d)));
        }
      }
      rows.add(section(tr('Filters', 'Filtros'), 'filters', onAdd: () => filterDialog(context)));
      if (!_closed.contains('filters')) {
        for (final f in s.filterList) {
          rows.add(row(
            lead: const Icon(Ic.funnel, size: 15, color: kMuted),
            label: f.name,
            count: s.countFor(Sel.filter(f.id)),
            on: nav.dest == Dest.tasks && nav.sel == Sel.filter(f.id),
            onTap: () => nav.select(Sel.filter(f.id)),
            onMenu: () => filterDialog(context, f),
          ));
        }
        if (s.filters.isEmpty) {
          rows.add(Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 8, 4),
            child: GestureDetector(
              onTap: () => filterDialog(context),
              child: Text(tr('Create views with your own rules', 'Crea vistas con tus condiciones'), style: TextStyle(color: kFaint, fontSize: Fs.xs)),
            ),
          ));
        }
      }
      rows.add(section(tr('Views', 'Vistas'), 'views'));
      if (!_closed.contains('views')) {
        for (final sm in [SmartList.tomorrow, SmartList.week, SmartList.all, SmartList.notes, SmartList.wontDo, SmartList.trash].where((x) => !s.hiddenSmart.contains(x.name))) {
          rows.add(row(
            lead: Icon(smartIcons[sm], size: 15, color: kMuted),
            label: smartNames[sm]!,
            on: nav.dest == Dest.tasks && nav.sel == Sel.smart(sm),
            onTap: () => nav.select(Sel.smart(sm)),
          ));
        }
      }
      final archived = s.archivedLists;
      if (archived.isNotEmpty) {
        rows.add(section(tr('Archived', 'Archivadas'), 'archived'));
        if (!_closed.contains('archived')) {
          for (final l in archived) {
            rows.add(listRow(l, 0));
          }
        }
      }
    } else {
      if (tags.isEmpty) {
        rows.add(Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Text(tr('Type #tag when creating a task', 'Escribe #etiqueta al crear una tarea'), style: TextStyle(color: kFaint, fontSize: Fs.sm)),
        ));
      }
      for (final tag in tags) {
        rows.add(row(
          lead: dot(tagColor(tag)),
          label: tag,
          count: cn.tag(tag),
          on: nav.dest == Dest.tasks && nav.sel == Sel.tag(tag),
          onTap: () => nav.select(Sel.tag(tag)),
        ));
      }
    }

    return Container(
      color: Colors.transparent,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DragArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(
                child: SizedBox(
                  height: 28,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(tr('Tasks', 'Tareas'),
                        style: TextStyle(fontSize: Fs.lg + 1, fontWeight: FontWeight.w700, color: C.text, height: 1.3, letterSpacing: -.4, leadingDistribution: TextLeadingDistribution.even)),
                  ),
                ),
              ),
              IconBtn(Ic.plus, size: 28, iconSize: 15, tip: tr('New list', 'Nueva lista'), onTap: () => newListDialog(context)),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.md - 2),
          child: _PanelSearch(onTap: () => showCommandPalette(context)),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.md - 2),
          child: _PanelRow(
            lead: const Icon(Ic.plus, size: 15, color: kText),
            label: tr('New task', 'Nueva tarea'),
            on: false,
            onTap: () {
              widget.onPicked?.call();
              if (nav.dest != Dest.today && nav.dest != Dest.tasks) nav.go(Dest.today);
              WidgetsBinding.instance.addPostFrameCallback((_) => nav.quickAddFocus.requestFocus());
            },
            hint: 'N',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
          child: _PanelSwitch(value: _tab, onChanged: (v) => setState(() => _tab = v)),
        ),
        Expanded(
          child: EdgeFade(
            top: 6,
            bottom: 30,
            child: ListView(padding: const EdgeInsets.fromLTRB(10, 4, 10, 16), children: rows),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.md - 2),
          child: _PanelRow(
            lead: const Icon(Ic.circleCheck, size: 15, color: kMuted),
            label: tr('Done', 'Hechas'),
            on: nav.dest == Dest.tasks && nav.sel == const Sel.smart(SmartList.completed),
            onTap: () => pick(() => nav.select(const Sel.smart(SmartList.completed))),
            hint: doneToday > 0 ? tr('$doneToday today', '$doneToday hoy') : null,
          ),
        ),
        const _StatusLine(),
      ]),
    );
  }
}

class _PanelSearch extends StatefulWidget {
  const _PanelSearch({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_PanelSearch> createState() => _PanelSearchState();
}

class _PanelSearchState extends State<_PanelSearch> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: Sp.md - 2),
            decoration: BoxDecoration(
              color: _h ? C.hover : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(children: [
              Icon(Ic.search, size: 15, color: kMuted),
              SizedBox(width: 10),
              Expanded(child: Text(tr('Search', 'Buscar'), style: TextStyle(color: kMuted, fontSize: Fs.sm, fontWeight: FontWeight.w500))),
              Text('Ctrl K', style: TextStyle(color: C.faint, fontSize: Fs.xs, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
          ),
        ),
      );
}

class _PanelSwitch extends StatelessWidget {
  const _PanelSwitch({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = [('lists', tr('Lists', 'Listas')), ('tags', tr('Tags', 'Etiquetas'))];
    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: .45), borderRadius: BorderRadius.circular(R.pill)),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / items.length;
        final idx = items.indexWhere((e) => e.$1 == value);
        return Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 260),
            curve: Mo.enter,
            left: idx * w,
            width: w,
            top: 0,
            bottom: 0,
            child: Container(decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(R.pill))),
          ),
          Row(children: [
            for (final (k, label) in items)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(k),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 160),
                        style: TextStyle(
                          fontFamily: appFont,
                          fontSize: Fs.sm,
                          fontWeight: FontWeight.w500,
                          color: k == value ? Colors.white : kMuted,
                        ),
                        child: Text(label),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

class _PanelRow extends StatefulWidget {
  const _PanelRow({
    required this.lead,
    required this.label,
    required this.on,
    required this.onTap,
    this.depth = 0,
    this.count,
    this.open,
    this.onChevron,
    this.onMenu,
    this.hint,
    this.pass = const {},
    this.last = true,
    this.longPressMenu = true,
  });
  final Widget lead;
  final String label;
  final bool on;
  final VoidCallback onTap;
  final int depth;

  final Set<int> pass;
  final bool last;
  final int? count;
  final bool? open;
  final VoidCallback? onChevron;
  final VoidCallback? onMenu;
  final String? hint;

  final bool longPressMenu;

  static const double rowH = 34;
  static const double padL = 6;
  static const double chevronW = 16;
  static const double iconW = 20;
  static const double indent = 22;

  @override
  State<_PanelRow> createState() => _PanelRowState();
}

class _PanelRowState extends State<_PanelRow> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    const lineX = _PanelRow.padL + _PanelRow.chevronW + _PanelRow.iconW / 2;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTap: widget.onMenu,
        onLongPress: widget.longPressMenu ? widget.onMenu : null,
        child: SizedBox(
          height: touchUI(context) ? 40 : _PanelRow.rowH,
          child: Stack(children: [
            if (widget.depth > 0)
              Positioned.fill(
                child: CustomPaint(
                  painter: _ElbowPainter(
                    depth: widget.depth,
                    pass: widget.pass,
                    last: widget.last,
                    x0: lineX,
                    endX: widget.depth * _PanelRow.indent + _PanelRow.padL + (widget.open == null ? _PanelRow.chevronW - 3 : 1),
                    lit: on,
                  ),
                ),
              ),
            Positioned.fill(
              left: widget.depth * _PanelRow.indent,
              child: AnimatedContainer(
                duration: Mo.fast,
                padding: const EdgeInsets.only(left: _PanelRow.padL, right: 10),
                decoration: BoxDecoration(
                  color: on ? C.active : (_h ? C.hover : Colors.transparent),
                  borderRadius: BorderRadius.circular(R.sm),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  SizedBox(
                    width: _PanelRow.chevronW,
                    child: widget.open == null
                        ? null
                        : GestureDetector(
                            onTap: widget.onChevron,
                            child: AnimatedRotation(
                              turns: widget.open! ? 0 : -.25,
                              duration: const Duration(milliseconds: 160),
                              child: const Icon(Ic.mExpandMoreRounded, size: 13, color: C.faint),
                            ),
                          ),
                  ),
                  SizedBox(width: _PanelRow.iconW, child: Center(child: widget.lead)),
                  const SizedBox(width: 9),
                  Expanded(
                    child: FitText(widget.label,
                        minScale: .85,
                        style: TextStyle(
                          fontSize: Fs.sm,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                          color: on || _h ? C.text : C.text2,
                        )),
                  ),
                  if (widget.hint != null) ...[const SizedBox(width: Sp.sm), Text(widget.hint!, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]))],
                  if (widget.count != null && widget.count! > 0)
                    SizedBox(
                      width: 24,
                      child: Text('${widget.count}',
                          textAlign: TextAlign.end,
                          style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: on ? C.text2 : C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ElbowPainter extends CustomPainter {
  _ElbowPainter({required this.depth, required this.pass, required this.last, required this.x0, required this.endX, this.lit = false});
  final int depth;
  final Set<int> pass;
  final bool last;
  final double x0, endX;
  final bool lit;

  double _x(int level) => x0 + (level - 1) * _PanelRow.indent;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()
      ..color = const Color(0x24FFFFFF)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final mid = size.height / 2;
    for (final l in pass) {
      canvas.drawLine(Offset(_x(l), 0), Offset(_x(l), size.height), base);
    }
    final lx = _x(depth);
    const r = 6.0;
    if (!last) canvas.drawLine(Offset(lx, mid - r), Offset(lx, size.height), base);
    final elbow = lit
        ? (Paint()
          ..color = const Color(0x66FFFFFF)
          ..strokeWidth = 1.4
          ..style = PaintingStyle.stroke)
        : base;
    canvas.drawPath(
      Path()
        ..moveTo(lx, 0)
        ..lineTo(lx, mid - r)
        ..quadraticBezierTo(lx, mid, lx + r, mid)
        ..lineTo(endX, mid),
      elbow,
    );
  }

  @override
  bool shouldRepaint(_ElbowPainter o) => o.depth != depth || o.last != last || o.lit != lit || !setEquals(o.pass, pass) || o.endX != endX || o.x0 != x0;
}

class _StatusLine extends StatelessWidget {
  const _StatusLine();

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final nav = Nav.instance;
    final started = f.running || f.elapsed > 0;
    final secs = f.stopwatch ? f.elapsed : f.remaining;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md - 2 + _PanelRow.padL + _PanelRow.chevronW + _PanelRow.iconW / 2 - 2, 6, 14, 16),
      child: Row(children: [
        AnimatedContainer(
          duration: springMs,
          width: 4,
          height: started ? 22 : 12,
          decoration: BoxDecoration(
            color: f.running ? C.green : Colors.white.withValues(alpha: .2),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: _PanelRow.iconW / 2 - 2 + 10),
        if (started)
          GestureDetector(
            onTap: () => nav.go(Dest.focus),
            child: Text(
              '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}',
              style: TextStyle(fontSize: Fs.sm, color: C.text2, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          )
        else
          Flexible(child: Text(tr('Ready to focus', 'Listo para concentrarte'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint))),
      ]),
    );
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = EdgeInsets.zero, this.radius = 24});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Padding(padding: padding, child: child);
}
