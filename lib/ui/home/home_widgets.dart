part of 'home_view.dart';

class _Clock extends StatefulWidget {
  const _Clock();
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late DateTime _now = DateTime.now();
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 5), (_) {
      final n = DateTime.now();
      if (mounted && n.minute != _now.minute) setState(() => _now = n);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final day = (_now.hour * 60 + _now.minute) / (24 * 60);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          DateFormat('HH:mm').format(_now),
          style: const TextStyle(
            color: kText,
            fontSize: 52,
            height: 1,
            fontWeight: FontWeight.w500,
            letterSpacing: -2.4,
            fontFeatures: [ui.FontFeature.tabularFigures()],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text(
        toBeginningOfSentenceCase(DateFormat("EEEE, d 'de' MMMM", 'es').format(_now)),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _muted, fontSize: Fs.md, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 14),
      Tooltip(
        message: '${(day * 100).round()} % del día',
        child: SizedBox(
          height: 2,
          child: LayoutBuilder(
            builder: (_, c) => Stack(children: [
              Container(width: c.maxWidth, color: C.s5),
              Container(width: c.maxWidth * day, color: C.text2),
            ]),
          ),
        ),
      ),
    ]);
  }
}

List<Map<String, dynamic>> _defaultLinks() {
  final v = Vault.instance;
  final s = AppState.instance;
  return [
    for (final d in [Dest.today, Dest.calendar, Dest.notes, Dest.study, Dest.board, Dest.habits]) {'t': 'dest', 'id': d.name},
    for (final x in v.subjects.values.take(3)) {'t': 'subject', 'id': x.id},
    for (final l in s.activeLists.take(3)) {'t': 'list', 'id': l.id},
  ];
}

(IconData, String, String)? _linkTile(Map link) {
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
            final n = s.tasks.values.where((t) => t.isOpen && !t.isNote && t.due != null && !dateOnly(t.due!).isAfter(today)).length;
            return n == 0 ? 'Al día' : '$n para hoy';
          }(),
        'calendar' => () {
            final end = today.add(const Duration(days: 7));
            final n = s.tasks.values.where((t) => t.isOpen && !t.isNote && t.due != null && !dateOnly(t.due!).isBefore(today) && dateOnly(t.due!).isBefore(end)).length;
            return n == 0 ? 'Semana libre' : '$n esta semana';
          }(),
        'notes' => '${v.notes.length} notas',
        'study' => '${v.subjects.length} asignaturas',
        'board' => '${v.boards.length} ${v.boards.length == 1 ? 'lienzo' : 'lienzos'}',
        'habits' => () {
            final hs = s.habits.values.where((h) => !h.archived && h.scheduledOn(DateTime.now())).toList();
            return '${hs.where((h) => h.doneOn(DateTime.now())).length} / ${hs.length} hoy';
          }(),
        _ => 'Apartado',
      };
      return (info.$1, info.$2, sub);
    case 'subject':
      return (info.$1, info.$2, 'Asignatura');
    case 'list':
      final n = s.tasks.values.where((t) => t.isOpen && t.listId == id).length;
      return (info.$1, info.$2, n == 0 ? 'Al día' : '$n abiertas');
    case 'note':
      return (info.$1, info.$2, 'Nota');
    case 'task':
      return (info.$1, info.$2, 'Tarea');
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

  void _save(List<Map<String, dynamic>> l) => Vault.instance.saveHomeLinks(l);

  Future<void> _add() async {
    final l = await _pickLink(context);
    if (l == null) return;
    final cur = _links;
    if (cur.any((x) => x['t'] == l['t'] && x['id'] == l['id'])) return;
    _save([...cur, l]);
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
    final items = [for (final l in all) if (_linkTile(l) != null) l];
    final n = items.length;
    final order = List<int>.generate(n, (i) => i);
    if (_from != null && _to != null) {
      order.remove(_from!);
      order.insert(_to!, _from!);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SectionHead(
        tabs: const ['Accesos'],
        trailing: Vault.instance.homeLinks == null ? null : _TextBtn(label: 'Restablecer', onTap: () => _save(_defaultLinks())),
      ),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, c) {
        final cols = max(2, min(4, ((c.maxWidth + _gap) / 190).floor()));
        final w = (c.maxWidth - _gap * (cols - 1)) / cols;
        Offset at(int slot) => Offset((slot % cols) * (w + _gap), (slot ~/ cols) * (_h + _gap));
        final rows = ((n + 1) / cols).ceil();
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
                  child: Draggable<int>(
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
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: at(n).dx,
                top: at(n).dy,
                width: w,
                height: _h,
                child: NewTile(label: 'Añadir', onTap: _add, compact: true),
              ),
            ]),
          ),
        );
      }),
    ]);
  }
}
