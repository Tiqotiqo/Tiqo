part of 'calendar_view.dart';

const _step = 15;
const _dayMin = 24 * 60;

String _span(int from, int len) {
  final a = DateTime(2000, 1, 1, 0, from), b = DateTime(2000, 1, 1, 0, from + len);
  return '${fmtTime(a)} – ${fmtTime(b)}';
}

bool _ownEvent(CalEvent e) => !e.id.startsWith('exam:') && AppState.instance.sources[e.calendar] == null;

CalEvent _eventAt(CalEvent e, DateTime start, DateTime end) =>
    CalEvent(id: e.id, title: e.title, start: start, end: end, allDay: e.allDay, calendar: e.calendar, location: e.location, notes: e.notes, color: e.color);

class _Live {
  const _Live(this.day, this.from, this.len, {this.title, this.color, this.id});
  final DateTime day;
  final int from, len;
  final String? title;
  final Color? color;
  final String? id;
}

class _TimeGrid extends StatefulWidget {
  const _TimeGrid({super.key, required this.days, required this.tasksOn, this.bare = false, this.onDay});

  final bool bare;
  final List<DateTime> days;
  final List<Task> Function(DateTime) tasksOn;
  final ValueChanged<DateTime>? onDay;

  @override
  State<_TimeGrid> createState() => _TimeGridState();
}

class _TimeGridState extends State<_TimeGrid> {
  static const hourH = 64.0;

  static double? _kept;

  late final _scroll = ScrollController(initialScrollOffset: widget.bare ? hourH * _firstHour : (_kept ?? hourH * _firstHour));
  final _view = GlobalKey();
  final _cols = <DateTime, GlobalKey>{};
  _Live? _live;
  bool _all = false;
  Timer? _pulling;
  Timer? _tick;
  double _pull = 0;

  DateTime? _drawDay;
  int _drawFrom = 0;
  Offset _drawDown = Offset.zero, _drawAt = Offset.zero;

  void _drawStart(DateTime d, Offset local, Offset global) {
    _drawDay = d;
    _drawDown = _drawAt = global;
    _drawFrom = ((local.dy / hourH * 60 / _step).floor() * _step).clamp(0, _dayMin - _step);
  }

  void _draw(Offset global) {
    final d = _drawDay;
    final box = _cols[d]?.currentContext?.findRenderObject() as RenderBox?;
    if (d == null || box == null) return;
    _drawAt = global;
    final to = _snap(box.globalToLocal(global).dy).clamp(0, _dayMin);
    final a = min(_drawFrom, to), b = max(to < _drawFrom ? _drawFrom + _step : _drawFrom, to);
    _show(_Live(d, a, max(_step, b - a)));
  }

  void _drawEnd() {
    final d = _drawDay, l = _live;
    _near(null);
    _drawDay = null;
    if (d == null || l == null) return;
    if (l.len <= _step && (_drawAt - _drawDown).distance < 8) return _propose(d, _drawFrom);
    _create(d, l.from, l.len);
  }

  void _drawCancel() {
    _near(null);
    if (_drawDay == null) return;
    _drawDay = null;
    _show(null);
  }

  void _propose(DateTime d, int at) {
    final from = min(at ~/ 30 * 30, _dayMin - 60);
    _create(d, from, 60);
  }

  double get _firstHour {
    final now = DateTime.now();
    if (!widget.days.contains(dateOnly(now))) return 7.5;
    if (widget.bare) return (now.hour - 2.0).clamp(0, 14);
    return now.hour < 8 ? max(0, now.hour - 1) : (now.hour > 15 ? now.hour - 7.5 : 7.5);
  }

  @override
  void initState() {
    super.initState();
    if (!widget.bare) _scroll.addListener(() => _kept = _scroll.offset);
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _pulling?.cancel();
    _tick?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _show(_Live? l) {
    if (l != null && _live != null && (l.from != _live!.from || l.len != _live!.len || l.day != _live!.day)) haptic();
    setState(() => _live = l);
  }

  void _near(Offset? global) {
    final box = _view.currentContext?.findRenderObject() as RenderBox?;
    var v = 0.0;
    if (global != null && box != null) {
      final y = box.globalToLocal(global).dy;
      if (y < 40) v = -(40 - y) / 5;
      if (y > box.size.height - 40) v = (y - box.size.height + 40) / 5;
    }
    _pull = v.clamp(-10, 10);
    if (_pull == 0) {
      _pulling?.cancel();
      _pulling = null;
      return;
    }
    _pulling ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo((_scroll.offset + _pull).clamp(0, _scroll.position.maxScrollExtent));
      if (_drawDay != null) _draw(_drawAt);
    });
  }

  int _snap(double dy, {bool floor = false}) => floor ? (dy / hourH * 60 / 30).floor() * 30 : (dy / hourH * 60 / _step).round() * _step;

  static int _mins(Object item) => switch (item) {
        Task t => t.duration ?? 30,
        CalEvent e => max(_step, e.end.difference(e.start).inMinutes),
        _ => 30,
      };

  Object? _dragged(Object data) => data is String ? AppState.instance.tasks[data] : (data is CalEvent ? data : null);

  _Live? _over(DateTime d, BuildContext ctx, DragTargetDetails<Object> det) {
    final item = _dragged(det.data);
    if (item == null) return null;
    final dy = (ctx.findRenderObject() as RenderBox).globalToLocal(det.offset).dy;
    final len = _mins(item);
    final from = _snap(dy).clamp(0, _dayMin - _step);
    return switch (item) {
      Task t => _Live(d, from, len, title: t.title, color: AppState.instance.colorOf(t), id: t.id),
      CalEvent e => _Live(d, from, len, title: e.title, color: Color(e.color), id: e.id),
      _ => null,
    };
  }

  void _drop(_Live l, Object item) {
    final s = AppState.instance;
    final at = DateTime(l.day.year, l.day.month, l.day.day, 0, l.from);
    haptic(true);
    if (item is Task) {
      s.update(item, (t) {
        t.due = at;
        t.hasTime = true;
        t.duration ??= 30;
      }, label: tr('Move block', 'Mover bloque'));
    } else if (item is CalEvent) {
      s.saveEvent(_eventAt(item, at, at.add(Duration(minutes: l.len))));
    }
  }

  void _resized(Object item, int len) {
    final s = AppState.instance;
    if (item is Task) {
      s.update(item, (t) => t.duration = len, label: tr('Change duration', 'Cambiar duración'));
    } else if (item is CalEvent) {
      s.saveEvent(_eventAt(item, item.start, item.start.add(Duration(minutes: len))));
    }
  }

  Future<void> _create(DateTime d, int from, int len) async {
    _show(_Live(d, from, len));
    final ctx = _cols[d]?.currentContext;
    final box = ctx?.findRenderObject() as RenderBox?;
    final rect = box == null ? null : box.localToGlobal(Offset(0, from / 60 * hourH)) & Size(box.size.width, len / 60 * hourH);
    await showNewAt(context, DateTime(d.year, d.month, d.day, 0, from), minutes: len, near: rect);
    if (mounted) _show(null);
    _DrawHint.learned();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final now = DateTime.now();
    final today = dateOnly(now);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final slim = phone && widget.days.length > 3;
    final rows = slim || widget.bare ? 0 : _WeekBars.place(widget.days, widget.tasksOn, untimed: true).$2.fold<int>(0, (a, t) => max(a, t.isEmpty ? 0 : t.reduce(max) + 1));
    const few = 4;
    final double? hoursAt = widget.bare ? null : (phone ? M.side : _edge);
    final gutter = widget.bare || slim ? 48.0 : (phone ? 54.0 : _edge + 38);
    final nowMin = now.hour * 60 + now.minute;
    final showNow = widget.days.contains(today);

    return Padding(
      padding: EdgeInsets.only(right: phone || widget.bare ? 12 : _edge),
      child: LayoutBuilder(builder: (context, all) {
        final fullH = min(rows * _WeekBars.pitch, max(few * _WeekBars.pitch, all.maxHeight * .45));
        final barsH = (_all ? fullH : min(rows, few) * _WeekBars.pitch) + (rows == 0 ? 0 : 6);
        return Column(children: [
          if (widget.days.length > 1)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: gutter),
              for (final d in widget.days) Expanded(child: _DayHead(day: d, today: d == today, slim: slim, dots: slim ? _dots(s, d) : const [], onTap: widget.onDay == null ? null : () => widget.onDay!(d))),
            ]),
          if (rows > 0)
            AnimatedContainer(
              duration: reduceMotion ? Duration.zero : Mo.panel,
              curve: Mo.enter,
              height: barsH,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                SizedBox(
                  width: gutter,
                  child: rows <= few
                      ? null
                      : Align(
                          alignment: Alignment.bottomRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 4, bottom: 5),
                            child: Tooltip(
                              message: _all ? tr('Show less', 'Ver menos') : tr('Show everything', 'Ver todo'),
                              child: Hover(
                                onTap: () => setState(() => _all = !_all),
                                r: R.pill,
                                padding: const EdgeInsets.all(4),
                                builder: (h) => AnimatedRotation(
                                  turns: _all ? .5 : 0,
                                  duration: Mo.base,
                                  curve: Mo.move,
                                  child: Icon(Ic.chevronDown, size: 14, color: h ? C.text : C.faint),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
                Expanded(
                  child: _all
                      ? EdgeFade(
                          top: 16,
                          bottom: 24,
                          child: SingleChildScrollView(
                            child: SizedBox(height: rows * _WeekBars.pitch, child: _WeekBars(days: widget.days, tasksOn: widget.tasksOn, untimed: true, top: 0, onMore: (_) {})),
                          ),
                        )
                      : _WeekBars(days: widget.days, tasksOn: widget.tasksOn, untimed: true, top: 0, onMore: (_) => setState(() => _all = true)),
                ),
              ]),
            ),
          if (!widget.bare) const SizedBox(height: Sp.xs),
          if (!phone) Padding(padding: EdgeInsets.only(left: widget.bare ? Sp.md : gutter), child: const _DrawHint()),
          Expanded(
            key: _view,
            child: EdgeFade(
              top: phone ? 18 : 28,
              bottom: 56,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.only(bottom: phone ? 90 : 0),
                child: SizedBox(
                  height: hourH * 24,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: gutter,
                      child: Stack(children: [
                        for (var h = 1; h < 24; h++)
                          Positioned(
                            top: h * hourH - 7,
                            left: hoursAt,
                            right: hoursAt == null ? 6 : null,
                            child: AnimatedOpacity(
                              duration: Mo.fast,
                              opacity: showNow && (h * 60 - nowMin).abs() < 14 ? 0 : 1,
                              child: Text(fmtHour(h), style: TextStyle(fontSize: Fs.xxs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                            ),
                          ),
                        if (showNow)
                          Positioned(
                            top: nowMin / 60 * hourH - 7,
                            left: hoursAt,
                            right: hoursAt == null ? 6 : null,
                            child: Text(fmtTime(now), style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w700, color: nowColor, fontFeatures: const [FontFeature.tabularFigures()])),
                          ),
                      ]),
                    ),
                    for (final d in widget.days) Expanded(child: _column(s, d, d == today ? nowMin : null, phone)),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  List<Color> _dots(AppState s, DateTime d) => [
        for (final e in s.eventsOn(d).where((e) => e.allDay)) pigment(Color(e.color)),
        for (final t in widget.tasksOn(d).where((t) => !t.hasTime)) t.isOpen ? _tint(s, t) : C.ghost,
      ];

  Widget _column(AppState s, DateTime d, int? nowMin, bool phone) {
    final key = _cols.putIfAbsent(d, GlobalKey.new);
    return LayoutBuilder(
      key: key,
      builder: (ctx, c) {
        final timed = widget.tasksOn(d).where((t) => t.hasTime && dateOnly(t.due!) == d).toList();
        final evs = s.eventsOn(d).where((e) => !e.allDay).toList();
        final spans = <(DateTime, DateTime, Object)>[
          for (final t in timed) (t.due!, t.due!.add(Duration(minutes: t.duration ?? 30)), t),
          for (final e in evs) (e.start.isBefore(d) ? d : e.start, e.end, e),
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        final lanes = layoutLanes([for (final x in spans) (x.$1, x.$2)]);
        final rects = <Rect>[
          for (final (i, (start, end, _)) in spans.indexed)
            () {
              final (lane, count) = lanes[i];
              final w = (c.maxWidth - 4) / count;
              final top = (start.hour + start.minute / 60) * hourH;
              final mins = end.difference(start).inMinutes.clamp(15, _dayMin);
              return Rect.fromLTWH(2 + lane * w, top + 1, w - 2, min(max(24.0, mins / 60 * hourH - 2), max(14.0, hourH * 24 - top)));
            }(),
        ];
        bool free(Offset p) => !rects.any((r) => r.contains(p));
        final live = _live;
        return DragTarget<Object>(
          onWillAcceptWithDetails: (det) => _dragged(det.data) != null,
          onMove: (det) {
            final l = _over(d, ctx, det);
            if (l != null) _show(l);
          },
          onLeave: (_) => _show(null),
          onAcceptWithDetails: (det) {
            final item = _dragged(det.data);
            final l = _over(d, ctx, det);
            _show(null);
            if (item != null && l != null) _drop(l, item);
          },
          builder: (_, _, _) => RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (r) => r.onTapUp = (det) => _propose(d, _snap(det.localPosition.dy, floor: true))),
              _DrawDrag: GestureRecognizerFactoryWithHandlers<_DrawDrag>(
                () => _DrawDrag()..dragStartBehavior = DragStartBehavior.down,
                (r) => r
                  ..free = free
                  ..onStart = (det) {
                    _drawStart(d, det.localPosition, det.globalPosition);
                    _draw(det.globalPosition);
                  }
                  ..onUpdate = (det) {
                    _draw(det.globalPosition);
                    _near(det.globalPosition);
                  }
                  ..onEnd = ((_) => _drawEnd())
                  ..onCancel = _drawCancel,
              ),
              _DrawHold: GestureRecognizerFactoryWithHandlers<_DrawHold>(
                _DrawHold.new,
                (r) => r
                  ..free = free
                  ..onLongPressStart = (det) {
                    haptic(true);
                    _drawStart(d, det.localPosition, det.globalPosition);
                    _draw(det.globalPosition);
                  }
                  ..onLongPressMoveUpdate = (det) {
                    _draw(det.globalPosition);
                    _near(det.globalPosition);
                  }
                  ..onLongPressEnd = ((_) => _drawEnd())
                  ..onLongPressCancel = _drawCancel,
              ),
            },
            child: Stack(children: [
              if (nowMin != null && widget.days.length > 1) Positioned.fill(right: 2, child: ColoredBox(color: C.veil(.028))),
              const Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: HourDots(hourH)))),
              if (nowMin != null)
                Positioned(top: nowMin / 60 * hourH - .75, left: 4, right: 4, height: 1.5, child: IgnorePointer(child: ColoredBox(key: const ValueKey('now-line'), color: nowColor))),
              for (final (i, (_, _, item)) in spans.indexed)
                AnimatedPositioned.fromRect(
                  key: ValueKey(item is Task ? 't${item.id}' : 'e${(item as CalEvent).id}'),
                  duration: reduceMotion ? Duration.zero : Mo.base,
                  curve: Mo.enter,
                  rect: rects[i],
                  child: _Block(
                    item: item,
                    width: rects[i].width,
                    ghost: live != null && live.id != null && live.id == (item is Task ? item.id : (item as CalEvent).id),
                    onPull: _near,
                    onResize: (len) => _resized(item, len),
                  ),
                ),
              if (nowMin != null)
                Positioned(
                  top: nowMin / 60 * hourH - 4,
                  left: 0,
                  child: IgnorePointer(child: Container(width: 8, height: 8, decoration: BoxDecoration(color: nowColor, shape: BoxShape.circle))),
                ),
              if (live != null && live.day == d)
                Positioned(
                  top: live.from / 60 * hourH + 1,
                  left: 2,
                  right: 4,
                  height: max(24, live.len / 60 * hourH - 2),
                  child: IgnorePointer(child: _Ghost(live)),
                ),
            ]),
          ),
        );
      },
    );
  }
}

class _DrawHint extends StatelessWidget {
  const _DrawHint();

  static const _key = 'gridHintSeen';

  static void learned() {
    if (!AppState.instance.setting(_key, false)) AppState.instance.setSetting(_key, true);
  }

  @override
  Widget build(BuildContext context) {
    final seen = AppState.instance.setting(_key, false);
    final touch = touchUI(context);
    return AnimatedSize(
      duration: reduceMotion ? Duration.zero : Mo.base,
      curve: Mo.enter,
      alignment: Alignment.topCenter,
      child: seen
          ? const SizedBox(width: double.infinity)
          : Container(
              margin: const EdgeInsets.only(bottom: Sp.sm),
              padding: const EdgeInsets.fromLTRB(Sp.md, Sp.xs, Sp.xs, Sp.xs),
              decoration: BoxDecoration(color: C.fill, borderRadius: BorderRadius.circular(R.md)),
              child: Row(children: [
                Expanded(
                  child: Text(
                    touch
                        ? tr('Hold and drag over a gap to book that time. A tap books one hour.', 'Mantén pulsado y arrastra sobre un hueco para reservar ese rato. Un toque reserva una hora.')
                        : tr('Drag over a gap to book that time. A click books one hour.', 'Arrastra sobre un hueco para reservar ese rato. Un clic reserva una hora.'),
                    style: TextStyle(fontSize: Fs.xs, height: 1.35, fontWeight: FontWeight.w500, color: C.text2),
                  ),
                ),
                const SizedBox(width: Sp.xs),
                IconBtn(Ic.x, size: 28, iconSize: 14, tip: tr('Got it', 'Entendido'), onTap: learned),
              ]),
            ),
    );
  }
}

class _DrawDrag extends VerticalDragGestureRecognizer {
  _DrawDrag() : super(supportedDevices: {PointerDeviceKind.mouse, PointerDeviceKind.stylus});
  bool Function(Offset)? free;

  @override
  bool isPointerAllowed(PointerEvent event) => event is PointerDownEvent && (free?.call(event.localPosition) ?? true) && super.isPointerAllowed(event);
}

class _DrawHold extends LongPressGestureRecognizer {
  _DrawHold() : super(duration: const Duration(milliseconds: 320), supportedDevices: {PointerDeviceKind.touch});
  bool Function(Offset)? free;

  @override
  bool isPointerAllowed(PointerDownEvent event) => (free?.call(event.localPosition) ?? true) && super.isPointerAllowed(event);
}

class _Ghost extends StatelessWidget {
  const _Ghost(this.l);
  final _Live l;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final tall = c.maxHeight >= 44;
        final long = c.maxHeight >= 96 && l.id == null;
        final time = _span(l.from, l.len);
        final st = TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()]);
        final body = Container(
          clipBehavior: Clip.hardEdge,
          padding: EdgeInsets.symmetric(horizontal: c.maxWidth < 60 ? 4 : 8, vertical: tall ? 7 : 0),
          alignment: tall ? Alignment.topLeft : Alignment.centerLeft,
          decoration: BoxDecoration(color: C.picked, borderRadius: BorderRadius.circular(R.sm)),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            maxHeight: double.infinity,
            fit: OverflowBoxFit.deferToChild,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.maxWidth < 90 ? fmtTime(DateTime(2000, 1, 1, 0, l.from)) : (tall ? time : '$time${l.title == null ? '' : '  ${l.title}'}'), maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: st),
              if (tall) Text(l.title ?? studyTime(l.len), maxLines: 1, overflow: TextOverflow.ellipsis, style: st.copyWith(fontWeight: FontWeight.w500, color: C.text2)),
            ]),
          ),
        );
        return !long
            ? body
            : Stack(fit: StackFit.expand, children: [
                body,
                Positioned(left: c.maxWidth < 60 ? 4 : 8, bottom: 7, child: Text(fmtTime(DateTime(2000, 1, 1, 0, l.from + l.len)), style: st)),
              ]);
      });
}

class _DayHead extends StatelessWidget {
  const _DayHead({required this.day, required this.today, required this.slim, required this.dots, this.onTap});
  final DateTime day;
  final bool today, slim;
  final List<Color> dots;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = Text(
      slim ? weekdayShort[day.weekday - 1] : toBeginningOfSentenceCase(DateFormat('EEE', Lang.code).format(day).replaceAll('.', '')),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.fade,
      style: TextStyle(color: today ? C.text2 : C.dim, fontSize: Fs.xs, fontWeight: FontWeight.w600),
    );
    Widget number(bool h) => DayNumber(day.day, today: today, size: slim ? Fs.xl : Fs.x2, color: h ? C.text : C.muted);
    return Hover(
      onTap: onTap,
      r: R.sm,
      hoverColor: Colors.transparent,
      builder: (h) => slim
          ? Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Column(children: [
                name,
                const SizedBox(height: 4),
                number(h),
                const SizedBox(height: 5),
                SizedBox(
                  height: 5,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (final (j, c) in dots.take(4).indexed) Container(width: 5, height: 5, margin: EdgeInsets.only(left: j == 0 ? 0 : 3), decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                  ]),
                ),
              ]),
            )
          : SizedBox(
              height: 58,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [name, const SizedBox(height: 1), number(h)]),
              ),
            ),
    );
  }
}

class _Block extends StatefulWidget {
  const _Block({required this.item, required this.width, required this.onPull, required this.onResize, this.ghost = false});
  final Object item;
  final double width;
  final bool ghost;
  final ValueChanged<Offset?> onPull;
  final ValueChanged<int> onResize;

  @override
  State<_Block> createState() => _BlockState();
}

class _BlockState extends State<_Block> {
  double? _dy;
  bool _h = false;

  int get _was => _TimeGridState._mins(widget.item);

  int get _len => (_was + ((_dy ?? 0) / _TimeGridState.hourH * 60 / _step).round() * _step).clamp(_step, 12 * 60);

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final t = item is Task ? item : null;
    final e = item is CalEvent ? item : null;
    final fixed = e != null && (!_ownEvent(e) || dateOnly(e.start) != dateOnly(e.end));
    final start = t?.due ?? e!.start;
    final from = start.hour * 60 + start.minute;
    final face = t != null
        ? BlockFace(title: t.title, time: _dy == null ? fmtTime(start) : _span(from, _len), color: AppState.instance.colorOf(t), done: !t.isOpen, hot: _h || _dy != null)
        : BlockFace(title: e!.title, time: _dy == null ? '${fmtTime(e.start)} – ${fmtTime(e.end)}' : _span(from, _len), color: Color(e.color), tinted: true, hot: _h || _dy != null);
    void open() => t != null ? openTask(context, t) : showEvent(context, e!);
    final tappable = Semantics(
      button: true,
      label: '${fmtTime(start)} ${t?.title ?? e!.title}',
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: open, child: face),
    );
    final lifted = HeldBlock(
      width: widget.width,
      height: min(132, max(24, _len / 60 * _TimeGridState.hourH - 2)),
      child: t != null
          ? BlockFace(title: t.title, time: fmtTime(start), color: AppState.instance.colorOf(t), done: !t.isOpen, hot: true)
          : BlockFace(title: e!.title, time: fmtTime(e.start), color: Color(e.color), tinted: true, hot: true),
    );
    final touch = touchUI(context);
    final Object data = t?.id ?? e!;
    final still = AnimatedOpacity(duration: Mo.fast, opacity: widget.ghost ? .35 : 1, child: tappable);
    final Widget body = fixed
        ? tappable
        : touch
            ? LongPressDraggable<Object>(
                data: data,
                delay: const Duration(milliseconds: 260),
                feedback: lifted,
                onDragUpdate: (d) => widget.onPull(d.globalPosition),
                onDragEnd: (_) => widget.onPull(null),
                childWhenDragging: Opacity(opacity: .35, child: face),
                child: still,
              )
            : _drag(data, lifted, still, face);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: LayoutBuilder(builder: (context, c) {
        final h = _dy == null ? c.maxHeight : max(24.0, _len / 60 * _TimeGridState.hourH - 2);
        return OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: h,
          maxHeight: h,
          child: Stack(children: [
            Positioned.fill(child: body),
            if (!fixed)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: touch ? 12 : 8,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeUpDown,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) => setState(() => _dy = 0),
                    onVerticalDragUpdate: (d) {
                      final was = _len;
                      setState(() => _dy = (_dy ?? 0) + d.delta.dy);
                      if (_len != was) haptic();
                    },
                    onVerticalDragEnd: (_) {
                      final len = _len;
                      setState(() => _dy = null);
                      if (len != _was) widget.onResize(len);
                    },
                    onVerticalDragCancel: () => setState(() => _dy = null),
                    child: Center(
                      child: AnimatedOpacity(
                        duration: Mo.fast,
                        opacity: _h || _dy != null ? 1 : (touch && c.maxHeight >= 44 && c.maxWidth >= 60 ? .7 : 0),
                        child: Container(width: 18, height: 3, decoration: BoxDecoration(color: Paint2.of(t != null ? AppState.instance.colorOf(t) : Color(e!.color), wash: t == null).ink.withValues(alpha: .45), borderRadius: BorderRadius.circular(R.pill))),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        );
      }),
    );
  }

  Widget _drag(Object data, Widget lifted, Widget still, Widget face) {
    void upd(DragUpdateDetails d) => widget.onPull(d.globalPosition);
    void end(DraggableDetails _) => widget.onPull(null);
    final gone = Opacity(opacity: .35, child: face);
    return data is String
        ? Draggable<String>(data: data, feedback: lifted, onDragUpdate: upd, onDragEnd: end, childWhenDragging: gone, child: still)
        : Draggable<Object>(data: data, feedback: lifted, onDragUpdate: upd, onDragEnd: end, childWhenDragging: gone, child: still);
  }
}
