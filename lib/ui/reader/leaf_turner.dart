import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../kit.dart';
import 'page_curl.dart';
import 'reader_skin.dart';

const _leafEase = Cubic(.42, 0, .24, 1);

class LeafTurner extends StatefulWidget {
  const LeafTurner({super.key, required this.count, required this.start, required this.sheet, required this.two, required this.curl, required this.skin, required this.onLand, required this.onEdge, required this.stamp});
  final int count;
  final int start;
  final Widget Function(int i, bool live) sheet;
  final bool two;
  final bool curl;
  final ReaderSkin skin;
  final ValueChanged<int> onLand;

  final ValueChanged<int> onEdge;

  final Object stamp;

  @override
  State<LeafTurner> createState() => LeafTurnerState();
}

class LeafTurnerState extends State<LeafTurner> with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(vsync: this, lowerBound: -1, upperBound: 1, value: 0);
  late int at = widget.start.clamp(0, max(0, widget.count - 1));
  final _keys = <int, GlobalKey>{};
  CurlShots? _shots;
  bool _shooting = false, _noCurl = false, _held = false;
  double _pull = 0, _tilt = 1;
  int _going = 0, _peeked = 0;

  bool get _curl => widget.curl && !_noCurl;
  bool get resting => _slide.value == 0 && _going == 0;
  double get _wide => (context.findRenderObject() as RenderBox?)?.size.width ?? 1;
  double get _tall => (context.findRenderObject() as RenderBox?)?.size.height ?? 1;
  bool _has(int i) => i >= 0 && i < widget.count;

  @override
  void didUpdateWidget(LeafTurner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stamp != widget.stamp) {
      _keys.clear();
      _drop();
      _going = _peeked = 0;
      _held = false;
      _slide.value = 0;
      at = widget.start;
    }
    at = at.clamp(0, max(0, widget.count - 1));
  }

  @override
  void dispose() {
    _shots?.dispose();
    _slide.dispose();
    super.dispose();
  }

  void jump(int i) {
    _going = _peeked = 0;
    _slide.value = 0;
    _drop();
    setState(() => at = i.clamp(0, widget.count - 1));
  }

  void turn(int dir, {bool still = false}) {
    if (_going != 0) _land();
    if (!_has(at + dir)) {
      _slide.animateTo(0, duration: Mo.base, curve: Mo.settle);
      return widget.onEdge(dir);
    }
    _going = dir;
    if (reduceMotion || still) return _land();
    if (_peeked == -dir) _slide.value = 0;
    final left = (dir - _slide.value).abs().clamp(.3, 1.0), held = _slide.value != 0 && _peeked == 0;
    _peeked = 0;
    if (_slide.value == 0) _tilt = 1;
    _slide.animateTo(dir.toDouble(), duration: Duration(milliseconds: (_curl ? 340 + 300 * left : Mo.panel.inMilliseconds * 1.35 * left).round()), curve: _curl && !held ? _leafEase : Mo.settle).whenCompleteOrCancel(() {
      if (mounted && _going == dir && _slide.value == dir) _land();
    });
  }

  void _land() {
    final to = at + _going;
    final moved = _going != 0 && _has(to);
    _going = 0;
    _slide.value = 0;
    _drop();
    if (!moved) return;
    setState(() => at = to);
    widget.onLand(to);
  }

  void grab(double y) {
    if (_going != 0) _land();
    _pull = _peeked != 0 ? _slide.value : 0;
    _peeked = 0;
    _held = true;
    _slide.stop();
    _tilt = y > _tall * .42 ? 1 : -1;
  }

  void drag(double dx) {
    _pull -= dx / _wide;
    final dir = _pull > 0 ? 1 : -1;
    _slide.value = _has(at + dir) ? _pull.clamp(-1.0, 1.0) : dir * .08 * (1 - exp(-_pull.abs() * 4));
  }

  void release(double speed) {
    if (!_held) return;
    _held = false;
    final v = -speed / _wide, dir = _pull > 0 ? 1 : -1;
    if ((_pull.abs() > .3 && v * dir > -.4) || v * dir > .6) return turn(dir);
    _back();
  }

  void _back() => _slide.animateTo(0, duration: Mo.slow, curve: Mo.settle).whenCompleteOrCancel(() {
        if (mounted && _slide.value == 0 && _going == 0) _drop();
      });

  void peek(int dir, [double y = 0]) {
    if (dir == _peeked || _held || _going != 0) return;
    if (dir != 0 && (_slide.value != 0 || !_curl || reduceMotion || !_has(at + dir))) return;
    _peeked = dir;
    if (dir == 0) return _back();
    _tilt = y > _tall * .42 ? 1 : -1;
    _slide.animateTo(dir * .06, duration: Mo.slow, curve: Mo.settle);
  }

  void _drop() {
    final s = _shots;
    _shots = null;
    if (s != null) WidgetsBinding.instance.addPostFrameCallback((_) => s.dispose());
  }

  void arrived() {
    if (_shots case CurlShots(:final int lo, :final int hi)) _shoot(lo, hi);
  }

  void _shoot(int lo, int hi) {
    if (_shooting) return;
    _shooting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _shooting = false;
      if (!mounted) return;
      final a = _keys[lo]?.currentContext?.findRenderObject(), b = _keys[hi]?.currentContext?.findRenderObject();
      if (a is! RenderRepaintBoundary || b is! RenderRepaintBoundary) return;
      try {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final next = CurlShots(lo, hi, a.toImageSync(pixelRatio: dpr), b.toImageSync(pixelRatio: dpr), dpr);
        _drop();
        setState(() => _shots = next);
      } catch (_) {
        setState(() => _noCurl = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_keys.length > 12) _keys.removeWhere((k, _) => k != at);
    final made = <int, Widget>{};
    Widget still(int i) => made[i] ??= RepaintBoundary(key: _keys[i] ??= GlobalKey(), child: ColoredBox(color: widget.skin.page, child: widget.sheet(i, i == at)));
    return AnimatedBuilder(
      animation: _slide,
      builder: (context, _) => LayoutBuilder(builder: (context, c) {
        final v = _slide.value, w = c.maxWidth;
        if (v == 0) return Stack(fit: StackFit.expand, children: [still(at)]);
        final next = at + (v > 0 ? 1 : -1), other = _has(next) ? next : null;
        if (_curl && other != null) {
          final lo = min(at, other), hi = max(at, other), shots = _shots;
          final fits = shots != null && shots.lo == lo && shots.hi == hi;
          if (!fits) _shoot(lo, hi);
          return Stack(fit: StackFit.expand, children: [
            still(other),
            still(at),
            if (fits) CustomPaint(painter: CurlPainter(shots: shots, turned: v > 0 ? v : 1 + v, two: widget.two, skin: widget.skin, tilt: _tilt)),
          ]);
        }
        final under = v > 0 ? other : at, over = v > 0 ? at : other;
        final x = over == null ? -v * w : (v > 0 ? -v * w : (-1 - v) * w);
        final open = over == null ? 0.0 : -x / w;
        return Stack(fit: StackFit.expand, children: [
          if (under != null)
            Transform.translate(
              offset: Offset(over == null ? x : (1 - open) * w * .14, 0),
              child: Stack(fit: StackFit.expand, children: [
                still(under),
                IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: (widget.skin.dark ? .42 : .16) * (1 - open)))),
              ]),
            )
          else
            ColoredBox(color: Color.lerp(widget.skin.page, Colors.black, .2)!),
          if (over != null)
            Transform.translate(
              offset: Offset(x, 0),
              child: DecoratedBox(
                decoration: BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .5 * (1 - open).clamp(0, 1)), blurRadius: 32, offset: const Offset(6, 0))]),
                child: still(over),
              ),
            ),
        ]);
      }),
    );
  }
}
