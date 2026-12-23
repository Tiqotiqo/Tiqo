import 'dart:math';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../logic/epub.dart' show foldText;
import '../kit.dart';
import 'marker.dart';
import 'read_marks.dart';
import 'reader_kit.dart';
import 'reader_skin.dart';

class PdfBody extends StatefulWidget {
  const PdfBody({super.key, required this.path, required this.prefs, required this.ctl, required this.start, required this.marks, required this.insets, required this.onPages});
  final String path;
  final ReaderPrefs prefs;
  final ReaderCtl ctl;
  final int start;
  final List<ReadMark> marks;
  final EdgeInsets insets;
  final ValueChanged<int> onPages;

  @override
  State<PdfBody> createState() => _PdfBodyState();
}

const _night = ColorFilter.matrix([
  .57, -1.43, -.14, 0, 255, //
  -.43, -.43, -.14, 0, 255,
  -.43, -1.43, .86, 0, 255,
  0, 0, 0, 1, 0,
]);

Color _nightInk(PaperTone tone) => tone == PaperTone.night ? const Color(0xFFDDD5C8) : const Color(0xFFDCDCE0);

Color beforeNight(Color want, PaperTone tone) {
  final t = _nightInk(tone), r = min(1.0, want.r / t.r), g = min(1.0, want.g / t.g), b = min(1.0, want.b / t.b);
  double at(double v) => v.clamp(0.0, 1.0);
  return Color.from(alpha: 1, red: at(.57 * r - 1.43 * g - .14 * b + 1), green: at(-.43 * r - .43 * g - .14 * b + 1), blue: at(-.43 * r - 1.43 * g + .86 * b + 1));
}

List<Rect> joinLines(Iterable<Rect> boxes) {
  final out = <Rect>[];
  for (final b in boxes) {
    if (out.lastOrNull case final l?) {
      final shared = min(l.bottom, b.bottom) - max(l.top, b.top), tall = max(l.height, b.height);
      if (shared > min(l.height, b.height) * .5 && b.left - l.right < tall * 2 && l.left - b.right < tall * 2) {
        out.last = l.expandToInclude(b);
        continue;
      }
    }
    out.add(b);
  }
  return out;
}

class _PdfBodyState extends State<PdfBody> implements ReaderPort {
  final _pdf = PdfViewerController();
  final _view = GlobalKey();
  PdfDocument? _doc;
  late int _page = max(1, widget.start);
  String _text = '';
  int _ask = 0;
  int _finding = 0;
  (int, List<List<double>>)? _lit;
  PdfTextSelection? _selection;
  int _pickAsk = 0;
  ReadMove _next = ReadMove.turn;

  @override
  void initState() {
    super.initState();
    widget.ctl
      ..port = this
      ..find = _find
      ..zoom = (d) {
        if (_pdf.isReady) d > 0 ? _pdf.zoomUp() : _pdf.zoomDown();
      };
  }

  @override
  void didUpdateWidget(PdfBody old) {
    super.didUpdateWidget(old);
    widget.ctl.port = this;
  }

  int get _count => _doc?.pages.length ?? 0;

  Future<void> _ready(PdfDocument doc) async {
    _doc = doc;
    widget.onPages(doc.pages.length);
    _seen(ReadMove.still);
    final out = <OutlineItem>[];
    void walk(List<PdfOutlineNode> l, int depth) {
      for (final n in l) {
        final p = n.dest?.pageNumber;
        if (p != null && n.title.trim().isNotEmpty) out.add((title: n.title.replaceAll(RegExp(r'\s+'), ' ').trim(), depth: min(depth, 4), place: '$p', at: (p - 1) / doc.pages.length));
        if (out.length < 3000) walk(n.children, depth + 1);
      }
    }

    try {
      walk(await doc.loadOutline(), 0);
    } catch (_) {}
    if (!mounted) return;
    widget.ctl.outline.value = out;
    _seen(ReadMove.still);
  }

  Future<void> _seen(ReadMove move) async {
    final n = _count;
    if (n == 0) return;
    final p = _page.clamp(1, n), ask = ++_ask;
    void tell(ReadMove m) {
      final o = widget.ctl.outline.value;
      var at = -1;
      for (var i = 0; i < o.length; i++) {
        if (int.parse(o[i].place) <= p) at = i;
      }
      final end = [for (final x in o.skip(at + 1)) if (int.parse(x.place) > p) int.parse(x.place) - 1].firstOrNull ?? n;
      widget.ctl.now.value = ReaderNow(
        place: '$p',
        from: (p - 1) * pageUnit,
        to: p * pageUnit,
        total: n * pageUnit,
        chapter: at < 0 ? '' : o[at].title,
        chapterLeft: max(0, end - p) * pageUnit,
        text: _text,
        move: m,
        last: p >= n,
        first: p <= 1,
      );
    }

    _text = '';
    tell(move);
    try {
      final t = await _doc!.pages[p - 1].loadText();
      if (!mounted || ask != _ask) return;
      _text = t?.fullText.trim() ?? '';
      tell(ReadMove.still);
    } catch (_) {}
  }

  @override
  void turn(int dir) {
    if (!_pdf.isReady) return;
    if (dir > 0 && _page >= _count) return widget.ctl.onEnd?.call();
    final to = (_page + dir).clamp(1, _count);
    _slideTo(to, reduceMotion ? Duration.zero : Mo.panel);
  }

  @override
  void go(String place, {int? to, bool light = false}) {
    final p = int.tryParse(place.split(':').first);
    if (p == null || !_pdf.isReady) return;
    _next = ReadMove.jump;
    final page = p.clamp(1, _count);
    _slideTo(page, reduceMotion || (page - _page).abs() > 3 ? Duration.zero : Mo.panel);
    if (page == _page) {
      _next = ReadMove.turn;
      _seen(ReadMove.jump);
    }
    if (light && place.contains(':')) _light(page, int.tryParse(place.split(':').last) ?? 0, to ?? 1);
  }

  void _slideTo(int page, Duration d) {
    final r = _pdf.layout.pageLayouts[page - 1], z = _pdf.currentZoom;
    final y = r.top - (widget.insets.top - 8) / z + _pdf.viewSize.height / 2 / z;
    _pdf.goTo(_pdf.calcMatrixFor(Offset(_pdf.centerPosition.dx.clamp(r.left, r.right), y), zoom: z), duration: d);
  }

  Future<void> _light(int page, int char, int length) async {
    final t = await _doc!.pages[page - 1].loadStructuredText();
    if (!mounted) return;
    final end = min(t.fullText.length, char + length);
    if (end <= char) return;
    setState(() => _lit = (page, _boxes(PdfPageTextRange(pageText: t, start: char, end: end))));
    _pdf.invalidate();
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _lit = null);
      if (_pdf.isReady) _pdf.invalidate();
    });
  }

  static List<List<double>> _boxes(PdfPageTextRange r) => [for (final f in r.enumerateFragmentBoundingRects()) [f.bounds.left, f.bounds.top, f.bounds.right, f.bounds.bottom]];

  @override
  void clear() {
    _pickAsk++;
    if (_pdf.isReady && (_selection?.hasSelectedText ?? false)) _pdf.textSelectionDelegate.clearTextSelection();
    widget.ctl.pick.value = null;
  }

  @override
  void refresh() {
    if (!mounted) return;
    setState(() {});
    if (_pdf.isReady) _pdf.invalidate();
  }

  Future<List<FindHit>> _find(String query) async {
    final q = foldText(query.trim());
    final mine = ++_finding;
    final out = <FindHit>[];
    if (q.length < 2 || _doc == null) return out;
    for (final p in _doc!.pages) {
      String t;
      try {
        t = (await p.loadStructuredText()).fullText;
      } catch (_) {
        continue;
      }
      if (!mounted || mine != _finding) return const [];
      final f = foldText(t);
      for (var at = f.indexOf(q); at >= 0; at = f.indexOf(q, at + q.length)) {
        final a = max(0, at - 42), z = min(t.length, at + q.length + 70);
        String flat(String s) => s.replaceAll(RegExp(r'\s+'), ' ');
        out.add((
          place: '${p.pageNumber}:$at',
          length: q.length,
          before: '${a > 0 ? '…' : ''}${flat(t.substring(a, at))}',
          found: flat(t.substring(at, at + q.length)),
          after: '${flat(t.substring(at + q.length, z))}${z < t.length ? '…' : ''}',
          where: tr('Page ${p.pageNumber}', 'Página ${p.pageNumber}'),
        ));
        if (out.length >= 200) return out;
      }
    }
    return out;
  }

  Future<void> _picked(PdfTextSelection s) async {
    _selection = s;
    final ask = ++_pickAsk;
    if (!s.hasSelectedText) {
      if (widget.ctl.pick.value?.fresh != null) widget.ctl.pick.value = null;
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (!mounted || ask != _pickAsk) return;
    final ranges = await s.getSelectedTextRanges();
    if (!mounted || ask != _pickAsk || ranges.isEmpty) return;
    final r = ranges.first;
    final text = ranges.map((x) => x.text).join('\n').replaceAll(RegExp(r'-\s*\n\s*(?=[a-záéíóúñü])'), '').replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
    final boxes = _boxes(r);
    final rect = _onScreen(r.pageNumber, boxes);
    if (text.isEmpty || rect == null) return;
    widget.ctl.pick.value = ReaderPick(text: text, rect: rect, fresh: ReadMark(page: r.pageNumber, boxes: boxes, text: text, chapter: widget.ctl.now.value?.chapter ?? ''));
  }

  Rect? _onScreen(int page, List<List<double>> boxes) {
    final host = context.findRenderObject();
    if (host is! RenderBox || boxes.isEmpty || !_pdf.isReady) return null;
    final p = _doc!.pages[page - 1], at = _pdf.layout.pageLayouts[page - 1];
    Rect? out;
    for (final b in boxes) {
      final r = PdfRect(b[0], b[1], b[2], b[3]).toRectInDocument(page: p, pageRect: at);
      out = out?.expandToInclude(r) ?? r;
    }
    final a = _pdf.documentToGlobal(out!.topLeft), z = _pdf.documentToGlobal(out.bottomRight);
    return a == null || z == null ? null : Rect.fromPoints(a, z);
  }

  bool _tap(PdfViewerGeneralTapHandlerDetails d) {
    if (d.type != PdfViewerGeneralTapType.tap) return false;
    if (widget.ctl.pick.value != null || (_selection?.hasSelectedText ?? false)) {
      clear();
      return true;
    }
    final h = _pdf.getPdfPageHitTestResult(d.documentPosition, useDocumentLayoutCoordinates: true);
    if (h != null) {
      for (final m in widget.marks.reversed) {
        if (m.flag || m.page != h.page.pageNumber) continue;
        if (!m.boxes.any((b) => h.offset.x >= b[0] - 2 && h.offset.x <= b[2] + 2 && h.offset.y <= b[1] + 2 && h.offset.y >= b[3] - 2)) continue;
        final r = _onScreen(m.page, m.boxes);
        if (r != null) widget.ctl.pick.value = ReaderPick(text: m.text, rect: r, mark: m);
        return true;
      }
    }
    widget.ctl.onCenter?.call();
    return true;
  }

  void _paint(Canvas c, Rect rect, PdfPage p) {
    final skin = widget.prefs.skin, tone = widget.prefs.tone;
    List<Rect> lines(List<List<double>> boxes) => joinLines([for (final b in boxes) PdfRect(b[0], b[1], b[2], b[3]).toRectInDocument(page: p, pageRect: rect).inflate(1)]);
    Color? ink(int i) => skin.dark ? beforeNight(Color.alphaBlend(markerOn(i, true), skin.page), tone) : null;

    for (final m in widget.marks) {
      if (!m.flag && m.page == p.pageNumber) drawMarker(c, lines(m.boxes), m.ink, dark: false, seed: m.id.hashCode, blend: BlendMode.multiply, color: ink(m.ink));
    }
    if (_lit case (final page, final boxes) when page == p.pageNumber) drawMarker(c, lines(boxes), 0, dark: false, blend: BlendMode.multiply, color: ink(0) ?? const Color(0xB3FFB020));
  }

  @override
  Widget build(BuildContext context) {
    final tone = widget.prefs.tone, skin = widget.prefs.skin;
    final phone = MediaQuery.sizeOf(context).width < 600;
    Widget body = PdfViewer.file(
      widget.path,
      key: _view,
      controller: _pdf,
      initialPageNumber: _page,
      params: PdfViewerParams(
        backgroundColor: skin.dark ? const Color(0xFFE6E6E4) : (tone == PaperTone.sepia ? const Color(0xFFF6F3EC) : const Color(0xFFEFEFF1)),
        margin: phone ? Sp.sm : Sp.lg,
        boundaryMargin: EdgeInsets.only(top: widget.insets.top, bottom: widget.insets.bottom),
        // ignore: deprecated_member_use
        calculateInitialZoom: (doc, _, fit, cover) => min(cover, 900 / doc.pages.first.width),
        pageDropShadow: skin.dark ? null : BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 18, offset: const Offset(0, 6), spreadRadius: -4),
        loadingBannerBuilder: (_, _, _) => Center(child: BlockLoader(color: skin.dark ? Colors.black : skin.title)),
        errorBannerBuilder: (_, e, _, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(Sp.xl),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Ic.pdf, size: 32, color: C.dim),
              const SizedBox(height: Sp.md),
              Text(tr('This PDF won\'t open. It may be damaged or locked with a password.', 'Este PDF no se abre. Puede estar dañado o tener contraseña.'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.dim, height: 1.45)),
            ]),
          ),
        ),
        onViewerReady: (doc, _) => _ready(doc),
        onPageChanged: (p) {
          if (p == null || p == _page) return;
          _page = p;
          final move = _next;
          _next = ReadMove.turn;
          _seen(move);
        },
        onGeneralTap: (_, _, d) => _tap(d),
        textSelectionParams: PdfTextSelectionParams(onTextSelectionChange: _picked, showContextMenuAutomatically: false),
        buildContextMenu: (_, _) => null,
        pagePaintCallbacks: [_paint],
        linkHandlerParams: PdfLinkHandlerParams(
          onLinkTap: (l) {
            if (l.url != null) return widget.ctl.onLink?.call('${l.url}');
            if (l.dest != null) widget.ctl.onJump?.call('${l.dest!.pageNumber}');
          },
          linkColor: Colors.transparent,
        ),
      ),
    );
    body = Theme(data: Theme.of(context).copyWith(textSelectionTheme: TextSelectionThemeData(selectionColor: Dk.blue.withValues(alpha: .28), selectionHandleColor: Dk.blue)), child: body);
    if (skin.dark) {
      body = ColorFiltered(colorFilter: _night, child: body);
      body = ColorFiltered(colorFilter: ColorFilter.mode(_nightInk(tone), BlendMode.multiply), child: body);
      if (tone != PaperTone.black) body = ColorFiltered(colorFilter: ColorFilter.mode(skin.page, BlendMode.lighten), child: body);
    }
    if (tone == PaperTone.sepia) body = ColorFiltered(colorFilter: ColorFilter.mode(skin.page, BlendMode.multiply), child: body);
    return body;
  }
}
