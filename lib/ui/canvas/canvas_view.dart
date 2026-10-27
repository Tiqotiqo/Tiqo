import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:markdraw/markdraw.dart' as md;
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart' show dateOnly;
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import 'draw_board.dart';

abstract final class CanvasNav {
  static String? open;
}

class CanvasView extends StatefulWidget {
  const CanvasView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<CanvasView> createState() => _CanvasViewState();
}

class _CanvasViewState extends State<CanvasView> {
  String? _id = CanvasNav.open;

  String? _folder;
  String _q = '';

  @override
  void initState() {
    super.initState();
    CanvasNav.open = null;
  }

  AppState get _st => AppState.instance;
  bool get _grid => _st.setting('canvasGrid', true);
  String get _sort => _st.setting('canvasSort', 'recent');

  void _new() {
    final f = _folder == null || _folder == '★' ? '' : _folder!;
    setState(() => _id = Vault.instance.newSketch(folder: f).id);
  }

  Future<void> _import() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['excalidraw', 'json'], withData: true, allowMultiple: true);
    if (r == null) return;
    var n = 0;
    for (final f in r.files) {
      if (f.bytes == null) continue;
      try {
        final text = utf8.decode(f.bytes!);
        jsonDecode(text);
        Vault.instance.newSketch(
          scene: text,
          title: f.name.replaceAll(RegExp(r'\.(excalidraw|json)$'), ''),
          folder: _folder == null || _folder == '★' ? '' : _folder!,
        );
        n++;
      } catch (_) {}
    }
    if (mounted) toast(context, n == 0 ? 'No se pudo leer ningún dibujo' : '$n ${n == 1 ? 'dibujo importado' : 'dibujos importados'}');
  }

  Future<void> _export(Sketch s) async {
    final text = s.scene ?? '{"type":"excalidraw","version":2,"elements":[],"appState":{},"files":{}}';
    await FilePicker.platform.saveFile(fileName: '${s.title.trim().isEmpty ? 'lienzo' : s.title.trim()}.excalidraw', bytes: utf8.encode(text));
  }

  Future<void> _newFolder() async {
    final name = await askText(context, 'Nueva carpeta', hint: 'Apuntes, Proyectos…', ok: 'Crear');
    if (name == null) return;
    final v = Vault.instance;
    v.setSketchFolders({...v.sketchFolders, name}.toList());
    setState(() => _folder = name);
  }

  Future<void> _folderMenu(String f, Offset at) async {
    final r = await menuAt(context, at, const [
      MenuOpt('rename', 'Renombrar carpeta', icon: Ic.pencil),
      MenuOpt('delete', 'Quitar carpeta', icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    final v = Vault.instance;
    if (r == 'rename') {
      final name = await askText(context, 'Renombrar carpeta', initial: f);
      if (name == null || name == f) return;
      for (final s in v.sketches.values.where((s) => s.folder == f)) {
        s.folder = name;
        v.saveSketch(s, notify: false);
      }
      v.setSketchFolders([for (final x in v.sketchFolders) x == f ? name : x]);
      setState(() => _folder = name);
    } else {
      if (!await confirmSq(context, 'Quitar «$f»', 'Los dibujos no se borran: pasan a «Sin carpeta».', ok: 'Quitar')) return;
      for (final s in v.sketches.values.where((s) => s.folder == f)) {
        s.folder = '';
        v.saveSketch(s, notify: false);
      }
      v.setSketchFolders([for (final x in v.sketchFolders) if (x != f) x]);
      setState(() => _folder = null);
    }
  }

  Future<void> _menu(Sketch s, Offset at) async {
    final v = Vault.instance;
    final folders = v.sketchFolders;
    final r = await menuAt(context, at, [
      const MenuOpt('open', 'Abrir', icon: Ic.maximize2),
      MenuOpt('pin', s.pinned ? 'Quitar de fijados' : 'Fijar', icon: Ic.pin),
      const MenuOpt('rename', 'Renombrar', icon: Ic.pencil),
      const MenuOpt('dup', 'Duplicar', icon: Ic.copy),
      const MenuOpt('move', 'Mover a carpeta…', icon: Ic.folderInput),
      const MenuOpt('export', 'Exportar .excalidraw', icon: Ic.download, divider: true),
      const MenuOpt('delete', 'Borrar', icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'open':
        setState(() => _id = s.id);
      case 'pin':
        s.pinned = !s.pinned;
        v.saveSketch(s);
      case 'rename':
        final t = await askText(context, 'Renombrar dibujo', initial: s.title);
        if (t != null) {
          s.title = t;
          v.saveSketch(s);
        }
      case 'dup':
        v.duplicateSketch(s);
      case 'move':
        if (!mounted) return;
        final f = await menuAt(context, at, [
          const MenuOpt('', 'Sin carpeta', icon: Ic.file),
          for (final f in folders) MenuOpt(f, f, icon: Ic.folder),
          const MenuOpt('\u0000new', 'Nueva carpeta…', icon: Ic.plus, divider: true),
        ]);
        if (f == null || !mounted) return;
        var dest = f;
        if (f == '\u0000new') {
          final n = await askText(context, 'Nueva carpeta', ok: 'Crear');
          if (n == null) return;
          v.setSketchFolders({...folders, n}.toList());
          dest = n;
        }
        s.folder = dest;
        v.saveSketch(s);
      case 'export':
        await _export(s);
      case 'delete':
        if (await confirmSq(context, '¿Borrar «${s.title}»?', 'El dibujo se borrará para siempre.')) v.deleteSketch(s);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    context.watch<AppState>();
    final sk = _id == null ? null : v.sketches[_id];
    if (sk != null) return DrawBoard(key: ValueKey(sk.id), sketch: sk, onBack: () => setState(() => _id = null));
    final folders = v.sketchFolders;
    if (_folder != null && _folder != '★' && !folders.contains(_folder)) _folder = null;
    final all = v.sketches.values.toList();
    var list = all.where((s) {
      if (_folder == '★' && !s.pinned) return false;
      if (_folder != null && _folder != '★' && s.folder != _folder) return false;
      return _q.isEmpty || s.title.toLowerCase().contains(_q.toLowerCase());
    }).toList();
    list.sort(switch (_sort) {
      'name' => (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      'created' => (a, b) => b.created.compareTo(a.created),
      _ => (a, b) => b.updated.compareTo(a.updated),
    });
    if (_folder != '★') list = [...list.where((s) => s.pinned), ...list.where((s) => !s.pinned)];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: 'Lienzo',
        sub: '${all.length} ${all.length == 1 ? 'dibujo' : 'dibujos'} · formato .excalidraw',
        onMenu: widget.onMenu,
        actions: [
          SizedBox(width: 200, child: Field(hint: 'Buscar dibujo', icon: Ic.search, dense: true, onChanged: (t) => setState(() => _q = t))),
          const SizedBox(width: 8),
          Btn('Importar', icon: Ic.upload, onTap: _import),
          if (!_grid) ...[const SizedBox(width: 8), Btn('Nuevo lienzo', icon: Ic.plus, onTap: _new)],
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Sp.xl + 2, 0, Sp.lg + 2, Sp.lg),
        child: Row(children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                _Tab('Todos', count: all.length, on: _folder == null, onTap: () => setState(() => _folder = null)),
                if (all.any((s) => s.pinned)) _Tab('Fijados', icon: Ic.pin, count: all.where((s) => s.pinned).length, on: _folder == '★', onTap: () => setState(() => _folder = '★')),
                for (final f in folders)
                  _Tab(f,
                      icon: Ic.folder,
                      count: all.where((s) => s.folder == f).length,
                      on: _folder == f,
                      onTap: () => setState(() => _folder = f),
                      onMenu: (at) => _folderMenu(f, at)),
                Btn('Carpeta', icon: Ic.plus, ghost: true, dense: true, onTap: _newFolder),
              ]),
            ),
          ),
          const SizedBox(width: 10),
          _SortBtn(value: _sort, onChanged: (v) => _st.setSetting('canvasSort', v)),
          const SizedBox(width: 4),
          IconBtn(Ic.layoutGrid, size: 32, iconSize: 16, tip: 'Cuadrícula', on: _grid, onTap: () => _st.setSetting('canvasGrid', true)),
          IconBtn(Ic.list, size: 32, iconSize: 16, tip: 'Lista', on: !_grid, onTap: () => _st.setSetting('canvasGrid', false)),
        ]),
      ),
      Expanded(
        child: list.isEmpty && all.isNotEmpty
                ? EmptyState(
                    icon: _q.isEmpty ? Ic.folderOpen : Ic.search,
                    title: _q.isEmpty ? 'Esta carpeta está vacía' : 'Nada con «$_q»',
                    subtitle: _q.isEmpty ? 'Mueve un dibujo aquí desde su menú o crea uno nuevo' : 'Prueba con otra palabra',
                  )
                : _grid
                    ? LayoutBuilder(builder: (context, c) {
                        final cols = max(1, ((c.maxWidth - 2 * (Sp.xl + 2)) / 250).floor());
                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(Sp.xl + 2, 0, Sp.xl + 2, Sp.x3),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: Sp.lg, crossAxisSpacing: Sp.lg, childAspectRatio: 1.12),
                          itemCount: list.length + 1,
                          itemBuilder: (_, i) => i == 0
                              ? NewTile(label: 'Nuevo lienzo', onTap: _new)
                              : _SketchCard(s: list[i - 1], showFolder: _folder == null, onTap: () => setState(() => _id = list[i - 1].id), onMenu: (at) => _menu(list[i - 1], at)),
                        );
                      })
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(Sp.lg + 2, 0, Sp.lg + 2, Sp.x3),
                        itemCount: list.length,
                        itemBuilder: (_, i) => _SketchRow(s: list[i], onTap: () => setState(() => _id = list[i].id), onMenu: (at) => _menu(list[i], at)),
                      ),
      ),
    ]);
  }
}
