import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart';
import '../ui/kit.dart';
import 'nav.dart';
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

List<SmartList> panelViews(AppState s) => [
      SmartList.tomorrow,
      SmartList.week,
      SmartList.all,
      SmartList.notes,
      SmartList.wontDo,
      SmartList.trash,
    ];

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
