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

abstract final class _K {
  static const tile = Color(0xFF151515);
  static const tileHover = Color(0xFF1E1E1E);
  static const muted = Color(0xFF9A9A9A);
  static const faint = Color(0xFF5E5E5E);
  static const green = Color(0xFF30D158);
  static const red = Color(0xFFFF5A4E);
  static const ease = Cubic(0.16, 1, 0.3, 1);
  static const fig = [FontFeature.tabularFigures()];
}

class DeskIslandApp extends StatelessWidget {
  const DeskIslandApp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return MaterialApp(
      title: 'Tiqo',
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
          _card = 'Terminar la navegación';
          _cardSub = 'En 5 min · Rediseño web';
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

  List<Task> _today(AppState s) {
    final now = DateTime.now();
    final l = s.tasks.values.where((t) => t.isOpen && !t.isNote && t.due != null && !dateOnly(t.due!).isAfter(dateOnly(now))).toList()
      ..sort((a, b) {
        if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
        return a.due!.compareTo(b.due!);
      });
    return l;
  }

  void _checkDue() {
    final now = DateTime.now();
    for (final t in _today(AppState.instance)) {
      if (!t.hasTime || _warned.contains(t.id)) continue;
      final m = t.due!.difference(now).inMinutes;
      if (m >= 0 && m <= 5) {
        _warned.add(t.id);
        _show(m == 0 ? 'Ahora: ${t.title}' : 'En $m min: ${t.title}', IcF.bell);
      }
    }
  }

  IslandShape _target() {
    final f = FocusController.instance;
    final focusing = f.running || f.elapsed > 0;
    final width = MediaQuery.sizeOf(context).width;
    IslandShape at(Size size, double radius) => IslandShape.centered(size, radius, width: width);
    return switch (_mode) {
      _Mode.open => at(Size(520, _openHeight()), 28),
      _Mode.card => at(const Size(420, 64), 26),
      _Mode.pill => focusing ? at(const Size(230, 36), 18) : at(const Size(200, 34), 17),
    };
  }

  double _openHeight() {
    if (_tab == 'focus') return 230;
    final n = _today(AppState.instance).length.clamp(0, 5);
    return 10 + 44 + 12 + 46 + 10 + (n == 0 ? 52 : n * 40) + 18;
  }

  void _retarget() {
    if (!mounted) return;
    final target = _target();
    if (target.body == _to.body && target.radius == _to.radius) return;
    _from = _shape;
    _to = target;
    _morph.value = 0;
    _morph.animateWith(SpringSimulation(_spring, 0, 1, 0));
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
    _hoverTimer = Timer(const Duration(milliseconds: 140), () => _setMode(_Mode.open));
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

  void _show(String text, IconData icon) {
    _cardTimer?.cancel();
    setState(() {
      _card = text;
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

  String _mmss(int secs) => '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = context.watch<FocusController>();
    final accent = s.accent;
    final focusing = f.running || f.elapsed > 0;
    if (_wasRunning && !f.running && f.elapsed == 0) _show(f.phase == FocusPhase.work ? 'Descanso terminado' : 'Sesión de Focus completada', IcF.timer);
    _wasRunning = f.running;
    WidgetsBinding.instance.addPostFrameCallback((_) => _retarget());

    final target = _target();
    final Widget content = switch (_mode) {
      _Mode.open => _Panel(
          key: const ValueKey('open'),
          tab: _tab,
          accent: accent,
          tasks: _today(s),
          onTab: (t) => setState(() => _tab = t),
          onTyping: _typingChanged,
          mmss: _mmss,
        ),
      _Mode.card => Row(key: ValueKey('card$_card'), children: [
          const SizedBox(width: 22),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: accent.withValues(alpha: .18), shape: BoxShape.circle),
            child: Icon(_cardIcon, size: 17, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(_card ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 14))),
          const SizedBox(width: 22),
        ]),
      _Mode.pill => Row(key: ValueKey(focusing ? 'focus' : 'idle'), children: [
          const SizedBox(width: 20),
          if (focusing) ...[
            Icon(f.running ? IcF.timer : IcF.pause, size: 15, color: f.running ? accent : Colors.white54),
            const SizedBox(width: 8),
            Text(_mmss(f.stopwatch ? f.elapsed : f.remaining),
                style: const TextStyle(fontFamily: 'GeistMono', color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
          ] else
            Text(fmtTime(DateTime.now()), style: const TextStyle(fontFamily: 'GeistMono', color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
          const Spacer(),
          Icon(IcF.circleCheck, size: 13, color: _today(s).isEmpty ? const Color(0xFF30D158) : Colors.white38),
          const SizedBox(width: 6),
          Text('${_today(s).length}', style: const TextStyle(fontFamily: 'GeistMono', color: Colors.white70, fontSize: 12.5)),
          const SizedBox(width: 20),
        ]),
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
                  switchInCurve: const Interval(0.3, 1, curve: Curves.easeOut),
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [...previous, if (current != null) current]),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(alignment: Alignment.topCenter, scale: Tween(begin: 0.94, end: 1.0).animate(animation), child: child),
                  ),
                  child: SizedBox(
                    key: content.key,
                    width: target.body.width,
                    height: target.body.height,
                    child: _mode == _Mode.pill
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              _hoverTimer?.cancel();
                              _setMode(_Mode.open);
                            },
                            child: content,
                          )
                        : content,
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

class _ShapeClip extends CustomClipper<Path> {
  _ShapeClip(this.state) : super(reclip: state._morph);
  final _DeskIslandState state;
  @override
  Path getClip(Size size) => state._shape.path();
  @override
  bool shouldReclip(_ShapeClip old) => true;
}

class _Panel extends StatefulWidget {
  const _Panel({super.key, required this.tab, required this.accent, required this.tasks, required this.onTab, required this.onTyping, required this.mmss});
  final String tab;
  final Color accent;
  final List<Task> tasks;
  final ValueChanged<String> onTab;
  final ValueChanged<bool> onTyping;
  final String Function(int) mmss;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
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
    _add.clear();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final a = widget.accent;
    final now = DateTime.now();
    Widget tab(String id, IconData icon, String label) {
      final on = widget.tab == id;
      return GestureDetector(
        onTap: () => widget.onTab(id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: on ? Colors.white.withValues(alpha: .1) : Colors.transparent, borderRadius: BorderRadius.circular(10)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: on ? Colors.white : Colors.white54),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: on ? Colors.white : Colors.white54, fontWeight: FontWeight.w500, fontSize: 12.5)),
          ]),
        ),
      );
    }

    Widget btn(IconData i, VoidCallback onTap, {bool big = false}) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: big ? 52 : 40,
            height: big ? 52 : 40,
            decoration: BoxDecoration(color: big ? a : Colors.white.withValues(alpha: .1), shape: BoxShape.circle),
            child: Icon(i, size: big ? 22 : 17, color: big ? onAccent(a) : Colors.white),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 12, 26, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 44,
          child: Row(children: [
            Text(fmtTime(now), style: const TextStyle(fontFamily: 'GeistMono', color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            Expanded(child: Text(fmtShortDay(now, now), style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w500))),
            tab('today', Ic.sun, 'Hoy'),
            const SizedBox(width: 4),
            tab('focus', Ic.timer, 'Focus'),
            const SizedBox(width: 6),
            GestureDetector(onTap: DeskIslandHost.showApp, child: const Icon(Ic.maximize2, size: 15, color: Colors.white54)),
          ]),
        ),
        const SizedBox(height: 12),
        if (widget.tab == 'focus')
          Expanded(
            child: Row(children: [
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.stopwatch ? 'Cronómetro' : (f.phase == FocusPhase.work ? 'Concentración' : 'Descanso'),
                      style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w500)),
                  Text(widget.mmss(f.stopwatch ? f.elapsed : f.remaining),
                      style: const TextStyle(fontFamily: 'GeistMono', color: Colors.white, fontSize: 52, fontWeight: FontWeight.w500, height: 1.1)),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(value: f.progress.clamp(0, 1), minHeight: 5, backgroundColor: Colors.white12, color: a),
                  ),
                ]),
              ),
              const SizedBox(width: 24),
              btn(Ic.rotateCcw, f.reset),
              const SizedBox(width: 10),
              btn(f.running ? IcF.pause : IcF.play, () => f.running ? f.pause() : f.start(), big: true),
              const SizedBox(width: 10),
              btn(Ic.skipForward, f.skip),
            ]),
          )
        else ...[
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .07), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Icon(Ic.plus, size: 16, color: a),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _add,
                  focusNode: _focus,
                  onSubmitted: _submit,
                  cursorColor: a,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 14),
                  decoration: const InputDecoration(
                    hintText: 'Añadir para hoy… (Intro)',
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
          const SizedBox(height: 10),
          if (widget.tasks.isEmpty)
            const SizedBox(height: 52, child: Center(child: Text('Todo hecho por hoy', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.w500))))
          else
            for (final t in widget.tasks.take(5))
              SizedBox(
                height: 40,
                child: Row(children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      AppState.instance.complete(t);
                    },
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.white38, width: 1.6)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 14))),
                  if (t.hasTime) Text(fmtTime(t.due!), style: const TextStyle(fontFamily: 'GeistMono', color: Colors.white54, fontSize: 12)),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () {
                      f.setTask(t.id);
                      f.start();
                      widget.onTab('focus');
                    },
                    child: const Icon(IcF.play, size: 14, color: Colors.white38),
                  ),
                ]),
              ),
        ],
      ]),
    );
  }
}
