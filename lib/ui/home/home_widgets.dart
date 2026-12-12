part of 'home_view.dart';

const _maxLinks = 8;

List<Map<String, dynamic>> _defaultLinks() {
  final s = AppState.instance;
  return [
    for (final d in [Dest.today, Dest.calendar, Dest.notes, Dest.study, Dest.board, Dest.habits]) {'t': 'dest', 'id': d.name},
    for (final l in s.activeLists.take(2)) {'t': 'list', 'id': l.id},
  ].take(_maxLinks).toList();
}

Future<void> _addLink(BuildContext context) async {
  final l = await _pickLink(context);
  if (l == null) return;
  final cur = [for (final x in Vault.instance.homeLinks ?? _defaultLinks()) if (_linkTile(x) != null) x];
  if (cur.any((x) => x['t'] == l['t'] && x['id'] == l['id'])) return;
  if (cur.length >= _maxLinks) {
    if (context.mounted) toast(context, tr('8 shortcuts max: remove one first', 'Máximo 8 accesos: quita uno primero'));
    return;
  }
  Vault.instance.saveHomeLinks([...cur, l]);
}

Future<void> _removeLink(BuildContext context) async {
  final all = Vault.instance.homeLinks ?? _defaultLinks();
  final shown = [for (final x in all) if (_linkTile(x) != null) x].take(_maxLinks).toList();
  if (shown.isEmpty) return;
  final r = await showSqDialog<Map<String, dynamic>>(
    context,
    width: 380,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Remove shortcut', 'Quitar acceso'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: kText)),
        const SizedBox(height: Sp.md),
        for (final x in shown)
          _PickRow(icon: _linkTile(x)!.$1, label: _linkTile(x)!.$2, onTap: () => Navigator.pop(ctx, x)),
      ]),
    ),
  );
  if (r == null) return;
  Vault.instance.saveHomeLinks([for (final x in all) if (!(x['t'] == r['t'] && x['id'] == r['id'])) x]);
}

Color _linkColor(Map link) {
  final id = link['id'] as String?;
  return switch (link['t']) {
    'dest' => switch (id) {
        'today' => C.amber,
        'calendar' => C.red,
        'notes' => C.blue,
        'study' => C.teal,
        'board' => C.rose,
        'habits' => C.sand,
        'focus' => C.green,
        'stats' => C.violet,
        _ => C.slate,
      },
    'list' => Color(AppState.instance.lists[id]?.color ?? C.slate.toARGB32()),
    'subject' => Color(Vault.instance.subjects[id]?.color ?? C.teal.toARGB32()),
    'note' => C.blue,
    _ => C.slate,
  };
}

(IconData, String, String)? _linkTile(Map link) {
  if (link['t'] == 'dest' && !destOn(Dest.values.firstWhere((d) => d.name == link['id'], orElse: () => Dest.today))) return null;
  final info = linkInfo(link);
  if (info == null) return null;
  final s = AppState.instance;
  final v = Vault.instance;
  final id = link['id'] as String?;
  final today = dateOnly(DateTime.now());
  switch (link['t']) {
    case 'dest':
      final sub = switch (id) {
        'today' => () {
            final n = s.tasks.values.where((t) => t.isOpen && !t.isNote && t.parentId == null && t.due != null && !dateOnly(t.due!).isAfter(today)).length;
            return n == 0 ? tr('All caught up', 'Al día') : tr('$n for today', '$n para hoy');
          }(),
        'calendar' => () {
            final end = addDays(today, 8 - today.weekday);
            final n = s.tasks.values.where((t) => t.isOpen && !t.isNote && t.parentId == null && t.due != null && !dateOnly(t.due!).isBefore(today) && dateOnly(t.due!).isBefore(end)).length;
            return n == 0 ? tr('Free week', 'Semana libre') : tr('$n this week', '$n esta semana');
          }(),
        'notes' => tr('${v.notes.length} notes', '${v.notes.length} notas'),
        'study' => tr('${v.subjects.length} subjects', '${v.subjects.length} asignaturas'),
        'board' => '${v.boards.length} ${v.boards.length == 1 ? tr('sketch', 'lienzo') : tr('sketches', 'lienzos')}',
        'habits' => () {
            final now = DateTime.now();
            final hs = s.habits.values.where((h) => !h.archived && h.scheduledOn(now)).toList();
            return hs.isEmpty ? tr('Nothing today', 'Nada hoy') : tr('${hs.where((h) => h.doneOn(now)).length} / ${hs.length} today', '${hs.where((h) => h.doneOn(now)).length} / ${hs.length} hoy');
          }(),
        _ => tr('Section', 'Apartado'),
      };
      return (info.$1, info.$2, sub);
    case 'subject':
      return (info.$1, info.$2, tr('Subject', 'Asignatura'));
    case 'list':
      final n = s.tasks.values.where((t) => t.isOpen && t.listId == id).length;
      return (info.$1, info.$2, n == 0 ? tr('All caught up', 'Al día') : tr('$n open', '$n abiertas'));
    case 'note':
      return (info.$1, info.$2, tr('Note', 'Nota'));
    case 'task':
      return (info.$1, info.$2, tr('Task', 'Tarea'));
  }
  return null;
}

class _Links extends StatefulWidget {
  const _Links();
  @override
  State<_Links> createState() => _LinksState();
}

class _LinksState extends State<_Links> {
  static const _h = 58.0, _gap = 10.0;
  final _area = GlobalKey();

  int? _from, _to;

  List<Map<String, dynamic>> get _links => Vault.instance.homeLinks ?? _defaultLinks();

  void _save(List<Map<String, dynamic>> l) {
    final hidden = [for (final x in _links) if (_linkTile(x) == null && linkInfo(x) != null) x];
    Vault.instance.saveHomeLinks([...l, ...hidden]);
  }

  void _hover(Offset topLeft, double w, int cols, int n) {
    final box = _area.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final p = box.globalToLocal(topLeft) + Offset(w / 2, _h / 2);
    final col = (p.dx / (w + _gap)).floor().clamp(0, cols - 1);
    final row = max(0, (p.dy / (_h + _gap)).floor());
    final to = (row * cols + col).clamp(0, n - 1);
    if (to != _to) setState(() => _to = to);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<Vault>();
    context.watch<AppState>();
    final all = _links;
    final items = [for (final l in all) if (_linkTile(l) != null) l].take(_maxLinks).toList();
    final n = items.length;
    final order = List<int>.generate(n, (i) => i);
    if (_from != null && _to != null) {
      order.remove(_from!);
      order.insert(_to!, _from!);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 4),
      LayoutBuilder(builder: (context, c) {
        final cols = max(2, min(4, ((c.maxWidth + _gap) / 190).floor()));
        final w = (c.maxWidth - _gap * (cols - 1)) / cols;
        Offset at(int slot) => Offset((slot % cols) * (w + _gap), (slot ~/ cols) * (_h + _gap));
        final rows = max(1, (n / cols).ceil());
        return DragTarget<int>(
          onWillAcceptWithDetails: (_) => true,
          onMove: (d) => _hover(d.offset, w, cols, n),
          onAcceptWithDetails: (_) {
            final from = _from, to = _to;
            setState(() => _from = _to = null);
            if (from == null || to == null || from == to) return;
            final l = [...items];
            final x = l.removeAt(from);
            l.insert(to, x);
            _save(l);
          },
          builder: (_, __, ___) => SizedBox(
            key: _area,
            height: rows * (_h + _gap) - _gap,
            child: Stack(clipBehavior: Clip.none, children: [
              for (var slot = 0; slot < n; slot++)
                AnimatedPositioned(
                  key: ValueKey('${items[order[slot]]['t']}:${items[order[slot]]['id']}'),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: at(slot).dx,
                  top: at(slot).dy,
                  width: w,
                  height: _h,
                  child: _dragOf<int>(
                    context,
                    data: order[slot],
                    onDragStarted: () => setState(() => _from = _to = order[slot]),
                    onDraggableCanceled: (_, __) => setState(() => _from = _to = null),
                    feedback: Material(color: Colors.transparent, child: SizedBox(width: w, height: _h, child: _LinkTile(link: items[order[slot]], lifted: true))),
                    childWhenDragging: const _Hole(),
                    child: _LinkTile(
                      link: items[order[slot]],
                      onRemove: () => _save([...items]..removeAt(order[slot])),
                    ),
                  ),
                ),
              if (n == 0)
                Positioned(left: 0, top: 0, width: w, height: _h, child: NewTile(label: tr('Add shortcut', 'Añadir acceso'), onTap: () => _addLink(context), compact: true)),
            ]),
          ),
        );
      }),
    ]);
  }
}

class _Hole extends StatelessWidget {
  const _Hole();
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _HolePainter(),
        child: const SizedBox.expand(),
      );
}

class _HolePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), const Radius.circular(R.md));
    canvas.drawRRect(rr, Paint()..color = C.lineSoft);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = C.lineStrong;
    for (final m in (Path()..addRRect(rr)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_HolePainter o) => false;
}

class _LinkTile extends StatefulWidget {
  const _LinkTile({required this.link, this.onRemove, this.lifted = false});
  final Map<String, dynamic> link;
  final VoidCallback? onRemove;
  final bool lifted;
  @override
  State<_LinkTile> createState() => _LinkTileState();
}

class _LinkTileState extends State<_LinkTile> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final info = _linkTile(widget.link);
    if (info == null) return const SizedBox.shrink();
    final (icon, label, sub) = info;
    final on = _h || widget.lifted;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openLink(context, widget.link),
        onSecondaryTapUp: widget.onRemove == null
            ? null
            : (d) async {
                final r = await menuAt<String>(context, d.globalPosition, [MenuOpt('remove', tr('Remove from Shortcuts', 'Quitar de Accesos'), icon: Ic.x, danger: true)]);
                if (r == 'remove') widget.onRemove!();
              },
        child: AnimatedContainer(
          duration: Mo.fast,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? Color.alphaBlend(C.hover, _box) : _box,
            borderRadius: BorderRadius.circular(R.md),
            border: Border.all(color: on ? C.lineStrong : _boxLine),
            boxShadow: widget.lifted ? Sh.lifted : kDepth,
          ),
          child: Row(children: [
            SizedBox(width: 22, child: Icon(icon, size: 18, color: _linkColor(widget.link))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                FitText(label, style: const TextStyle(color: kText, fontSize: Fs.md, fontWeight: FontWeight.w400)),
                const SizedBox(height: 2),
                FitText(sub, minScale: .7, style: const TextStyle(color: _faint, fontSize: Fs.xs, fontWeight: FontWeight.w400)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Agenda extends StatelessWidget {
  const _Agenda({required this.byDay, required this.onDay});
  final Map<DateTime, List<Task>> byDay;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final rows = <Widget>[];
    final free = <DateTime>[];
    final overdue = [
      for (final e in byDay.entries)
        if (e.key.isBefore(today)) ...e.value.where((t) => t.isOpen),
    ];
    final f = DateFormat('EEE d', Lang.code);

    Widget head(String a, String b, {VoidCallback? onTap}) => Padding(
          padding: EdgeInsets.only(top: rows.isEmpty ? 0 : 18, bottom: 6),
          child: GestureDetector(
            onTap: onTap,
            child: Text.rich(TextSpan(children: [
              TextSpan(text: a, style: const TextStyle(color: kText, fontWeight: FontWeight.w600)),
              TextSpan(text: '  $b', style: const TextStyle(color: _faint, fontWeight: FontWeight.w400)),
            ]), style: const TextStyle(fontSize: Fs.sm)),
          ),
        );

    void flushFree() {
      if (free.isEmpty) return;
      rows.add(Padding(
        padding: EdgeInsets.only(top: rows.isEmpty ? 0 : 18),
        child: Text(
          free.length == 1
              ? tr('${toBeginningOfSentenceCase(f.format(free.first).replaceAll('.', ''))} · free', '${toBeginningOfSentenceCase(f.format(free.first).replaceAll('.', ''))} · libre')
              : tr('${toBeginningOfSentenceCase(f.format(free.first).replaceAll('.', ''))} to ${f.format(free.last).replaceAll('.', '')} · free', '${toBeginningOfSentenceCase(f.format(free.first).replaceAll('.', ''))} a ${f.format(free.last).replaceAll('.', '')} · libres'),
          style: const TextStyle(color: _faint, fontSize: Fs.sm, fontWeight: FontWeight.w400),
        ),
      ));
      free.clear();
    }

    for (var i = 0; i < 7; i++) {
      final d = addDays(today, i);
      final ts = [if (i == 0) ...overdue, ...(byDay[d] ?? const <Task>[])]
        ..sort((x, y) {
          if (x.shownOpen != y.shownOpen) return x.shownOpen ? -1 : 1;
          return x.due!.compareTo(y.due!);
        });
      if (ts.isEmpty && i > 0) {
        free.add(d);
        continue;
      }
      flushFree();
      final cap = i == 0 ? 6 : 3;
      rows.add(head(
        i == 0 ? tr('Today', 'Hoy') : (i == 1 ? tr('Tomorrow', 'Mañana') : toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(d))),
        i < 2 ? f.format(d).replaceAll('.', '') : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d).replaceAll('.', ''),
        onTap: () => onDay(d),
      ));
      if (ts.isEmpty) {
        rows.add(Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text(tr('Nothing for today.', 'Nada para hoy.'), style: TextStyle(color: _faint, fontSize: Fs.sm)),
        ));
      }
      for (final t in ts.take(cap)) {
        rows.add(_AgendaRow(t: t, today: today));
      }
      if (ts.length > cap) {
        rows.add(Align(alignment: Alignment.centerLeft, child: _TextBtn(label: tr('${ts.length - cap} more', '${ts.length - cap} más'), onTap: () => onDay(d))));
      }
    }
    flushFree();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _AgendaRow extends StatefulWidget {
  const _AgendaRow({required this.t, required this.today});
  final Task t;
  final DateTime today;
  @override
  State<_AgendaRow> createState() => _AgendaRowState();
}

class _AgendaRowState extends State<_AgendaRow> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final touch = touchUI(context);
    final late = t.isOpen && (dateOnly(t.due!).isBefore(widget.today) || t.isOverdue(DateTime.now()));
    final ago = calDays(dateOnly(t.due!), widget.today);
    final when = dateOnly(t.due!).isBefore(widget.today)
        ? (ago <= 1 ? tr('Yesterday', 'Ayer') : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!).replaceAll('.', ''))
        : (t.hasTime ? fmtTime(t.due!) : '');
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openTask(context, t),
        child: AnimatedContainer(
          duration: Mo.fast,
          height: touch ? 42 : 34,
          padding: const EdgeInsets.only(left: 8, right: 4),
          decoration: BoxDecoration(color: _h ? _box : Colors.transparent, borderRadius: BorderRadius.circular(R.sm)),
          child: Row(children: [
            SizedBox(
              width: 52,
              child: Text(when,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w400, color: late ? C.red : _faint, fontFeatures: const [ui.FontFeature.tabularFigures()])),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.isOpen ? kText : _faint,
                    fontSize: Fs.md,
                    fontWeight: FontWeight.w400,
                    decoration: t.isOpen ? null : TextDecoration.lineThrough,
                    decorationColor: _faint,
                  )),
            ),
            AnimatedOpacity(
              opacity: _h || touch ? 1 : 0,
              duration: Mo.fast,
              child: IconBtn(t.isOpen ? Ic.check : Ic.rotateCcw, tip: t.isOpen ? tr('Complete', 'Completar') : tr('Reopen', 'Reabrir'), size: touch ? 40 : 26, iconSize: 14, onTap: () => AppState.instance.toggle(t)),
            ),
          ]),
        ),
      ),
    );
  }
}
