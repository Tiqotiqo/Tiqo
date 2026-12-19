import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:markdraw/markdraw.dart' as md;
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/excalidraw_convert.dart';
import '../common.dart';
import '../kit.dart';
import '../library/book_links.dart' show pickBook;
import '../library/library_view.dart' show bookName, bookStatusLabel;
import '../../mobile/m_kit.dart' show M, MRound, MenuDots, MPress;
import '../../mobile/m_sheet.dart' show showMActions, MAction;
import '../../app/lang.dart';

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
  static const _config = md.MarkdrawEditorConfig(showMarkdownButton: false, initialStyle: _style);
  static const _phoneConfig = md.MarkdrawEditorConfig(showMarkdownButton: false, showMenu: false, initialStyle: _style);
  late final md.MarkdrawController _c = md.MarkdrawController(config: _config);
  late final md.MarkdrawFileHandler _files = md.MarkdrawFileHandler(controller: _c);
  late final _title = TextEditingController(text: widget.sketch.title);
  Timer? _debounce;
  bool _dirty = false;
  ThemeMode _mode = ThemeMode.values.firstWhere((m) => m.name == AppState.instance.setting<String>('sketchTheme', 'dark'), orElse: () => ThemeMode.dark);

  bool _darkFor(ThemeMode m) => switch (m) {
        ThemeMode.dark => true,
        ThemeMode.light => false,
        ThemeMode.system => WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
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
    if (_dirty) _store();
    _c.dispose();
    _title.dispose();
    super.dispose();
  }

  void _changed(md.Scene _) {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), _save);
  }

  void _store() {
    widget.sketch.scene = _c.serializeScene(format: md.DocumentFormat.excalidraw);
    Vault.instance.saveSketch(widget.sketch, notify: false);
    _dirty = false;
  }

  Future<void> _save() async {
    _store();
    try {
      final png = await _c.exportPng(scale: 1, selectedOnly: false);
      if (png != null && png.length < 600 * 1024) {
        widget.sketch.thumb = base64Encode(png);
        Vault.instance.saveSketch(widget.sketch, notify: false);
      }
    } catch (_) {}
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
    final size = MediaQuery.sizeOf(context);
    final mid = _c.editorState.viewport.screenToScene(Offset(size.width / 2, size.height / 2));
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
      if (mounted) toast(context, tr('Couldn\'t open: $e', 'No se pudo abrir: $e'));
    }
  }

  Future<void> _exportExcalidraw() async {
    final text = _c.serializeScene(format: md.DocumentFormat.excalidraw);
    final name = '${widget.sketch.title.trim().isEmpty ? 'lienzo' : widget.sketch.title.trim()}.excalidraw';
    await FilePicker.platform.saveFile(fileName: name, bytes: utf8.encode(text));
  }

  Future<void> _rename() async {
    final r = await askText(context, tr('Drawing name', 'Nombre del dibujo'), hint: tr('Title', 'Título'), initial: widget.sketch.title, ok: tr('Save', 'Guardar'));
    if (r == null || !mounted) return;
    setState(() {
      widget.sketch.title = r.trim();
      _title.text = r.trim();
    });
    Vault.instance.saveSketch(widget.sketch, notify: false);
  }

  Future<void> _phoneMenu() async {
    final grid = _c.gridSize != null;
    final dark = _darkFor(_mode);
    final v = await showMActions<String>(context, [
      MAction('rename', tr('Rename', 'Cambiar nombre'), icon: Ic.pencilLine),
      MAction('grid', grid ? tr('Hide grid', 'Quitar cuadrícula') : tr('Show grid', 'Mostrar cuadrícula'), icon: Ic.layoutGrid),
      MAction('theme', dark ? tr('Light canvas', 'Lienzo claro') : tr('Dark canvas', 'Lienzo oscuro'), icon: dark ? Ic.sun : Ic.moon),
      MAction('library', tr('Shape library', 'Biblioteca de formas'), icon: SolarIconsOutline.library),
      MAction('image', tr('Insert image', 'Insertar imagen'), icon: Ic.imagePlus, group: 1),
      MAction('book', tr('Insert a book', 'Insertar un libro'), icon: Ic.book2, group: 1),
      MAction('open', tr('Open an .excalidraw', 'Abrir un .excalidraw'), icon: Ic.folderOpen, group: 1),
      MAction('saveas', tr('Save a copy', 'Guardar una copia'), icon: Ic.download, group: 2),
      MAction('png', tr('Export as image', 'Exportar como imagen'), icon: SolarIconsOutline.gallery, group: 2),
      MAction('svg', tr('Export as SVG', 'Exportar como SVG'), icon: Ic.code, group: 2),
    ]);
    if (!mounted || v == null) return;
    switch (v) {
      case 'rename':
        _rename();
      case 'grid':
        setState(_c.toggleGrid);
      case 'theme':
        _setMode(dark ? ThemeMode.light : ThemeMode.dark);
      case 'library':
        md.showCompactLibrary(context, _c, onImportLibrary: _files.importLibrary, onExportLibrary: _files.exportLibrary);
      case 'image':
        _files.importImage(context);
      case 'book':
        _addBook();
      case 'open':
        _importExcalidraw();
      case 'saveas':
        _exportExcalidraw();
      case 'png':
        _files.exportPng();
      case 'svg':
        _files.exportSvg();
    }
  }

  Widget _phoneHead() => Padding(
        padding: const EdgeInsets.fromLTRB(M.side, 8, M.side, 10),
        child: Row(children: [
          MRound(Ic.chevronLeft, tip: tr('Back', 'Volver'), onTap: () async {
            if (_dirty) await _save();
            if (mounted) widget.onBack();
          }),
          const SizedBox(width: Sp.md),
          Expanded(
            child: MPress(
              onTap: _rename,
              scale: .98,
              wash: false,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(widget.sketch.title.trim().isEmpty ? tr('Untitled', 'Sin título') : widget.sketch.title.trim(),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.5, height: 1.15, color: C.text)),
                const SizedBox(height: 2),
                Text(tr('Sketch', 'Lienzo'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
              ]),
            ),
          ),
          const SizedBox(width: Sp.sm),
          MenuDots(onTap: _phoneMenu),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (phone) _phoneHead() else Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Row(children: [
          IconBtn(Ic.chevronLeft, tip: tr('Back', 'Volver'), onTap: () async {
            if (_dirty) await _save();
            if (mounted) widget.onBack();
          }),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _title,
              onChanged: (t) {
                widget.sketch.title = t;
                Vault.instance.saveSketch(widget.sketch, notify: false);
              },
              style: const TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.lg),
              decoration: InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, isDense: true, hintText: tr('Title', 'Título'), hintStyle: TextStyle(color: C.dim)),
            ),
          ),
          IconBtn(Ic.book2, tip: tr('Insert a book', 'Insertar un libro'), onTap: _addBook),
        ]),
      ),
      Expanded(
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? M.side - 6 : 10, 0, phone ? M.side - 6 : 10, 10 + MediaQuery.viewPaddingOf(context).bottom),
          child: SqClip(
            r: 16,
            child: Theme(
              data: md.excalidrawTheme(Theme.of(context)),
              child: md.MarkdrawEditor(
              key: ValueKey(md.ExTheme.dark),
              controller: _c,
              config: phone ? _phoneConfig : _config,
              currentThemeMode: _mode,
              onThemeModeChanged: _setMode,
              onSceneChanged: _changed,
              onOpen: _importExcalidraw,
              onSave: _save,
              onSaveAs: _exportExcalidraw,
              onExportPng: _files.exportPng,
              onExportSvg: _files.exportSvg,
              onImportImage: () => _files.importImage(context),
              onImportLibrary: _files.importLibrary,
              onExportLibrary: _files.exportLibrary,
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
