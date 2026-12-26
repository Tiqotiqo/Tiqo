import 'dart:math' show max, min;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../app/lang.dart';
import '../app/theme.dart';
import '../ui/kit.dart' show SnapAlign, reduceMotion;
import '../ui/motion/motion.dart' show PullPhysics;
import '../app/dock.dart' show dockMax;
import 'm_kit.dart' show M;

class MSheetRoute<T> extends PopupRoute<T> {
  MSheetRoute({required this.builder, this.themes, this.recede = .06, this.from});
  final WidgetBuilder builder;
  final CapturedThemes? themes;
  final double recede;

  final Rect? from;
  bool _pulled = false;

  @override
  Color? get barrierColor => C.light ? const Color(0x52131110) : Colors.black.withValues(alpha: .55);
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => tr('Close', 'Cerrar');
  @override
  Curve get barrierCurve => Curves.linear;
  @override
  Duration get transitionDuration => Mo.panel;

  @override
  Simulation? createSimulation({required bool forward}) {
    final from = controller?.value ?? 0;
    if (reduceMotion) return _Leave(from, forward ? 1 : 0, .001);
    return forward ? SpringSimulation(Spr.present, from, 1, 0) : _Leave(from, 0, .2);
  }

  double get shown => controller?.value ?? 0;

  void pull(double dy, double span) {
    final c = controller;
    if (c == null || span <= 0) return;
    c.stop();
    _pulled = true;
    c.value -= dy / span;
  }

  void peek(double progress) {
    final c = controller;
    if (c == null) return;
    c.stop();
    c.value = 1 - .16 * Mo.enter.transform(progress.clamp(0.0, 1.0));
  }

  void unpeek() => controller?.animateWith(SpringSimulation(Spr.back, controller!.value, 1, 0));

  void release(double velocity, double span) {
    final c = controller;
    if (c == null || !isActive) return;
    if (velocity > 650 || (velocity > -200 && c.value < .62)) {
      HapticFeedback.selectionClick();
      navigator?.maybePop();
    } else {
      c.animateWith(SpringSimulation(Spr.back, c.value, 1, span <= 0 ? 0 : -velocity / span));
    }
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final page = Builder(builder: builder);
    return themes?.wrap(page) ?? page;
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => AnimatedBuilder(
        animation: Listenable.merge([animation, secondaryAnimation]),
        child: child,
        builder: (_, child) {
          final under = secondaryAnimation.value, v = animation.value;
          if (v >= 1 && animation.status == AnimationStatus.completed) _pulled = false;
          final grow = from != null && !_pulled && !reduceMotion;
          return SnapAlign(
            alignment: Alignment.bottomCenter,
            child: FractionalTranslation(
              translation: Offset(0, grow ? 0 : 1 - v),
              child: ClipRRect(
              clipBehavior: grow && v < 1 ? Clip.antiAlias : Clip.none,
              clipper: grow ? _Grow(from!, v, MediaQuery.sizeOf(context), max(MediaQuery.viewInsetsOf(context).bottom, MediaQuery.viewPaddingOf(context).bottom)) : null,
              child: Opacity(opacity: grow ? (v * 5).clamp(0.0, 1.0) : 1, child: Transform.translate(
                offset: Offset(0, -14 * under),
                child: Transform.scale(
                  scale: 1 - .06 * under,
                  alignment: Alignment.topCenter,
                  child: Opacity(opacity: 1 - .35 * under, child: child),
                ),
              ))),
            ),
          );
        },
      );

  @override
  DelegatedTransitionBuilder? get delegatedTransition => (context, animation, secondaryAnimation, allowSnapshotting, child) => AnimatedBuilder(
        animation: secondaryAnimation,
        child: child,
        builder: (_, child) {
          final v = reduceMotion ? 0.0 : secondaryAnimation.value;
          return Transform.scale(
            scale: 1 - recede * v,
            child: ClipRRect(borderRadius: BorderRadius.circular(R.x2 * v), clipBehavior: v == 0 ? Clip.none : Clip.antiAlias, child: child),
          );
        },
      );
}

class _Grow extends CustomClipper<RRect> {
  const _Grow(this.from, this.v, this.screen, this.low);
  final Rect from;
  final double v;
  final Size screen;

  final double low;

  @override
  RRect getClip(Size size) {
    final start = from.shift(Offset((size.width - screen.width) / 2, size.height - screen.height));
    final r = Rect.lerp(start, Rect.fromLTRB(Sp.sm, 0, size.width - Sp.sm, max(Sp.x3, size.height - low - Sp.sm)), v.clamp(0.0, 1.0))!;
    return RRect.fromRectAndRadius(r, Radius.circular(min(R.x2, r.shortestSide / 2)));
  }

  @override
  bool shouldReclip(_Grow o) => o.v != v || o.from != from || o.screen != screen || o.low != low;
}

class _Leave extends Simulation {
  _Leave(this.from, this.to, this.seconds);
  final double from, to, seconds;

  @override
  double x(double time) => from + (to - from) * Mo.exit.transform((time / seconds).clamp(0.0, 1.0));
  @override
  double dx(double time) => 0;
  @override
  bool isDone(double time) => time >= seconds;
}

class MSheetDrag extends StatefulWidget {
  const MSheetDrag({super.key, required this.child, this.span});
  final Widget child;

  final double? span;

  @override
  State<MSheetDrag> createState() => _MSheetDragState();
}

class _MSheetDragState extends State<MSheetDrag> with WidgetsBindingObserver {
  bool _back = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent e) {
    final r = _route;
    _back = !e.isButtonEvent && r != null && r.isCurrent && !reduceMotion && r.popDisposition == RoutePopDisposition.pop;
    if (_back) r!.peek(e.progress);
    return _back;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent e) {
    if (_back) _route?.peek(e.progress);
  }

  @override
  void handleCancelBackGesture() {
    if (_back) _route?.unpeek();
    _back = false;
  }

  @override
  void handleCommitBackGesture() {
    if (_back && (_route?.isCurrent ?? false)) Navigator.of(context).pop();
    _back = false;
  }

  VelocityTracker? _speed;
  late final _physics = PullPhysics(_consume);

  MSheetRoute<dynamic>? get _route => switch (ModalRoute.of(context)) {
        final MSheetRoute<dynamic> r => r,
        _ => null,
      };
  double _tall = 400;
  double get _span => widget.span ?? _tall;

  double _consume(ScrollMetrics m, double dy) {
    final r = _route;
    if (r == null || m.axisDirection != AxisDirection.down) return dy;
    if (r.shown < 1 || (dy > 0 && m.pixels <= m.minScrollExtent)) _moved = true;
    if (r.shown < 1 && dy < 0) {
      final room = (1 - r.shown) * _span;
      final used = -dy > room ? -room : dy;
      r.pull(used, _span);
      return dy - used;
    }
    if (dy > 0 && m.pixels <= m.minScrollExtent) {
      r.pull(dy, _span);
      return 0;
    }
    return dy;
  }

  void _end(PointerEvent e) {
    final v = _speed?.getVelocity().pixelsPerSecond.dy ?? 0;
    _speed = null;
    final r = _route;
    if (_moved && r != null && r.isCurrent) r.release(v, _span);
    _moved = false;
  }

  bool _moved = false;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (e) {
          _tall = context.size?.height ?? _tall;
          _speed = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.position);
        },
        onPointerMove: (e) {
          _speed?.addPosition(e.timeStamp, e.position);
          if ((_route?.shown ?? 1) < 1) _moved = true;
        },
        onPointerUp: _end,
        onPointerCancel: _end,
        child: GestureDetector(
          onVerticalDragUpdate: (d) {
            _moved = true;
            _route?.pull(d.delta.dy, _span);
          },
          child: ScrollConfiguration(behavior: _PullBehavior(_physics), child: widget.child),
        ),
      );
}

class _PullBehavior extends MaterialScrollBehavior {
  const _PullBehavior(this.physics);
  final PullPhysics physics;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => physics.applyTo(const ClampingScrollPhysics());

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;

  @override
  bool shouldNotify(_PullBehavior old) => old.physics != physics;
}

class MDockMenuRoute extends MSheetRoute<void> {
  MDockMenuRoute({required super.builder, super.themes, this.hasAdd = true}) : super(recede: .04);
  final bool hasAdd;

  static Rect panelOf(BuildContext context) {
    final mq = MediaQuery.of(context);
    final h = (mq.size.height - mq.viewPadding.top - mq.viewPadding.bottom - 6) * .86;
    final w = min(mq.size.width - 16, 600.0);
    return Rect.fromLTWH((mq.size.width - w) / 2, mq.size.height - mq.viewPadding.bottom - 6 - h, w, h);
  }

  Rect _bar(BuildContext context) {
    final mq = MediaQuery.of(context);
    final w = min(mq.size.width - 32, dockMax);
    return Rect.fromLTWH((mq.size.width - w) / 2, mq.size.height - mq.viewPadding.bottom - 64, w - (hasAdd ? 68 : 0), 58);
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => AnimatedBuilder(
        animation: Listenable.merge([animation, secondaryAnimation]),
        child: child,
        builder: (context, child) {
          final v = animation.value, under = secondaryAnimation.value;
          final end = panelOf(context);
          final r = Rect.lerp(_bar(context), end, v)!;
          final radius = 28 + (1 - v);
          final ink = const Interval(.28, .9).transform(v);
          return Stack(children: [
            Positioned.fromRect(
              rect: r,
              child: Opacity(
                opacity: (v * 8).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 1 - .06 * under,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: ColoredBox(
                      color: M.sheet,
                      child: OverflowBox(
                        alignment: Alignment.bottomCenter,
                        minWidth: end.width,
                        maxWidth: end.width,
                        minHeight: end.height,
                        maxHeight: end.height,
                        child: Opacity(opacity: ink * (1 - .35 * under), child: Transform.scale(scale: .94 + .06 * ink, alignment: Alignment.bottomCenter, child: child)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        },
      );
}
