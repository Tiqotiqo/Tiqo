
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
import 'shell.dart';
import 'sidebar.dart';
import 'theme.dart';
import 'icons.dart';
import '../ui/kit.dart';
import '../ui/notes/notes_view.dart';
import '../ui/glyph.dart';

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

const _groups = [
  [
    _RailItem(Dest.home, Ic.house, IcF.house, 'Inicio', motion: IconMotion.lift),
    _RailItem(Dest.today, Ic.sun, IcF.sun, 'Hoy', motion: IconMotion.spin),
    _RailItem(Dest.upcoming, Ic.calendarRange, IcF.calendarRange, 'Próximos', motion: IconMotion.lift),
    _RailItem(Dest.calendar, Ic.calendar, IcF.calendar, 'Calendario', motion: IconMotion.swing),
    _RailItem(Dest.tasks, Ic.squareCheckBig, IcF.squareCheckBig, 'Tareas', sel: Sel.smart(SmartList.all)),
  ],
  [
    _RailItem(Dest.notes, Ic.notebook, IcF.notebook, 'Bóveda', motion: IconMotion.tilt),
    _RailItem(Dest.canvas, Ic.pencilLine, IcF.pencilLine, 'Lienzo', motion: IconMotion.tilt),
    _RailItem(Dest.board, Ic.board, IcF.board, 'Canvas', motion: IconMotion.pop),
    _RailItem(Dest.study, Ic.student, IcF.student, 'Estudios', motion: IconMotion.lift),
    _RailItem(Dest.files, Ic.file, IcF.file, 'Archivos', motion: IconMotion.lift),
  ],
  [
    _RailItem(Dest.habits, Ic.flame, IcF.flame, 'Hábitos', motion: IconMotion.rise),
    _RailItem(Dest.focus, Ic.timer, IcF.timer, 'Focus', motion: IconMotion.swing),
    _RailItem(Dest.matrix, Ic.squaresFour, IcF.squaresFour, 'Matriz'),
    _RailItem(Dest.countdowns, Ic.hourglass, IcF.hourglass, 'Cuentas atrás', motion: IconMotion.spin),
  ],
];

const _bottom = [
  _RailItem(Dest.stats, Ic.chartColumn, IcF.chartColumn, 'Estadísticas', motion: IconMotion.rise),
];

class Rail extends StatelessWidget {
  const Rail({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final s = context.watch<AppState>();
    final f = context.watch<FocusController>();

    Widget btn(_RailItem it) {
      final on = nav.dest == it.dest;
      final badge = switch (it.dest) {
        Dest.today => s.countFor(const Sel.smart(SmartList.today)) > 0,
        Dest.habits => s.habits.values.any((h) => !h.archived && h.scheduledOn(DateTime.now()) && !h.doneOn(DateTime.now())),
        Dest.focus => f.running,
        _ => false,
      };
      return _RailButton(
        icon: it.icon,
        iconOn: it.iconOn,
        label: it.label,
        on: on,
        badge: badge,
        badgeColor: it.dest == Dest.focus ? C.green : C.amber,
        motion: it.motion,
        onTap: () => it.sel != null ? nav.select(it.sel!) : nav.go(it.dest),
      );
    }

    Widget sep() => const SizedBox(height: Sp.md);

    final flat = s.setting('frame', 'cards') == 'flat' && !context.watch<Wallpaper>().active;
    return Container(
      width: 64,
      color: flat ? C.s3 : kBackdrop,
      child: Column(children: [
        const DragArea(child: SizedBox(height: 17, width: double.infinity)),
        _RailButton(icon: Ic.search, label: 'Buscar  Ctrl K', on: false, motion: IconMotion.tilt, onTap: () => showCommandPalette(context)),
        sep(),
        Expanded(
          child: ScrollConfiguration(
            behavior: const ScrollBehavior().copyWith(scrollbars: false),
            child: SingleChildScrollView(
              child: Column(children: [
                for (var g = 0; g < _groups.length; g++) ...[
                  if (g > 0) sep(),
                  for (final it in _groups[g]) btn(it),
                ],
              ]),
            ),
          ),
        ),
        for (final it in _bottom) btn(it),
        sep(),
        _RailButton(icon: Ic.settings, iconOn: IcF.settings, label: 'Ajustes', motion: IconMotion.spin, on: nav.dest == Dest.settings || nav.dest == Dest.personalize, onTap: () => nav.go(Dest.settings)),
        const SizedBox(height: Sp.md),
      ]),
    );
  }
}

class _RailButton extends StatefulWidget {
  const _RailButton({required this.icon, this.iconOn, required this.label, required this.on, required this.onTap, this.badge = false, this.badgeColor, this.motion = IconMotion.pop});
  final IconData icon;
  final IconData? iconOn;
  final String label;
  final bool on;
  final bool badge;
  final Color? badgeColor;
  final VoidCallback onTap;
  final IconMotion motion;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    return Tooltip(
      message: widget.label,
      preferBelow: false,
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: SizedBox(
            width: 64,
            height: 42,
            child: Center(
              child: AnimatedScale(
                scale: _down ? .94 : 1,
                duration: const Duration(milliseconds: 110),
                curve: Curves.easeOut,
                child: AnimatedContainer(
                  duration: Mo.fast,
                  curve: Mo.ease,
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: on ? C.s6 : (_hover ? const Color(0x0DFFFFFF) : Colors.transparent),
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

  Future<void> _renameFolder(BuildContext context, String path) async {
    final c = TextEditingController(text: path);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renombrar carpeta'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Usa / para anidar'), onSubmitted: (v) => Navigator.pop(ctx, v)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Quitar carpeta')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Guardar')),
        ],
      ),
    );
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
    final doneToday = s.tasks.values.where((t) => t.isDone && t.completedAt != null && dateOnly(t.completedAt!) == dateOnly(DateTime.now())).length;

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
      }, label: 'Mover a lista');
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
    }) {
      final w = _PanelRow(
        lead: lead,
        label: label,
        on: on,
        depth: depth,
        count: count,
        open: open,
        onChevron: onChevron,
        onTap: () => pick(onTap),
        onMenu: onMenu,
      );
      if (onDrop == null) return w;
      return DragTarget<String>(
        onAcceptWithDetails: (d) => onDrop(d.data),
        builder: (_, c, __) => AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: c.isNotEmpty ? C.lineStrong : Colors.transparent),
          ),
          child: w,
        ),
      );
    }

    Widget section(String title, String key, {VoidCallback? onAdd}) => Padding(
          padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.lg + 2, Sp.xs + 2, Sp.xs),
          child: Row(children: [
            GestureDetector(
              onTap: () => _toggle(key),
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
            const Spacer(),
            if (onAdd != null) IconBtn(Ic.plus, size: 24, iconSize: 13, tip: 'Nueva', onTap: onAdd),
          ]),
        );

    Widget dot(Color c) => Center(child: Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)));
    Widget listLead(TaskList l) => l.emoji.isEmpty ? dot(l.colorValue) : Glyph(l.emoji, color: l.colorValue, size: 15);

    final rows = <Widget>[];
    if (_tab == 'lists') {
      rows.add(row(
        lead: const Icon(Ic.inbox, size: 15, color: kMuted),
        label: 'Bandeja de entrada',
        count: s.countFor(const Sel.smart(SmartList.inbox)),
        on: nav.dest == Dest.tasks && nav.sel == const Sel.smart(SmartList.inbox),
        onTap: () => nav.select(const Sel.smart(SmartList.inbox)),
        onDrop: (id) => dropTo(null, id),
      ));
      rows.add(section('Listas', 'lists', onAdd: () => newListDialog(context)));
      Widget listRow(TaskList l, int depth) => row(
            depth: depth,
            lead: listLead(l),
            label: l.name,
            count: s.countFor(Sel.list(l.id)),
            on: nav.dest == Dest.tasks && nav.sel == Sel.list(l.id),
            onTap: () => nav.select(Sel.list(l.id)),
            onMenu: () => editListDialog(context, l),
            onDrop: (id) => dropTo(l.id, id),
          );
      int folderCount(String path) =>
          lists.where((l) => l.folder == path || (l.folder ?? '').startsWith('$path/')).fold<int>(0, (a, l) => a + s.countFor(Sel.list(l.id)));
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
          rows.add(row(
            depth: depth,
            lead: Icon(open ? Ic.folderOpen : Ic.folder, size: 16, color: kMuted),
            label: path.split('/').last,
            count: folderCount(path),
            on: false,
            open: open,
            onChevron: () => _toggle(k),
            onTap: () => _toggle(k),
            onMenu: () => _renameFolder(context, path),
          ));
          if (open) {
            folderRows(path, depth + 1);
            for (final l in lists.where((l) => l.folder == path)) {
              rows.add(listRow(l, depth + 1));
            }
          }
        }
      }

      if (!_closed.contains('lists')) {
        folderRows('', 0);
        for (final l in lists.where((l) => (l.folder ?? '').isEmpty)) {
          rows.add(listRow(l, 0));
        }
      }
      rows.add(section('Filtros', 'filters', onAdd: () => filterDialog(context)));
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
              child: const Text('Crea vistas con tus condiciones', style: TextStyle(color: kFaint, fontSize: 12.5)),
            ),
          ));
        }
      }
      rows.add(section('Vistas', 'views'));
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
        rows.add(section('Archivadas', 'archived'));
        if (!_closed.contains('archived')) {
          for (final l in archived) {
            rows.add(listRow(l, 0));
          }
        }
      }
    } else {
      if (tags.isEmpty) {
        rows.add(const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Text('Escribe #etiqueta al crear una tarea', style: TextStyle(color: kFaint, fontSize: 13)),
        ));
      }
      for (final tag in tags) {
        rows.add(row(
          lead: dot(tagColor(tag)),
          label: tag,
          count: s.countFor(Sel.tag(tag)),
          on: nav.dest == Dest.tasks && nav.sel == Sel.tag(tag),
          onTap: () => nav.select(Sel.tag(tag)),
        ));
      }
    }

    return Container(
      color: Colors.transparent, // el color lo pone el CardFrame del armazón (sólido o cristal)
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DragArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              const Expanded(
                child: SizedBox(
                  height: 28,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Tiqo',
                        style: TextStyle(fontFamily: 'Inter', fontSize: Fs.lg + 1, fontWeight: FontWeight.w700, color: C.text, height: 1.3, letterSpacing: -.4, leadingDistribution: TextLeadingDistribution.even)),
                  ),
                ),
              ),
              IconBtn(Ic.plus, size: 28, iconSize: 15, tip: 'Nueva lista', onTap: () => newListDialog(context)),
              IconBtn(Ic.panelLeftClose, size: 28, iconSize: 15, tip: 'Ocultar panel', onTap: nav.toggleSidebar),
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
            label: 'Nueva tarea',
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
            label: 'Hechas',
            on: nav.dest == Dest.tasks && nav.sel == const Sel.smart(SmartList.completed),
            onTap: () => pick(() => nav.select(const Sel.smart(SmartList.completed))),
            hint: doneToday > 0 ? '$doneToday hoy' : null,
          ),
        ),
        const _StatusLine(),
      ]),
    );
  }
}
