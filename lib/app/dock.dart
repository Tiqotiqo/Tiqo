import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../mobile/m_kit.dart';
import 'icons.dart';
import 'nav.dart';
import 'theme.dart';

final _lead = SpringDescription.withDampingRatio(mass: 1, stiffness: 700, ratio: .82);
final _trail = SpringDescription.withDampingRatio(mass: 1, stiffness: 320, ratio: .82);

const dockHeight = 58.0;
const dockMargin = 14.0;
const _inset = 6.0;

const defaultTabs = [Dest.today, Dest.calendar, Dest.habits, Dest.notes];

const _fallback = [Dest.today, Dest.calendar, Dest.habits, Dest.notes, Dest.focus, Dest.upcoming, Dest.tasks, Dest.countdowns];

List<Dest> dockTabs(AppState s) {
  final raw = s.setting<String>('mobileTabs4', '');
  final list = raw.isEmpty ? defaultTabs : [for (final n in raw.split(',')) ...Dest.values.where((d) => d.name == n)];
  final out = <Dest>[for (final d in list) if (destOn(d) && d != Dest.home) d];
  for (final d in _fallback) {
    if (out.length >= 4) break;
    if (!out.contains(d) && destOn(d)) out.add(d);
  }
  return out.take(4).toList();
}

void pinToDock(Dest d, {int? at}) {
  final s = AppState.instance;
  final tabs = dockTabs(s);
  if (tabs.contains(d)) return;
  final next = [...tabs];
  if (at != null && at >= 0 && at < next.length) {
    next[at] = d;
  } else {
    next[next.length - 1] = d;
  }
  s.setSetting('mobileTabs4', next.map((x) => x.name).join(','));
}

IconData destBold(Dest d) => switch (d) {
      Dest.home => IcF.house,
      Dest.today => IcF.sun,
      Dest.upcoming => IcF.calendarRange,
      Dest.calendar => IcF.calendarDays,
      Dest.tasks => IcF.squareCheck,
      Dest.habits => IcF.flame,
      Dest.board => IcF.board,
      Dest.focus => IcF.timer,
      Dest.matrix => IcF.layoutGrid,
      Dest.countdowns => IcF.hourglass,
      Dest.stats => IcF.chartColumn,
      Dest.settings => IcF.settings,
      Dest.personalize => IcF.palette,
      Dest.notes => IcF.notebook,
      Dest.canvas => IcF.pencilLine,
      Dest.study => IcF.student,
      Dest.files => IcF.file,
      Dest.ai => IcF.sparkle,
    };

IconData destLine(Dest d) => switch (d) {
      Dest.home => Ic.house,
      Dest.today => Ic.sun,
      Dest.upcoming => Ic.calendarRange,
      Dest.calendar => Ic.calendarDays,
      Dest.tasks => Ic.squareCheck,
      Dest.habits => Ic.flame,
      Dest.board => Ic.board,
      Dest.focus => Ic.timer,
      Dest.matrix => Ic.layoutGrid,
      Dest.countdowns => Ic.hourglass,
      Dest.stats => Ic.chartColumn,
      Dest.settings => Ic.settings,
      Dest.personalize => Ic.palette,
      Dest.notes => Ic.notebook,
      Dest.canvas => Ic.pencilLine,
      Dest.study => Ic.student,
      Dest.files => Ic.file,
      Dest.ai => Ic.sparkle,
    };

class Dock extends StatefulWidget {
  const Dock({super.key, required this.child, this.fab, this.selection});
  final Widget child;
  final Widget? fab;
  final Widget? selection;

  @override
  State<Dock> createState() => _DockState();
}

class _DockState extends State<Dock> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _from = AnimationController.unbounded(vsync: this);
  late final _to = AnimationController.unbounded(vsync: this);
  late final _shown = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  late final _compact = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  double _scrollAcc = 0;
  Dest? _lastDest;

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical || n.scrollDelta == null) return false;
    final d = n.scrollDelta!;
    if (n.metrics.pixels <= 8) {
      _scrollAcc = 0;
      if (_compact.value > 0 && _compact.status != AnimationStatus.reverse) _compact.reverse();
      return false;
    }
    _scrollAcc = (d > 0) == (_scrollAcc > 0) ? _scrollAcc + d : d;
    if (_scrollAcc > 24 && _compact.status != AnimationStatus.forward && _compact.value < 1) _compact.forward();
    if (_scrollAcc < -24 && _compact.status != AnimationStatus.reverse && _compact.value > 0) _compact.reverse();
    return false;
  }
  double _slot = 70;
  int _lastIndex = -1;
  int _target = -1;
  int _down = -1;
  bool _placed = false;
  bool _holding = false;

  bool _kb = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    final v = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final kb = v != null && v.viewInsets.bottom > 0;
    if (kb != _kb && mounted) setState(() => _kb = kb);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _from.dispose();
    _to.dispose();
    _shown.dispose();
    _press.dispose();
    _compact.dispose();
    super.dispose();
  }

  void _glide(int i) {
    _target = i;
    if (i < 0) {
      _shown.reverse();
      return;
    }
    if (_shown.value == 0) {
      _from.value = i.toDouble();
      _to.value = i.toDouble();
    }
    _shown.forward();
    final right = i > (_from.value + _to.value) / 2;
    _from.animateWith(SpringSimulation(right ? _trail : _lead, _from.value, i.toDouble(), _from.velocity));
    _to.animateWith(SpringSimulation(right ? _lead : _trail, _to.value, i.toDouble(), _to.velocity));
  }

  void _go(Dest d) {
    HapticFeedback.selectionClick();
    Nav.instance.go(d);
  }

  double _at(Offset local, int n) => ((local.dx - _inset) / _slot - .5).clamp(0, n - 1).toDouble();

  void _hold(LongPressStartDetails d, int n) {
    _holding = true;
    _press.forward();
    _shown.forward();
    final x = _at(d.localPosition, n);
    _from.value = x;
    _to.value = x;
    _lastIndex = x.round();
    HapticFeedback.selectionClick();
  }

  void _drag(LongPressMoveUpdateDetails d, int n) {
    final x = _at(d.localPosition, n);
    _from.value = x;
    _to.value = x;
    final i = x.round();
    if (i != _lastIndex) {
      _lastIndex = i;
      HapticFeedback.selectionClick();
    }
  }

  void _drop(List<Dest> tabs) {
    _holding = false;
    _press.reverse();
    final i = ((_from.value + _to.value) / 2).round().clamp(0, tabs.length - 1);
    _glide(i);
    if (tabs[i] != Nav.instance.dest) _go(tabs[i]);
  }

  void _tap(TapUpDetails d, List<Dest> tabs) {
    final i = _at(d.localPosition, tabs.length).round();
    if (tabs[i] != Nav.instance.dest) _go(tabs[i]);
    setState(() => _down = -1);
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final s = context.watch<AppState>();
    final tabs = dockTabs(s);
    final n = tabs.length;
    final active = tabs.indexOf(nav.dest);
    if (_lastDest != nav.dest) {
      _lastDest = nav.dest;
      _scrollAcc = 0;
      if (_compact.value > 0) _compact.reverse();
    }
    if (!_placed) {
      _placed = true;
      _from.value = _to.value = active < 0 ? 0 : active.toDouble();
      _shown.value = active < 0 ? 0 : 1;
      _target = active;
    } else if (!_holding && active != _target) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_holding) _glide(active);
      });
    }
    final bottom = MediaQuery.paddingOf(context).bottom;
    final selecting = nav.selecting && widget.selection != null && !_kb;
    final hide = nav.dockHidden || _kb || selecting;
    final reserved = hide && !selecting ? bottom : dockHeight + dockMargin + 6 + bottom;
    final screenW = MediaQuery.sizeOf(context).width;

    return Stack(fit: StackFit.expand, children: [
      Positioned.fill(
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(padding: MediaQuery.paddingOf(context).copyWith(bottom: reserved)),
          child: NotificationListener<ScrollUpdateNotification>(onNotification: _onScroll, child: widget.child),
        ),
      ),
      if (!hide && !(nav.dest == Dest.focus && AppState.instance.setting<String>('focusBgScene', '').isNotEmpty)) Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: reserved + 10,
        child: const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000E0E0E), Color(0xCC0E0E0E), Color(0xF20E0E0E)], stops: [0, .55, 1]),
            ),
          ),
        ),
      ),
      if (!hide) Positioned(
        left: dockMargin,
        right: dockMargin,
        bottom: 6 + bottom,
        height: dockHeight,
        child: AnimatedBuilder(
          animation: Listenable.merge([_from, _to, _press, _shown, _compact]),
          builder: (context, _) {
            final c = Curves.easeInOutCubic.transform(_compact.value);
            final squeeze = 22.0 * c;
            final height = dockHeight - 10 * c;
            final fabW = widget.fab != null ? height + 10 : 0.0;
            final barW = screenW - dockMargin * 2 - fabW - squeeze * 2;
            _slot = (barW - _inset * 2) / n;
            final press = Curves.easeOut.transform(_press.value);
            final left = _inset + _slot * _from.value + 2;
            final right = _inset + _slot * (_to.value + 1) - 2;
            final lensH = height - _inset * 2 + 2 * press;
            return Padding(padding: EdgeInsets.symmetric(horizontal: squeeze), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: {
                  TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                    TapGestureRecognizer.new,
                    (t) => t
                      ..onTapDown = ((d) => setState(() => _down = _at(d.localPosition, n).round()))
                      ..onTapCancel = (() => setState(() => _down = -1))
                      ..onTapUp = ((d) => _tap(d, tabs)),
                  ),
                  LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                    () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 220)),
                    (p) => p
                      ..onLongPressStart = ((d) {
                        setState(() => _down = -1);
                        _hold(d, n);
                      })
                      ..onLongPressMoveUpdate = ((d) => _drag(d, n))
                      ..onLongPressEnd = ((_) => _drop(tabs))
                      ..onLongPressCancel = (() => _drop(tabs)),
                  ),
                },
                child: DockGlass(
                  width: barW,
                  height: height,
                  child: Stack(clipBehavior: Clip.none, children: [
                    if (_shown.value > 0)
                      Positioned(
                        left: left,
                        width: _max(0, right - left),
                        top: (height - lensH) / 2,
                        height: lensH,
                        child: Opacity(
                          opacity: _shown.value,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(lensH / 2),
                              color: Colors.white.withValues(alpha: .10 + .05 * press),
                            ),
                          ),
                        ),
                      ),
                    Positioned.fill(
                      left: _inset,
                      right: _inset,
                      child: Row(children: [
                        for (var i = 0; i < n; i++)
                          _Item(
                            dest: tabs[i],
                            width: _slot,
                            lit: (1 - (((_from.value + _to.value) / 2) - i).abs()).clamp(0.0, 1.0) * _shown.value,
                            down: _down == i,
                          ),
                      ]),
                    ),
                  ]),
                ),
              ),
              if (widget.fab != null) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: height,
                  height: height,
                  child: Center(child: SizedBox(width: height - 10, height: height - 10, child: widget.fab)),
                ),
              ],
            ]));
          },
        ),
      ),
      if (selecting)
        Positioned(
          left: 0,
          right: 0,
          bottom: 6 + bottom,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 40 * (1 - v)), child: child)),
            child: widget.selection!,
          ),
        ),
    ]);
  }
}

double _max(double a, double b) => a > b ? a : b;

class DockGlass extends StatelessWidget {
  const DockGlass({super.key, required this.child, this.width, this.height, this.radius, this.bottomRadius});
  final Widget child;
  final double? width;
  final double? height;
  final double? radius;
  final double? bottomRadius;

  @override
  Widget build(BuildContext context) {
    final top = Radius.circular(radius ?? (height ?? 60) / 2);
    final bottom = Radius.circular(bottomRadius ?? radius ?? (height ?? 60) / 2);
    final r = BorderRadius.vertical(top: top, bottom: bottom);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: const [
          BoxShadow(color: Color(0x80000000), blurRadius: 28, offset: Offset(0, 10)),
          BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1)),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [const Color(0xFF242424).withValues(alpha: .82), const Color(0xFF1A1A1A).withValues(alpha: .86)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: .08)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.dest, required this.width, required this.lit, required this.down});
  final Dest dest;
  final double width;
  final double lit;
  final bool down;

  @override
  Widget build(BuildContext context) {
    final label = destShort(dest);
    final tint = Color.lerp(C.text.withValues(alpha: .55), C.text, lit)!;
    return Semantics(
      button: true,
      selected: lit > .5,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: AnimatedScale(
          scale: down ? .86 : 1,
          duration: Duration(milliseconds: down ? 90 : 260),
          curve: down ? Curves.easeOut : Curves.easeOutBack,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(
              width: 26,
              height: 26,
              child: Stack(alignment: Alignment.center, children: [
                Opacity(opacity: 1 - lit, child: Icon(destLine(dest), size: 24, color: tint)),
                Opacity(opacity: lit, child: Icon(destBold(dest), size: 24, color: tint)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../mobile/m_kit.dart';
import 'icons.dart';
import 'nav.dart';
import 'theme.dart';

final _lead = SpringDescription.withDampingRatio(mass: 1, stiffness: 700, ratio: .82);
final _trail = SpringDescription.withDampingRatio(mass: 1, stiffness: 320, ratio: .82);

const dockHeight = 64.0;
const _short = 52.0;
const dockMargin = 14.0;
const _inset = 6.0;

const defaultTabs = [Dest.today, Dest.calendar, Dest.habits, Dest.notes];

const _fallback = [Dest.today, Dest.calendar, Dest.habits, Dest.notes, Dest.focus, Dest.upcoming, Dest.tasks, Dest.countdowns];

List<Dest> dockTabs(AppState s) {
  final raw = s.setting<String>('mobileTabs4', '');
  final list = raw.isEmpty ? defaultTabs : [for (final n in raw.split(',')) ...Dest.values.where((d) => d.name == n)];
  final out = <Dest>[for (final d in list) if (destOn(d) && d != Dest.home) d];
  for (final d in _fallback) {
    if (out.length >= 4) break;
    if (!out.contains(d) && destOn(d)) out.add(d);
  }
  return out.take(4).toList();
}

void pinToDock(Dest d) {
  final s = AppState.instance;
  final tabs = dockTabs(s);
  if (tabs.contains(d)) return;
  final next = [...tabs.take(3), d];
  s.setSetting('mobileTabs4', next.map((x) => x.name).join(','));
}

IconData destBold(Dest d) => switch (d) {
      Dest.home => IcF.house,
      Dest.today => IcF.sun,
      Dest.upcoming => IcF.calendarRange,
      Dest.calendar => IcF.calendarDays,
      Dest.tasks => IcF.squareCheck,
      Dest.habits => IcF.flame,
      Dest.board => IcF.board,
      Dest.focus => IcF.timer,
      Dest.matrix => IcF.layoutGrid,
      Dest.countdowns => IcF.hourglass,
      Dest.stats => IcF.chartColumn,
      Dest.settings => IcF.settings,
      Dest.personalize => IcF.palette,
      Dest.notes => IcF.notebook,
      Dest.canvas => IcF.pencilLine,
      Dest.study => IcF.student,
      Dest.files => IcF.file,
      Dest.ai => IcF.sparkle,
    };

IconData destLine(Dest d) => switch (d) {
      Dest.home => Ic.house,
      Dest.today => Ic.sun,
      Dest.upcoming => Ic.calendarRange,
      Dest.calendar => Ic.calendarDays,
      Dest.tasks => Ic.squareCheck,
      Dest.habits => Ic.flame,
      Dest.board => Ic.board,
      Dest.focus => Ic.timer,
      Dest.matrix => Ic.layoutGrid,
      Dest.countdowns => Ic.hourglass,
      Dest.stats => Ic.chartColumn,
      Dest.settings => Ic.settings,
      Dest.personalize => Ic.palette,
      Dest.notes => Ic.notebook,
      Dest.canvas => Ic.pencilLine,
      Dest.study => Ic.student,
      Dest.files => Ic.file,
      Dest.ai => Ic.sparkle,
    };

class Dock extends StatefulWidget {
  const Dock({super.key, required this.child, this.fab});
  final Widget child;
  final Widget? fab;

  @override
  State<Dock> createState() => _DockState();
}

class _DockState extends State<Dock> with TickerProviderStateMixin {
  late final _from = AnimationController.unbounded(vsync: this);
  late final _to = AnimationController.unbounded(vsync: this);
  late final _shown = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  late final _fold = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  double _slot = 70;
  int _lastIndex = -1;
  int _target = -1;
  int _down = -1;
  bool _placed = false;
  bool _holding = false;

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _shown.dispose();
    _press.dispose();
    _fold.dispose();
    super.dispose();
  }

  void _glide(int i) {
    _target = i;
    if (i < 0) {
      _shown.reverse();
      return;
    }
    if (_shown.value == 0) {
      _from.value = i.toDouble();
      _to.value = i.toDouble();
    }
    _shown.forward();
    final right = i > (_from.value + _to.value) / 2;
    _from.animateWith(SpringSimulation(right ? _trail : _lead, _from.value, i.toDouble(), _from.velocity));
    _to.animateWith(SpringSimulation(right ? _lead : _trail, _to.value, i.toDouble(), _to.velocity));
  }

  void _go(Dest d) {
    HapticFeedback.selectionClick();
    Nav.instance.go(d);
  }

  double _at(Offset local, int n) => ((local.dx - _inset) / _slot - .5).clamp(0, n - 1).toDouble();

  void _hold(LongPressStartDetails d, int n) {
    _holding = true;
    _press.forward();
    _shown.forward();
    final x = _at(d.localPosition, n);
    _from.value = x;
    _to.value = x;
    _lastIndex = x.round();
    HapticFeedback.selectionClick();
  }

  void _drag(LongPressMoveUpdateDetails d, int n) {
    final x = _at(d.localPosition, n);
    _from.value = x;
    _to.value = x;
    final i = x.round();
    if (i != _lastIndex) {
      _lastIndex = i;
      HapticFeedback.selectionClick();
    }
  }

  void _drop(List<Dest> tabs) {
    _holding = false;
    _press.reverse();
    final i = ((_from.value + _to.value) / 2).round().clamp(0, tabs.length - 1);
    _glide(i);
    if (tabs[i] != Nav.instance.dest) _go(tabs[i]);
  }

  void _tap(TapUpDetails d, List<Dest> tabs) {
    final i = _at(d.localPosition, tabs.length).round();
    if (tabs[i] != Nav.instance.dest) _go(tabs[i]);
    setState(() => _down = -1);
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollUpdateNotification && n.dragDetails != null) {
      final dy = n.scrollDelta ?? 0;
      if (dy > 6 && n.metrics.pixels > 40) _fold.forward();
      if (dy < -6) _fold.reverse();
    }
    if (n.metrics.pixels <= 0) _fold.reverse();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final s = context.watch<AppState>();
    final tabs = dockTabs(s);
    final n = tabs.length;
    final active = tabs.indexOf(nav.dest);
    if (!_placed) {
      _placed = true;
      _from.value = _to.value = active < 0 ? 0 : active.toDouble();
      _shown.value = active < 0 ? 0 : 1;
      _target = active;
    } else if (!_holding && active != _target) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_holding) _glide(active);
      });
    }
    final bottom = MediaQuery.paddingOf(context).bottom;
    final reserved = dockHeight + dockMargin + 6 + bottom;
    final screenW = MediaQuery.sizeOf(context).width;

    return Stack(fit: StackFit.expand, children: [
      Positioned.fill(
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(padding: MediaQuery.paddingOf(context).copyWith(bottom: reserved)),
            child: widget.child,
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: reserved + 10,
        child: const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000E0E0E), Color(0xCC0E0E0E), Color(0xF20E0E0E)], stops: [0, .55, 1]),
            ),
          ),
        ),
      ),
      Positioned(
        left: dockMargin,
        right: dockMargin,
        bottom: 6 + bottom,
        height: dockHeight,
        child: AnimatedBuilder(
          animation: Listenable.merge([_fold, _from, _to, _press, _shown]),
          builder: (context, _) {
            final fold = Curves.easeInOutCubic.transform(_fold.value);
            final fabW = widget.fab != null ? dockHeight + 10 : 0.0;
            final barW = screenW - dockMargin * 2 - fabW;
            final height = lerpDouble(dockHeight, _short, fold)!;
            _slot = (barW - _inset * 2) / n;
            final press = Curves.easeOut.transform(_press.value);
            final left = _inset + _slot * _from.value + 2;
            final right = _inset + _slot * (_to.value + 1) - 2;
            final lensH = height - _inset * 2 + 2 * press;
            return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: {
                  TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                    TapGestureRecognizer.new,
                    (t) => t
                      ..onTapDown = ((d) => setState(() => _down = _at(d.localPosition, n).round()))
                      ..onTapCancel = (() => setState(() => _down = -1))
                      ..onTapUp = ((d) => _tap(d, tabs)),
                  ),
                  LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                    () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 220)),
                    (p) => p
                      ..onLongPressStart = ((d) {
                        setState(() => _down = -1);
                        _hold(d, n);
                      })
                      ..onLongPressMoveUpdate = ((d) => _drag(d, n))
                      ..onLongPressEnd = ((_) => _drop(tabs))
                      ..onLongPressCancel = (() => _drop(tabs)),
                  ),
                },
                child: DockGlass(
                  width: barW,
                  height: height,
                  child: Stack(clipBehavior: Clip.none, children: [
                    if (_shown.value > 0)
                      Positioned(
                        left: left,
                        width: _max(0, right - left),
                        top: (height - lensH) / 2,
                        height: lensH,
                        child: Opacity(
                          opacity: _shown.value,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(lensH / 2),
                              color: Colors.white.withValues(alpha: .10 + .05 * press),
                            ),
                          ),
                        ),
                      ),
                    Positioned.fill(
                      left: _inset,
                      right: _inset,
                      child: Row(children: [
                        for (var i = 0; i < n; i++)
                          _Item(
                            dest: tabs[i],
                            width: _slot,
                            lit: (1 - (((_from.value + _to.value) / 2) - i).abs()).clamp(0.0, 1.0) * _shown.value,
                            down: _down == i,
                            fold: fold,
                          ),
                      ]),
                    ),
                  ]),
                ),
              ),
              if (widget.fab != null) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: height,
                  height: height,
                  child: Center(child: SizedBox(width: height - 10, height: height - 10, child: widget.fab)),
                ),
              ],
            ]);
          },
        ),
      ),
    ]);
  }
}

double _max(double a, double b) => a > b ? a : b;

class DockGlass extends StatelessWidget {
  const DockGlass({super.key, required this.child, this.width, this.height, this.radius, this.bottomRadius});
  final Widget child;
  final double? width;
  final double? height;
  final double? radius;
  final double? bottomRadius;

  @override
  Widget build(BuildContext context) {
    final top = Radius.circular(radius ?? (height ?? 60) / 2);
    final bottom = Radius.circular(bottomRadius ?? radius ?? (height ?? 60) / 2);
    final r = BorderRadius.vertical(top: top, bottom: bottom);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: const [
          BoxShadow(color: Color(0x80000000), blurRadius: 28, offset: Offset(0, 10)),
          BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1)),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [const Color(0xFF242424).withValues(alpha: .82), const Color(0xFF1A1A1A).withValues(alpha: .86)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: .08)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.dest, required this.width, required this.lit, required this.down, required this.fold});
  final Dest dest;
  final double width;
  final double lit;
  final bool down;
  final double fold;

  @override
  Widget build(BuildContext context) {
    final label = destShort(dest);
    final tint = Color.lerp(C.text.withValues(alpha: .55), C.text, lit)!;
    return Semantics(
      button: true,
      selected: lit > .5,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: AnimatedScale(
          scale: down ? .86 : 1,
          duration: Duration(milliseconds: down ? 90 : 260),
          curve: down ? Curves.easeOut : Curves.easeOutBack,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Stack(alignment: Alignment.center, children: [
                Opacity(opacity: 1 - lit, child: Icon(destLine(dest), size: 22, color: tint)),
                Opacity(opacity: lit, child: Icon(destBold(dest), size: 22, color: tint)),
              ]),
            ),
            ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1 - fold,
                child: Opacity(
                  opacity: (1 - fold * 1.8).clamp(0.0, 1.0),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: SizedBox(
                      width: width - 6,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(label,
                            maxLines: 1,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(fontFamily: appFont, fontSize: 11, height: 1.1, fontWeight: lit > .5 ? FontWeight.w700 : FontWeight.w600, color: tint)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
