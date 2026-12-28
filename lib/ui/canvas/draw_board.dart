import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:markdraw/markdraw.dart' as md;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/excalidraw_convert.dart';
import '../../mobile/m_kit.dart' show M, MRound, MenuDots, MPress;
import '../../mobile/m_sheet.dart' show showMSheet;
import '../common.dart';
import '../kit.dart';
import '../library/book_links.dart' show pickBook;
import '../library/library_view.dart' show bookName, bookStatusLabel;
import 'draw_chrome.dart';
import 'draw_help.dart';
import 'draw_kit.dart';
import 'draw_library.dart';
import 'draw_panel.dart';

class DrawBoard extends StatefulWidget {
  static String? debugScene;
  static String? debugTool;

  const DrawBoard({super.key, required this.sketch, required this.onBack});
  final Sketch sketch;
  final VoidCallback onBack;

  @override
  State<DrawBoard> createState() => _DrawBoardState();
}

class _DrawBoardState extends State<DrawBoard> {
  static const _style = md.ElementStyle(
    strokeColor: '#1e1e1e',
    backgroundColor: 'transparent',
    fillStyle: md.FillStyle.solid,
    strokeWidth: 2,
    strokeStyle: md.StrokeStyle.solid,
    roughness: 1,
    opacity: 1,
    roundness: md.Roundness.adaptive(value: 0),
    arrowType: md.ArrowType.round,
    fontSize: Fs.xl,
    fontFamily: 'Excalifont',
  );
  static final _config = md.MarkdrawEditorConfig(initialStyle: _style, compactBreakpoint: 600, onLinkOpen: openExternal);
  late final md.MarkdrawController _c = md.MarkdrawController(config: _config);
  late final _title = TextEditingController(text: widget.sketch.title);
  Timer? _debounce;
  bool _dirty = false;
  ThemeMode _mode = ThemeMode.values.firstWhere((m) => m.name == AppState.instance.setting<String>('sketchTheme', 'system'), orElse: () => ThemeMode.system);

  bool _darkFor(ThemeMode m) => switch (m) {
        ThemeMode.dark => true,
        ThemeMode.light => false,
        ThemeMode.system => !C.light,
      };

  void _setMode(ThemeMode m) {
    AppState.instance.setSetting('sketchTheme', m.name);
    setState(() {
      _mode = m;
      md.ExTheme.dark = _darkFor(m);
    });
  }

  static bool _patternHooked = false;

  @override
  void initState() {
    super.initState();
    Shapes.load(_c);
    _c.addListener(_asked);
    md.ExTheme.dark = _darkFor(_mode);
    if (!_patternHooked) {
      _patternHooked = true;
      md.CanvasPattern.value.value = AppState.instance.setting('drawPattern', 'dots');
      md.CanvasPattern.value.addListener(() => AppState.instance.setSetting('drawPattern', md.CanvasPattern.value.value));
    }
    final s = widget.sketch;
    final content = lightScene(s.scene ?? (s.elements.isEmpty ? null : legacyToExcalidraw(s.elements)));
    if (content != null) {
      try {
        _c.loadFromContent(content, 'escena.excalidraw');
      } catch (_) {}
    }
    if (s.scene == null && s.elements.isNotEmpty) _save();
    if (DrawBoard.debugScene != null) {
      _c.loadFromContent(DrawBoard.debugScene!, 'demo.excalidraw');
      final t = md.ToolType.values.where((x) => x.name == DrawBoard.debugTool).firstOrNull;
      if (t != null) _c.switchTool(t);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    dropper.value = null;
    if (_dirty) {
      _store();
      _draw(notify: true);
    }
    _c.removeListener(_asked);
    _c.dispose();
    _title.dispose();
    super.dispose();
  }

  void _changed(md.Scene _) {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), _save);
  }

  bool get _alive => identical(Vault.instance.sketches[widget.sketch.id], widget.sketch);

  void _store() {
    _dirty = false;
    widget.sketch.scene = _c.serializeScene(format: md.DocumentFormat.excalidraw);
    if (_alive) Vault.instance.saveSketch(widget.sketch, notify: false);
  }

  Future<void> _draw({bool notify = false}) async {
    final s = widget.sketch;
    try {
      final blank = _c.editorState.scene.activeElements.isEmpty;
      final png = blank ? null : await _c.exportPng(scale: 1, maxSide: 900, selectedOnly: false, embedScene: false);
      if (png == null && !blank) return;
      s.thumb = png == null ? null : base64Encode(png);
      if (identical(Vault.instance.sketches[s.id], s)) Vault.instance.saveSketch(s, notify: notify);
    } catch (_) {}
  }

  Future<void> _save() async {
    _store();
    await _draw();
  }

  Future<void> _leave() async {
    _debounce?.cancel();
    if (_dirty) await _save();
    if (mounted) widget.onBack();
  }

  void _asked() {
    final t = _c.pendingColorPicker;
    if (t == null) return;
    scheduleMicrotask(() {
      if (!mounted) return;
      _c.clearPendingColorPicker();
      if (DrawStyle.of(_c) == null) return;
      t == md.ColorPickerTarget.font ? pickFont(context, _c) : pickInk(context, _c, fill: t == md.ColorPickerTarget.background);
    });
  }

  Future<void> _addBook() async {
    final b = await pickBook(context);
    if (b == null || !mounted) return;
    final raw = Vault.instance.blob(b.coverKey);
    final bytes = raw == null ? null : base64Decode(raw);
    double ratio = .66;
    if (bytes != null) {
      final img = await decodeImageFromList(bytes);
      ratio = img.width / img.height;
      img.dispose();
      if (!mounted) return;
    }
    final mid = _c.editorState.viewport.screenToScene(_c.room.center(Offset.zero));
    const h = 260.0;
    final w = bytes == null ? 0.0 : h * ratio;
    final text = md.TextElement(
      id: md.ElementId.generate(),
      x: 0,
      y: 0,
      width: 1,
      height: 1,
      text: [bookName(b), if (b.author.isNotEmpty) b.author, if (b.pages > 0) tr('${b.pages} pages', '${b.pages} páginas'), bookStatusLabel(b.status)].join('\n'),
      strokeColor: '#1e1e1e',
    );
    final (tw, th) = md.TextRenderer.measure(text);
    final left = mid.dx - (w + 24 + tw) / 2, top = mid.dy - h / 2;
    final card = text.copyWith(x: left + (w > 0 ? w + 24 : 0), y: mid.dy - th / 2, width: tw, height: th);
    final id = 'b${b.id.replaceAll('-', '').substring(0, 6)}${bytes?.length ?? 0}';
    final mime = bytes == null ? '' : (bytes[0] == 0x89 ? 'image/png' : bytes[0] == 0x52 ? 'image/webp' : 'image/jpeg');
    final cover = bytes == null ? null : md.ImageElement(id: md.ElementId.generate(), x: left, y: top, width: w, height: h, fileId: id, mimeType: mime);
    _c.pushHistory();
    _c.applyResult(md.CompoundResult([
      if (cover != null) ...[md.AddFileResult(fileId: id, file: md.ImageFile(mimeType: mime, bytes: bytes!)), md.AddElementResult(cover)],
      md.AddElementResult(card),
      md.SetSelectionResult({?cover?.id, card.id}),
    ]));
  }

  Future<void> _importExcalidraw() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['excalidraw', 'json', 'markdraw'], withData: true);
    final f = r?.files.single;
    if (f?.bytes == null) return;
    try {
      _c.loadFromContent(utf8.decode(f!.bytes!), f.name);
      await _save();
      if (mounted) toast(context, tr('Drawing imported', 'Dibujo importado'));
    } catch (e) {
      if (mounted) toast(context, tr('Couldn\'t open: $e', 'No se pudo abrir: $e'), bad: true);
    }
  }

  String get _name => widget.sketch.title.trim().isEmpty ? tr('sketch', 'lienzo') : widget.sketch.title.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');

  Future<void> _write(String ext, List<int>? bytes) async {
    if (bytes == null || bytes.isEmpty) {
      if (mounted) toast(context, tr('There is nothing drawn yet', 'Aún no hay nada dibujado'), bad: true);
      return;
    }
    final to = await FilePicker.platform.saveFile(fileName: '$_name.$ext', bytes: Uint8List.fromList(bytes));
    if (to != null && mounted) toast(context, tr('Saved', 'Guardado'));
  }

  Future<void> _exportExcalidraw() => _write('excalidraw', utf8.encode(_c.serializeScene(format: md.DocumentFormat.excalidraw)));
  Future<void> _exportPng() async => _write('png', await _c.exportPng());
  Future<void> _exportSvg() => _write('svg', _c.editorState.scene.activeElements.isEmpty ? null : utf8.encode(_c.exportSvg()));

  Future<void> _importImage() async {
    final f = (await FilePicker.platform.pickFiles(type: FileType.image, withData: true))?.files.single;
    if (f?.bytes == null || !mounted) return;
    try {
      await _c.importImage(f!.bytes!, f.name, _c.room);
    } catch (_) {
      if (mounted) toast(context, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'), bad: true);
    }
  }

  Future<void> _importShapes() async {
    final f = (await FilePicker.platform.pickFiles(type: FileType.any, withData: true))?.files.single;
    if (f?.bytes == null || !mounted) return;
    final before = _c.libraryItems.length;
    try {
      _c.importLibraryFromContent(utf8.decode(f!.bytes!), f.name);
      final n = _c.libraryItems.length - before;
      toast(context, tr('$n ${n == 1 ? 'shape' : 'shapes'} added', '$n ${n == 1 ? 'forma añadida' : 'formas añadidas'}'));
    } catch (_) {
      toast(context, tr('That file has no shapes', 'Ese archivo no tiene formas'), bad: true);
    }
  }

  Future<void> _exportShapes() async {
    if (_c.libraryItems.isEmpty) return;
    await FilePicker.platform.saveFile(fileName: '${tr('shapes', 'formas')}.excalidrawlib', bytes: utf8.encode(_c.exportLibraryContent()));
  }

  void _clear() {
    if (_c.editorState.scene.activeElements.isEmpty) return;
    _c.act(_c.resetCanvas);
    toast(context, tr('Drawing cleared', 'Dibujo vaciado'), onUndo: () {
      if (mounted) _c.act(_c.undo);
    });
  }

  Future<void> _rename() async {
    final r = await askText(context, tr('Drawing name', 'Nombre del dibujo'), hint: tr('Title', 'Título'), initial: widget.sketch.title, ok: tr('Save', 'Guardar'));
    if (r == null || !mounted) return;
    setState(() => _title.text = widget.sketch.title = r.trim());
    if (_alive) Vault.instance.saveSketch(widget.sketch, notify: false);
  }

  void _shapesSheet() => showMSheet(context, builder: (_) => ShapesPanel(_c, sheet: true, onImport: _importShapes, onExport: _exportShapes));

  Future<void> _menu(Rect at, {required bool phone}) async {
    final any = _c.editorState.scene.activeElements.isNotEmpty;
    final v = await menuAt<String>(context, at.bottomLeft, anchor: at, [
      if (phone) MenuOpt('rename', tr('Rename', 'Cambiar nombre'), icon: Ic.pencilLine),
      MenuOpt('paper', tr('Paper…', 'Papel…'), icon: Ic.file),
      if (phone) MenuOpt('shapes', tr('My shapes', 'Mis formas'), icon: libraryIcon),
      MenuOpt('find', tr('Find text', 'Buscar texto'), icon: Ic.search, keys: 'Ctrl F'),
      MenuOpt('snap', tr('Snap to shapes', 'Ajustar a las formas'), icon: PhosphorIconsRegular.magnet, keys: 'Alt S', selected: _c.objectsSnapMode),
      MenuOpt('read', tr('Read mode', 'Modo lectura'), icon: Ic.eye, keys: 'Alt R', selected: _c.viewMode, divider: true),
      if (!phone) MenuOpt('zen', tr('Drawing only', 'Solo el dibujo'), icon: Ic.maximize2, keys: 'Alt Z', selected: _c.zenMode),
      MenuOpt('image', tr('Insert an image', 'Insertar una imagen'), icon: Ic.imagePlus, keys: '9', divider: true),
      if (phone) MenuOpt('book', tr('Insert a book', 'Insertar un libro'), icon: Ic.book2),
      MenuOpt('open', tr('Open an .excalidraw', 'Abrir un .excalidraw'), icon: Ic.folderOpen, keys: 'Ctrl O'),
      MenuOpt('export', tr('Export', 'Exportar'), icon: Ic.download, children: [
        MenuOpt('png', tr('As an image', 'Como imagen'), icon: Ic.gallery),
        MenuOpt('svg', tr('As SVG', 'Como SVG'), icon: Ic.code),
        MenuOpt('saveas', tr('As .excalidraw', 'Como .excalidraw'), icon: Ic.file),
      ]),
      if (!phone) MenuOpt('help', tr('Shortcuts', 'Atajos'), icon: Ic.keyboard, keys: '?', divider: true),
      if (any) MenuOpt('clear', tr('Clear the drawing', 'Vaciar el dibujo'), icon: PhosphorIconsRegular.eraser, danger: true, divider: true),
    ]);
    if (!mounted) return;
    switch (v) {
      case 'rename':
        _rename();
      case 'paper':
        showPaper(context, _c, () => _mode, _setMode);
      case 'shapes':
        _shapesSheet();
      case 'find':
        _c.openFind();
      case 'snap':
        _c.act(_c.toggleObjectsSnapMode);
      case 'read':
        _c.act(_c.toggleViewMode);
      case 'zen':
        _c.act(_c.toggleZenMode);
      case 'image':
        _importImage();
      case 'book':
        _addBook();
      case 'open':
        _importExcalidraw();
      case 'png':
        _exportPng();
      case 'svg':
        _exportSvg();
      case 'saveas':
        _exportExcalidraw();
      case 'help':
        showDrawHelp(context);
      case 'clear':
        _clear();
    }
  }

  Widget _phoneHead() => Padding(
        padding: const EdgeInsets.fromLTRB(M.side, M.top, M.side, 10),
        child: Row(children: [
          MRound(Ic.chevronLeft, tip: tr('Back', 'Volver'), onTap: _leave),
          const SizedBox(width: Sp.md),
          Expanded(
            child: MPress(
              onTap: _rename,
              scale: .98,
              wash: false,
              child: Text(widget.sketch.title.trim().isEmpty ? tr('Untitled', 'Sin título') : widget.sketch.title.trim(),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, height: 1.2, color: C.text)),
            ),
          ),
          const SizedBox(width: Sp.sm),
          UndoPair(_c, button: (i, tip, f) => MRound(i, tip: tip.split('  ').first, onTap: f, fill: Colors.transparent, color: f == null ? C.ghost : C.text2)),
          Builder(builder: (ctx) => MenuDots(onTap: () => _menu(rectOf(ctx)!, phone: true))),
        ]),
      );

  Widget _head(bool narrow) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Row(children: [
          IconBtn(Ic.chevronLeft, tip: tr('Back', 'Volver'), onTap: _leave),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _title,
              onChanged: (t) {
                widget.sketch.title = t;
                if (_alive) Vault.instance.saveSketch(widget.sketch, notify: false);
              },
              onSubmitted: (_) => _c.keyboardFocusNode.requestFocus(),
              style: TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.lg),
              decoration: InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, isDense: true, hintText: tr('Title', 'Título'), hintStyle: TextStyle(color: C.dim)),
            ),
          ),
          const SizedBox(width: Sp.md),
          if (narrow) ...[ZoomBar(_c, bare: true), vRule()],
          UndoPair(_c, button: (i, tip, f) => IconBtn(i, tip: tip, onTap: f)),
          vRule(),
          IconBtn(Ic.book2, tip: tr('Insert a book', 'Insertar un libro'), onTap: _addBook),
          Slice(_c, of: () => _c.showLibraryPanel, builder: (_) => IconBtn(libraryIcon, tip: tr('My shapes', 'Mis formas'), on: _c.showLibraryPanel, onTap: () => _c.act(() => _c.showLibraryPanel = !_c.showLibraryPanel))),
          Builder(builder: (ctx) => IconBtn(Ic.ellipsis, tip: tr('Menu', 'Menú'), onTap: () => _menu(rectOf(ctx)!, phone: false))),
        ]),
      );

  List<Widget> _floats(bool narrow) => [
        Positioned(top: Sp.md, left: Sp.md, bottom: 68, width: DrawPanel.width, child: Align(alignment: Alignment.topLeft, child: DrawPanel(_c))),
        Positioned(
          left: Sp.md,
          right: Sp.md,
          bottom: 14,
          child: Slice(
            _c,
            of: () => (_c.viewMode, _c.zenMode),
            builder: (context) => Stack(alignment: Alignment.bottomCenter, children: [
              Rise(show: !_c.viewMode && !_c.zenMode, child: ToolBar(_c, onImage: _importImage)),
              if (!narrow && !_c.zenMode) ...[
                Align(alignment: Alignment.bottomLeft, heightFactor: 1, child: ZoomBar(_c)),
                Align(alignment: Alignment.bottomRight, heightFactor: 1, child: Float(padding: const EdgeInsets.all(3), child: IconBtn(PhosphorIconsRegular.question, size: 30, iconSize: 17, tip: tr('Shortcuts  ?', 'Atajos  ?'), onTap: () => showDrawHelp(context)))),
              ],
            ]),
          ),
        ),
        Positioned(
          top: Sp.md,
          right: Sp.md,
          bottom: 68,
          width: ShapesPanel.width,
          child: Slice(
            _c,
            of: () => _c.showLibraryPanel && !_c.zenMode && !_c.viewMode,
            builder: (_) => Rise(
              show: _c.showLibraryPanel && !_c.zenMode && !_c.viewMode,
              from: const Offset(12, 0),
              align: Alignment.topRight,
              child: Float(r: R.lg, padding: EdgeInsets.zero, child: ShapesPanel(_c, onImport: _importShapes, onExport: _exportShapes)),
            ),
          ),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    md.ExTheme.dark = _darkFor(_mode);
    md.SelectionRenderer.accent = drawAccent;
    final low = MediaQuery.viewPaddingOf(context).bottom, typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return LayoutBuilder(builder: (context, box) {
      final narrow = box.maxWidth < 920;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (phone) _phoneHead() else _head(narrow),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(phone ? M.side - 6 : 10, 0, phone ? M.side - 6 : 10, phone ? 0 : 10 + low),
            child: SqClip(
              r: 16,
              child: Stack(children: [
                Positioned.fill(
                  child: Theme(
                    data: md.excalidrawTheme(Theme.of(context)),
                    child: md.MarkdrawEditor(
                      key: ValueKey(md.ExTheme.dark),
                      controller: _c,
                      config: _config,
                      currentThemeMode: _mode,
                      onThemeModeChanged: _setMode,
                      onSceneChanged: _changed,
                      onOpen: _importExcalidraw,
                      onSave: _save,
                      onSaveAs: _exportExcalidraw,
                      onExportPng: _exportPng,
                      onImportImage: _importImage,
                      chrome: (_, _) => const [],
                      revealOnOpen: true,
                      onShowHelp: () => showDrawHelp(context),
                      onContextMenu: (at, _) => drawMenu(context, _c, at, onImage: _importImage),
                    ),
                  ),
                ),
                Positioned.fill(child: BlankHint(_c)),
                if (!phone) ..._floats(narrow),
                Positioned.fill(child: LinkNote(_c)),
                Positioned.fill(child: DropperLayer(_c)),
                Positioned(top: Sp.md, left: Sp.md, right: Sp.md, child: Center(heightFactor: 1, child: TopNotes(_c))),
              ]),
            ),
          ),
        ),
        if (phone)
          Slice(
            _c,
            of: () => _c.viewMode,
            builder: (_) => _c.viewMode
                ? SizedBox(height: Sp.md + low)
                : TextFieldTapRegion(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(M.side - 6, Sp.xs, M.side - 6, typing ? Sp.xs : Sp.sm + low),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        QuickStyle(_c),
                        if (!typing) ...[const SizedBox(height: Sp.xs), ToolBar(_c, phone: true, onImage: _importImage)],
                      ]),
                    ),
                  ),
          ),
      ]);
    });
  }
}
