import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:markdraw/markdraw.dart' as md;

import '../../app/icons.dart';
import '../../data/vault.dart';
import '../../logic/excalidraw_convert.dart';
import '../common.dart';
import '../kit.dart';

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
  static const _config = md.MarkdrawEditorConfig(
    showMarkdownButton: false,
    initialStyle: md.ElementStyle(
      strokeColor: '#1e1e1e',
      backgroundColor: 'transparent',
      fillStyle: md.FillStyle.solid,
      strokeWidth: 2,
      strokeStyle: md.StrokeStyle.solid,
      roughness: 1,
      opacity: 1,
      roundness: md.Roundness.adaptive(value: 0),
      arrowType: md.ArrowType.round,
      fontSize: 20,
      fontFamily: 'Excalifont',
    ),
  );
  late final md.MarkdrawController _c = md.MarkdrawController(config: _config);
  late final md.MarkdrawFileHandler _files = md.MarkdrawFileHandler(controller: _c);
  late final _title = TextEditingController(text: widget.sketch.title);
  Timer? _debounce;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    md.ExTheme.dark = true;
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

  Future<void> _importExcalidraw() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['excalidraw', 'json', 'markdraw'], withData: true);
    final f = r?.files.single;
    if (f?.bytes == null) return;
    try {
      _c.loadFromContent(utf8.decode(f!.bytes!), f.name);
      await _save();
      if (mounted) toast(context, 'Dibujo importado');
    } catch (e) {
      if (mounted) toast(context, 'No se pudo abrir: $e');
    }
  }

  Future<void> _exportExcalidraw() async {
    final text = _c.serializeScene(format: md.DocumentFormat.excalidraw);
    final name = '${widget.sketch.title.trim().isEmpty ? 'lienzo' : widget.sketch.title.trim()}.excalidraw';
    await FilePicker.platform.saveFile(fileName: name, bytes: utf8.encode(text));
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Row(children: [
          IconBtn(Ic.chevronLeft, tip: 'Volver', onTap: () async {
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
              decoration: const InputDecoration(border: InputBorder.none, filled: false, isDense: true, hintText: 'Sin título'),
            ),
          ),
        ]),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: SqClip(
            r: 16,
            child: Theme(
              data: md.excalidrawDarkTheme(Theme.of(context)),
              child: md.MarkdrawEditor(
              controller: _c,
              config: _config,
              currentThemeMode: ThemeMode.dark,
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
