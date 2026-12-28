import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show hasNativeWindow, openExternal;
import '../../app/native/drag_zone.dart' show NativeWindow;
import '../../app/shell.dart' show DragArea;
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/book_formats.dart';
import '../../logic/comic.dart';
import '../../logic/epub.dart';
import '../../logic/flashcards.dart' show appendCard;
import '../../logic/tiqo_context.dart';
import '../../mobile/m_kit.dart' show onPhone;
import '../../mobile/m_sheet.dart' show showMSheet;
import '../ai/ask_tiqo.dart';
import '../common.dart';
import '../kit.dart';
import '../library/book_editor.dart' show bookNote, openBookNote;
import '../library/book_links.dart' show endPlan;
import '../library/library_view.dart' show bookName;
import '../mascot.dart';
import 'book_files.dart';
import 'epub_body.dart';
import 'pdf_body.dart';
import 'read_marks.dart';
import 'reader_end.dart';
import 'reader_kit.dart';
import 'reader_panel.dart';
import 'reader_skin.dart';
import 'ruler.dart';
import 'sheet_book.dart';
import 'sheet_scroll.dart';
import 'sheets.dart';

abstract final class EpubDesk {
  static String? _path;
  static EpubBook? _book;

  static void put(String path, EpubBook b) {
    _path = path;
    _book = b;
  }

  static EpubBook? at(String path) => _path == path ? _book : null;

  static Future<EpubBook> open(String path) async {
    final hit = at(path);
    if (hit != null) return hit;
    final b = await compute(_parse, path);
    put(path, b);
    return b;
  }

  static const _pictures = 48 << 20;

  static EpubBook _parse(String path) => parseBook(BookFiles.readNow(path), path, keep: _pictures);
}

String bookFormats() => tr('EPUB, PDF, Kindle, FB2, comic (CBZ), TXT or Markdown', 'EPUB, PDF, Kindle, FB2, cómic (CBZ), TXT o Markdown');

String epubFault(Object e) => switch (e is EpubError ? e.fault : EpubFault.broken) {
      EpubFault.drm => tr('This book is locked by the shop that sold it (DRM), so only its own app can open it.', 'Este libro lleva el candado de la tienda que lo vendió (DRM) y solo se abre en su app.'),
      EpubFault.empty => tr('There\'s nothing to read inside this file.', 'Este archivo no trae nada que leer dentro.'),
      EpubFault.tooBig => tr('This file is too big to open.', 'Este archivo es demasiado grande para abrirlo.'),
      EpubFault.broken => tr('This file is damaged, or it isn\'t what its name says.', 'Este archivo está dañado o no es lo que dice su nombre.'),
      EpubFault.password => tr('This file asks for a password. Unlock it where you got it and add it again.', 'Este archivo pide contraseña. Quítasela donde lo conseguiste y vuelve a añadirlo.'),
      EpubFault.packed => tr('This comic is compressed with RAR, which has no free reader. Save it as CBZ (a ZIP) and it opens.', 'Este cómic va comprimido con RAR, que no tiene lector libre. Guárdalo como CBZ (un ZIP) y se abre.'),
      EpubFault.kindle => tr('This Kindle file is of a kind only Amazon\'s apps can read. An EPUB, MOBI or AZW3 does open.', 'Este archivo de Kindle es de un tipo que solo leen las apps de Amazon. En EPUB, MOBI o AZW3 sí se abre.'),
    };

String pdfFault() => tr('This PDF won\'t open. It may be damaged or locked with a password.', 'Este PDF no se abre. Puede estar dañado o tener contraseña.');

abstract final class ComicDesk {
  static (String, Comic)? _last;

  static Future<Comic> open(String path) async {
    if (_last case (final p, final c) when p == path) return c;
    final c = await compute(BookFiles.scanNow, path);
    _last = (path, c);
    return c;
  }
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key, required this.book, required this.path});
  final Book book;
  final String path;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with SingleTickerProviderStateMixin {
  final _ctl = ReaderCtl();
  final _focus = FocusScopeNode();
  final _bar = GlobalKey();
  late var _prefs = ReaderPrefs.of(b);
  late final List<ReadMark> _marks = marksOf(b);
  EpubBook? _epub;
  String? _fault;
  SheetSource? _sheets;
  bool _ui = true;
  bool _mouseOn = false;
  bool _panel = false;
  bool _type = false;
  bool _ended = false;
  PanelTab _tab = PanelTab.chapters;
  String _query = '';
  String? _back;
  Offset _shift = Offset.zero;
  Timer? _hide;
  Timer? _keep;
  Timer? _warm;

  late final AnimationController _wash;
  final _lineAt = ValueNotifier<double?>(null);
  final _sheet = GlobalKey();
  ui.Image? _before;
  Offset _drop = Offset.zero;
  Animation<double>? _flight;
  bool _flying = false;

  late int _far = b.status == BookStatus.reading ? b.page : 0;
  ReaderNow? _last;
  DateTime _since = DateTime.now();
  late double _pace = AppState.instance.setting<num>(_paceKey, b.isPdf ? 900 : (b.isComic ? 4800 : 1100)).toDouble();

  Book get b => widget.book;
  bool get _pdf => b.isPdf;
  bool get _comic => b.isComic || _sheets is EpubSheets;
  String get _paceKey => b.isPdf ? 'rdPdfPace' : (b.isComic ? 'rdComicPace' : 'rdPace');
  int get _pages => b.pages > 0 ? b.pages : (_epub?.paperPages ?? max(1, _sheets?.count ?? 0));

  @override
  void initState() {
    super.initState();
    _wash = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
    _ctl
      ..onEnd = _end
      ..onCenter = (() => _show(!_ui, stay: true))
      ..onLink = ((u) => safeLink(u) ? openExternal(u) : null)
      ..onJump = _jump
      ..onExact = _exact
      ..onNote = _footnote
      ..endLabel = tr('Finish the book', 'Terminar el libro');
    _ctl.now.addListener(_moved);
    _ctl.pick.addListener(() {
      final host = context.findRenderObject();
      if (host is RenderBox && host.hasSize) _shift = host.globalToLocal(Offset.zero);
    });
    TiqoContext.show(this, _view);
    TiqoContext.book = _forTiqo;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MascotStage.zen.value = true;
    });
    if (onPhone) WakelockPlus.enable().catchError((_) {});
    if (onPhone && AppState.instance.setting('rdSeen', false)) _ui = false;
    AppState.instance.setSettingQuiet('rdSeen', true);
    _hideSoon(4200);
    if (b.bySheet) {
      _openSheets().then((s) {
        if (!mounted) return s.dispose();
        setState(() => _lay(s));
      }, onError: (Object e) {
        if (mounted) setState(() => _fault = _pdf ? pdfFault() : epubFault(e));
      });
      return;
    }
    final ready = EpubDesk.at(widget.path);
    if (ready != null) {
      _open(ready);
    } else {
      EpubDesk.open(widget.path).then((e) {
        if (mounted) setState(() => _open(e));
      }, onError: (Object e) {
        if (mounted) setState(() => _fault = epubFault(e));
      });
    }
  }

  Future<SheetSource> _openSheets() async {
    if (_pdf) {
      pdfrxFlutterInitialize();
      final doc = await PdfDocument.openFile(widget.path);
      if (doc.pages.isEmpty) throw const EpubError(EpubFault.empty);
      return PdfSheets(doc);
    }
    return ComicSheets(widget.path, await ComicDesk.open(widget.path));
  }

  void _lay(SheetSource s) {
    _sheets = s;
    if (b.pages <= 0) b.pages = s is EpubSheets ? _epub!.paperPages : s.count;
    _prefs = ReaderPrefs.of(b, rtl: s.rtl, strips: s.strips);
    if (s is EpubSheets) return;
    _ctl.find = s.find;
    s.outline().then((l) {
      if (mounted && l.isNotEmpty) setState(() => _ctl.outline.value = l);
    });
  }

  void _open(EpubBook e) {
    _epub = e;
    if (e.comic) _lay(EpubSheets(widget.path, e));
    if (b.pages <= 0) b.pages = e.paperPages;
    for (final m in _marks) {
      m.settle(e);
    }
    _ctl
      ..find = ((q) async => [for (final h in e.find(q)) (place: '${h.block}:${h.start}', length: h.end - h.start, before: h.before, found: h.found, after: h.after, where: e.chapterTitle(h.block))])
      ..outline.value = [for (final c in e.toc) (title: c.title, depth: c.depth, place: '${c.block}:0', at: e.starts[c.block] / e.length)];
  }

  int get _start {
    final e = _epub!;
    final p = readPlace(b.place);
    if (p != null && p.$1 < e.blocks.length) return e.offsetOf(p.$1, p.$2);
    return b.page > 0 && b.status != BookStatus.finished ? (b.page / _pages * e.length).round().clamp(0, e.length - 1) : 0;
  }

  String get _sheetStart {
    final s = _sheets!;
    if (b.place.isNotEmpty && placeFits(b.place, pdf: b.bySheet)) return b.place;
    return s.placeOf(b.status == BookStatus.finished ? 0 : max(0, b.page - 1).clamp(0, s.count - 1));
  }

  void _exact(String place) {
    if (b.place == place) return;
    b.place = place;
    _save();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final a = ModalRoute.of(context)?.animation;
    if (a == _flight) return;
    _flight?.removeStatusListener(_flew);
    _flight = a?..addStatusListener(_flew);
    _flying = !reduceMotion && a?.status == AnimationStatus.forward;
  }

  void _flew(AnimationStatus s) {
    final on = !reduceMotion && (s == AnimationStatus.forward || s == AnimationStatus.reverse);
    if (mounted && on != _flying) setState(() => _flying = on);
  }

  bool get _bars => _ui && !_flying;

  @override
  void dispose() {
    _flight?.removeStatusListener(_flew);
    _lineAt.dispose();
    _wash.dispose();
    _before?.dispose();
    _hide?.cancel();
    _warm?.cancel();
    TiqoContext.hide(this);
    if (TiqoContext.book == _forTiqo) TiqoContext.book = null;
    if (onPhone) WakelockPlus.disable().catchError((_) {});
    if (_keep?.isActive ?? false) {
      _keep!.cancel();
      scheduleMicrotask(() => Vault.instance.keepReading(b));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => MascotStage.zen.value = false);
    _sheets?.dispose();
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  late final _forTiqo = OpenBook(
    count: () => _pages,
    at: () => _ctl.now.value == null ? max(1, b.page) : max(1, _pageOf(_ctl.now.value!)),
    chapters: () => [for (final c in _ctl.outline.value) if (c.depth < 2) (c.title, (c.at * _pages).floor().clamp(0, _pages - 1) + 1)],
    read: (p) async {
      final e = _epub, s = _sheets;
      if (e != null && s == null) return textBetween(e, (e.length * (p - 1) / _pages).round(), (e.length * p / _pages).round());
      return s == null || p > s.count ? '' : s.textOf(p - 1);
    },
  );

  TiqoView? _view() {
    final n = _ctl.now.value;
    if (n == null) return null;
    return TiqoView(kind: 'book', title: [bookName(b), if (b.author.isNotEmpty) b.author, if (n.chapter.isNotEmpty) n.chapter].join(' · '), text: n.text);
  }


  int _pageOf(ReaderNow n) => n.last ? _pages : (n.done * _pages).round().clamp(n.done > 0 ? 1 : 0, _pages);

  void _moved() {
    final n = _ctl.now.value;
    if (n == null) return;
    final old = _last, now = DateTime.now();
    _last = n;
    if (n.move == ReadMove.still && old?.place == n.place) return setState(() {});
    if (n.move == ReadMove.turn && old != null && n.from >= old.from) {
      final chars = old.to - old.from, took = now.difference(_since).inMilliseconds / 60000;
      if (chars > 150 && took > .05 && took < 4) {
        _pace = _pace * .85 + (chars / took).clamp(250, _comic ? 16000 : 3500) * .15;
        AppState.instance.setSettingQuiet(_paceKey, _pace.round());
      }
      if (b.status == BookStatus.toRead || b.status == BookStatus.dropped) b.moveTo(BookStatus.reading);
      b.readOn(now);
    }
    _since = now;
    final s = _sheets;
    if (s == null || n.move != ReadMove.still || b.place.isEmpty || s.at(b.place).$1 != s.at(n.place).$1) b.place = n.place;
    if (b.status != BookStatus.finished && n.move != ReadMove.still) {
      final p = _pageOf(n);
      if (n.move == ReadMove.turn && p > _far) {
        b.page = _far;
        b.readTo(p, now);
      } else {
        b.page = p;
      }
      _far = max(_far, p);
    }
    if (n.move != ReadMove.still) _save();
    setState(() {});
  }

  void _save() {
    _keep?.cancel();
    _keep = Timer(const Duration(milliseconds: 1200), () => Vault.instance.keepReading(b));
  }

  void _end() {
    if (_ended) return;
    if (b.status != BookStatus.finished) {
      b.readTo(_pages);
      b.moveTo(BookStatus.finished);
      b.place = '';
      endPlan(context, b);
      _save();
      MascotCheer.fire();
    }
    haptic(true);
    _show(false);
    setState(() {
      _ended = true;
      _panel = _type = false;
    });
  }


  void _show(bool on, {bool stay = false}) {
    _hide?.cancel();
    if (_ui != on) setState(() => _ui = on);
    if (!on && (_type || _panel)) setState(() => _type = _panel = false);
    if (on && !stay) _hideSoon(2600);
  }

  void _hideSoon(int ms) {
    _hide?.cancel();
    _hide = Timer(Duration(milliseconds: ms), () {
      if (mounted && _ctl.pick.value != null) return _hideSoon(1200);
      if (mounted && !_type && !_panel && !_mouseOn && _ui) setState(() => _ui = false);
    });
  }

  void _hover(PointerEvent e, Size size) {
    if (e.kind != PointerDeviceKind.mouse) return;
    _lineAt.value = e.localPosition.dy;
    final near = e.localPosition.dy < 76 || e.localPosition.dy > size.height - 84;
    if (near == _mouseOn) return;
    _mouseOn = near;
    near ? _show(true, stay: true) : _hideSoon(900);
  }

  String? get _hereExact {
    final at = _ctl.now.value?.place, s = _sheets;
    return at != null && s != null && _prefs.scroll && s.at(at).$1 == s.at(b.place).$1 ? b.place : at;
  }

  void _jump(String place) {
    final from = _hereExact;
    _ctl.port?.go(place);
    if (from != null && from != place) {
      setState(() => _back = from);
      _warm?.cancel();
      _warm = Timer(const Duration(seconds: 12), () {
        if (mounted) setState(() => _back = null);
      });
    }
  }

  void _goTo(String place, {int? length}) {
    final from = _hereExact;
    final e = _epub;
    if (e != null && length != null) {
      final p = readPlace(place)!;
      _ctl.port?.go(place, to: e.offsetOf(p.$1, p.$2) + length, light: true);
    } else {
      _ctl.port?.go(place, to: length, light: length != null);
    }
    if (from != null && from != place) setState(() => _back = from);
    _warm?.cancel();
    _warm = Timer(const Duration(seconds: 12), () {
      if (mounted) setState(() => _back = null);
    });
  }

  void _slideTo(double at) {
    final e = _epub;
    if (e != null) {
      final (k, c) = e.placeAt((at * e.length).round());
      _jump('$k:$c');
    } else {
      final n = _sheets?.count ?? 1;
      _jump('${(at * n).ceil().clamp(1, n)}');
    }
  }

  (String, String) _labelAt(double at) {
    var t = '';
    for (final o in _ctl.outline.value) {
      if (o.at <= at + .0001) t = o.title;
    }
    final p = (at * _pages).ceil().clamp(1, _pages);
    return (t, tr('Page $p of $_pages', 'Página $p de $_pages'));
  }

  void _setPrefs(ReaderPrefs p) {
    p.keep(b, _prefs);
    if (p.scroll != _prefs.scroll || p.rtl != _prefs.rtl) _save();
    _ctl.port?.clear();
    if (p.tone != _prefs.tone) _spill();
    setState(() => _prefs = p);
  }

  void _way([bool? scroll]) {
    if (_sheets == null && _epub == null) return;
    haptic();
    _setPrefs(_prefs.but(scroll: scroll ?? !_prefs.scroll));
  }

  void _spill() {
    if (reduceMotion) return;
    final box = _sheet.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary || !box.hasSize) return;
    try {
      final im = box.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context));
      _before?.dispose();
      _before = im;
      final from = TapOrigin.last;
      _drop = _type && from != null ? box.globalToLocal(from) : Offset(box.size.width - 60, MediaQuery.paddingOf(context).top + 28);
      if (MediaQuery.sizeOf(context).width < 700) _drop = Offset(box.size.width / 2, box.size.height);
      _wash.forward(from: 0).whenCompleteOrCancel(() {
        if (!mounted || !_wash.isCompleted) return;
        setState(() {
          _before?.dispose();
          _before = null;
        });
      });
    } catch (_) {}
  }

  Future<void> _askPage() async {
    final c = TextEditingController();
    final p = await showSqDialog<int>(
      context,
      width: 360,
      builder: (ctx) => SqAlert(
        title: tr('Go to page', 'Ir a la página'),
        actions: dialogActions(ctx, ok: tr('Go', 'Ir'), onOk: () => Navigator.pop(ctx, int.tryParse(c.text.trim()))),
        child: Field(controller: c, autofocus: true, keyboard: TextInputType.number, hint: _pages == 1 ? '1' : tr('From 1 to $_pages', 'De 1 a $_pages'), onSubmit: (t) => Navigator.pop(ctx, int.tryParse(t.trim()))),
      ),
    );
    Future.delayed(const Duration(milliseconds: 600), c.dispose);
    if (!mounted || p == null) return;
    _slideTo(((p.clamp(1, _pages) - (b.bySheet ? .5 : 1)) / _pages).clamp(0, 1).toDouble());
  }

  Future<void> _openPanel(PanelTab t) async {
    _ctl.port?.clear();
    if (MediaQuery.sizeOf(context).width >= 700) {
      final same = _panel && _tab == t;
      setState(() {
        _type = false;
        _tab = t;
        _panel = !same;
        _ui = true;
      });
      if (same) _hideSoon(1200);
      return;
    }
    _tab = t;
    await showMSheet<void>(
      context,
      scroll: false,
      builder: (ctx) => SizedBox(height: MediaQuery.sizeOf(ctx).height * .74, child: _contents(ctx, close: () => Navigator.pop(ctx))),
    );
  }

  Widget _contents(BuildContext ctx, {VoidCallback? close}) => ReaderPanel(
        key: ValueKey(_tab),
        ctl: _ctl,
        tab: _tab,
        comic: _comic,
        marks: () => _sorted,
        pageAt: (at) => (at * _pages).floor() + 1,
        query: _query,
        onQuery: (q) => _query = q,
        onErase: _erase,
        onExport: _export,
        onClose: close == null ? () => setState(() => _panel = false) : null,
        onGo: (p, {length}) {
          close?.call();
          _goTo(p, length: length);
        },
      );

  List<ReadMark> get _sorted => [..._marks]..sort((a, z) => a.page != z.page ? a.page - z.page : (a.block != z.block ? a.block - z.block : a.char - z.char));

  Future<void> _openType() async {
    _ctl.port?.clear();
    if (MediaQuery.sizeOf(context).width >= 700) {
      setState(() {
        _panel = false;
        _type = !_type;
        _ui = true;
      });
      if (!_type) _hideSoon(1200);
      return;
    }
    await showMSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => TypePanel(
          prefs: _prefs,
          pdf: _pdf,
          comic: _comic,
          onZoom: (d) => _ctl.zoom?.call(d),
          onChanged: (p) {
            _setPrefs(p);
            set(() {});
          },
        ),
      ),
    );
  }


  void _keepAll() {
    keepMarks(b, _marks);
    _ctl.port?.refresh();
    if (mounted) setState(() {});
  }

  ReadMark? get _flagHere {
    final n = _ctl.now.value;
    if (n == null) return null;
    for (final m in _marks) {
      if (!m.flag) continue;
      if (b.bySheet ? (m.page - 1) * pageUnit >= n.from && m.page * pageUnit <= n.to : (m.from(_epub!) >= n.from && m.from(_epub!) < max(n.to, n.from + 1))) return m;
    }
    return null;
  }

  void _flag() {
    final n = _ctl.now.value;
    if (n == null) return;
    haptic();
    final had = _flagHere;
    if (had != null) {
      _marks.remove(had);
    } else {
      final p = b.bySheet ? readSheet(n.place) : readPlace(n.place)!;
      final line = n.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final text = line.length > 90 ? '${line.substring(0, 90)}…' : line;
      final said = text.isEmpty ? tr('Page ${_pageOf(n)}', 'Página ${_pageOf(n)}') : text;
      _marks.add(b.bySheet ? ReadMark(flag: true, page: p.$1, text: text.isEmpty ? tr('Page ${p.$1}', 'Página ${p.$1}') : text, chapter: n.chapter) : ReadMark(flag: true, block: p.$1, char: p.$2.toInt(), text: said, chapter: n.chapter));
    }
    _keepAll();
  }

  void _erase(ReadMark m) {
    final at = _marks.indexOf(m);
    if (at < 0) return;
    _marks.removeAt(at);
    _ctl.port?.clear();
    _keepAll();
    if (m.note.isNotEmpty) {
      toast(context, tr('Highlight removed', 'Subrayado quitado'), many: (n) => n == 1 ? tr('Highlight removed', 'Subrayado quitado') : tr('$n highlights removed', '$n subrayados quitados'), onUndo: () {
        _marks.add(m);
        _keepAll();
      });
    }
  }

  ReadMark _draw(ReaderPick p, int ink) {
    final m = p.mark ?? p.fresh!;
    m.ink = ink;
    if (p.mark == null) {
      final e = _epub;
      if (e != null) _marks.removeWhere((x) => !x.flag && x.note.isEmpty && x.from(e) >= m.from(e) && x.to(e) <= m.to(e));
      _marks.add(m);
    }
    AppState.instance.setSettingQuiet('rdInk', ink);
    return m;
  }

  void _ink(ReaderPick p, int ink) {
    haptic();
    if (p.mark != null && p.mark!.ink == ink) return _erase(p.mark!);
    _draw(p, ink);
    _ctl.port?.clear();
    _keepAll();
  }

  Future<void> _write(ReaderPick p) async {
    final c = TextEditingController(text: p.mark?.note ?? '');
    final ok = await showSqDialog<bool>(
      context,
      width: 440,
      scroll: true,
      builder: (ctx) => SqAlert(
        title: tr('About this', 'Sobre esto'),
        actions: dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, true)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Quote(p.text, color: p.mark?.color ?? markInks[_lastInk]),
          const SizedBox(height: Sp.md),
          Field(controller: c, autofocus: true, maxLines: 4, hint: tr('What it makes you think', 'Lo que te hace pensar')),
        ]),
      ),
    );
    final t = c.text.trim();
    Future.delayed(const Duration(milliseconds: 600), c.dispose);
    if (ok != true || !mounted) return;
    _draw(p, p.mark?.ink ?? _lastInk).note = t;
    _ctl.port?.clear();
    _keepAll();
  }

  int get _lastInk => AppState.instance.setting<int>('rdInk', 0).clamp(0, markInks.length - 1);

  String get _where {
    final n = _ctl.now.value;
    return [if (n != null && n.chapter.isNotEmpty) n.chapter, if (n != null) tr('p. ${_pageOf(n)}', 'p. ${_pageOf(n)}')].join(', ');
  }

  static String _cite(String text) => text.trim().split('\n').where((l) => l.trim().isNotEmpty).map((l) => '> ${l.trim()}').join('\n> \n');

  int _markPage(ReadMark m) => m.page > 0 ? m.page : (m.from(_epub!) / _epub!.length * _pages).ceil().clamp(1, _pages);

  void _export() {
    final n = bookNote(b);
    final out = StringBuffer();
    var chapter = '', count = 0;
    for (final m in _sorted) {
      if (m.flag) continue;
      final cite = _cite(m.text);
      if (cite.isEmpty || alreadyQuoted(n.body, cite)) continue;
      if (m.chapter != chapter) {
        chapter = m.chapter;
        final head = '### $chapter';
        if (chapter.isNotEmpty) out.write('$head\n\n');
      }
      out.write('$cite\n> — *${tr('p. ${_markPage(m)}', 'p. ${_markPage(m)}')}*\n\n');
      if (m.note.isNotEmpty) out.write('${m.note}\n\n');
      count++;
    }
    if (count == 0) return toast(context, tr('They were all in the note already', 'Ya estaban todos en la nota'));
    final body = n.body.trimRight();
    Vault.instance.updateNote(n, (n) => n.body = '${body.isEmpty ? '' : '$body\n\n'}${out.toString().trimRight()}\n');
    toast(context, count == 1 ? tr('1 highlight added to the note', '1 subrayado pasado a la nota') : tr('$count highlights added to the note', '$count subrayados pasados a la nota'));
  }

  void _quote(ReaderPick p) {
    final n = bookNote(b);
    final body = n.body.trimRight();
    final cite = _cite(p.text);
    Vault.instance.updateNote(n, (n) => n.body = '${body.isEmpty ? '' : '$body\n\n'}$cite\n> — *$_where*\n');
    _ctl.port?.clear();
    toast(context, tr('It\'s in the book\'s note', 'Ya está en la nota del libro'));
  }

  Future<void> _card(ReaderPick p) async {
    final q = TextEditingController(), a = TextEditingController(text: p.text.replaceAll(RegExp(r'\s+'), ' ').trim());
    var empty = false;
    final ok = await showSqDialog<bool>(
      context,
      width: 460,
      scroll: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SqAlert(
          title: tr('Review card', 'Tarjeta de repaso'),
          actions: dialogActions(ctx, ok: tr('Create', 'Crear'), onOk: () {
            if (q.text.trim().isEmpty || a.text.trim().isEmpty) return set(() => empty = true);
            Navigator.pop(ctx, true);
          }),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Field(controller: q, autofocus: true, maxLines: 2, hint: tr('What do you want to be asked?', '¿Qué quieres que te pregunte?')),
            const SizedBox(height: Sp.sm),
            Field(controller: a, maxLines: 5, hint: tr('Answer', 'Respuesta')),
            const SizedBox(height: Sp.md),
            Text(
              empty ? tr('It needs a question and an answer.', 'Le falta la pregunta o la respuesta.') : tr('It\'s kept in the book\'s note and comes up when you review.', 'Se guarda en la nota del libro y sale cuando repasas.'),
              style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, height: 1.4, color: empty ? C.late : C.faint),
            ),
          ]),
        ),
      ),
    );
    final question = q.text.trim(), answer = a.text.trim();
    Future.delayed(const Duration(milliseconds: 600), () {
      q.dispose();
      a.dispose();
    });
    if (ok != true || !mounted) return;
    final n = bookNote(b);
    Vault.instance.updateNote(n, (n) => n.body = appendCard(n.body, question, answer));
    _ctl.port?.clear();
    toast(context, tr('Card ready to review', 'Tarjeta lista para repasar'));
  }

  void _askTiqo([ReaderPick? p]) {
    final v = _view();
    _ctl.port?.clear();
    askTiqo(context, view: v, prompt: p == null ? null : tr('Explain this passage from “${bookName(b)}”:\n\n“${p.text}”', 'Explícame este trozo de «${bookName(b)}»:\n\n«${p.text}»'));
  }

  Future<void> _footnote(String text, String? place, Offset at) => showSqDialog<void>(
        context,
        width: 420,
        scroll: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Note', 'Nota'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            const SizedBox(height: Sp.sm),
            Text(text, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: C.text, height: 1.5)),
            if (place != null) ...[
              const SizedBox(height: Sp.lg),
              Align(
                alignment: Alignment.centerLeft,
                child: Btn(tr('Go there', 'Ir a ella'), onTap: () {
                  Navigator.pop(ctx);
                  _jump(place);
                }),
              ),
            ],
          ]),
        ),
      );


  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey, ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    final typing = FocusManager.instance.primaryFocus?.context?.widget is EditableText;
    if (k == LogicalKeyboardKey.escape) {
      if (_ctl.pick.value != null) {
        _ctl.port?.clear();
      } else if (_panel || _type) {
        setState(() => _panel = _type = false);
        _focus.requestFocus();
      } else if (_ended) {
        setState(() => _ended = false);
      } else {
        Navigator.maybePop(context);
      }
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyF) {
      if (_comic) return KeyEventResult.handled;
      _openPanel(PanelTab.find);
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyC && _ctl.pick.value != null) {
      copyText(context, _ctl.pick.value!.text);
      _ctl.port?.clear();
      return KeyEventResult.handled;
    }
    if (typing || ctrl) return KeyEventResult.ignored;
    final flip = _sheets != null && _prefs.rtl && !_prefs.scroll;
    if (_prefs.scroll && !_ended && (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp)) {
      _ctl.port?.nudge(k == LogicalKeyboardKey.arrowDown ? 1 : -1);
      return KeyEventResult.handled;
    }
    final fwd = k == (flip ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight) || k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.pageDown || (k == LogicalKeyboardKey.space && !HardwareKeyboard.instance.isShiftPressed);
    final bwd = k == (flip ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft) || k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.space;
    if (_ended && bwd) {
      setState(() => _ended = false);
      return KeyEventResult.handled;
    }
    if (fwd || bwd) {
      if (!_ended) _ctl.port?.turn(fwd ? 1 : -1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.home) _slideTo(0);
    if (k == LogicalKeyboardKey.end) _slideTo(.9999);
    if (k == LogicalKeyboardKey.keyB || k == LogicalKeyboardKey.keyM) _flag();
    if (k == LogicalKeyboardKey.keyN) _setPrefs(_prefs.but(tone: PaperTone.values[(_prefs.tone.index + 1) % PaperTone.values.length]));
    if (k == LogicalKeyboardKey.keyV) _way();
    if (k == LogicalKeyboardKey.keyR && !_comic) _setPrefs(_prefs.but(ruler: !_prefs.ruler));
    if (k == LogicalKeyboardKey.keyG) {
      _askPage();
      return KeyEventResult.handled;
    }
    final up = k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd || k == LogicalKeyboardKey.equal, down = k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract;
    if (up || down) _sheets != null ? _ctl.zoom?.call(up ? 1 : -1) : _setPrefs(_prefs.but(size: (_prefs.size + (up ? 1 : -1)).clamp(ReaderPrefs.minSize, ReaderPrefs.maxSize)));
    return KeyEventResult.ignored;
  }


  String get _left {
    final n = _ctl.now.value;
    if (n == null || n.chapterLeft <= 0) return '';
    final m = (n.chapterLeft / _pace).ceil();
    final named = _ctl.outline.value.isNotEmpty;
    if (m > 240) return '';
    if (m <= 1) return named ? tr('Under a minute left in the chapter', 'Menos de un minuto de capítulo') : tr('Under a minute left', 'Menos de un minuto');
    return named ? tr('~$m min left in the chapter', '~$m min de capítulo') : tr('~$m min left', 'Quedan ~$m min');
  }

  String _count(ReaderNow n) {
    final z = _pageOf(n), a = b.bySheet ? min(z, n.from ~/ pageUnit + 1) : z, p = a < z ? '$a-$z' : '$z';
    return tr('$p of $_pages', '$p de $_pages');
  }

  Widget _foot(ReaderSkin skin, EdgeInsets safe, bool phone) {
    final n = _ctl.now.value;
    if (n == null) return const SizedBox.shrink();
    final style = TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: skin.faint, height: 1.3, fontFeatures: const [FontFeature.tabularFigures()]);
    final page = _count(n);
    return Padding(
      padding: EdgeInsets.fromLTRB(phone ? Sp.xl : Sp.x2, 0, phone ? Sp.xl : Sp.x2, safe.bottom + (phone ? Sp.md : Sp.lg)),
      child: Row(children: [
        Expanded(child: Text(_left.isEmpty ? n.chapter : _left, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
        const SizedBox(width: Sp.md),
        Text(page, style: style),
      ]),
    );
  }

  Widget _top(ReaderSkin skin, EdgeInsets safe, bool phone) {
    final n = _ctl.now.value;
    final flagged = _flagHere != null;
    final back = InkIcon(Ic.chevronLeft, skin: skin, tip: tr('Back to the Library', 'Volver a la Biblioteca'), onTap: () => Navigator.maybePop(context));
    final flag = InkIcon(flagged ? IcF.bookmark : Ic.bookmark, skin: skin, tint: flagged ? C.late : null, tip: flagged ? tr('Remove the bookmark', 'Quitar el marcador') : tr('Bookmark this page', 'Marcar esta página'), onTap: n == null ? null : _flag);
    final name = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: phone ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
      Text(bookName(b), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: skin.title, height: 1.3)),
      if (n != null && n.chapter.isNotEmpty) Text(n.chapter, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: skin.faint, height: 1.3)),
    ]);
    final row = Container(
      padding: EdgeInsets.fromLTRB(safe.left + Sp.sm, safe.top + Sp.xs, safe.right + Sp.sm, Sp.xs),
      decoration: BoxDecoration(color: skin.bar, border: Border(bottom: BorderSide(color: skin.line))),
      child: SizedBox(
        height: 48,
        child: Row(children: [
          back,
          const SizedBox(width: Sp.xs),
          Expanded(child: name),
          const SizedBox(width: Sp.xs),
          if (!phone) ...[
            InkIcon(Ic.menu, skin: skin, on: _panel && _tab != PanelTab.find, tip: tr('Contents', 'Índice'), onTap: () => _openPanel(PanelTab.chapters)),
            if (!_comic) InkIcon(Ic.search, skin: skin, on: _panel && _tab == PanelTab.find, tip: tr('Search  Ctrl F', 'Buscar  Ctrl F'), onTap: () => _openPanel(PanelTab.find)),
            InkIcon(Ic.sparkle, skin: skin, tip: tr('Ask Tiqo about this page', 'Pregúntale a Tiqo por esta página'), onTap: n == null ? null : _askTiqo),
          ],
          flag,
          if (!phone) ...[
            WaySwitch(scroll: _prefs.scroll, skin: skin, onTap: _fault == null ? _way : null),
            _Aa(key: _bar, skin: skin, on: _type, onTap: _openType),
            if (hasNativeWindow && Wallpaper.instance.ownTitleBar) ...[
              Container(width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: Sp.sm), color: skin.line),
              InkIcon(Ic.minus, skin: skin, tip: tr('Minimize', 'Minimizar'), onTap: NativeWindow.minimize),
              InkIcon(Ic.square, skin: skin, tip: tr('Maximize', 'Maximizar'), onTap: NativeWindow.toggleMaximize),
              InkIcon(Ic.x, skin: skin, tip: tr('Close Tiqotiqo', 'Cerrar Tiqotiqo'), onTap: NativeWindow.close),
            ],
          ],
        ]),
      ),
    );
    return phone ? row : DragArea(child: row);
  }

  Widget _bottom(ReaderSkin skin, EdgeInsets safe, bool phone) {
    final n = _ctl.now.value;
    final style = TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: skin.soft, height: 1.3, fontFeatures: const [FontFeature.tabularFigures()]);
    final track = ReadTrack(at: n?.at ?? 0, cuts: [for (final o in _ctl.outline.value) if (o.depth == 0) o.at], skin: skin, label: _labelAt, onGo: _slideTo);
    final page = n == null ? '' : _count(n);
    return Container(
      padding: EdgeInsets.fromLTRB(safe.left + (phone ? Sp.lg : Sp.x2), Sp.sm, safe.right + (phone ? Sp.lg : Sp.x2), safe.bottom + (phone ? Sp.xs : Sp.md)),
      decoration: BoxDecoration(color: skin.bar, border: Border(top: BorderSide(color: skin.line))),
      child: phone
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              track,
              Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Row(children: [Expanded(child: Text(_left, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)), _pageBtn(page, skin, style)])),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Transform.translate(offset: const Offset(-Sp.sm, 0), child: InkIcon(Ic.menu, size: 48, skin: skin, tip: tr('Contents', 'Índice'), onTap: () => _openPanel(PanelTab.chapters))),
                InkIcon(_prefs.scroll ? Ic.book : null, size: 48, skin: skin, glyph: WayGlyph(scroll: !_prefs.scroll, color: skin.soft), tip: _prefs.scroll ? tr('Read as an open book', 'Leer como libro abierto') : tr('Read from top to bottom', 'Leer de arriba abajo'), onTap: _way),
                if (!_comic) InkIcon(Ic.search, size: 48, skin: skin, tip: tr('Search', 'Buscar'), onTap: () => _openPanel(PanelTab.find)),
                InkIcon(Ic.sparkle, size: 48, skin: skin, tip: tr('Ask Tiqo about this page', 'Pregúntale a Tiqo por esta página'), onTap: n == null ? null : _askTiqo),
                Transform.translate(offset: const Offset(Sp.sm, 0), child: _Aa(skin: skin, size: 48, on: false, onTap: _openType)),
              ]),
            ])
          : Row(children: [
              SizedBox(width: 210, child: Text(_left.isEmpty ? n?.chapter ?? '' : _left, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
              const SizedBox(width: Sp.lg),
              Expanded(child: track),
              const SizedBox(width: Sp.lg),
              SizedBox(width: 210, child: Align(alignment: Alignment.centerRight, child: Transform.translate(offset: const Offset(Sp.sm, 0), child: _pageBtn(page, skin, style)))),
            ]),
    );
  }

  Widget _pageBtn(String page, ReaderSkin skin, TextStyle style) => Tooltip(
        message: tr('Go to page', 'Ir a la página'),
        child: Hover(onTap: _askPage, r: R.sm, hoverColor: skin.hover, padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: touchUI(context) ? Sp.sm : 6), builder: (h) => Text(page, style: style.copyWith(color: h ? skin.title : null))),
      );

  Widget _reveal({required bool on, required double from, required Widget child}) => IgnorePointer(
        ignoring: !on,
        child: AnimatedSlide(
          offset: Offset(0, on || reduceMotion ? 0 : from),
          duration: on ? Mo.panel : Mo.base,
          curve: on ? Mo.settle : Mo.exit,
          child: AnimatedOpacity(opacity: on ? 1 : 0, duration: on ? Mo.base : Mo.fast, child: ExcludeFocus(excluding: !on, child: child)),
        ),
      );

  Widget _picker(Size size, EdgeInsets safe) => ValueListenableBuilder(
        valueListenable: _ctl.pick,
        builder: (context, p, _) {
          if (p == null) return const SizedBox.shrink();
          final at = pickSpot(p.rect.shift(_shift), Size(PickBar.width, PickBar.height(p)), size, safe);
          return Stack(children: [
            Positioned(
              left: at.dx,
              top: at.dy,
              child: Entrance(
                key: ValueKey(p),
                offset: 6,
                child: PickBar(
                  pick: p,
                  onInk: (i) => _ink(p, i),
                  onNote: () => _write(p),
                  onCopy: () {
                    copyText(context, p.text);
                    _ctl.port?.clear();
                  },
                  onCard: () => _card(p),
                  onQuote: () => _quote(p),
                  onTiqo: () => _askTiqo(p),
                  onErase: () => _erase(p.mark!),
                ),
              ),
            ),
          ]);
        },
      );

  Widget _shrink(Size size, EdgeInsets safe, EdgeInsets insets, bool can) {
    final own = _sheets == null ? insets : _tight(insets);
    final top = safe.top + 57 + Sp.sm, end = size.height - safe.bottom - (size.width < 700 ? 124 : 57) - Sp.sm;
    final k = ((end - top) / (size.height - own.vertical)).clamp(.6, .98);
    final pivot = (top - k * own.top) / (1 - k);
    return AnimatedScale(
      scale: can && _bars && _ctl.now.value != null ? k : 1,
      alignment: Alignment(0, pivot / size.height * 2 - 1),
      duration: reduceMotion ? Duration.zero : (_bars ? Mo.panel : Mo.base),
      curve: Mo.settle,
      child: _body(insets),
    );
  }

  EdgeInsets _tight(EdgeInsets i) => MediaQuery.sizeOf(context).width < 700 ? EdgeInsets.fromLTRB(Sp.xs, i.top - 36, Sp.xs, i.bottom - 12) : EdgeInsets.fromLTRB(i.left, i.top - 52, i.right, i.bottom - 24);

  Widget _body(EdgeInsets insets) {
    if (_fault != null) return _Broken(text: _fault!, skin: _prefs.skin);
    final e = _epub, s = _sheets, outline = _ctl.outline.value;
    if (s != null) {
      if (!_prefs.scroll) return SheetBook(source: s, prefs: _prefs, ctl: _ctl, start: _sheetStart, marks: _marks, insets: _tight(insets), outline: outline);
      if (s is PdfSheets) return PdfBody(source: s, prefs: _prefs, ctl: _ctl, start: _sheetStart, marks: _marks, insets: insets, outline: outline);
      return SheetScroll(source: s, prefs: _prefs, ctl: _ctl, start: _sheetStart, outline: outline, bottom: insets.bottom, onWide: (w) => _setPrefs(_prefs.but(strip: w)));
    }
    if (e == null) return Center(child: BlockLoader.page(color: _prefs.skin.soft));
    return EpubBody(book: e, path: widget.path, prefs: _prefs, ctl: _ctl, start: _start, marks: _marks, insets: insets);
  }

  @override
  Widget build(BuildContext context) {
    final skin = _prefs.skin;
    final size = MediaQuery.sizeOf(context), safe = MediaQuery.paddingOf(context);
    final phone = size.width < 700;
    final insets = EdgeInsets.fromLTRB(phone ? Sp.xl : Sp.x3, safe.top + (phone ? 44 : 72), phone ? Sp.xl : Sp.x3, safe.bottom + (phone ? 48 : 68));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (skin.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      child: FocusScope(
        node: _focus,
        autofocus: true,
        onKeyEvent: _key,
        child: RepaintBoundary(
          key: _sheet,
          child: Material(
          color: skin.page,
          child: Listener(
            onPointerHover: (e) => _hover(e, size),
            child: Stack(fit: StackFit.expand, children: [
              Positioned.fill(child: _shrink(size, safe, insets, _sheets != null ? !_prefs.scroll : phone)),
              if (_prefs.ruler && !_flying && !_comic) Positioned.fill(child: ReadingRuler(skin: skin, line: _sheets != null ? 22 : _prefs.size * _prefs.leading, top: insets.top, bottom: insets.bottom, y: _lineAt)),
              Positioned(left: 0, right: 0, bottom: 0, child: IgnorePointer(child: AnimatedOpacity(opacity: _bars || _flying || (_prefs.scroll && _sheets != null) ? 0 : 1, duration: Mo.base, child: _foot(skin, safe, phone)))),
              Positioned(left: 0, right: 0, top: 0, child: _reveal(on: _bars, from: -.4, child: _top(skin, safe, phone))),
              Positioned(left: 0, right: 0, bottom: 0, child: _reveal(on: _bars && _ctl.now.value != null, from: .4, child: _bottom(skin, safe, phone))),
              if (_back case final to?)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: safe.bottom + (_bars ? (phone ? 148 : 80) : 52),
                  child: Center(
                    child: Entrance(
                      offset: 8,
                      child: InkBtn(tr('Back to where you were', 'Volver a donde ibas'), icon: Ic.undo2, skin: skin, onTap: () {
                        _warm?.cancel();
                        _ctl.port?.go(to);
                        setState(() => _back = null);
                      }),
                    ),
                  ),
                ),
              if (_panel || _type) Positioned.fill(top: safe.top + 57, child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: () {
                setState(() => _panel = _type = false);
                _hideSoon(1200);
              })),
              if (_panel)
                Positioned(
                  key: const ValueKey('panel'),
                  left: Sp.md,
                  top: safe.top + 57 + Sp.md,
                  bottom: safe.bottom + 57 + Sp.md,
                  width: 372,
                  child: Entrance(offset: 8, child: _Card(child: _contents(context))),
                ),
              if (_type)
                Positioned(
                  key: const ValueKey('type'),
                  right: Sp.md,
                  top: safe.top + 57 + Sp.md,
                  width: 344,
                  child: Entrance(
                    offset: 8,
                    child: _Card(child: ConstrainedBox(constraints: BoxConstraints(maxHeight: size.height - 57 * 2 - Sp.xl), child: EdgeFade(top: 0, bottom: 40, child: SingleChildScrollView(child: TypePanel(prefs: _prefs, pdf: _pdf, comic: _comic, onZoom: (d) => _ctl.zoom?.call(d), onChanged: _setPrefs))))),
                  ),
                ),
              if (_prefs.dim > 0) Positioned.fill(child: IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: _prefs.dim * .8)))),
              Positioned.fill(child: _picker(size, safe)),
              if (_ended)
                Positioned.fill(
                  child: ReaderEnd(
                    book: b,
                    skin: skin,
                    marks: _marks.where((m) => !m.flag).length,
                    onRate: (v) => setState(() {
                      b.rating = v;
                      _save();
                    }),
                    onBack: () => setState(() => _ended = false),
                    onNote: () {
                      Navigator.pop(context);
                      openBookNote(b);
                    },
                    onDone: () => Navigator.maybePop(context),
                  ),
                ),
              if (_before != null) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Spill(_before!, _drop, _wash)))),
            ]),
          ),
          ),
        ),
      ),
    );
  }
}

class _Spill extends CustomPainter {
  _Spill(this.old, this.from, this.t) : super(repaint: t);
  final ui.Image old;
  final Offset from;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final k = Mo.move.transform(t.value), far = [Offset.zero, Offset(size.width, 0), Offset(0, size.height), Offset(size.width, size.height)].map((c) => (c - from).distance).reduce(max);
    final r = far * k;
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: from, radius: r)));
    canvas.drawImageRect(old, Offset.zero & Size(old.width.toDouble(), old.height.toDouble()), Offset.zero & size, Paint()..filterQuality = FilterQuality.low);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Spill old) => old.old != this.old || old.from != from;
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(color: Colors.transparent, child: Container(decoration: sqBox(color: C.s5, r: R.xl, border: C.line, shadow: Sh.lifted), clipBehavior: Clip.antiAlias, child: child));
}

class _Aa extends StatelessWidget {
  const _Aa({super.key, required this.skin, required this.on, required this.onTap, this.size = 40});
  final ReaderSkin skin;
  final bool on;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('Text and page', 'Letra y hoja'),
        child: Semantics(
          button: true,
          label: tr('Text and page', 'Letra y hoja'),
          excludeSemantics: true,
          child: Hover(
            onTap: onTap,
            r: R.pill,
            scale: .92,
            on: on,
            hoverColor: skin.hover,
            onColor: skin.hover,
            builder: (h) => SizedBox(
              width: size,
              height: size,
              child: Center(child: Text('Aa', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -.4, height: 1, color: h || on ? skin.title : skin.soft))),
            ),
          ),
        ),
      );
}

class _Quote extends StatelessWidget {
  const _Quote(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: Sp.md),
          Expanded(child: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted, height: 1.45))),
        ]),
      );
}

class _Broken extends StatelessWidget {
  const _Broken({required this.text, required this.skin});
  final String text;
  final ReaderSkin skin;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (mascotOn) Mascot(mood: TiqoMood.look, size: 96) else Icon(Ic.book, size: 36, color: skin.faint),
              const SizedBox(height: Sp.lg),
              Text(tr('It won\'t open', 'No se abre'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: skin.title, letterSpacing: -.3)),
              const SizedBox(height: Sp.sm),
              Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: skin.soft, height: 1.45)),
              const SizedBox(height: Sp.xl),
              InkBtn(tr('Back to the Library', 'Volver a la Biblioteca'), skin: skin, onTap: () => Navigator.maybePop(context)),
            ]),
          ),
        ),
      );
}
