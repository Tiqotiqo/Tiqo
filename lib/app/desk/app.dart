import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../../ui/common.dart' show fmtTime, fmtShortDay;
import '../../ui/focus/focus_view.dart';
import '../icons.dart';
import '../theme.dart';
import 'host.dart';
import 'shape.dart';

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

class DeskIsland extends StatefulWidget {
  const DeskIsland({super.key});

  @override
  State<DeskIsland> createState() => _DeskIslandState();
}

class _DeskIslandState extends State<DeskIsland> with TickerProviderStateMixin {
  static const _spring = SpringDescription(mass: 1, stiffness: 380, damping: 29);

  late final AnimationController _morph = AnimationController.unbounded(vsync: this, value: 1)..addListener(_sendShape);
  late IslandShape _from;
  late IslandShape _to;
  _Mode _mode = _Mode.pill;
  String _tab = 'today';
  String? _card;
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
  bool _wasRunning = false;

  IslandShape get _shape => IslandShape.lerp(_from, _to, _morph.value);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ratio = MediaQuery.devicePixelRatioOf(context);
    if (!_started) {
      _started = true;
      _from = _to = _target();
      DeskIslandHost.hidden.addListener(_hiddenChanged);
      DeskIslandHost.blurred.addListener(_stopTyping);
      _clock = Timer.periodic(const Duration(seconds: 15), (_) {
        _checkDue();
        if (mounted) setState(() {});
      });
    }
    _sent = null;
    _sendShape();
  }

  @override
  void dispose() {
    DeskIslandHost.hidden.removeListener(_hiddenChanged);
    DeskIslandHost.blurred.removeListener(_stopTyping);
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
          Icon(IcF.circleCheck, size: 13, color: _today(s).isEmpty ? const Color(0xFF62C37A) : Colors.white38),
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
