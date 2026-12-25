import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../logic/epub.dart';
import '../common.dart';
import '../kit.dart';
import 'marker.dart';
import 'page_curl.dart';
import 'page_layout.dart';
import 'read_marks.dart';
import 'reader_kit.dart';
import 'reader_skin.dart';
import 'sheets.dart' show AwayImage;

class EpubBody extends StatefulWidget {
  const EpubBody({super.key, required this.book, this.path = '', required this.prefs, required this.ctl, required this.start, required this.marks, required this.insets});
  final EpubBook book;

  final String path;
  final ReaderPrefs prefs;
  final ReaderCtl ctl;
  final int start;
  final List<ReadMark> marks;
  final EdgeInsets insets;

  @override
  State<EpubBody> createState() => _EpubBodyState();
}

typedef _At = ({int section, int leaf});

const _leafEase = Cubic(.42, 0, .24, 1);
const _inkEase = Cubic(.4, .1, .4, 1);

class InkRun {
  const InkRun({this.id, this.gone, this.was});
  final String? id;
  final ReadMark? gone;
  final int? was;
}

class _EpubBodyState extends State<EpubBody> with TickerProviderStateMixin implements ReaderPort {
  late final _slide = AnimationController(vsync: this, lowerBound: -1, upperBound: 1, value: 0);
  late final _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  final _sel = ValueNotifier<(int, int)?>(null);
  final _spots = <_SliceViewState>{};
  final _made = <int, List<Leaf>>{};
  PageSetter? _setter;
  late int _anchor = widget.start;
  _At? _at;
  bool _two = false;
  Size _box = Size.zero;
  double _pull = 0;
  int _going = 0;
  (int, int)? _lit;
  int _selFrom = 0;
  bool _touchSel = false;

  final _sheets = <_At, GlobalKey>{};
  CurlShots? _shots;
  bool _shooting = false;
  bool _noCurl = false;
  double _tilt = 1;
  bool _mouseTurn = false;

  late final AnimationController _stroke;
  late Map<String, (ReadMark, int)> _known;
  InkRun _run = const InkRun();
  int _peeked = 0;
  bool _held = false;

  final _scroll = ScrollController();
  int _pivot = 0;
  double _nudge = 0;
  Timer? _tell;

  EpubBook get book => widget.book;
  bool get _paged => !widget.prefs.scroll;
  bool get _curl => widget.prefs.curl && !_noCurl;

  @override
  void initState() {
    super.initState();
    _stroke = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
    _known = _marksNow;
    widget.ctl.port = this;
    _scroll.addListener(_scrolled);
    _sel.addListener(_regrip);
    _pivot = book.placeAt(_anchor).$1;
  }

  @override
  void didUpdateWidget(EpubBody old) {
    super.didUpdateWidget(old);
    widget.ctl.port = this;
    if (old.prefs.scroll != widget.prefs.scroll) _repivot();
  }

  @override
  void dispose() {
    _tell?.cancel();
    _shots?.dispose();
    _slide.dispose();
    _flash.dispose();
    _stroke.dispose();
    _sel.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _repivot() {
    final (b, c) = book.placeAt(_anchor);
    _pivot = b;
    _nudge = c.toDouble();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _paged || !_scroll.hasClients) return;
      final l = _setter!.lay(b);
      _scroll.jumpTo(l.count > 0 ? l.lines[l.lineOf(_nudge.round())] : 0);
    });
  }

  List<Leaf> _leaves(int s) {
    final hit = _made[s];
    if (hit != null) return hit;
    if (_made.length > 8) _made.remove(_made.keys.firstWhere((k) => (k - s).abs() > 1, orElse: () => _made.keys.first));
    return _made[s] = _setter!.leaves(s);
  }

  _At _locate(int offset) {
    final (b, c) = book.placeAt(offset);
    final s = book.sectionOf(b);
    final l = _leaves(s);
    var at = 0;
    for (var i = 1; i < l.length; i++) {
      if (l[i].block > b || (l[i].block == b && l[i].char > c)) break;
      at = i;
    }
    return (section: s, leaf: _two ? at - at % 2 : at);
  }

  _At? _beside(_At a, int dir) {
    final step = _two ? 2 : 1;
    final n = a.leaf + dir * step;
    if (n >= 0 && n < _leaves(a.section).length) return (section: a.section, leaf: n);
    final s = a.section + dir;
    if (s < 0 || s >= book.sections.length) return null;
    if (dir > 0) return (section: s, leaf: 0);
    final last = _leaves(s).length - 1;
    return (section: s, leaf: max(0, _two ? last - last % 2 : last));
  }

  void _fit(Size box, double scale) {
    final p = widget.prefs;
    final i = _insetsIn(box);
    final wide = box.width - i.horizontal;
    final two = widget.prefs.opensInTwo(box);
    const gutter = 88.0;
    final room = two ? (wide - gutter) / 2 : wide;
    final type = PageType(prefs: p, width: min(room, p.measure * scale).floorToDouble(), height: max(48, box.height - i.vertical), scale: scale);
    final same = _setter?.type == type && _two == two;
    if (same && _at != null) return;
    if (_setter?.type != type) {
      _setter = PageSetter(book, type);
      _made.clear();
    }
    _sheets.clear();
    _dropShots();
    _two = two;
    _box = box;
    _peeked = 0;
    _slide.value = 0;
    _at = _locate(_anchor);
    if (!_paged) _repivot();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _report(ReadMove.still) : null);
  }

  (int, int) _shown() {
    final a = _at!;
    final l = _leaves(a.section);
    if (l.isEmpty) return (_anchor, _anchor);
    final z = l[min(l.length - 1, a.leaf + (_two ? 1 : 0))];
    return (book.offsetOf(l[a.leaf].block, l[a.leaf].char), book.offsetOf(z.endBlock, z.endChar));
  }

  void _report(ReadMove move) {
    if (_setter == null) return;
    var from = _anchor, to = _anchor;
    if (_paged) {
      (from, to) = _shown();
    } else {
      final r = _visible();
      if (r != null) (from, to) = r;
    }
    final (b, c) = book.placeAt(from);
    final (last, _) = book.placeAt(max(from, to - 1));
    final end = book.starts[book.chapterEnd(b)];
    widget.ctl.now.value = ReaderNow(
      place: '$b:$c',
      from: from,
      to: to,
      total: book.length,
      chapter: book.chapterTitle(last),
      chapterLeft: max(0, end - to),
      text: textBetween(book, from, to),
      move: move,
      last: to >= book.length - 1,
      first: from <= 0,
    );
  }

  @override
  void turn(int dir) {
    if (!_paged) {
      if (!_scroll.hasClients) return;
      final to = (_scroll.offset + dir * (_box.height - widget.insets.vertical) * .88).clamp(_scroll.position.minScrollExtent, _scroll.position.maxScrollExtent);
      if (dir > 0 && _scroll.position.extentAfter < 2) return widget.ctl.onEnd?.call();
      reduceMotion ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: Mo.panel, curve: Mo.settle);
      return;
    }
    if (_going != 0) _land();
    final a = _at;
    if (a == null) return;
    if (_beside(a, dir) == null) {
      _slide.animateTo(0, duration: Mo.base, curve: Mo.settle);
      if (dir > 0) widget.ctl.onEnd?.call();
      return;
    }
    clear();
    _going = dir;
    if (reduceMotion) {
      _land();
      return;
    }
    if (_peeked == -dir) _slide.value = 0;
    final left = (dir - _slide.value).abs().clamp(.3, 1.0), held = _slide.value != 0 && _peeked == 0;
    if (_peeked != 0) _tilt = _slide.value == 0 ? 1 : _tilt;
    _peeked = 0;
    if (_slide.value == 0) _tilt = 1;
    _slide.animateTo(dir.toDouble(), duration: Duration(milliseconds: (_curl ? 340 + 300 * left : Mo.panel.inMilliseconds * 1.35 * left).round()), curve: _curl && !held ? _leafEase : Mo.settle).whenCompleteOrCancel(() {
      if (mounted && _going == dir && _slide.value == dir) _land();
    });
  }

  void _land() {
    final dir = _going;
    _going = 0;
    final n = dir == 0 || _at == null ? null : _beside(_at!, dir);
    _slide.value = 0;
    _dropShots();
    if (n == null) return;
    setState(() => _at = n);
    _anchor = _shown().$1;
    _report(ReadMove.turn);
  }

  @override
  void nudge(int dir) {
    if (_paged || !_scroll.hasClients) return turn(dir);
    final p = _scroll.position, to = (_scroll.offset + dir * 120).clamp(p.minScrollExtent, p.maxScrollExtent);
    reduceMotion ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: Mo.fast, curve: Mo.settle);
  }

  @override
  void go(String place, {int? to, bool light = false}) {
    final p = readPlace(place);
    if (p == null) return;
    final from = book.offsetOf(p.$1, p.$2);
    clear();
    _going = 0;
    _peeked = 0;
    _slide.value = 0;
    _anchor = from;
    if (light) {
      _lit = (from, to ?? from + 1);
      reduceMotion ? _flash.value = 1 : _flash.forward(from: 0);
      Future.delayed(const Duration(milliseconds: 1700), () {
        if (mounted && _lit?.$1 == from) setState(() => _lit = null);
      });
    }
    if (_setter == null) return;
    setState(() => _at = _locate(from));
    if (!_paged) {
      _repivot();
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _report(ReadMove.jump) : null);
    } else {
      _report(ReadMove.jump);
    }
  }

  @override
  void clear() {
    if (_sel.value != null) setState(() => _sel.value = null);
    widget.ctl.pick.value = null;
  }

  @override
  void refresh() {
    if (!mounted) return;
    final now = _marksNow, was = _known;
    final born = [for (final k in now.keys) if (!was.containsKey(k)) k], gone = [for (final k in was.keys) if (!now.containsKey(k)) k];
    final inked = [for (final MapEntry(:key, :value) in now.entries) if (was[key] case (_, final old) when old != value.$2) key];
    _known = now;
    final (run, m) = switch ((born, inked, gone)) {
      ([final k], _, _) => (InkRun(id: k), now[k]!.$1),
      ([], [final k], _) => (InkRun(id: k, was: was[k]!.$2), now[k]!.$1),
      ([], [], [final k]) => (InkRun(gone: was[k]!.$1), was[k]!.$1),
      _ => (const InkRun(), null),
    };
    _run = run;
    if (m != null && !reduceMotion) {
      final long = m.to(book) - m.from(book);
      _stroke.duration = Duration(milliseconds: (260 + long * 2.4).clamp(300, 1300).round());
      _stroke.forward(from: 0);
    } else {
      _stroke.value = 1;
    }
    setState(() {});
  }

  Map<String, (ReadMark, int)> get _marksNow => {for (final m in widget.marks) if (!m.flag) m.id: (m, m.ink)};

  void _peek(int dir, [double y = 0]) {
    if (dir == _peeked || _held || _going != 0) return;
    if (dir != 0 && (_slide.value != 0 || !_curl || reduceMotion || _sel.value != null || _at == null || _beside(_at!, dir) == null)) return;
    _peeked = dir;
    if (dir != 0) _tilt = y > _box.height * .42 ? 1 : -1;
    _slide.animateTo(dir * .06, duration: Mo.slow, curve: Mo.settle).whenCompleteOrCancel(() {
      if (mounted && _slide.value == 0 && _going == 0) _dropShots();
    });
  }

  void _hover(PointerHoverEvent e) {
    if (!_paged || e.kind != PointerDeviceKind.mouse) return;
    _peek(_grabs(e.position) ? (e.localPosition.dx > _box.width / 2 ? 1 : -1) : 0, e.localPosition.dy);
  }


  (int, int)? _visible() {
    final host = context.findRenderObject();
    if (host is! RenderBox || !host.hasSize) return null;
    final top = widget.insets.top - 8, bottom = host.size.height - widget.insets.bottom;
    int? from, to;
    for (final s in _spots) {
      final r = s.rectIn(host);
      if (r == null || r.bottom <= top || r.top >= bottom) continue;
      final l = s.widget.slice.laid;
      final base = book.starts[l.index];
      var a = base, z = base + l.block.weight;
      if (l.text != null) {
        for (var i = 0; i < l.count; i++) {
          if (r.top + l.lines[i + 1] > top) {
            a = base + l.charAt(i);
            break;
          }
        }
        for (var i = l.count - 1; i >= 0; i--) {
          if (r.top + l.lines[i] < bottom) {
            z = base + l.charAt(i + 1);
            break;
          }
        }
      }
      from = from == null ? a : min(from, a);
      to = to == null ? z : max(to, z);
    }
    return from == null ? null : (from, to!);
  }

  void _scrolled() {
    if (_paged) return;
    final r = _visible();
    if (r != null) _anchor = r.$1;
    if (widget.ctl.pick.value != null) widget.ctl.pick.value = null;
    _tell ??= Timer(const Duration(milliseconds: 220), () {
      _tell = null;
      if (mounted && !_paged) _report(ReadMove.turn);
    });
  }


  (_SliceViewState, int)? _hit(Offset global, {bool near = false}) {
    _SliceViewState? best;
    var far = double.infinity;
    for (final s in _spots) {
      if (s.widget.slice.laid.text == null) continue;
      final r = s.rectOn();
      if (r == null || r.right < 0 || r.left > _box.width || !s.widget.live) continue;
      if (r.contains(global)) {
        best = s;
        break;
      }
      if (!near) continue;
      final dx = global.dx < r.left ? r.left - global.dx : max(0.0, global.dx - r.right);
      final dy = global.dy < r.top ? r.top - global.dy : max(0.0, global.dy - r.bottom);
      final d = dx * 3 + dy;
      if (d < far) {
        far = d;
        best = s;
      }
    }
    if (best == null) return null;
    final p = best.locate(global);
    return (best, book.starts[best.widget.slice.laid.index] + p);
  }

  (int, int) _word(int offset) {
    final (b, c) = book.placeAt(offset);
    final t = _setter!.lay(b).text;
    if (t == null) return (offset, offset);
    final raw = book.blocks[b].text;
    if (raw.isEmpty) return (offset, offset);
    var at = min(c, raw.length - 1);
    while (at > 0 && raw[at].trim().isEmpty) {
      at--;
    }
    final w = t.getWordBoundary(TextPosition(offset: at));
    return (book.starts[b] + w.start, book.starts[b] + min(w.end, book.blocks[b].text.length));
  }

  EpubSpan? _linkAt(Offset global) {
    final h = _hit(global);
    if (h == null) return null;
    final b = h.$1.widget.slice.laid;
    final c = h.$2 - book.starts[b.index];
    for (final s in b.block.spans) {
      if (s.href == null || c < s.start - 1 || c > s.end + 1) continue;
      final boxes = b.text!.getBoxesForSelection(TextSelection(baseOffset: s.start, extentOffset: s.end));
      final at = h.$1.local(global);
      if (boxes.any((x) => x.toRect().inflate(s.end - s.start < 4 ? 12 : 3).contains(at))) return s;
    }
    return null;
  }

  ReadMark? _markAt(Offset global) {
    final h = _hit(global);
    if (h == null) return null;
    for (final m in widget.marks.reversed) {
      if (!m.flag && h.$2 >= m.from(book) && h.$2 < m.to(book)) return m;
    }
    return null;
  }

  DateTime _lastTap = DateTime(0);
  Offset _lastAt = Offset.zero;

  void _tapped(TapUpDetails d) {
    final mouse = d.kind == PointerDeviceKind.mouse;
    final now = DateTime.now();
    final twice = mouse && now.difference(_lastTap).inMilliseconds < 320 && (d.globalPosition - _lastAt).distance < 8;
    _lastTap = now;
    _lastAt = d.globalPosition;
    if (_sel.value != null || widget.ctl.pick.value != null) {
      clear();
      if (!twice) return;
    }
    if (twice) {
      final h = _hit(d.globalPosition);
      if (h == null) return;
      _sel.value = _word(h.$2);
      _touchSel = false;
      _offer();
      return;
    }
    final link = _linkAt(d.globalPosition);
    if (link != null) return _follow(link, d.globalPosition);
    final m = _markAt(d.globalPosition);
    if (m != null) return _openMark(m);
    final x = d.localPosition.dx / _box.width;
    if (_paged && mouse) {
      final edge = _hit(d.globalPosition) == null;
      if (edge && x < .28) return turn(-1);
      if (edge && x > .72) return turn(1);
      widget.ctl.onCenter?.call();
      return;
    }
    if (_paged && x < .26) return turn(-1);
    if (_paged && x > .74) return turn(1);
    widget.ctl.onCenter?.call();
  }

  void _follow(EpubSpan s, Offset at) {
    final to = s.href!;
    if (to.startsWith(RegExp('https?:|mailto:', caseSensitive: false))) return widget.ctl.onLink?.call(to);
    final note = book.notes[to];
    final block = book.anchors[to] ?? book.anchors[to.split('#').first];
    if (note != null) return widget.ctl.onNote?.call(note, null, at);
    if (block == null) return;
    final t = book.blocks[block].text;
    if (s.end - s.start < 6 && to.contains('#') && t.length < 700) return widget.ctl.onNote?.call(t, '$block:0', at);
    widget.ctl.onJump?.call('$block:0');
  }

  void _openMark(ReadMark m) {
    _sel.value = null;
    final r = _rectOf(m.from(book), m.to(book));
    if (r == null) return;
    widget.ctl.pick.value = ReaderPick(text: m.text, rect: r, mark: m);
  }

  Rect? _rectOf(int a, int z) {
    Rect? out;
    for (final s in _spots) {
      if (!s.widget.live) continue;
      for (final b in s.boxes(a, z)) {
        out = out?.expandToInclude(b) ?? b;
      }
    }
    return out;
  }

  void _offer() {
    final s = _sel.value;
    if (s == null || s.$1 == s.$2) return clear();
    final a = min(s.$1, s.$2), z = max(s.$1, s.$2);
    final text = textBetween(book, a, z).trim();
    final r = _rectOf(a, z);
    if (text.isEmpty || r == null) return clear();
    final (b, c) = book.placeAt(a);
    final (eb, ec) = book.placeAt(z - 1);
    widget.ctl.pick.value = ReaderPick(
      text: text,
      rect: r,
      fresh: ReadMark(block: b, char: c, endBlock: eb, endChar: ec + 1, text: text, chapter: book.chapterTitle(b)),
    );
    setState(() {});
  }

  bool _grabs(Offset at) {
    if (!_paged || _hit(at) != null) return false;
    final x = (context.findRenderObject()! as RenderBox).globalToLocal(at).dx, edge = max(28.0, widget.insets.left * .9);
    return x < edge || x > _box.width - edge;
  }

  void _pull0(Offset global) {
    if (_going != 0) _land();
    clear();
    _pull = _peeked != 0 ? _slide.value : 0;
    _peeked = 0;
    _held = true;
    _slide.stop();
    _tilt = (context.findRenderObject()! as RenderBox).globalToLocal(global).dy > _box.height * .42 ? 1 : -1;
  }

  void _selStart(Offset at, {bool word = false}) {
    final h = _hit(at, near: true);
    if (h == null) return;
    widget.ctl.pick.value = null;
    _touchSel = word;
    if (word) haptic();
    _selFrom = h.$2;
    _sel.value = word ? _word(h.$2) : (h.$2, h.$2);
  }

  void _selMove(Offset at) {
    if (_sel.value == null) return;
    final h = _hit(at, near: true);
    if (h == null) return;
    if (_touchSel) {
      final a = _word(_selFrom), b = _word(h.$2);
      _sel.value = (min(a.$1, b.$1), max(a.$2, b.$2));
    } else {
      _sel.value = (_selFrom, h.$2);
    }
  }

  void _grip(bool start, Offset at) {
    final s = _sel.value;
    final h = _hit(at, near: true);
    if (s == null || h == null) return;
    final a = min(s.$1, s.$2), z = max(s.$1, s.$2);
    widget.ctl.pick.value = null;
    _sel.value = start ? (min(h.$2, z - 1), z) : (a, max(h.$2, a + 1));
    setState(() {});
  }


  Map<Type, GestureRecognizerFactory> get _gestures => {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (r) => r.onTapUp = _tapped),
        LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 380), supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
          (r) => r
            ..onLongPressStart = ((d) => _selStart(d.globalPosition, word: true))
            ..onLongPressMoveUpdate = ((d) => _selMove(d.globalPosition))
            ..onLongPressEnd = ((_) => _offer()),
        ),
        PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
          () => PanGestureRecognizer(supportedDevices: const {PointerDeviceKind.mouse}),
          (r) => r
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = ((d) {
              _mouseTurn = _grabs(d.globalPosition);
              _mouseTurn ? _pull0(d.globalPosition) : _selStart(d.globalPosition);
            })
            ..onUpdate = ((d) => _mouseTurn ? _dragged(d) : _selMove(d.globalPosition))
            ..onEnd = ((d) => _mouseTurn ? _dropped(d) : _offer()),
        ),
        if (_paged)
          HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
            () => HorizontalDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.trackpad}),
            (r) => r
              ..onStart = ((d) => _pull0(d.globalPosition))
              ..onUpdate = _dragged
              ..onEnd = _dropped,
          ),
      };

  void _dragged(DragUpdateDetails d) {
    _pull -= d.delta.dx / _box.width;
    final dir = _pull > 0 ? 1 : -1;
    final open = _at != null && _beside(_at!, dir) != null;
    _slide.value = open ? _pull.clamp(-1.0, 1.0) : dir * .08 * (1 - exp(-_pull.abs() * 4));
  }

  void _dropped(DragEndDetails d) {
    _held = false;
    final v = -d.velocity.pixelsPerSecond.dx / _box.width;
    final dir = _pull > 0 ? 1 : -1;
    if ((_pull.abs() > .3 && v * dir > -.4) || v * dir > .6) return turn(dir);
    _slide.animateTo(0, duration: Mo.slow, curve: Mo.settle).whenCompleteOrCancel(() {
      if (mounted && _slide.value == 0) _dropShots();
    });
  }

  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || !_paged || HardwareKeyboard.instance.isControlPressed) return;
    final now = DateTime.now();
    if (now.difference(_lastWheel).inMilliseconds < 260) return;
    final d = e.scrollDelta.dy.abs() > e.scrollDelta.dx.abs() ? e.scrollDelta.dy : e.scrollDelta.dx;
    if (d.abs() < 6) return;
    _lastWheel = now;
    turn(d > 0 ? 1 : -1);
  }

  DateTime _lastWheel = DateTime(0);

  Widget _view(Slice s, {required bool live}) => _SliceView(key: ValueKey((s.laid.index, s.from)), host: this, slice: s, live: live);

  Widget _leaf(Leaf? l, {required bool live}) {
    final t = _setter!.type;
    return SizedBox(
      width: t.width,
      height: t.height,
      child: l == null
          ? null
          : Stack(clipBehavior: Clip.none, children: [
              for (final s in l.slices) Positioned(left: 0, top: s.top, width: t.width, height: s.height, child: _view(s, live: live)),
            ]),
    );
  }

  void _dropShots() {
    final s = _shots;
    _shots = null;
    if (s != null) WidgetsBinding.instance.addPostFrameCallback((_) => s.dispose());
  }

  void _shoot(_At lo, _At hi) {
    if (_shooting) return;
    _shooting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _shooting = false;
      if (!mounted) return;
      final a = _sheets[lo]?.currentContext?.findRenderObject(), b = _sheets[hi]?.currentContext?.findRenderObject();
      if (a is! RenderRepaintBoundary || b is! RenderRepaintBoundary) return;
      try {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final next = CurlShots(lo, hi, a.toImageSync(pixelRatio: dpr), b.toImageSync(pixelRatio: dpr), dpr);
        _dropShots();
        setState(() => _shots = next);
      } catch (_) {
        setState(() => _noCurl = true);
      }
    });
  }

  EdgeInsets _insetsIn(Size box) {
    final i = widget.insets, room = box.height - i.vertical;
    if (room >= 200 || i.vertical <= 0) return i;
    final k = ((box.height - 200) / i.vertical).clamp(.12, 1.0);
    return i.copyWith(top: i.top * k, bottom: i.bottom * k);
  }

  Widget _spread(_At a, {required bool live}) {
    final l = _leaves(a.section);
    final skin = widget.prefs.skin;
    Leaf? at(int i) => i < l.length ? l[i] : null;
    return RepaintBoundary(
      key: _sheets[a] ??= GlobalKey(),
      child: ColoredBox(
        color: skin.page,
        child: Stack(children: [
          if (_two)
            Center(
              child: SizedBox(
                width: 72,
                height: double.infinity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.black.withValues(alpha: 0),
                      Colors.black.withValues(alpha: skin.dark ? .2 : .05),
                      Colors.black.withValues(alpha: skin.dark ? .42 : .13),
                      Colors.black.withValues(alpha: skin.dark ? .14 : .03),
                      Colors.black.withValues(alpha: 0),
                    ], stops: const [0, .38, .5, .6, 1]),
                  ),
                ),
              ),
            ),
          Padding(
            padding: _insetsIn(_box),
            child: _two
                ? Row(children: [
                    Expanded(child: Center(child: _leaf(at(a.leaf), live: live))),
                    const SizedBox(width: 88),
                    Expanded(child: Center(child: _leaf(at(a.leaf + 1), live: live))),
                  ])
                : Center(child: _leaf(at(a.leaf), live: live)),
          ),
        ]),
      ),
    );
  }

  Widget _pages() {
    final a = _at!;
    if (_sheets.length > 12) _sheets.removeWhere((k, _) => k != a);
    final made = <_At, Widget>{};
    Widget still(_At x) => made[x] ??= _spread(x, live: x == a);
    return AnimatedBuilder(
      animation: _slide,
      builder: (context, _) {
        final v = _slide.value, w = _box.width;
        if (v == 0) return Stack(fit: StackFit.expand, children: [still(a)]);
        final other = _beside(a, v > 0 ? 1 : -1);
        if (_curl && other != null) {
          final lo = v > 0 ? a : other, hi = v > 0 ? other : a, shots = _shots;
          final fits = shots != null && shots.lo == lo && shots.hi == hi;
          if (!fits) _shoot(lo, hi);
          return Stack(fit: StackFit.expand, children: [
            still(other),
            still(a),
            if (fits) CustomPaint(painter: CurlPainter(shots: shots, turned: v > 0 ? v : 1 + v, two: _two, skin: widget.prefs.skin, tilt: _tilt)),
          ]);
        }
        final under = v > 0 ? other : a, over = v > 0 ? a : other;
        final x = over == null ? -v * w : (v > 0 ? -v * w : (-1 - v) * w);
        final open = over == null ? 0.0 : -x / w;
        return Stack(fit: StackFit.expand, children: [
          if (under != null)
            Transform.translate(
              offset: Offset(over == null ? x : (1 - open) * w * .14, 0),
              child: Stack(fit: StackFit.expand, children: [
                still(under),
                IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: (widget.prefs.skin.dark ? .42 : .16) * (1 - open)))),
              ]),
            )
          else
            ColoredBox(color: Color.lerp(widget.prefs.skin.page, Colors.black, .2)!),
          if (over != null)
            Transform.translate(
              offset: Offset(x, 0),
              child: DecoratedBox(
                decoration: BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .5 * (1 - open).clamp(0, 1)), blurRadius: 32, offset: const Offset(6, 0))]),
                child: still(over),
              ),
            ),
        ]);
      },
    );
  }

  Widget _flow() {
    final t = _setter!.type;
    Widget item(int i) {
      final l = _setter!.lay(i);
      final first = book.sections.contains(i) && i > 0;
      return Padding(
        padding: EdgeInsets.only(top: first ? max(l.before, t.size * 3.4) : l.before, bottom: l.after),
        child: Center(
          child: SizedBox(
            width: t.width,
            height: l.height,
            child: _view(Slice(l, 0, height: l.height, from: 0, to: l.block.weight), live: true),
          ),
        ),
      );
    }

    const middle = ValueKey('pivot');
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: EdgeFade(
        top: 20,
        bottom: 44,
        child: CustomScrollView(
          controller: _scroll,
          center: middle,
          anchor: (widget.insets.top / _box.height).clamp(0, .4),
          slivers: [
            SliverList.builder(itemCount: _pivot, itemBuilder: (_, i) => item(_pivot - 1 - i)),
            SliverList.builder(key: middle, itemCount: book.blocks.length - _pivot, itemBuilder: (_, i) => item(_pivot + i)),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(Sp.lg, Sp.x3, Sp.lg, widget.insets.bottom + Sp.x3),
                child: Center(child: InkBtn(widget.ctl.endLabel, skin: widget.prefs.skin, onTap: () => widget.ctl.onEnd?.call())),
              ),
            ),
          ],
        ),
      ),
    );
  }

  (Offset, Offset)? _ends;

  void _regrip() {
    _ends = null;
    final s = _sel.value;
    final host = context.findRenderObject();
    if (s == null || !_touchSel || host is! RenderBox || !host.hasSize) return;
    final a = min(s.$1, s.$2), z = max(s.$1, s.$2);
    Rect? first, last;
    for (final v in _spots) {
      if (!v.widget.live) continue;
      for (final b in v.boxes(a, z)) {
        if (first == null || b.top < first.top - 2 || (b.top - first.top).abs() < 2 && b.left < first.left) first = b;
        if (last == null || b.bottom > last.bottom + 2 || (b.bottom - last.bottom).abs() < 2 && b.right > last.right) last = b;
      }
    }
    if (first != null && last != null) _ends = (host.globalToLocal(first.topLeft), host.globalToLocal(last.bottomRight));
  }

  List<Widget> _grips() {
    final ends = _ends;
    if (_sel.value == null || ends == null) return const [];
    Widget grip(bool start, Offset p) {
      return Positioned(
        left: p.dx - 22,
        top: start ? p.dy - 34 : p.dy - 10,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => _grip(start, d.globalPosition + Offset(0, start ? 18 : -18)),
          onPanEnd: (_) => _offer(),
          child: SizedBox(width: 44, height: 44, child: Center(child: Container(width: 13, height: 13, decoration: BoxDecoration(shape: BoxShape.circle, color: Dk.blue, border: Border.all(color: widget.prefs.skin.page, width: 2))))),
        ),
      );
    }

    return [grip(true, ends.$1), grip(false, ends.$2)];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        _box = c.biggest;
        _fit(c.biggest, MediaQuery.textScalerOf(context).scale(16) / 16);
        return Listener(
          onPointerSignal: _wheel,
          child: Stack(fit: StackFit.expand, children: [
            MouseRegion(
              onHover: _hover,
              onExit: (_) => _peek(0),
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: _gestures,
                child: ClipRect(child: _paged ? _pages() : _flow()),
              ),
            ),
            if (_touchSel) ValueListenableBuilder(valueListenable: _sel, builder: (_, _, _) => Stack(children: _grips())),
          ]),
        );
      });
}

class _SliceView extends StatefulWidget {
  const _SliceView({super.key, required this.host, required this.slice, required this.live});
  final _EpubBodyState host;
  final Slice slice;
  final bool live;

  @override
  State<_SliceView> createState() => _SliceViewState();
}

class _SliceViewState extends State<_SliceView> {
  @override
  void initState() {
    super.initState();
    widget.host._spots.add(this);
  }

  @override
  void dispose() {
    widget.host._spots.remove(this);
    super.dispose();
  }

  RenderBox? get _rb {
    if (!mounted) return null;
    final r = context.findRenderObject();
    return r is RenderBox && r.attached && r.hasSize ? r : null;
  }

  Rect? rectOn() {
    final r = _rb;
    return r == null ? null : Rect.fromPoints(r.localToGlobal(Offset.zero), r.localToGlobal(r.size.bottomRight(Offset.zero)));
  }

  Rect? rectIn(RenderBox host) {
    final r = _rb;
    return r == null ? null : host.globalToLocal(r.localToGlobal(Offset.zero)) & r.size;
  }

  Offset local(Offset global) => _rb!.globalToLocal(global) + Offset(-widget.slice.laid.left, widget.slice.cut);

  int locate(Offset global) {
    final s = widget.slice;
    return s.laid.text!.getPositionForOffset(local(global)).offset.clamp(s.from, s.to);
  }

  List<Rect> boxes(int a, int z) {
    final r = _rb;
    final s = widget.slice, t = s.laid.text;
    if (r == null || t == null) return const [];
    return [for (final b in sliceBoxes(widget.host.book, s, a, z)) Rect.fromPoints(r.localToGlobal(b.topLeft), r.localToGlobal(b.bottomRight))];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.slice, h = widget.host;
    final b = s.laid.block;
    if (b.kind == BlockKind.image) {
      final w = s.laid.width * s.pictureScale;
      return Center(
        child: Semantics(
          image: true,
          label: b.marker.isEmpty ? null : b.marker,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(R.xs),
            child: () {
              final px = min(b.w, (w * MediaQuery.devicePixelRatioOf(context) * 1.2).ceil()), raw = h.book.images[b.image];
              return Image(
                image: raw == null ? AwayImage(h.book, h.widget.path, b.image!, px) : ResizeImage.resizeIfNeeded(px, null, MemoryImage(raw)),
                width: w,
                height: s.height,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              );
            }(),
          ),
        ),
      );
    }
    final paint = CustomPaint(
      size: Size.infinite,
      painter: _SlicePainter(h.book, s, h.widget.prefs.skin, [for (final m in h.widget.marks) if (!m.flag) m], h._sel, h._lit, h._flash, h._setter!.type.size, h._stroke, h._run),
    );
    return b.text.isEmpty ? paint : Semantics(label: b.text.substring(min(s.from, b.text.length), min(s.to, b.text.length)), header: b.kind == BlockKind.heading, child: paint);
  }
}

List<Rect> sliceBoxes(EpubBook book, Slice s, int a, int z) {
  final l = s.laid;
  final base = book.starts[l.index];
  final from = max(a - base, s.from), to = min(z - base, s.to);
  if (l.text == null || to <= from) return const [];
  final out = <Rect>[];
  for (final b in l.text!.getBoxesForSelection(TextSelection(baseOffset: from, extentOffset: to))) {
    final mid = (b.top + b.bottom) / 2;
    var i = 0;
    while (i < l.count - 1 && l.lines[i + 1] <= mid) {
      i++;
    }
    final h = l.lines[i + 1] - l.lines[i], pad = h * .09;
    final r = Rect.fromLTRB(b.left + l.left, l.lines[i] - s.cut + pad, b.right + l.left, l.lines[i + 1] - s.cut - pad);
    if (r.bottom <= 0 || r.top >= s.height) continue;
    if (out.isNotEmpty && (out.last.top - r.top).abs() < 1) {
      out[out.length - 1] = out.last.expandToInclude(r);
    } else {
      out.add(r);
    }
  }
  return out;
}

class _SlicePainter extends CustomPainter {
  _SlicePainter(this.book, this.s, this.skin, this.marks, this.sel, this.lit, this.flash, this.size, this.stroke, this.run) : super(repaint: Listenable.merge([sel, flash, stroke]));
  final EpubBook book;
  final Slice s;
  final ReaderSkin skin;
  final List<ReadMark> marks;
  final ValueListenable<(int, int)?> sel;
  final (int, int)? lit;
  final Animation<double> flash;
  final double size;
  final Animation<double> stroke;
  final InkRun run;

  void _glaze(Canvas c, int a, int z, Color color) {
    final p = Paint()..color = color;
    for (final r in sliceBoxes(book, s, a, z)) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(r.left - 2, r.top, r.right + 2, r.bottom), const Radius.circular(4)), p);
    }
  }

  @override
  void paint(Canvas canvas, Size box) {
    final l = s.laid, b = l.block;
    if (b.kind == BlockKind.rule) {
      final p = Paint()..color = skin.faint;
      for (var i = -1; i <= 1; i++) {
        canvas.drawCircle(Offset(box.width / 2 + i * size * .95, box.height / 2), size * .1, p);
      }
      return;
    }
    if (b.kind == BlockKind.row) {
      final line = Paint()..color = skin.line..strokeWidth = 1;
      if (b.edge & 1 != 0) canvas.drawLine(Offset.zero, Offset(box.width, 0), line);
      canvas.drawLine(Offset(0, box.height - .5), Offset(box.width, box.height - .5), line);
      canvas.save();
      canvas.clipRect(Offset.zero & box);
      for (final (i, c) in l.cells.indexed) {
        c.paint(canvas, Offset(i * l.cellWidth, size * .36));
      }
      canvas.restore();
      return;
    }
    final gone = run.gone, k = stroke.value < 1 ? _inkEase.transform(stroke.value) : 1.0;
    for (final m in [if (gone != null && k < 1) gone, ...marks]) {
      final a = m.from(book), z = m.to(book);
      final boxes = sliceBoxes(book, s, a, z);
      if (boxes.isEmpty) continue;
      final base = book.starts[l.index], long = z - a;
      final head = max(a, base + s.from), tail = min(z, base + s.to);
      final here = k >= 1 || long <= 0 ? 1.0 : ((k * long - (head - a)) / max(1, tail - head)).clamp(0.0, 1.0);
      void ink(int color, {double from = 0, double to = 1}) => drawMarker(canvas, boxes, color, dark: skin.dark, seed: m.id.hashCode, opens: a - base >= s.from, ends: z - base <= s.to, from: from, drawn: to);
      if (identical(m, gone)) {
        ink(m.ink, from: here);
      } else if (m.id == run.id) {
        if (run.was case final was? when here < 1) ink(was, from: here);
        ink(m.ink, to: here);
      } else {
        ink(m.ink);
      }
    }
    if (lit case (final a, final z)) _glaze(canvas, a, z, const Color(0xFFFFB020).withValues(alpha: (skin.dark ? .5 : .6) * (1 - Mo.exit.transform(flash.value))));
    if (sel.value case (final a, final z)) _glaze(canvas, min(a, z), max(a, z), Dk.blue.withValues(alpha: skin.dark ? .38 : .26));
    if (b.kind == BlockKind.quote) {
      final x = l.left - size * .8;
      canvas.drawRRect(RRect.fromLTRBR(x, 2, x + 3, box.height - 2, const Radius.circular(2)), Paint()..color = skin.faint.withValues(alpha: .55));
    }
    if (s.cut == 0) l.marker?.paint(canvas, Offset(l.left - l.marker!.width - size * .5, 0));
    if (s.cut == 0 && s.height >= l.height - .5) {
      l.text!.paint(canvas, Offset(l.left, 0));
      return;
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-20, 0, box.width + 20, box.height));
    l.text!.paint(canvas, Offset(l.left, -s.cut));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SlicePainter old) => true;
}

String textBetween(EpubBook book, int a, int z) {
  if (z <= a) return '';
  final (b0, c0) = book.placeAt(a);
  final (b1, c1) = book.placeAt(z - 1);
  if (b0 == b1) return book.blocks[b0].text.isEmpty ? '' : book.blocks[b0].text.substring(min(c0, book.blocks[b0].text.length), min(c1 + 1, book.blocks[b0].text.length));
  return [
    for (var i = b0; i <= b1; i++)
      if (book.blocks[i].text.isNotEmpty) i == b0 ? book.blocks[i].text.substring(min(c0, book.blocks[i].text.length)) : (i == b1 ? book.blocks[i].text.substring(0, min(c1 + 1, book.blocks[i].text.length)) : book.blocks[i].text),
  ].join('\n\n');
}
