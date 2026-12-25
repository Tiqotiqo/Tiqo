import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../common.dart';
import '../kit.dart';
import 'leaf_turner.dart';
import 'pdf_body.dart' show inTone, joinLines, paintSheetMarks, pdfBoxes;
import 'read_marks.dart';
import 'reader_kit.dart';
import 'reader_skin.dart';
import 'sheets.dart';

List<List<int>> pairSheets(int count, double Function(int i) ratio, {required bool two}) {
  if (!two) return [for (var i = 0; i < count; i++) [i]];
  final out = <List<int>>[];
  for (var i = 0; i < count;) {
    if (i == 0 || i + 1 >= count || ratio(i) < 1 || ratio(i + 1) < 1) {
      out.add([i]);
      i++;
    } else {
      out.add([i, i + 1]);
      i += 2;
    }
  }
  return out;
}

class SheetBook extends StatefulWidget {
  const SheetBook({super.key, required this.source, required this.prefs, required this.ctl, required this.start, required this.marks, required this.insets, required this.outline});
  final SheetSource source;
  final ReaderPrefs prefs;
  final ReaderCtl ctl;
  final String start;
  final List<ReadMark> marks;
  final EdgeInsets insets;
  final List<OutlineItem> outline;

  @override
  State<SheetBook> createState() => _SheetBookState();
}

typedef _Sel = ({int page, int a, int z});

class _SheetBookState extends State<SheetBook> with TickerProviderStateMixin implements ReaderPort {
  final _turner = GlobalKey<LeafTurnerState>();
  late final _zoomer = AnimationController(vsync: this, duration: Mo.panel);
  final _view = ValueNotifier<(double, Offset)>((1, Offset.zero));
  final _sel = ValueNotifier<_Sel?>(null);
  final _boxes = <int, GlobalKey>{};
  final _letters = <int, PdfPageText>{};
  final _links = <int, List<PdfLink>>{};
  late int _page = widget.source.at(widget.start).$1;
  List<List<int>> _spreads = const [];
  Size _box = Size.zero;
  bool _two = false;
  double _sharp = 1;
  (int, List<List<double>>)? _lit;
  int _ask = 0;

  SheetSource get src => widget.source;
  PdfSheets? get _pdf => src is PdfSheets ? src as PdfSheets : null;
  bool get _rtl => widget.prefs.rtl;
  double get _z => _view.value.$1;
  int get _lead => _spreadOf(_page);

  @override
  void initState() {
    super.initState();
    widget.ctl
      ..port = this
      ..zoom = (d) => _zoomTo((_z * (d > 0 ? 1.25 : .8)).clamp(1, 4), _box.center(Offset.zero));
    _zoomer.addListener(_zooming);
  }

  @override
  void didUpdateWidget(SheetBook old) {
    super.didUpdateWidget(old);
    widget.ctl.port = this;
    if (old.outline != widget.outline || old.prefs.rtl != widget.prefs.rtl) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _report(ReadMove.still) : null);
  }

  @override
  void dispose() {
    _settle?.cancel();
    _zoomer.dispose();
    _view.dispose();
    _sel.dispose();
    super.dispose();
  }


  int _spreadOf(int page) {
    for (final (i, s) in _spreads.indexed) {
      if (s.last >= page) return i;
    }
    return max(0, _spreads.length - 1);
  }

  int _seat(int spread) => _rtl ? _spreads.length - 1 - spread : spread;

  void _fit(Size box) {
    final two = widget.prefs.opensInTwo(box) && src.ratio(src.count > 1 ? 1 : 0) >= 1;
    if (box == _box && two == _two && _spreads.isNotEmpty) return;
    _box = box;
    _two = two;
    _spreads = pairSheets(src.count, src.ratio, two: two);
    _view.value = (1, Offset.zero);
    _sharp = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _report(ReadMove.still) : null);
  }

  List<(int, Rect)> _lay(List<int> s) {
    final i = widget.insets, room = Rect.fromLTRB(i.left, i.top, _box.width - i.right, _box.height - i.bottom);
    Size fit(int p, double w, double h) {
      final k = src.ratio(p), wide = min(w, h / k);
      return Size(wide, wide * k);
    }

    if (!_two || (s.length == 1 && src.ratio(s.first) < 1)) {
      final z = fit(s.first, room.width, room.height);
      return [(s.first, Rect.fromCenter(center: room.center, width: z.width, height: z.height))];
    }
    final half = room.width / 2;
    final tall = s.map((p) => fit(p, half, room.height).height).reduce(min);
    return [
      for (final (k, p) in s.indexed)
        () {
          final w = tall / src.ratio(p);
          final right = (s.length == 1 ? p == 0 : k == 1) != _rtl;
          return (p, Rect.fromLTWH(right ? room.center.dx : room.center.dx - w, room.center.dy - tall / 2, w, tall));
        }(),
    ];
  }


  List<int> get _shown => _spreads.isEmpty ? [_page] : _spreads[_lead];

  Future<void> _report(ReadMove move) async {
    if (!mounted || _spreads.isEmpty) return;
    final s = _shown, ask = ++_ask;
    widget.ctl.now.value = src.now(s.first, s.last, widget.outline, move: move);
    _ready();
    try {
      final t = [for (final p in s) await src.textOf(p)].where((t) => t.isNotEmpty).join('\n\n');
      if (!mounted || ask != _ask || t.isEmpty) return;
      widget.ctl.now.value = src.now(s.first, s.last, widget.outline, text: t, move: ReadMove.still);
    } catch (_) {}
  }

  Future<void> _ready() async {
    final here = _lead, pdf = _pdf, shown = _shown;
    for (final k in [here + 1, here - 1]) {
      if (k < 0 || k >= _spreads.length) continue;
      for (final (p, r) in _lay(_spreads[k])) {
        precacheImage(SheetImage(src, p, _px(r)), context, onError: (_, _) {});
      }
    }
    _letters.removeWhere((k, _) => !shown.contains(k));
    _links.removeWhere((k, _) => !shown.contains(k));
    if (pdf == null) return;
    for (final p in shown) {
      try {
        final t = await pdf.letters(p), l = await pdf.links(p);
        if (!mounted || !_shown.contains(p)) return;
        _letters[p] = t;
        _links[p] = l;
      } catch (_) {}
    }
  }

  int _px(Rect r) => sheetPx(r.width * _sharp, MediaQuery.devicePixelRatioOf(context));

  @override
  void turn(int dir) {
    if (dir < 0 && _lead == 0) return;
    if (_z > 1) {
      clear();
      final to = _lead + dir;
      if (to >= _spreads.length) return widget.ctl.onEnd?.call();
      _turner.currentState?.turn(_rtl ? -dir : dir, still: true);
      _view.value = (_z, _held(_z, Offset(_view.value.$2.dx, dir > 0 ? 0 : -double.infinity)));
      return;
    }
    clear();
    _turner.currentState?.turn(_rtl ? -dir : dir);
  }

  @override
  void nudge(int dir) => _z > 1 ? _pan(Offset(0, -dir * 120.0)) : turn(dir);

  void _landed(int seat) {
    setState(() => _page = _spreads[_seat(seat)].first);
    _report(ReadMove.turn);
  }

  @override
  void go(String place, {int? to, bool light = false}) {
    final (p, _) = src.at(place);
    clear();
    setState(() => _page = p);
    _turner.currentState?.jump(_seat(_lead));
    _view.value = (1, Offset.zero);
    _report(ReadMove.jump);
    if (light && place.contains(':') && _pdf != null) _light(p, int.tryParse(place.split(':').last) ?? 0, to ?? 1);
  }

  Future<void> _light(int page, int char, int length) async {
    final t = await _pdf!.letters(page);
    final end = min(t.fullText.length, char + length);
    if (!mounted || end <= char) return;
    final lit = (page, pdfBoxes(PdfPageTextRange(pageText: t, start: char, end: end)));
    setState(() => _lit = lit);
    Future.delayed(const Duration(seconds: 2), () => mounted && identical(_lit, lit) ? setState(() => _lit = null) : null);
  }

  @override
  void clear() {
    _sel.value = null;
    widget.ctl.pick.value = null;
  }

  @override
  void refresh() {
    if (mounted) setState(() {});
  }


  (double, Offset) _from = (1, Offset.zero), _to = (1, Offset.zero);

  void _zooming() {
    final k = Mo.settle.transform(_zoomer.value);
    _view.value = (_from.$1 + (_to.$1 - _from.$1) * k, Offset.lerp(_from.$2, _to.$2, k)!);
    if (_zoomer.isCompleted) _sharpen();
  }

  Offset _held(double z, Offset o) => Offset(o.dx.clamp(_box.width * (1 - z), 0).toDouble(), o.dy.clamp(_box.height * (1 - z), 0).toDouble());

  void _zoomTo(double z, Offset at, {bool now = false}) {
    widget.ctl.pick.value = null;
    final (was, off) = _view.value;
    final to = z < 1.03 ? 1.0 : z;
    final next = (to, _held(to, at - (at - off) * (to / was)));
    if (now || reduceMotion) {
      _view.value = next;
      if (!now) _sharpen();
      return;
    }
    _from = _view.value;
    _to = next;
    _zoomer.forward(from: 0);
  }

  void _pan(Offset d) => _view.value = (_z, _held(_z, _view.value.$2 + d));

  void _sharpen() {
    final s = _z <= 1.05 ? 1.0 : (_z <= 2 ? 2.0 : 3.0);
    if (s != _sharp) setState(() => _sharp = s);
  }


  RenderBox? _rb(int page) {
    final r = _boxes[page]?.currentContext?.findRenderObject();
    return r is RenderBox && r.attached && r.hasSize ? r : null;
  }

  ({int page, int at, int char, PdfPoint point})? _hit(Offset global, {bool near = false, int? only}) {
    final pdf = _pdf;
    if (pdf == null) return null;
    for (final p in only != null ? [only] : _shown) {
      final t = _letters[p], r = _rb(p);
      if (r == null) continue;
      final l = r.globalToLocal(global);
      if (only == null && !(Offset.zero & r.size).inflate(near ? 24 : 0).contains(l)) continue;
      final page = pdf.doc.pages[p], pt = l.toPdfPoint(page: page, scaledPageSize: r.size);
      if (t == null || t.charRects.isEmpty) return near ? null : (page: p, at: -1, char: -1, point: pt);
      var best = -1;
      var far = double.infinity;
      for (var i = 0; i < t.charRects.length; i++) {
        final c = t.charRects[i];
        if (c.right <= c.left && c.top <= c.bottom) continue;
        final dx = pt.x < c.left ? c.left - pt.x : max(0.0, pt.x - c.right), dy = pt.y > c.top ? pt.y - c.top : max(0.0, c.bottom - pt.y);
        final d = dx + dy * 3;
        if (d < far) {
          far = d;
          best = i;
          if (d == 0) break;
        }
      }
      if (best < 0 || (!near && far > 9)) return (page: p, at: -1, char: -1, point: pt);
      final c = t.charRects[best];
      return (page: p, at: best + (pt.x > (c.left + c.right) / 2 ? 1 : 0), char: best, point: pt);
    }
    return null;
  }

  (int, int) _word(int page, int at) {
    final t = _letters[page]!.fullText;
    if (t.isEmpty) return (0, 0);
    var a = at.clamp(0, t.length - 1), z = a;
    final part = RegExp(r'[\p{L}\p{N}_’\x27-]', unicode: true);
    if (!part.hasMatch(t[a])) return (a, a + 1);
    while (a > 0 && part.hasMatch(t[a - 1])) {
      a--;
    }
    while (z < t.length && part.hasMatch(t[z])) {
      z++;
    }
    return (a, z);
  }

  int _first = 0;
  bool _byWord = false;

  bool _selStart(Offset at, {bool word = false}) {
    final h = _hit(at, near: word);
    if (h == null || h.at < 0) return false;
    widget.ctl.pick.value = null;
    _byWord = word;
    _first = word ? h.char : h.at;
    if (word) {
      haptic();
      final (a, z) = _word(h.page, h.char);
      _sel.value = (page: h.page, a: a, z: z);
    } else {
      _sel.value = (page: h.page, a: h.at, z: h.at);
    }
    return true;
  }

  void _selMove(Offset at) {
    final s = _sel.value;
    if (s == null) return;
    final h = _hit(at, near: true, only: s.page);
    if (h == null || h.at < 0) return;
    if (_byWord) {
      final a = _word(s.page, _first), b = _word(s.page, h.char);
      _sel.value = (page: s.page, a: min(a.$1, b.$1), z: max(a.$2, b.$2));
    } else {
      _sel.value = (page: s.page, a: min(_first, h.at), z: max(_first, h.at));
    }
  }

  void _grip(bool start, Offset at) {
    final s = _sel.value;
    if (s == null) return;
    final h = _hit(at, near: true, only: s.page);
    if (h == null || h.at < 0) return;
    widget.ctl.pick.value = null;
    _sel.value = start ? (page: s.page, a: min(h.at, s.z - 1), z: s.z) : (page: s.page, a: s.a, z: max(h.at, s.a + 1));
  }

  List<List<double>> _of(_Sel s) => s.z <= s.a ? const [] : pdfBoxes(PdfPageTextRange(pageText: _letters[s.page]!, start: s.a, end: s.z));

  void _offer() {
    final s = _sel.value;
    if (s == null || s.a >= s.z || !_letters.containsKey(s.page)) return clear();
    final boxes = _of(s);
    final text = _letters[s.page]!.fullText.substring(s.a, s.z).replaceAll(RegExp(r'-\s*\n\s*(?=[a-záéíóúñü])'), '').replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
    final r = _onScreen(s.page, boxes);
    if (text.isEmpty || r == null) return clear();
    widget.ctl.pick.value = ReaderPick(text: text, rect: r, fresh: ReadMark(page: s.page + 1, boxes: boxes, text: text, chapter: widget.ctl.now.value?.chapter ?? ''));
  }

  Rect? _onScreen(int page, List<List<double>> boxes) {
    final r = _rb(page), p = _pdf?.doc.pages[page];
    if (r == null || p == null || boxes.isEmpty) return null;
    final all = [for (final b in boxes) PdfRect(b[0], b[1], b[2], b[3]).toRect(page: p, scaledPageSize: r.size)].reduce((a, b) => a.expandToInclude(b));
    return Rect.fromPoints(r.localToGlobal(all.topLeft), r.localToGlobal(all.bottomRight));
  }


  DateTime _lastTap = DateTime(0);
  Offset _lastAt = Offset.zero;

  void _tapped(TapUpDetails d) {
    final mouse = d.kind == PointerDeviceKind.mouse, now = DateTime.now();
    final twice = now.difference(_lastTap).inMilliseconds < 320 && (d.globalPosition - _lastAt).distance < 24;
    _lastTap = twice ? DateTime(0) : now;
    _lastAt = d.globalPosition;
    if (_sel.value != null || widget.ctl.pick.value != null) {
      clear();
      if (!twice) return;
    }
    final h = _hit(d.globalPosition), x = d.localPosition.dx / _box.width, middle = x > .26 && x < .74;
    if (twice && mouse && h != null && h.at >= 0) {
      final (a, z) = _word(h.page, h.char);
      _byWord = false;
      _sel.value = (page: h.page, a: a, z: z);
      return _offer();
    }
    if (twice && middle) {
      widget.ctl.onCenter?.call();
      return _zoomTo(_z > 1 ? 1 : 2, d.localPosition);
    }
    if (h != null) {
      for (final l in _links[h.page] ?? const <PdfLink>[]) {
        if (!l.rects.any((r) => h.point.x >= r.left && h.point.x <= r.right && h.point.y <= r.top && h.point.y >= r.bottom)) continue;
        if (l.url != null) return widget.ctl.onLink?.call('${l.url}');
        if (l.dest != null) return widget.ctl.onJump?.call('${l.dest!.pageNumber}');
      }
      for (final m in widget.marks.reversed) {
        if (m.flag || m.page != h.page + 1 || !m.boxes.any((b) => h.point.x >= b[0] - 2 && h.point.x <= b[2] + 2 && h.point.y <= b[1] + 2 && h.point.y >= b[3] - 2)) continue;
        final r = _onScreen(h.page, m.boxes);
        if (r != null) widget.ctl.pick.value = ReaderPick(text: m.text, rect: r, mark: m);
        return;
      }
    }
    if (mouse && !_margin(d.localPosition.dx)) return widget.ctl.onCenter?.call();
    if (!middle) return turn((x < .5) == _rtl ? 1 : -1);
    widget.ctl.onCenter?.call();
  }

  bool _margin(double x) {
    final (z, o) = _view.value;
    final all = _lay(_shown).map((e) => e.$2).reduce((a, b) => a.expandToInclude(b)), at = (x - o.dx) / z;
    return at < max(28, all.left) || at > min(_box.width - 28, all.right);
  }

  bool _picking = false, _pulling = false, _pinching = false;
  Offset _last = Offset.zero;
  double _base = 1;

  void _pull(Offset local) {
    clear();
    _pulling = true;
    _turner.currentState?.grab(local.dy);
  }

  void _mouseDown(DragStartDetails d) {
    _picking = _selStart(d.globalPosition);
    if (_picking || _z > 1) return;
    _pull(d.localPosition);
  }

  void _mouseMove(DragUpdateDetails d) {
    if (_picking) return _selMove(d.globalPosition);
    _pulling ? _turner.currentState?.drag(d.delta.dx) : _pan(d.delta);
  }

  void _mouseUp(DragEndDetails d) {
    if (_picking) return _offer();
    if (_pulling) _turner.currentState?.release(d.velocity.pixelsPerSecond.dx);
    _pulling = false;
  }

  void _fingers(ScaleStartDetails d) {
    _last = d.localFocalPoint;
    _base = _z;
    _pinching = false;
    _pulling = false;
    _zoomer.stop();
  }

  void _fingersMove(ScaleUpdateDetails d) {
    final by = d.localFocalPoint - _last;
    _last = d.localFocalPoint;
    if (!_pinching && (d.scale - 1).abs() > .04) {
      _pinching = true;
      _base = _z / d.scale;
      if (_pulling) _turner.currentState?.release(0);
      _pulling = false;
      clear();
    }
    if (_pinching) {
      _zoomTo((_base * d.scale).clamp(1, 4), d.localFocalPoint, now: true);
      return _pan(by);
    }
    if (_z > 1) return _pan(by);
    if (!_pulling) {
      if (by.dx.abs() < by.dy.abs() || by.dx == 0) return;
      _pull(d.localFocalPoint);
    }
    _turner.currentState?.drag(by.dx);
  }

  void _fingersUp(ScaleEndDetails d) {
    if (_pulling) _turner.currentState?.release(d.velocity.pixelsPerSecond.dx);
    _pulling = _pinching = false;
    _sharpen();
  }

  DateTime _lastWheel = DateTime(0);

  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    if (HardwareKeyboard.instance.isControlPressed) {
      _zoomTo((_z * (e.scrollDelta.dy > 0 ? 1 / 1.12 : 1.12)).clamp(1, 4), e.localPosition, now: true);
      _settle?.cancel();
      _settle = Timer(const Duration(milliseconds: 220), () => mounted ? _sharpen() : null);
      return;
    }
    if (_z > 1) return _pan(-e.scrollDelta);
    final d = e.scrollDelta.dy.abs() > e.scrollDelta.dx.abs() ? e.scrollDelta.dy : e.scrollDelta.dx, now = DateTime.now();
    if (d.abs() < 6 || now.difference(_lastWheel).inMilliseconds < 260) return;
    _lastWheel = now;
    turn(d > 0 ? 1 : -1);
  }

  Timer? _settle;

  void _hover(PointerHoverEvent e) {
    if (e.kind != PointerDeviceKind.mouse || _z > 1 || _sel.value != null) return;
    final edge = max(28.0, widget.insets.left * .9), x = e.localPosition.dx;
    _turner.currentState?.peek(x < edge ? -1 : (x > _box.width - edge ? 1 : 0), e.localPosition.dy);
  }

  Map<Type, GestureRecognizerFactory> get _gestures => {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (r) => r.onTapUp = _tapped),
        if (_pdf != null)
          LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 380), supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
            (r) => r
              ..onLongPressStart = ((d) => _selStart(d.globalPosition, word: true))
              ..onLongPressMoveUpdate = ((d) => _selMove(d.globalPosition))
              ..onLongPressEnd = ((_) => _sel.value == null ? null : _offer()),
          ),
        PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
          () => PanGestureRecognizer(supportedDevices: const {PointerDeviceKind.mouse}),
          (r) => r
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = _mouseDown
            ..onUpdate = _mouseMove
            ..onEnd = _mouseUp,
        ),
        ScaleGestureRecognizer: GestureRecognizerFactoryWithHandlers<ScaleGestureRecognizer>(
          () => ScaleGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.trackpad}),
          (r) => r
            ..onStart = _fingers
            ..onUpdate = _fingersMove
            ..onEnd = _fingersUp,
        ),
      };


  Widget _sheet(int p, Rect r, bool live) {
    final skin = widget.prefs.skin, pdf = _pdf;
    Widget face = SheetPicture(source: src, page: p, px: _px(r), blank: pdf != null ? const Color(0xFFFFFFFF) : skin.bar, faint: skin.faint, onReady: () => _turner.currentState?.arrived());
    if (pdf != null) {
      face = CustomPaint(foregroundPainter: _Marks((c, box) => paintSheetMarks(c, box, pdf.doc.pages[p], widget.marks, _lit, widget.prefs)), child: face);
      face = ClipRect(child: inTone(widget.prefs, face));
      if (live) {
        face = CustomPaint(
          foregroundPainter: _Picked(_sel, p, (s) => _letters.containsKey(p) ? joinLines([for (final b in _of(s)) PdfRect(b[0], b[1], b[2], b[3]).toRect(page: pdf.doc.pages[p], scaledPageSize: r.size).inflate(1)]) : const [], Dk.blue.withValues(alpha: skin.dark ? .38 : .26)),
          child: face,
        );
      }
    }
    return SizedBox.expand(key: live ? _boxes[p] ??= GlobalKey() : null, child: face);
  }

  Widget _spread(int seat, bool live) {
    final s = _spreads[_seat(seat)], dark = widget.prefs.skin.dark;
    final laid = _lay(s), all = laid.map((e) => e.$2).reduce((a, b) => a.expandToInclude(b));
    return Stack(children: [
      for (final (p, r) in laid) Positioned.fromRect(rect: r, child: _sheet(p, r, live)),
      if (_two)
        Positioned(
          left: _box.width / 2 - 36,
          width: 72,
          top: src.printed ? 0 : all.top,
          height: src.printed ? _box.height : all.height,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  for (final a in dark ? const [0.0, .2, .42, .14, 0.0] : const [0.0, .05, .13, .03, 0.0]) Colors.black.withValues(alpha: a),
                ], stops: const [0, .38, .5, .6, 1]),
              ),
            ),
          ),
        ),
    ]);
  }

  List<Widget> _grips(_Sel s) {
    final host = context.findRenderObject(), r = _rb(s.page), p = _pdf?.doc.pages[s.page];
    if (!_byWord || host is! RenderBox || r == null || p == null) return const [];
    final l = joinLines([for (final b in _of(s)) PdfRect(b[0], b[1], b[2], b[3]).toRect(page: p, scaledPageSize: r.size)]);
    if (l.isEmpty) return const [];
    Widget grip(bool start, Offset local) {
      final at = host.globalToLocal(r.localToGlobal(local));
      return Positioned(
        left: at.dx - 22,
        top: start ? at.dy - 34 : at.dy - 10,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => _grip(start, d.globalPosition + Offset(0, start ? 18 : -18)),
          onPanEnd: (_) => _offer(),
          child: SizedBox(width: 44, height: 44, child: Center(child: Container(width: 13, height: 13, decoration: BoxDecoration(shape: BoxShape.circle, color: Dk.blue, border: Border.all(color: widget.prefs.skin.page, width: 2))))),
        ),
      );
    }

    return [grip(true, l.first.topLeft), grip(false, l.last.bottomRight)];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        _fit(c.biggest);
        if (_boxes.length > 8) _boxes.removeWhere((k, _) => !_shown.contains(k));
        return Listener(
          onPointerSignal: _wheel,
          child: Stack(fit: StackFit.expand, children: [
            MouseRegion(
              onHover: _hover,
              onExit: (_) => _turner.currentState?.peek(0),
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: _gestures,
                child: ClipRect(
                  child: ValueListenableBuilder(
                    valueListenable: _view,
                    child: LeafTurner(
                      key: _turner,
                      count: _spreads.length,
                      start: _seat(_lead),
                      two: _two,
                      curl: widget.prefs.curl,
                      skin: widget.prefs.skin,
                      stamp: (_box, _two, _rtl, widget.prefs.tone, _spreads.length),
                      sheet: _spread,
                      onLand: _landed,
                      onEdge: (d) => (d > 0) != _rtl ? widget.ctl.onEnd?.call() : null,
                    ),
                    builder: (_, v, child) => Transform(transform: Matrix4.identity()..translateByDouble(v.$2.dx, v.$2.dy, 0, 1)..scaleByDouble(v.$1, v.$1, 1, 1), child: child),
                  ),
                ),
              ),
            ),
            ValueListenableBuilder(valueListenable: _sel, builder: (_, s, _) => s == null ? const SizedBox.shrink() : Stack(children: _grips(s))),
          ]),
        );
      });
}

class _Marks extends CustomPainter {
  const _Marks(this.draw);
  final void Function(Canvas c, Rect box) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_Marks old) => true;
}

class _Picked extends CustomPainter {
  _Picked(this.sel, this.page, this.lines, this.color) : super(repaint: sel);
  final ValueListenable<_Sel?> sel;
  final int page;
  final List<Rect> Function(_Sel s) lines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = sel.value;
    if (s == null || s.page != page) return;
    final p = Paint()..color = color;
    for (final r in lines(s)) {
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)), p);
    }
  }

  @override
  bool shouldRepaint(_Picked old) => true;
}
