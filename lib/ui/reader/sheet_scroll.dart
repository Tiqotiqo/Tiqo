import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit.dart';
import 'reader_kit.dart';
import 'reader_skin.dart';
import 'sheets.dart';

class SheetScroll extends StatefulWidget {
  const SheetScroll({super.key, required this.source, required this.prefs, required this.ctl, required this.start, required this.outline, required this.bottom, required this.onWide});
  final SheetSource source;
  final ReaderPrefs prefs;
  final ReaderCtl ctl;
  final String start;
  final List<OutlineItem> outline;
  final double bottom;

  final ValueChanged<double> onWide;

  @override
  State<SheetScroll> createState() => _SheetScrollState();
}

class _SheetScrollState extends State<SheetScroll> implements ReaderPort {
  final _scroll = _Exact();
  Size _box = Size.zero;
  double _wide = 0;
  List<double> _tops = const [0];
  late (int, double) _at = widget.source.at(widget.start);
  Timer? _tell;
  ReadMove _next = ReadMove.turn;

  SheetSource get src => widget.source;

  double get _eye => _box.height / 3;

  @override
  void initState() {
    super.initState();
    widget.ctl
      ..port = this
      ..zoom = _zoom;
    _scroll.addListener(_moved);
  }

  void _zoom(int d) => widget.onWide((widget.prefs.strip + d * .1).clamp(ReaderPrefs.minStrip, 1).toDouble());

  @override
  void didUpdateWidget(SheetScroll old) {
    super.didUpdateWidget(old);
    widget.ctl.port = this;
    if (old.outline != widget.outline) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _report(ReadMove.still) : null);
  }

  @override
  void dispose() {
    _tell?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  double _offset((int, double) at) {
    final max0 = max(0.0, _tops.last + _foot - _box.height);
    return (at.$2 == 0 ? _tops[at.$1] : _tops[at.$1] + (_tops[at.$1 + 1] - _tops[at.$1]) * at.$2 - _eye).clamp(0, max0).toDouble();
  }

  double get _foot => widget.bottom + 128;

  void _fit(Size box) {
    final wide = (box.width * widget.prefs.strip).roundToDouble();
    if (box == _box && wide == _wide) return;
    _box = box;
    _wide = wide;
    final tops = <double>[0];
    for (var i = 0; i < src.count; i++) {
      tops.add(tops.last + max(1.0, (wide * src.ratio(i)).roundToDouble()));
    }
    _tops = tops;
    _scroll.put(_offset(_at));
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _report(ReadMove.still) : null);
  }

  int _under(double y) {
    var lo = 0, hi = src.count - 1;
    while (lo < hi) {
      final m = (lo + hi + 1) >> 1;
      _tops[m] <= y ? lo = m : hi = m - 1;
    }
    return lo;
  }

  void _moved() {
    if (!_scroll.hasClients || _wide == 0) return;
    final y = _scroll.offset + _eye, i = _under(y);
    _at = (i, ((y - _tops[i]) / (_tops[i + 1] - _tops[i])).clamp(0.0, 1.0));
    _tell ??= Timer(const Duration(milliseconds: 220), () {
      _tell = null;
      if (!mounted) return;
      final move = _next;
      _next = ReadMove.turn;
      _report(move);
    });
  }

  void _report(ReadMove move) {
    if (_wide == 0) return;
    final i = _at.$1, was = widget.ctl.now.value;
    final seen = _scroll.hasClients ? _scroll.offset + _box.height : _tops[i] + _box.height;
    final now = src.now(i, i, widget.outline, move: move, last: i == src.count - 1 && seen >= _tops.last - 2);
    if (move != ReadMove.turn || was?.place != now.place || was?.last != now.last) widget.ctl.now.value = now;
    widget.ctl.onExact?.call(src.placeOf(i, _at.$2));
  }

  void _by(double d, Duration t) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (d > 0 && p.extentAfter < 2) return widget.ctl.onEnd?.call();
    final to = (_scroll.offset + d).clamp(p.minScrollExtent, p.maxScrollExtent);
    reduceMotion ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: t, curve: Mo.settle);
  }

  @override
  void turn(int dir) => _by(dir * _box.height * .88, Mo.panel);

  @override
  void nudge(int dir) => _by(dir * 120, Mo.fast);

  @override
  void go(String place, {int? to, bool light = false}) {
    if (!_scroll.hasClients) return;
    _at = src.at(place);
    _next = ReadMove.jump;
    _scroll.jumpTo(_offset(_at));
    _tell?.cancel();
    _tell = null;
    _next = ReadMove.turn;
    _at = src.at(place);
    _report(ReadMove.jump);
  }

  @override
  void clear() => widget.ctl.pick.value = null;

  @override
  void refresh() {}

  void _wheel(PointerSignalEvent e) {
    if (e is PointerScrollEvent && HardwareKeyboard.instance.isControlPressed) {
      GestureBinding.instance.pointerSignalResolver.register(e, (_) => _zoom(e.scrollDelta.dy > 0 ? -1 : 1));
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        _fit(c.biggest);
        final skin = widget.prefs.skin, px = sheetPx(_wide, MediaQuery.devicePixelRatioOf(context));
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.ctl.onCenter?.call(),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false, dragDevices: PointerDeviceKind.values.toSet()),
            child: CustomScrollView(
              controller: _scroll,
              cacheExtent: _box.height * 1.5,
              slivers: [
                SliverVariedExtentList.builder(
                  itemCount: src.count,
                  itemExtentBuilder: (i, _) => i < 0 || i >= src.count ? null : _tops[i + 1] - _tops[i],
                  itemBuilder: (_, i) => Listener(
                    onPointerSignal: _wheel,
                    child: Center(child: SizedBox(width: _wide, height: double.infinity, child: SheetPicture(source: src, page: i, px: px, blank: skin.bar, faint: skin.faint))),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: _foot,
                    child: Padding(padding: EdgeInsets.only(bottom: widget.bottom), child: Center(child: InkBtn(widget.ctl.endLabel, skin: skin, onTap: () => widget.ctl.onEnd?.call()))),
                  ),
                ),
              ],
            ),
          ),
        );
      });
}

class _Exact extends ScrollController {
  double _first = 0;

  @override
  double get initialScrollOffset => _first;

  void put(double o) {
    _first = o;
    if (hasClients) position.correctPixels(o);
  }
}
