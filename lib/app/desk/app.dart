import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../../mobile/m_kit.dart' show MTick;
import '../../ui/common.dart' show fmtTime;
import '../../ui/focus/focus_view.dart';
import '../../ui/glyph.dart';
import '../icons.dart';
import '../nav.dart';
import '../theme.dart';
import 'host.dart';
import 'shape.dart';
import '../lang.dart';

abstract final class _K {
  static const tile = Color(0xFF151515);
  static const tileHover = Color(0xFF1E1E1E);
  static const muted = Color(0xFF9A9A9A);
  static const faint = Color(0xFF5E5E5E);
  static const green = C.green;
  static const red = C.red;
  static const ease = Cubic(0.16, 1, 0.3, 1);
  static const fig = [FontFeature.tabularFigures()];
}

class DeskIslandApp extends StatelessWidget {
  const DeskIslandApp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return MaterialApp(
      title: 'Tiqotiqo',
      color: Colors.transparent,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.dark, s.accent, s.style).copyWith(scaffoldBackgroundColor: Colors.transparent, canvasColor: Colors.transparent),
      themeMode: ThemeMode.dark,
      home: const DeskIsland(),
    );
  }
}

enum _Mode { pill, card, open }

enum _Tab { today, tasks, agenda, focus }

class DeskIsland extends StatefulWidget {
  const DeskIsland({super.key});

  static String? debugMode;

  @override
  State<DeskIsland> createState() => _DeskIslandState();
}

class _DeskIslandState extends State<DeskIsland> with TickerProviderStateMixin {
  static final _openSpring = SpringDescription.withDampingRatio(mass: 1, stiffness: 224, ratio: .8);
  static final _closeSpring = SpringDescription.withDampingRatio(mass: 1, stiffness: 195, ratio: 1);

  late final AnimationController _morph = AnimationController.unbounded(vsync: this, value: 1)..addListener(_sendShape);
  late IslandShape _from;
  late IslandShape _to;
  _Mode _mode = _Mode.pill;
  _Tab _tab = _Tab.today;
  String? _card;
  String? _cardSub;
  IconData _cardIcon = IcF.bell;
  Timer? _hoverTimer;
  Timer? _cardTimer;
  Timer? _clock;
  bool _typing = false;
  bool _hovering = false;
  bool _started = false;
  double _ratio = 1;
  Int32List? _sent;
  final Set<String> _warned = {};
  int _doneSeen = 0;

  IslandShape get _shape => IslandShape.lerp(_from, _to, _morph.value);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ratio = MediaQuery.devicePixelRatioOf(context);
    if (!_started) {
      _started = true;
      switch (DeskIsland.debugMode) {
        case 'open':
          _mode = _Mode.open;
        case 'tasks':
          _mode = _Mode.open;
          _tab = _Tab.tasks;
        case 'agenda':
          _mode = _Mode.open;
          _tab = _Tab.agenda;
        case 'focus':
          _mode = _Mode.open;
          _tab = _Tab.focus;
        case 'card':
          _card = tr('Finish the navigation', 'Terminar la navegación');
          _cardSub = tr('In 5 min · Web redesign', 'En 5 min · Rediseño web');
          _mode = _Mode.card;
      }
      _doneSeen = FocusController.instance.doneCount;
      FocusController.instance.addListener(_focusChanged);
      _from = _to = _target();
      DeskIslandHost.hidden.addListener(_hiddenChanged);
      DeskIslandHost.blurred.addListener(_stopTyping);
      _clock = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!mounted) return;
        _checkDue();
        setState(() {});
      });
    }
    _sent = null;
    _sendShape();
  }

  @override
  void dispose() {
    DeskIslandHost.hidden.removeListener(_hiddenChanged);
    DeskIslandHost.blurred.removeListener(_stopTyping);
    FocusController.instance.removeListener(_focusChanged);
    _hoverTimer?.cancel();
    _cardTimer?.cancel();
    _clock?.cancel();
    _morph.dispose();
    super.dispose();
  }

  void _focusChanged() {
    final f = FocusController.instance;
    if (f.doneCount == _doneSeen) return;
    _doneSeen = f.doneCount;
    final work = f.phase == FocusPhase.work;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _show(work ? tr('Break\'s over', 'Descanso terminado') : tr('Focus session complete', 'Sesión de Focus completada'), work ? tr('Another round?', '¿Otra ronda?') : tr('Take a breather', 'Tómate un respiro'), IcF.timer);
    });
  }

  void _checkDue() {
    final now = DateTime.now();
    for (final t in _todayTasks(AppState.instance)) {
      if (!t.hasTime || _warned.contains(t.id)) continue;
      final m = t.due!.difference(now).inMinutes;
      if (m >= 0 && m <= 5) {
        _warned.add(t.id);
        _show(t.title, m == 0 ? tr('Now', 'Ahora') : tr('In $m min', 'En $m min'), IcF.bell);
      }
    }
  }

  IslandShape _target() {
    final f = FocusController.instance;
    final focusing = f.running || f.elapsed > 0;
    final width = MediaQuery.sizeOf(context).width;
    IslandShape at(Size size, double radius) => IslandShape.centered(size, radius, width: width);
    return switch (_mode) {
      _Mode.open => at(_panelSize, 26),
      _Mode.card => at(const Size(440, 72), 28),
      _Mode.pill => focusing ? at(const Size(300, 38), 19) : (_next(AppState.instance) != null ? at(const Size(360, 36), 18) : at(const Size(236, 36), 18)),
    };
  }

  void _retarget() {
    if (!mounted) return;
    final target = _target();
    if (target.body == _to.body && target.radius == _to.radius) return;
    _from = _shape;
    _to = target;
    _morph.value = 0;
    _morph.animateWith(SpringSimulation(_mode == _Mode.open ? _openSpring : _closeSpring, 0, 1, 0));
  }

  void _sendShape() {
    final points = _shape.region(_ratio);
    final last = _sent;
    if (last != null && listEquals(last, points)) return;
    _sent = points;
    DeskIslandHost.shape(points);
  }

  void _setMode(_Mode mode) {
    if (!mounted || mode == _mode) return;
    if (mode != _Mode.open) _stopTyping();
    setState(() => _mode = mode);
  }

  void _enter() {
    _hoverTimer?.cancel();
    _hovering = true;
    if (_mode == _Mode.open) return;
    _hoverTimer = Timer(const Duration(milliseconds: 260), () => _setMode(_Mode.open));
  }

  void _exit() {
    _hoverTimer?.cancel();
    _hovering = false;
    if (_typing) return;
    _hoverTimer = Timer(const Duration(milliseconds: 380), _fold);
  }

  void _fold() => _setMode(_card == null ? _Mode.pill : _Mode.card);

  void _typingChanged(bool typing) {
    if (typing == _typing) return;
    _typing = typing;
    DeskIslandHost.keyboard(typing);
    if (typing || _hovering || _mode != _Mode.open) return;
    _hoverTimer?.cancel();
    _hoverTimer = Timer(const Duration(milliseconds: 380), _fold);
  }

  void _stopTyping() {
    if (!_typing) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _typingChanged(false);
  }

  void _hiddenChanged() {
    if (!DeskIslandHost.hidden.value) return;
    _hoverTimer?.cancel();
    _fold();
  }

  void _show(String text, String sub, IconData icon) {
    _cardTimer?.cancel();
    setState(() {
      _card = text;
      _cardSub = sub;
      _cardIcon = icon;
      if (_mode == _Mode.pill) _mode = _Mode.card;
    });
    _cardTimer = Timer(const Duration(seconds: 7), () {
      if (!mounted) return;
      setState(() {
        _card = null;
        if (_mode == _Mode.card) _mode = _Mode.pill;
      });
    });
  }

  void _openApp([Task? t, Dest? dest]) {
    if (dest != null) Nav.instance.go(dest);
    if (t != null) Nav.instance.open(t.id);
    DeskIslandHost.showApp();
    _hoverTimer?.cancel();
    _fold();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = context.watch<FocusController>();
    final accent = s.accent;
    final focusing = f.running || f.elapsed > 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => _retarget());
    final today = dateOnly(DateTime.now());

    final target = _target();
    final Widget content = switch (_mode) {
      _Mode.open => _Panel(
          key: const ValueKey('open'),
          tab: _tab,
          onTab: (t) => setState(() => _tab = t),
          onTyping: _typingChanged,
          onOpen: _openApp,
        ),
      _Mode.card => _Card(key: ValueKey('card$_card'), icon: _cardIcon, title: _card ?? '', sub: _cardSub ?? ''),
      _Mode.pill => _Pill(
          key: ValueKey(focusing ? 'focus' : 'idle'),
          focusing: focusing,
          next: _next(s),
          left: _todayTasks(s).length + _habitsToday(s).where((h) => !h.doneOn(today)).length,
          done: _doneToday(s),
        ),
    };

    return Material(
      type: MaterialType.transparency,
      child: MouseRegion(
        onEnter: (_) => _enter(),
        onExit: (_) => _exit(),
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _morph,
              builder: (context, _) => CustomPaint(
                painter: IslandPainter(
                  shape: _shape,
                  accent: accent,
                  glow: _mode == _Mode.pill && f.running ? .6 : 0,
                  progress: _mode != _Mode.open && focusing && !f.stopwatch ? f.progress : null,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: ClipPath(
              clipper: _ShapeClip(this),
              child: Align(
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  reverseDuration: const Duration(milliseconds: 140),
                  switchInCurve: const Interval(0.3, 1, curve: _K.ease),
                  switchOutCurve: Mo.enter,
                  layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [...previous, ?current]),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(alignment: Alignment.topCenter, scale: Tween(begin: 0.96, end: 1.0).animate(animation), child: child),
                  ),
                  child: SizedBox(
                    key: content.key,
                    width: target.body.width,
                    height: target.body.height,
                    child: _mode == _Mode.open
                        ? content
                        : GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              _hoverTimer?.cancel();
                              _setMode(_Mode.open);
                            },
                            child: content,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

List<Task> _todayTasks(AppState s) {
  final today = dateOnly(DateTime.now());
  return s.tasks.values
      .where((t) =>
          t.isOpen &&
          t.deletedAt == null &&
          !t.template &&
          !t.isNote &&
          t.due != null &&
          !dateOnly(t.due!).isAfter(today) &&
          (t.parentId == null || !s.tasks.containsKey(t.parentId)))
      .toList()
    ..sort((a, b) {
      final la = dateOnly(a.due!).isBefore(today), lb = dateOnly(b.due!).isBefore(today);
      if (la != lb) return la ? 1 : -1;
      if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
      return a.due!.compareTo(b.due!);
    });
}

List<Habit> _habitsToday(AppState s) {
  final today = dateOnly(DateTime.now());
  return s.habits.values.where((h) => !h.archived && h.scheduledOn(today)).toList()..sort((a, b) => a.order.compareTo(b.order));
}

int _doneToday(AppState s) {
  final today = dateOnly(DateTime.now());
  return s.tasks.values.where((t) => t.isDone && t.deletedAt == null && t.completedAt != null && dateOnly(t.completedAt!) == today).length +
      _habitsToday(s).where((h) => h.doneOn(today)).length;
}

Task? _next(AppState s) {
  final now = DateTime.now();
  for (final t in _todayTasks(s)) {
    if (!t.hasTime) continue;
    final m = t.due!.difference(now).inMinutes;
    if (m >= 0 && m <= 60) return t;
  }
  return null;
}

List<(DateTime, String, Color, Object)> _agenda(AppState s) {
  final today = dateOnly(DateTime.now());
  return [
    for (final e in s.eventsOn(today)) if (!e.allDay) (e.start, e.title, Color(e.color), e),
    for (final t in _todayTasks(s)) if (t.hasTime && dateOnly(t.due!) == today) (t.due!, t.title, s.colorOf(t), t),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
}

String _mmss(int secs) => '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.focusing, required this.next, required this.left, required this.done});
  final bool focusing;
  final Task? next;
  final int left;
  final int done;

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final s = AppState.instance;
    final now = DateTime.now();
    final all = left == 0 && done > 0;
    return Row(children: [
      const SizedBox(width: 18),
      if (focusing) ...[
        Icon(f.running ? IcF.timer : IcF.pause, size: 15, color: f.running ? (f.phase == FocusPhase.work ? Colors.white : _K.green) : Colors.white54),
        const SizedBox(width: 8),
        Text(_mmss(f.stopwatch ? f.elapsed : f.remaining), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white, fontSize: Fs.md, fontWeight: FontWeight.w700)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            f.stopwatch ? tr('Stopwatch', 'Cronómetro') : (f.phase == FocusPhase.work ? (s.tasks[f.taskId]?.title ?? tr('Focus', 'Concentración')) : tr('Break', 'Descanso')),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: Fs.xs, fontWeight: FontWeight.w500),
          ),
        ),
      ] else ...[
        Text(fmtTime(now), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white, fontSize: Fs.sm, fontWeight: FontWeight.w700)),
        const SizedBox(width: 10),
        if (next case final n?) ...[
          Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: s.colorOf(n))),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: n.due!.difference(now).inMinutes < 1 ? tr('Now  ', 'Ahora  ') : tr('In ${n.due!.difference(now).inMinutes} min  ', 'En ${n.due!.difference(now).inMinutes} min  '), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                TextSpan(text: n.title),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white60, fontSize: Fs.xs, fontWeight: FontWeight.w500),
            ),
          ),
        ] else
          Expanded(
            child: Text(toBeginningOfSentenceCase(DateFormat('EEE d', Lang.code).format(now)), maxLines: 1, style: const TextStyle(color: Colors.white54, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
          ),
      ],
      const SizedBox(width: 10),
      _Ring(
        value: left + done == 0 ? 0 : done / (left + done),
        color: all ? _K.green : Colors.white,
        size: 22,
        stroke: 2.4,
        child: all ? const MTick(size: 12, color: _K.green, stroke: 2.2) : Text('$left', style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white, fontSize: Fs.micro, fontWeight: FontWeight.w700)),
      ),
      const SizedBox(width: 12),
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.icon, required this.title, required this.sub});
  final IconData icon;
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) => Row(children: [
        const SizedBox(width: 18),
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: Icon(icon, size: 19, color: Colors.black),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: Fs.base)),
            if (sub.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _K.muted, fontWeight: FontWeight.w500, fontSize: Fs.xs)),
            ],
          ]),
        ),
        const SizedBox(width: 22),
      ]);
}

class _ShapeClip extends CustomClipper<Path> {
  _ShapeClip(this.state) : super(reclip: state._morph);
  final _DeskIslandState state;
  @override
  Path getClip(Size size) => state._shape.path();
  @override
  bool shouldReclip(_ShapeClip old) => true;
}

const _panelSize = Size(640, 206);

class _Panel extends StatelessWidget {
  const _Panel({super.key, required this.tab, required this.onTab, required this.onTyping, required this.onOpen});
  final _Tab tab;
  final ValueChanged<_Tab> onTab;
  final ValueChanged<bool> onTyping;
  final void Function([Task? t, Dest? dest]) onOpen;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final body = switch (tab) {
      _Tab.today => _TodayTab(onTab: onTab, onOpen: onOpen),
      _Tab.tasks => _TasksTab(onTyping: onTyping, onOpen: onOpen),
      _Tab.agenda => _AgendaTab(onOpen: onOpen),
      _Tab.focus => _FocusTab(onOpen: onOpen),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 30,
          child: Row(children: [
            _Tabs(tab: tab, onTab: onTab),
            const SizedBox(width: 12),
            Text(switch (tab) { _Tab.today => tr('Today', 'Hoy'), _Tab.tasks => tr('Tasks', 'Tareas'), _Tab.agenda => 'Agenda', _Tab.focus => 'Focus' },
                style: const TextStyle(color: Colors.white, fontSize: Fs.sm, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? 'EEE d MMM' : 'EEE, MMM d', Lang.code).format(now)), style: const TextStyle(color: _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
            const SizedBox(width: 10),
            Text(fmtTime(now), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white, fontSize: Fs.sm, fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            _IconBtn(Ic.maximize2, tip: tr('Open Tiqotiqo', 'Abrir Tiqotiqo'), onTap: () => onOpen()),
          ]),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            reverseDuration: const Duration(milliseconds: 120),
            switchInCurve: _K.ease,
            transitionBuilder: (child, a) => AnimatedBuilder(
              animation: a,
              child: child,
              builder: (_, child) {
                final b = (1 - a.value) * 8;
                return Opacity(
                  opacity: a.value.clamp(0, 1),
                  child: b < .1 ? child : ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: b, sigmaY: b), child: child),
                );
              },
            ),
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, ?cur]),
            child: KeyedSubtree(key: ValueKey(tab), child: body),
          ),
        ),
      ]),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.onTab});
  final _Tab tab;
  final ValueChanged<_Tab> onTab;

  static final _items = [
    (_Tab.today, IcF.sun, tr('Today', 'Hoy')),
    (_Tab.tasks, IcF.squareCheck, tr('Tasks', 'Tareas')),
    (_Tab.agenda, IcF.calendarDays, 'Agenda'),
    (_Tab.focus, IcF.timer, 'Focus'),
  ];

  @override
  Widget build(BuildContext context) {
    const w = 42.0;
    const h = 28.0;
    final i = _items.indexWhere((e) => e.$1 == tab);
    return SizedBox(
      width: w * _items.length,
      height: h,
      child: Stack(children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 300),
          curve: _K.ease,
          left: i * w,
          top: 0,
          width: w,
          height: h,
          child: DecoratedBox(decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(h / 2))),
        ),
        Row(children: [
          for (final (t, icon, label) in _items)
            Tooltip(
              message: label,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTab(t);
                },
                child: SizedBox(
                  width: w,
                  height: h,
                  child: Center(child: Icon(icon, size: 15, color: t == tab ? Colors.white : _K.faint)),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _TodayTab extends StatelessWidget {
  const _TodayTab({required this.onTab, required this.onOpen});
  final ValueChanged<_Tab> onTab;
  final void Function([Task? t, Dest? dest]) onOpen;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final habits = _habitsToday(s);
    final tasks = _todayTasks(s);
    final done = _doneToday(s);
    final total = done + tasks.length + habits.where((h) => !h.doneOn(today)).length;
    final ratio = total == 0 ? 0.0 : done / total;
    final all = total > 0 && done == total;
    final next = tasks.where((t) => t.hasTime && t.due!.isAfter(DateTime.now())).firstOrNull ?? tasks.firstOrNull;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 112,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          _Ring(
            value: ratio,
            color: all ? _K.green : Colors.white,
            size: 84,
            stroke: 6,
            child: all
                ? const MTick(size: 30, color: _K.green)
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$done', style: const TextStyle(color: Colors.white, fontSize: Fs.x2, fontWeight: FontWeight.w700, height: 1, fontFeatures: _K.fig)),
                    Text(tr('of $total', 'de $total'), style: const TextStyle(color: _K.muted, fontSize: Fs.xxs, fontWeight: FontWeight.w600)),
                  ]),
          ),
          const SizedBox(height: 10),
          Text(all ? tr('All done', 'Todo hecho') : (total == 0 ? tr('Free day', 'Día libre') : tr('Done today', 'Hechas hoy')), style: const TextStyle(color: _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
        ]),
      ),
      const _Divider(),
      Expanded(
        child: habits.isEmpty
            ? Center(child: Text(tr('No habits for today', 'Sin hábitos para hoy'), style: TextStyle(color: _K.muted, fontSize: Fs.sm)))
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Habits', 'Hábitos'), style: TextStyle(color: _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                Expanded(
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final h in habits.take(habits.length > 5 ? 4 : 5)) _HabitDot(habit: h),
                    if (habits.length > 5) _MoreDot(n: habits.length - 4, onTap: () => onOpen(null, Dest.habits)),
                    for (var k = habits.length; k < 5; k++) const SizedBox(width: 50),
                  ]),
                ),
              ]),
      ),
      const _Divider(),
      SizedBox(
        width: 156,
        child: _Hover(
          onTap: next == null ? () => onTab(_Tab.tasks) : () => onOpen(next),
          builder: (h) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: h ? _K.tileHover : _K.tile, borderRadius: BorderRadius.circular(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Next', 'Siguiente'), style: TextStyle(color: _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Expanded(
                child: Text(next?.title ?? tr('Nothing pending. Jot down something new.', 'Nada pendiente. Apunta algo nuevo.'),
                    maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: next == null ? _K.muted : Colors.white, fontSize: Fs.md, fontWeight: FontWeight.w600, height: 1.3)),
              ),
              if (next != null)
                Row(children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: s.colorOf(next))),
                  const SizedBox(width: 6),
                  Text(next.hasTime ? fmtTime(next.due!) : tr('Today', 'Hoy'), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  _MiniPlay(onTap: () {
                    FocusController.instance.setTask(next.id);
                    FocusController.instance.start();
                    onTab(_Tab.focus);
                  }),
                ]),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), color: Colors.white.withValues(alpha: .08));
}

class _HabitDot extends StatelessWidget {
  const _HabitDot({required this.habit});
  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final h = habit;
    final today = dateOnly(DateTime.now());
    final done = h.doneOn(today);
    final c = h.colorValue;
    final ratio = done ? 1.0 : (h.countOn(today) / (h.goal < 1 ? 1 : h.goal)).clamp(0.0, 1.0);
    return Tooltip(message: h.name, child: _Hover(
      onTap: () {
        HapticFeedback.selectionClick();
        AppState.instance.habitTap(h, today);
      },
      builder: (hover) => SizedBox(
        width: 50,
        child: Column(children: [
          _Ring(
            value: ratio,
            color: c,
            size: 48,
            stroke: 4.5,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: done
                  ? MTick(key: const ValueKey('d'), size: 22, color: c)
                  : KeyedSubtree(key: const ValueKey('o'), child: h.emoji.isNotEmpty ? Glyph(h.emoji, size: 20, color: hover ? Colors.white : c) : Icon(IcF.flame, size: 20, color: hover ? Colors.white : c)),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            h.goal > 1 ? '${h.countOn(today)}/${h.goal}' : (h.currentStreak(today) > 0 ? '${h.currentStreak(today)} d' : '–'),
            maxLines: 1,
            style: TextStyle(color: done ? c : _K.muted, fontSize: Fs.xxs, fontWeight: FontWeight.w700, fontFeatures: _K.fig),
          ),
        ]),
      ),
    ));
  }
}

class _MoreDot extends StatelessWidget {
  const _MoreDot({required this.n, required this.onTap});
  final int n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Hover(
        onTap: onTap,
        builder: (h) => SizedBox(
          width: 50,
          child: Column(children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: h ? .3 : .12), width: 4.5)),
              child: Text('+$n', style: const TextStyle(color: Colors.white, fontSize: Fs.sm, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 7),
            Text(tr('More', 'Más'), style: TextStyle(color: _K.muted, fontSize: Fs.xxs, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}

class _MiniPlay extends StatelessWidget {
  const _MiniPlay({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('Start Focus', 'Empezar Focus'),
        child: _Hover(
          onTap: onTap,
          builder: (h) => Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(shape: BoxShape.circle, color: h ? Colors.white : Colors.white.withValues(alpha: .12)),
            child: Icon(IcF.play, size: 12, color: h ? Colors.black : Colors.white),
          ),
        ),
      );
}

class _TasksTab extends StatefulWidget {
  const _TasksTab({required this.onTyping, required this.onOpen});
  final ValueChanged<bool> onTyping;
  final void Function([Task? t, Dest? dest]) onOpen;

  @override
  State<_TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<_TasksTab> {
  final _add = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => widget.onTyping(_focus.hasFocus));
  }

  @override
  void dispose() {
    _add.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String t) {
    if (t.trim().isEmpty) return;
    final s = AppState.instance;
    final p = parseQuick(t.trim(), DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
    s.addParsed(p, context: const Sel.smart(SmartList.today));
    HapticFeedback.lightImpact();
    _add.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tasks = _todayTasks(s);
    final today = dateOnly(DateTime.now());
    final late = tasks.where((t) => dateOnly(t.due!).isBefore(today)).length;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 210,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: _K.tile, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              const Icon(Ic.plus, size: 16, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _add,
                  focusNode: _focus,
                  onSubmitted: _submit,
                  cursorColor: Colors.white,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: Fs.sm),
                  decoration: InputDecoration(
                    hintText: tr('Add for today', 'Apuntar para hoy'),
                    hintStyle: TextStyle(color: Colors.white38),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.only(left: 4),
            child: Text(tr('"call Ana 5pm #work"', '«llamar a Ana 17:00 #trabajo»'), style: TextStyle(color: _K.faint, fontSize: Fs.xxs)),
          ),
          const Spacer(),
          Row(children: [
            _Stat(n: tasks.length - late, label: tr('for today', 'para hoy')),
            const SizedBox(width: 18),
            _Stat(n: late, label: tr('overdue', 'vencidas'), color: late > 0 ? _K.red : null),
          ]),
        ]),
      ),
      const _Divider(),
      Expanded(
        child: tasks.isEmpty
            ? Center(child: Text(tr('Nothing pending today', 'Nada pendiente para hoy'), style: TextStyle(color: _K.muted, fontSize: Fs.sm)))
            : ListView(padding: EdgeInsets.zero, children: [
                for (final t in tasks.take(8)) _TaskRow(key: ValueKey(t.id), task: t, late: dateOnly(t.due!).isBefore(today), onOpen: widget.onOpen),
                if (tasks.length > 8)
                  _Hover(
                    onTap: () => widget.onOpen(null, Dest.today),
                    builder: (h) => SizedBox(
                      height: 34,
                      child: Row(children: [
                        const SizedBox(width: 32),
                        Text(tr('See all ${tasks.length} in Tiqotiqo', 'Ver las ${tasks.length} en Tiqotiqo'), style: TextStyle(color: h ? Colors.white : _K.muted, fontWeight: FontWeight.w600, fontSize: Fs.xs)),
                      ]),
                    ),
                  ),
              ]),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.n, required this.label, this.color});
  final int n;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('$n', style: TextStyle(color: color ?? Colors.white, fontSize: 22, fontWeight: FontWeight.w700, height: 1.1, fontFeatures: _K.fig)),
        Text(label, style: const TextStyle(color: _K.muted, fontSize: Fs.xxs, fontWeight: FontWeight.w600)),
      ]);
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({super.key, required this.task, required this.late, required this.onOpen});
  final Task task;
  final bool late;
  final void Function([Task? t, Dest? dest]) onOpen;

  @override
  Widget build(BuildContext context) {
    final t = task;
    return _Hover(
      onTap: () => onOpen(t),
      builder: (h) => Container(
        height: 34,
        padding: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(color: h ? _K.tile : Colors.transparent, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          _TaskCheck(task: t),
          const SizedBox(width: 6),
          Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: Fs.sm))),
          const SizedBox(width: 8),
          if (h)
            _MiniPlay(onTap: () {
              FocusController.instance.setTask(t.id);
              FocusController.instance.start();
            })
          else
            Text(
              late ? tr('Overdue', 'Vencida') : (t.hasTime ? fmtTime(t.due!) : ''),
              style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], color: late ? _K.red : _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600),
            ),
        ]),
      ),
    );
  }
}

class _TaskCheck extends StatefulWidget {
  const _TaskCheck({required this.task});
  final Task task;

  @override
  State<_TaskCheck> createState() => _TaskCheckState();
}

class _TaskCheckState extends State<_TaskCheck> {
  bool _on = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.task.priority == Priority.none ? Colors.white54 : priorityColor(widget.task.priority, Colors.white54);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_on) return;
        HapticFeedback.selectionClick();
        setState(() => _on = true);
        Future.delayed(const Duration(milliseconds: 260), () => AppState.instance.complete(widget.task));
      },
      child: SizedBox(
        width: 28,
        height: 34,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: _K.ease,
            width: 18,
            height: 18,
            decoration: BoxDecoration(shape: BoxShape.circle, color: _on ? c : Colors.transparent, border: Border.all(color: c, width: 2)),
            child: _on ? const Center(child: MTick(size: 12, color: Colors.black, stroke: 2.4)) : null,
          ),
        ),
      ),
    );
  }
}

class _AgendaTab extends StatelessWidget {
  const _AgendaTab({required this.onOpen});
  final void Function([Task? t, Dest? dest]) onOpen;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final items = _agenda(s);
    final start = addDays(today, -((today.weekday - s.weekStart) % 7));
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 240,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(now)), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            TextSpan(text: '  ${now.year}', style: const TextStyle(color: _K.muted, fontWeight: FontWeight.w500)),
          ]), style: const TextStyle(fontSize: 18)),
          const Spacer(),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var i = 0; i < 7; i++)
              Builder(builder: (_) {
                final d = addDays(start, i);
                final on = d == today;
                final busy = s.eventsOn(d).isNotEmpty || s.tasks.values.any((t) => t.isOpen && t.deletedAt == null && t.due != null && dateOnly(t.due!) == d);
                return Container(
                  width: 30,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(color: on ? Colors.white.withValues(alpha: .12) : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                  child: Column(children: [
                    Text(DateFormat('EEEEE', Lang.code).format(d).toUpperCase(), style: TextStyle(color: on ? Colors.white : _K.faint, fontSize: Fs.micro, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('${d.day}', style: TextStyle(color: on ? Colors.white : _K.muted, fontSize: Fs.md, fontWeight: on ? FontWeight.w700 : FontWeight.w500, fontFeatures: _K.fig)),
                    const SizedBox(height: 4),
                    Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, color: busy ? (on ? Colors.white : _K.faint) : Colors.transparent)),
                  ]),
                );
              }),
          ]),
          const Spacer(),
          _Hover(
            onTap: () => onOpen(null, Dest.calendar),
            builder: (h) => Text(tr('Open the calendar', 'Abrir el calendario'), style: TextStyle(color: h ? Colors.white : _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
      const _Divider(),
      Expanded(
        child: items.isEmpty
            ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(tr('Nothing scheduled today', 'Nada con hora hoy'), style: TextStyle(color: Colors.white, fontSize: Fs.md, fontWeight: FontWeight.w700)),
                SizedBox(height: 3),
                Text(tr('A day to move at your own pace', 'Un día para avanzar a tu ritmo'), style: TextStyle(color: _K.muted, fontSize: Fs.xs)),
              ])
            : ListView(padding: EdgeInsets.zero, children: [
                for (final (at, title, color, obj) in items)
                  _Hover(
                    onTap: () => obj is Task ? onOpen(obj) : onOpen(null, Dest.calendar),
                    builder: (h) => Container(
                      height: 40,
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.only(left: 6, right: 10),
                      decoration: BoxDecoration(color: h ? _K.tileHover : _K.tile, borderRadius: BorderRadius.circular(12)),
                      child: Row(children: [
                        Container(width: 3, height: 22, decoration: BoxDecoration(color: at.isBefore(now) ? _K.faint : color, borderRadius: BorderRadius.circular(2))),
                        const SizedBox(width: 10),
                        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: at.isBefore(now) ? _K.muted : Colors.white, fontWeight: FontWeight.w600, fontSize: Fs.sm))),
                        const SizedBox(width: 8),
                        Text(fmtTime(at), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
              ]),
      ),
    ]);
  }
}

class _FocusTab extends StatelessWidget {
  const _FocusTab({required this.onOpen});
  final void Function([Task? t, Dest? dest]) onOpen;

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final task = AppState.instance.tasks[f.taskId];
    final work = f.phase == FocusPhase.work;
    final label = f.stopwatch ? tr('Stopwatch', 'Cronómetro') : (work ? tr('Focus', 'Concentración') : tr('Break', 'Descanso'));
    final value = (f.stopwatch ? (f.elapsed % 3600) / 3600 : f.progress).clamp(0.0, 1.0);
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 250,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Row(children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: f.running ? (work ? Colors.white : _K.green) : _K.faint)),
            const SizedBox(width: 8),
            Text(f.stopwatch ? label : tr('$label · round ${f.cycle % f.longEvery + 1} of ${f.longEvery}', '$label · ronda ${f.cycle % f.longEvery + 1} de ${f.longEvery}'), style: const TextStyle(color: _K.muted, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 6),
          Text(_mmss(f.stopwatch ? f.elapsed : f.remaining), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white, fontSize: 54, fontWeight: FontWeight.w500, height: 1.05, letterSpacing: -1)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value),
              duration: const Duration(milliseconds: 280),
              curve: _K.ease,
              builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 5, backgroundColor: Colors.white.withValues(alpha: .1), color: work ? Colors.white : _K.green),
            ),
          ),
        ]),
      ),
      const _Divider(),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Hover(
            onTap: task == null ? () => onOpen(null, Dest.focus) : () => onOpen(task),
            builder: (h) => Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: h ? _K.tileHover : _K.tile, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(task == null ? Ic.plus : Ic.squareCheck, size: 14, color: _K.muted),
                const SizedBox(width: 8),
                Expanded(child: Text(task?.title ?? tr('No linked task', 'Sin tarea vinculada'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: task == null ? _K.muted : Colors.white, fontSize: Fs.sm, fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            for (final m in const [15, 25, 50]) ...[
              Expanded(
                child: _Hover(
                  onTap: f.running
                      ? null
                      : () {
                          AppState.instance.setSetting('pomoWork', m);
                          f.reset();
                        },
                  builder: (h) => Container(
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: f.workMin == m && !f.stopwatch ? Colors.white.withValues(alpha: .14) : (h ? _K.tileHover : _K.tile), borderRadius: BorderRadius.circular(15)),
                    child: Text('$m min', style: TextStyle(color: f.running ? _K.faint : Colors.white, fontSize: Fs.xs, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              if (m != 50) const SizedBox(width: 6),
            ],
          ]),
          const Spacer(),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _RoundBtn(Ic.rotateCcw, tip: tr('Reset', 'Reiniciar'), onTap: f.reset),
            const SizedBox(width: 14),
            _RoundBtn(f.running ? IcF.pause : IcF.play, tip: f.running ? tr('Pause', 'Pausar') : tr('Start', 'Empezar'), big: true, onTap: () => f.running ? f.pause() : f.start()),
            const SizedBox(width: 14),
            _RoundBtn(Ic.skipForward, tip: tr('Skip phase', 'Saltar fase'), onTap: f.skip),
          ]),
        ]),
      ),
    ]);
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.color, required this.size, required this.stroke, this.child});
  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value),
          duration: const Duration(milliseconds: 280),
          curve: _K.ease,
          builder: (_, v, child) => CustomPaint(painter: _RingPainter(v, color, stroke), child: Center(child: child)),
          child: child,
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.w);
  final double v;
  final Color color;
  final double w;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(w / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = Colors.white.withValues(alpha: .12));
    if (v <= 0) return;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v.clamp(0, 1), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.w != w;
}

class _Hover extends StatefulWidget {
  const _Hover({required this.builder, this.onTap});
  final Widget Function(bool hover) builder;
  final VoidCallback? onTap;

  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  bool _h = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() {
          _h = false;
          _down = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _down ? .97 : 1,
            duration: const Duration(milliseconds: 120),
            curve: Mo.enter,
            child: widget.builder(_h && widget.onTap != null),
          ),
        ),
      );
}

class _IconBtn extends StatelessWidget {
  const _IconBtn(this.icon, {required this.tip, required this.onTap});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: _Hover(
          onTap: onTap,
          builder: (h) => Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(shape: BoxShape.circle, color: h ? Colors.white.withValues(alpha: .12) : Colors.transparent),
            child: Icon(icon, size: 15, color: h ? Colors.white : _K.muted),
          ),
        ),
      );
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn(this.icon, {required this.tip, required this.onTap, this.big = false});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool big;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: _Hover(
          onTap: onTap,
          builder: (h) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: big ? 54 : 42,
            height: big ? 54 : 42,
            decoration: BoxDecoration(shape: BoxShape.circle, color: big ? Colors.white : (h ? _K.tileHover : _K.tile)),
            child: Icon(icon, size: big ? 22 : 17, color: big ? Colors.black : Colors.white),
          ),
        ),
      );
}
