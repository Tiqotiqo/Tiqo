part of 'home_view.dart';

final homeTiles = <String, (String, IconData)>{
  'links': (tr('Shortcuts', 'Accesos'), Ic.squaresFour),
  'today': (tr('Today', 'Hoy'), Ic.sun),
  'habits': (tr('Habits', 'Hábitos'), Ic.flame),
  'focus': ('Focus', Ic.timer),
  'week': (tr('This week', 'Esta semana'), Ic.chartColumn),
  'agenda': (tr('Coming days', 'Próximos días'), Ic.calendarDays),
  'progress': (tr('Progress', 'Progreso'), Ic.hourglass),
  'dates': (tr('Dates', 'Fechas'), Ic.calendarStar),
  'notes': (tr('Recent notes', 'Notas recientes'), Ic.notebook),
  'month': (tr('Month', 'Mes'), Ic.calendar),
  'cards': (tr('Your cards', 'Tus tarjetas'), Ic.stickyNote),
};

const _wideTiles = {'links', 'cards'};

bool _tileOn(String id) => switch (id) {
  'habits' => destOn(Dest.habits),
  'focus' => destOn(Dest.focus),
  'dates' => destOn(Dest.countdowns),
  'notes' => destOn(Dest.notes),
  'agenda' || 'month' => destOn(Dest.calendar),
  _ => true,
};

List<String> homeOrder(AppState s) {
  final saved = s.setting<String>('homeOrder', '').split(',').where(homeTiles.containsKey).toList();
  return [...saved, ...homeTiles.keys.where((k) => !saved.contains(k))];
}

Set<String> homeHidden(AppState s) => s.setting<String>('homeHidden', 'links').split(',').where((x) => x.isNotEmpty).toSet();

void setHomeHidden(AppState s, String id, bool hide) {
  final h = homeHidden(s);
  hide ? h.add(id) : h.remove(id);
  s.setSetting('homeHidden', h.join(','));
}

void _moveTile(AppState s, String id, int by) {
  final o = homeOrder(s);
  final i = o.indexOf(id);
  final j = (i + by).clamp(0, o.length - 1);
  if (i < 0 || i == j) return;
  o.removeAt(i);
  o.insert(j, id);
  s.setSetting('homeOrder', o.join(','));
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 700;
    final greet = context.select<AppState, bool>((s) => s.setting('heroGreeting', true));
    final clock = context.select<AppState, bool>((s) => s.setting('heroClock', true));
    final bh = context.select<AppState, double>(bannerHeight);
    return LayoutBuilder(
      builder: (context, c) {
        final h = bh * (wide ? 1 : .85);
        return SizedBox(
          height: h,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Banner(height: h),
              if (greet || clock) IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(R.lg),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.35, 1], colors: [Colors.transparent, Color(0xB3000000)]),
                    ),
                  ),
                ),
              ),
              if (greet || clock)
                Positioned(
                  left: wide ? 26 : 18,
                  right: wide ? 26 : 18,
                  bottom: wide ? 18 : 14,
                  child: IgnorePointer(child: RepaintBoundary(child: _HeroText(greet: greet, clock: clock))),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _HeroText extends StatefulWidget {
  const _HeroText({this.greet = true, this.clock = true});
  final bool greet, clock;
  @override
  State<_HeroText> createState() => _HeroTextState();
}

class _HeroTextState extends State<_HeroText> {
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
    const shadow = [Shadow(color: Color(0x80000000), blurRadius: 12)];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: !widget.greet ? const SizedBox.shrink() : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FitText(
                greeting(_now),
                minScale: .6,
                style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -.7, height: 1.1, shadows: shadow),
              ),
              const SizedBox(height: 4),
              Text(
                toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE, d 'de' MMMM" : "EEEE, MMMM d", Lang.code).format(_now)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: Fs.md, fontWeight: FontWeight.w500, shadows: shadow),
              ),
            ],
          ),
        ),
        if (widget.clock) ...[
        const SizedBox(width: Sp.lg),
        Text(
          DateFormat('HH:mm').format(_now),
          style: const TextStyle(color: Colors.white, fontSize: 38, height: 1, fontWeight: FontWeight.w500, letterSpacing: -2, shadows: shadow, fontFeatures: [ui.FontFeature.tabularFigures()]),
        ),
        ],
      ],
    );
  }
}

class _Bento extends StatelessWidget {
  const _Bento({required this.day, required this.onDay});
  final DateTime day;
  final ValueChanged<DateTime> onDay;

  static Map<DateTime, List<Task>> _byDay(AppState s) {
    final m = <DateTime, List<Task>>{};
    for (final t in s.tasks.values) {
      if (t.inTrash || t.isNote || t.due == null) continue;
      m.putIfAbsent(dateOnly(t.due!), () => []).add(t);
    }
    return m;
  }

  Widget _tile(BuildContext context, String id, AppState s) => switch (id) {
    'links' => _Tile(
      id: 'links',
      extra: [
        if ((Vault.instance.homeLinks ?? _defaultLinks()).where((l) => _linkTile(l) != null).length < _maxLinks)
          (MenuOpt('add', tr('Add shortcut', 'Añadir acceso'), icon: Ic.plus), () => _addLink(context))
        else
          (MenuOpt('full', tr('8 max: remove one to add another', 'Máximo 8: quita uno para añadir'), icon: Ic.info), () {}),
        if ((Vault.instance.homeLinks ?? _defaultLinks()).any((l) => _linkTile(l) != null))
          (MenuOpt('remove', tr('Remove shortcut…', 'Quitar acceso…'), icon: Ic.x), () => _removeLink(context)),
        if (Vault.instance.homeLinks != null) (MenuOpt('reset', tr('Reset', 'Restablecer'), icon: Ic.rotateCcw), () => Vault.instance.saveHomeLinks(_defaultLinks())),
      ],
      child: const _Links(),
    ),
    'cards' => _Tile(
      id: 'cards',
      action: _TileLink(tr('New', 'Nueva'), () => _editCard(context, null)),
      extra: [(MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil), () => renameCards(context))],
      child: const _Cards(),
    ),
    'today' => const _TodayTile(),
    'habits' => const _HabitsTile(),
    'focus' => const _FocusTile(),
    'week' => const _WeekTile(),
    'agenda' => _Tile(
      id: 'agenda',
      action: _TileLink(tr('Calendar', 'Calendario'), () => Nav.instance.go(Dest.calendar)),
      child: _Agenda(byDay: _byDay(s), onDay: onDay),
    ),
    'progress' => const _ProgressTile(),
    'dates' => const _DatesTile(),
    'notes' => const _NotesTile(),
    'month' => _Tile(
      id: 'month',
      child: _Calendar(day: day, onDay: onDay, monthOnly: true),
    ),
    _ => const SizedBox.shrink(),
  };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Vault>();
    final hidden = homeHidden(s);
    final ids = [
      for (final id in homeOrder(s))
        if (!hidden.contains(id) && !(id == 'cards' && Vault.instance.homeCards.isEmpty) && _tileOn(id)) id,
    ];
    if (ids.isEmpty) {
      return CreateEmpty(label: tr('Show all cards', 'Mostrar todas las tarjetas'), sub: tr('You hid them all; one click brings them back', 'Las ocultaste todas; vuelven con un clic'), onTap: () => s.setSetting('homeHidden', ''));
    }
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 1000 ? 3 : (c.maxWidth >= 620 ? 2 : 1);
        const gap = 14.0;
        final out = <Widget>[];
        var run = <String>[];
        void flush() {
          if (run.isEmpty) return;
          out.add(Masonry(cols: cols, gap: gap, children: [for (final (i, id) in run.indexed) Entrance(delay: Duration(milliseconds: 80 + min(i, 8) * 50), offset: 18, child: _tile(context, id, s))]));
          run = [];
        }

        for (final id in ids) {
          if (_wideTiles.contains(id)) {
            flush();
            out.add(_tile(context, id, s));
          } else {
            run.add(id);
          }
        }
        flush();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < out.length; i++) ...[if (i > 0) const SizedBox(height: gap), out[i]],
          ],
        );
      },
    );
  }
}

class Masonry extends MultiChildRenderObjectWidget {
  const Masonry({super.key, required this.cols, this.gap = 14, required super.children});
  final int cols;
  final double gap;

  @override
  RenderMasonry createRenderObject(BuildContext context) => RenderMasonry(cols, gap);

  @override
  void updateRenderObject(BuildContext context, RenderMasonry renderObject) => renderObject
    ..cols = cols
    ..gap = gap;
}

class _MasonryData extends ContainerBoxParentData<RenderBox> {}

class RenderMasonry extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _MasonryData>, RenderBoxContainerDefaultsMixin<RenderBox, _MasonryData> {
  RenderMasonry(this._cols, this._gap);
  int _cols;
  double _gap;
  set cols(int v) {
    if (v == _cols) return;
    _cols = v;
    markNeedsLayout();
  }

  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MasonryData) child.parentData = _MasonryData();
  }

  @override
  void performLayout() {
    final w = constraints.maxWidth;
    final cw = (w - _gap * (_cols - 1)) / _cols;
    final hs = List<double>.filled(_cols, 0);
    var child = firstChild;
    while (child != null) {
      var k = 0;
      for (var i = 1; i < _cols; i++) {
        if (hs[i] < hs[k] - .5) k = i;
      }
      child.layout(BoxConstraints.tightFor(width: cw), parentUsesSize: true);
      final d = child.parentData! as _MasonryData;
      d.offset = Offset(k * (cw + _gap), hs[k]);
      hs[k] += child.size.height + _gap;
      child = d.nextSibling;
    }
    final h = hs.reduce(max);
    size = constraints.constrain(Size(w, max(0, h - _gap)));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

class _Tile extends StatefulWidget {
  const _Tile({required this.id, required this.child, this.action, this.meta, this.extra = const []});
  final String id;
  final Widget child;
  final Widget? action;
  final String? meta;

  final List<(MenuOpt<String>, VoidCallback)> extra;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    var (title, icon) = homeTiles[widget.id]!;
    if (widget.id == 'cards') title = AppState.instance.setting('homeCardsTitle', title);
    final s = AppState.instance;
    final touch = touchUI(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: Container(
        padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.md, Sp.lg),
        decoration: sqBox(color: C.s3, r: R.lg, border: C.line, shadow: kDepth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: touch ? 40 : 30,
              child: Row(
                children: [
                  Icon(icon, size: 15, color: C.faint),
                  const SizedBox(width: Sp.sm),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: C.text, fontSize: Fs.md, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (widget.meta != null) ...[
                          const SizedBox(width: Sp.sm),
                          Text(
                            widget.meta!,
                            style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: [ui.FontFeature.tabularFigures()]),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ?widget.action,
                  AnimatedOpacity(
                    opacity: _h || touch ? 1 : 0,
                    duration: Mo.fast,
                    child: Builder(
                      builder: (bc) => IconBtn(
                        Ic.ellipsis,
                        size: touch ? 40 : 26,
                        iconSize: 15,
                        tip: tr('Card options', 'Opciones de la tarjeta'),
                        onTap: () async {
                          final box = bc.findRenderObject() as RenderBox?;
                          if (box == null || !box.hasSize) return;
                          final v = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height)), [
                            for (final e in widget.extra) e.$1,
                            MenuOpt('up', tr('Move up', 'Subir'), icon: Ic.arrowUp, divider: widget.extra.isNotEmpty),
                            MenuOpt('down', tr('Move down', 'Bajar'), icon: Ic.arrowDown),
                            MenuOpt('hide', tr('Hide', 'Ocultar'), icon: Ic.eyeOff, divider: true),
                          ]);
                          if (v == null) return;
                          for (final e in widget.extra) {
                            if (v == e.$1.value) e.$2();
                          }
                          if (v == 'up') _moveTile(s, widget.id, -1);
                          if (v == 'down') _moveTile(s, widget.id, 1);
                          if (v == 'hide') setHomeHidden(s, widget.id, true);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Sp.sm),
            widget.child,
          ],
        ),
      ),
    );
  }
}

class _TileLink extends StatelessWidget {
  const _TileLink(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
    onTap: onTap,
    r: R.xs,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    builder: (h) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(color: h ? C.text : C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500),
        ),
        Icon(Ic.chevronRight, size: 12, color: h ? C.text : C.faint),
      ],
    ),
  );
}

class _TileEmpty extends StatelessWidget {
  const _TileEmpty({required this.icon, required this.text, required this.action, required this.onTap});
  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Sp.md),
    child: Column(
      children: [
        EmptyArt(icon: icon, size: 110),
        const SizedBox(height: Sp.sm),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: C.muted, fontSize: Fs.sm, height: 1.45),
        ),
        const SizedBox(height: Sp.md),
        Btn(action, icon: Ic.plus, dense: true, onTap: onTap),
      ],
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.value, {this.color = C.text2});
  final double value;
  final Color color;
  static const height = 4.0;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: SizedBox(
      height: height,
      child: Stack(
        children: [
          const Positioned.fill(child: ColoredBox(color: C.active)),
          FractionallySizedBox(
            widthFactor: value.clamp(0, 1),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 520),
              curve: Mo.settle,
              builder: (_, t, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: t,
                child: ColoredBox(color: color),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

List<Task> _todayTasks(AppState s) {
  final today = dateOnly(DateTime.now());
  return s.tasks.values.where((t) => t.isOpen && !t.isNote && t.parentId == null && t.due != null && !dateOnly(t.due!).isAfter(today)).toList()..sort((a, b) {
    final la = dateOnly(a.due!).isBefore(today), lb = dateOnly(b.due!).isBefore(today);
    if (la != lb) return la ? -1 : 1;
    if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
    return a.due!.compareTo(b.due!);
  });
}

String _mins(int m) => m < 60 ? '$m min' : '${m ~/ 60} h${m % 60 == 0 ? '' : ' ${m % 60} min'}';

class _TodayTile extends StatelessWidget {
  const _TodayTile();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final open = _todayTasks(s);
    final doneToday = s.tasks.values.where((t) => t.isDone && !t.inTrash && !t.isNote && t.completedAt != null && dateOnly(t.completedAt!) == today).length;
    final total = open.length + doneToday;
    return _Tile(
      id: 'today',
      meta: total == 0 ? null : tr('$doneToday of $total', '$doneToday de $total'),
      action: _TileLink(tr('View', 'Ver'), () => Nav.instance.go(Dest.today)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (total > 0) ...[_Bar(total == 0 ? 0 : doneToday / total), const SizedBox(height: Sp.sm)],
          if (open.isEmpty)
            _TileEmpty(
              icon: Ic.circleCheck,
              text: doneToday > 0 ? tr('All done for today. Good job.', 'Todo hecho por hoy. Buen trabajo.') : tr('Nothing pending today.\nWrite down the first thing you want off your plate.', 'Nada pendiente para hoy.\nApunta lo primero que quieras quitarte.'),
              action: tr('New task', 'Nueva tarea'),
              onTap: () {
                Nav.instance.go(Dest.today);
                WidgetsBinding.instance.addPostFrameCallback((_) => Nav.instance.quickAddFocus.requestFocus());
              },
            )
          else ...[
            for (final t in open.take(6)) _CheckRow(key: ValueKey(t.id), t: t, today: today),
            if (open.length > 6)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _TextBtn(label: tr('${open.length - 6} more', '${open.length - 6} más'), onTap: () => Nav.instance.go(Dest.today)),
              ),
          ],
        ],
      ),
    );
  }
}

class _CheckRow extends StatefulWidget {
  const _CheckRow({super.key, required this.t, required this.today});
  final Task t;
  final DateTime today;
  @override
  State<_CheckRow> createState() => _CheckRowState();
}

class _CheckRowState extends State<_CheckRow> {
  bool _h = false;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final late = dateOnly(t.due!).isBefore(widget.today);
    final when = late ? DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!).replaceAll('.', '') : (t.hasTime ? fmtTime(t.due!) : '');
    final pc = t.priority == Priority.none ? C.faint : priorityColor(t.priority, C.faint);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openTask(context, t),
        child: AnimatedContainer(
          duration: Mo.fast,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: _h ? C.hover : null, borderRadius: BorderRadius.circular(R.sm)),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () async {
                  if (_done) return;
                  setState(() => _done = true);
                  haptic();
                  await Future.delayed(const Duration(milliseconds: 260));
                  AppState.instance.toggle(t);
                },
                child: SizedBox(
                  width: 24,
                  height: 36,
                  child: Center(
                    child: AnimatedContainer(
                      duration: Mo.fast,
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _done ? C.text2 : Colors.transparent,
                        border: Border.all(color: _done ? C.text2 : pc, width: 1.5),
                      ),
                      child: _done ? const Icon(Ic.check, size: 11, color: C.s3) : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AnimatedOpacity(
                  opacity: _done ? .45 : 1,
                  duration: Mo.fast,
                  child: Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: C.text, fontSize: Fs.sm + .5, fontWeight: FontWeight.w500, decoration: _done ? TextDecoration.lineThrough : null, decorationColor: C.faint),
                  ),
                ),
              ),
              if (when.isNotEmpty) ...[
                const SizedBox(width: Sp.sm),
                Text(
                  when,
                  // Lo de días pasados va en gris claro (como en Hoy); solo la hora de hoy ya pasada se marca en rojo.
                  style: TextStyle(color: late ? C.muted : (t.isOverdue(DateTime.now()) ? C.red : C.faint), fontSize: Fs.xs, fontFeatures: const [ui.FontFeature.tabularFigures()]),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitsTile extends StatelessWidget {
  const _HabitsTile();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final hs = s.activeHabits.where((h) => h.activeOn(now)).toList();
    final due = hs.where((h) => h.scheduledOn(now)).toList();
    final done = due.where((h) => h.doneOn(now)).length;
    final days = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
    return _Tile(
      id: 'habits',
      meta: due.isEmpty ? null : tr('$done of ${due.length} today', '$done de ${due.length} hoy'),
      action: _TileLink(tr('View', 'Ver'), () => Nav.instance.go(Dest.habits)),
      child: hs.isEmpty
          ? _TileEmpty(icon: Ic.flame, text: tr('Small habits, done daily,\nare the ones that change the most.', 'Los hábitos pequeños, hechos a diario,\nson los que más cambian.'), action: tr('Create habit', 'Crear hábito'), onTap: () => Nav.instance.go(Dest.habits))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Spacer(),
                    for (final d in days)
                      SizedBox(
                        width: 20,
                        child: Text(
                          DateFormat('E', Lang.code).format(d).substring(0, 1).toUpperCase(),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: d == today ? C.text : C.dim, fontSize: Fs.micro, fontWeight: FontWeight.w600),
                        ),
                      ),
                    const SizedBox(width: 40),
                  ],
                ),
                const SizedBox(height: 4),
                for (final h in hs.take(6)) _HabitRow(h: h, days: days, today: today),
              ],
            ),
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.h, required this.days, required this.today});
  final Habit h;
  final List<DateTime> days;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final c = h.colorValue;
    final streak = h.currentStreak(today);
    final doneToday = h.doneOn(today);
    final count = h.countOn(today);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Glyph(h.emoji, size: 15, color: c),
          const SizedBox(width: Sp.sm + 2),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                ),
                if (streak > 1 || h.goal > 1)
                  FitText(
                    [if (h.goal > 1) '$count/${h.goal}${h.unit.isEmpty ? '' : ' ${h.unit}'}', if (streak > 1) tr('$streak days in a row', '$streak días seguidos')].join(' · '),
                    style: const TextStyle(color: C.faint, fontSize: Fs.xxs),
                  ),
              ],
            ),
          ),
          for (final d in days)
            SizedBox(
              width: 20,
              child: Center(
                child: Tooltip(
                  message: DateFormat('EEE d', Lang.code).format(d),
                  waitDuration: const Duration(milliseconds: 500),
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: h.doneOn(d) ? c : (h.countOn(d) > 0 ? c.withValues(alpha: .35) : (h.scheduledOn(d) ? C.active : Colors.transparent)),
                      border: h.scheduledOn(d) || h.doneOn(d) ? null : Border.all(color: C.line),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          Tooltip(
            message: doneToday ? tr('Done today (uncheck)', 'Hecho hoy (desmarcar)') : (h.goal > 1 ? tr('Add one', 'Sumar uno') : tr('Mark done', 'Marcar hecho')),
            child: Hover(
              onTap: () {
                haptic();
                AppState.instance.habitTap(h, today);
              },
              r: 999,
              scale: .9,
              builder: (hv) => AnimatedContainer(
                duration: Mo.fast,
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: doneToday ? c.withValues(alpha: .9) : Colors.transparent,
                  border: Border.all(color: doneToday ? c : (hv ? C.text2 : C.lineStrong), width: 1.4),
                ),
                child: Icon(doneToday ? Ic.check : (h.goal > 1 ? Ic.plus : Ic.check), size: 14, color: doneToday ? C.s3 : (hv ? C.text : C.faint)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FocusTile extends StatelessWidget {
  const _FocusTile();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = context.watch<FocusController>();
    final today = dateOnly(DateTime.now());
    final goal = s.setting('focusGoal', 120);
    final mins = s.focusMinutesOn(today);
    final week = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
    final per = [for (final d in week) s.focusMinutesOn(d)];
    final top = max(goal.toDouble(), per.fold<int>(0, max).toDouble());
    return _Tile(
      id: 'focus',
      meta: f.running ? tr('running', 'en marcha') : null,
      action: _TileLink(tr('Open', 'Abrir'), () => Nav.instance.go(Dest.focus)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _mins(mins),
                style: const TextStyle(color: C.text, fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: -1, height: 1, fontFeatures: [ui.FontFeature.tabularFigures()]),
              ),
              const SizedBox(width: Sp.sm),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  tr('of ${_mins(goal)}', 'de ${_mins(goal)}'),
                  style: const TextStyle(color: C.faint, fontSize: Fs.sm),
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.md),
          _Bar(goal == 0 ? 0 : mins / goal, color: C.amber),
          const SizedBox(height: Sp.lg),
          if (per.every((m) => m == 0))
            Padding(
              padding: EdgeInsets.only(bottom: Sp.xs),
              child: Text(tr('No sessions this week.', 'Sin sesiones esta semana.'), style: TextStyle(color: C.faint, fontSize: Fs.sm)),
            )
          else
          SizedBox(
            height: 56,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Tooltip(
                      message: '${DateFormat('EEE d', Lang.code).format(week[i])}: ${_mins(per[i])}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: top == 0 ? 0 : per[i] / top),
                            duration: const Duration(milliseconds: 520),
                            curve: Mo.settle,
                            builder: (_, v, _) => Container(
                              height: max(3, 40 * v),
                              decoration: BoxDecoration(color: i == 6 ? C.amber : const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(3)),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            DateFormat('E', Lang.code).format(week[i]).substring(0, 1).toUpperCase(),
                            style: TextStyle(color: i == 6 ? C.text : C.dim, fontSize: Fs.micro, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Sp.md),
          Btn(
            f.running ? tr('Pause', 'Pausar') : (mins == 0 ? tr('Start focusing', 'Empezar a concentrarte') : tr('Another session', 'Otra sesión')),
            icon: f.running ? IcF.pause : IcF.play,
            onTap: () {
              if (f.running) {
                f.pause();
              } else {
                final next = _todayTasks(s).firstOrNull;
                if (next != null && f.taskId == null) f.setTask(next.id);
                f.start();
              }
            },
          ),
        ],
      ),
    );
  }
}

class _WeekTile extends StatelessWidget {
  const _WeekTile();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final monday = DateTime(today.year, today.month, today.day - (today.weekday - 1));
    final days = [for (var i = 0; i < 7; i++) DateTime(monday.year, monday.month, monday.day + i)];
    final counts = <DateTime, int>{for (final d in days) d: 0};
    var last = 0;
    final lastMonday = DateTime(monday.year, monday.month, monday.day - 7);
    for (final t in s.tasks.values) {
      if (!t.isDone || t.inTrash || t.completedAt == null || t.isNote) continue;
      final d = dateOnly(t.completedAt!);
      if (counts.containsKey(d)) counts[d] = counts[d]! + 1;
      if (!d.isBefore(lastMonday) && d.isBefore(monday) && calDays(lastMonday, d) < today.weekday) last++;
    }
    final total = counts.values.fold(0, (a, b) => a + b);
    final top = max(1, counts.values.fold(0, max));
    final diff = total - last;
    return _Tile(
      id: 'week',
      action: _TileLink(tr('Stats', 'Estadísticas'), () => Nav.instance.go(Dest.stats)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$total',
                style: const TextStyle(color: C.text, fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: -1, height: 1, fontFeatures: [ui.FontFeature.tabularFigures()]),
              ),
              const SizedBox(width: Sp.sm),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  total == 1 ? tr('task done', 'tarea hecha') : tr('tasks done', 'tareas hechas'),
                  style: const TextStyle(color: C.faint, fontSize: Fs.sm),
                ),
              ),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: last > 0 || total > 0
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          diff == 0 ? tr('same as last week', 'igual que la pasada') : tr('${diff > 0 ? '+' : '−'}${diff.abs()} vs last week', '${diff > 0 ? '+' : '−'}${diff.abs()} que la pasada'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TextStyle(color: diff > 0 ? C.green : (diff < 0 ? C.muted : C.faint), fontSize: Fs.xs, fontWeight: FontWeight.w500),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: Sp.lg),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 100),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (counts[days[i]]! > 0)
                          Text(
                            '${counts[days[i]]}',
                            style: TextStyle(color: days[i] == today ? C.text : C.faint, fontSize: Fs.micro, fontWeight: FontWeight.w600),
                          ),
                        const SizedBox(height: 3),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: counts[days[i]]! / top),
                          duration: const Duration(milliseconds: 520),
                          curve: Mo.settle,
                          builder: (_, v, _) => Container(
                            height: max(3, 62 * v),
                            decoration: BoxDecoration(
                              color: days[i] == today ? C.green : (days[i].isAfter(today) ? const Color(0x0AFFFFFF) : C.green.withValues(alpha: .32)),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          DateFormat('E', Lang.code).format(days[i]).substring(0, 1).toUpperCase(),
                          style: TextStyle(color: days[i] == today ? C.text : C.dim, fontSize: Fs.micro, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressTile extends StatelessWidget {
  const _ProgressTile();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final y0 = DateTime(now.year), y1 = DateTime(now.year + 1);
    final m0 = DateTime(now.year, now.month), m1 = DateTime(now.year, now.month + 1);
    final w0 = DateTime(now.year, now.month, now.day - (now.weekday - 1)), w1 = DateTime(w0.year, w0.month, w0.day + 7);
    final d0 = dateOnly(now), d1 = DateTime(now.year, now.month, now.day + 1);
    double p(DateTime a, DateTime b) => now.difference(a).inSeconds / b.difference(a).inSeconds;
    Widget row(String label, double v, String left) => Padding(
      padding: const EdgeInsets.only(bottom: Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                label,
                style: const TextStyle(color: C.text2, fontSize: Fs.sm, fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text(
                  left,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.faint, fontSize: Fs.xs),
                ),
              ),
              Text(
                '${(v * 100).floor()} %',
                style: const TextStyle(color: C.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600, fontFeatures: [ui.FontFeature.tabularFigures()]),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _Bar(v),
        ],
      ),
    );
    final leftYear = y1.difference(d0).inDays;
    final leftMonth = m1.difference(d0).inDays;
    final hoursLeft = d1.difference(now).inHours;
    return _Tile(
      id: 'progress',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row('${now.year}', p(y0, y1), tr('$leftYear days left', 'quedan $leftYear días')),
          row(toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(now)), p(m0, m1), leftMonth == 1 ? tr('last day', 'último día') : tr('$leftMonth days left', 'quedan $leftMonth días')),
          row(tr('Week', 'Semana'), p(w0, w1), now.weekday == 7 ? tr('last day', 'último día') : tr('${7 - now.weekday} days left', 'quedan ${7 - now.weekday} días')),
          row(tr('Today', 'Hoy'), p(d0, d1), hoursLeft <= 1 ? tr('almost over', 'casi acabado') : tr('$hoursLeft h left', 'quedan $hoursLeft h')),
        ],
      ),
    );
  }
}

class _DatesTile extends StatelessWidget {
  const _DatesTile();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final items = [for (final c in s.countdowns.values) (c, c.nextDate(today))]..sort((a, b) => a.$2.compareTo(b.$2));
    final future = items.where((x) => !x.$2.isBefore(today)).toList();
    return _Tile(
      id: 'dates',
      action: _TileLink(tr('View', 'Ver'), () => Nav.instance.go(Dest.countdowns)),
      child: future.isEmpty
          ? _TileEmpty(icon: Ic.calendarStar, text: tr('Trips, exams, birthdays…\nCount the days left.', 'Viajes, exámenes, cumpleaños…\nCuenta los días que faltan.'), action: tr('New date', 'Nueva fecha'), onTap: () => Nav.instance.go(Dest.countdowns))
          : Column(
              children: [
                for (final (c, d) in future.take(4))
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: sqBox(color: C.s4, r: R.sm, border: C.lineSoft),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                DateFormat('MMM', Lang.code).format(d).replaceAll('.', '').toUpperCase(),
                                style: TextStyle(color: Color(c.color), fontSize: 8, fontWeight: FontWeight.w700, height: 1),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${d.day}',
                                style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w700, height: 1),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: Sp.md),
                        Expanded(
                          child: Text(
                            c.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                          ),
                        ),
                        Text(() {
                          final n = calDays(today, d);
                          return n == 0 ? tr('today', 'hoy') : (n == 1 ? tr('tomorrow', 'mañana') : tr('in $n days', 'en $n días'));
                        }(), style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontFeatures: [ui.FontFeature.tabularFigures()])),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _NotesTile extends StatelessWidget {
  const _NotesTile();

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final notes = v.notes.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
    String ago(DateTime d) {
      final m = DateTime.now().difference(d).inMinutes;
      if (m < 2) return tr('now', 'ahora');
      if (m < 60) return tr('$m min ago', 'hace $m min');
      if (m < 60 * 24) return tr('${m ~/ 60} h ago', 'hace ${m ~/ 60} h');
      return DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d).replaceAll('.', '');
    }

    return _Tile(
      id: 'notes',
      action: _TileLink(tr('Vault', 'Bóveda'), () => Nav.instance.go(Dest.notes)),
      child: notes.isEmpty
          ? _TileEmpty(
              icon: Ic.notebook,
              text: tr('Ideas, notes and journals in Markdown,\nlinked to each other.', 'Ideas, apuntes y diarios en Markdown,\nenlazados entre sí.'),
              action: tr('New note', 'Nueva nota'),
              onTap: () {
                Nav.instance.go(Dest.notes);
                NoteNav.instance.openNote(null);
              },
            )
          : Column(
              children: [
                for (final n in notes.take(4))
                  Hover(
                    onTap: () {
                      Nav.instance.go(Dest.notes);
                      NoteNav.instance.openNote(n.id);
                    },
                    r: R.sm,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    builder: (_) => SizedBox(
                      height: 44,
                      child: Row(
                        children: [
                          const Icon(Ic.stickyNote, size: 15, color: C.faint),
                          const SizedBox(width: Sp.md),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                                ),
                                Text(
                                  [if (n.folder.isNotEmpty) n.folder, tr('${n.words} words', '${n.words} palabras')].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: C.faint, fontSize: Fs.xxs),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            ago(n.updated),
                            style: const TextStyle(color: C.faint, fontSize: Fs.xs),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
