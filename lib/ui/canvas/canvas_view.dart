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

class _Tab extends StatefulWidget {
  const _Tab(this.label, {this.icon, required this.count, required this.on, required this.onTap, this.onMenu});
  final String label;
  final IconData? icon;
  final int count;
  final bool on;
  final VoidCallback onTap;
  final void Function(Offset at)? onMenu;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapUp: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
          child: AnimatedContainer(
            duration: Mo.fast,
            curve: Mo.ease,
            margin: const EdgeInsets.only(right: Sp.xs),
            height: 30,
            padding: const EdgeInsets.only(left: 10, right: 6),
            decoration: BoxDecoration(
              color: widget.on ? C.s7 : (_h ? C.hover : Colors.transparent),
              borderRadius: BorderRadius.circular(R.sm),
              border: Border.all(color: widget.on ? C.lineSoft : Colors.transparent),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (widget.icon != null) ...[
                Icon(widget.on ? (widget.icon == Ic.folder ? IcF.folder : (widget.icon == Ic.pin ? IcF.pin : widget.icon)) : widget.icon, size: 14, color: widget.on ? kText : C.faint),
                const SizedBox(width: 6),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(widget.label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: widget.on || _h ? kText : kMuted)),
              ),
              const SizedBox(width: 6),
              Container(
                constraints: const BoxConstraints(minWidth: 20),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: widget.on ? C.s4 : C.lineSoft, borderRadius: BorderRadius.circular(R.xs)),
                child: Text('${widget.count}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: C.muted, height: 1, fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ]),
          ),
        ),
      );
}

class _SortBtn extends StatelessWidget {
  const _SortBtn({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  static const _labels = {'recent': 'Editados', 'created': 'Creados', 'name': 'Nombre'};

  @override
  Widget build(BuildContext context) => Builder(
        builder: (ctx) => Btn(_labels[value] ?? 'Editados', icon: Ic.arrowDownUp, dense: true, ghost: true, onTap: () async {
          final box = ctx.findRenderObject() as RenderBox;
          final at = box.localToGlobal(Offset(0, box.size.height + 4));
          final r = await menuAt(ctx, at, [for (final e in _labels.entries) MenuOpt(e.key, e.value, icon: e.key == value ? Ic.check : null)]);
          if (r != null) onChanged(r);
        }),
      );
}

class _Thumb extends StatelessWidget {
  const _Thumb(this.s);
  final Sketch s;

  @override
  Widget build(BuildContext context) {
    if (s.thumb != null) {
      return ColorFiltered(
        colorFilter: md.exDarkFilter,
        child: ColoredBox(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Image.memory(base64Decode(s.thumb!), fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium),
          ),
        ),
      );
    }
    if (s.elements.isNotEmpty) {
      return ColoredBox(
        color: C.s2,
        child: CustomPaint(painter: _SketchPainter(s.elements, null, Matrix4.identity(), fit: true), size: Size.infinite),
      );
    }
    return const ColoredBox(
      color: C.s1,
      child: CustomPaint(painter: _Dots(), child: Center(child: Icon(Ic.pencilLine, size: 20, color: C.dim))),
    );
  }
}

class _Dots extends CustomPainter {
  const _Dots();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x14FFFFFF);
    const step = 14.0;
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), .9, p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dots o) => false;
}

String _when(DateTime d) {
  final now = DateTime.now();
  final diff = now.difference(d);
  if (diff.inMinutes < 1) return 'ahora';
  if (diff.inHours < 1) return 'hace ${diff.inMinutes} min';
  if (dateOnly(d) == dateOnly(now)) return 'hoy, ${DateFormat('HH:mm').format(d)}';
  if (dateOnly(d) == dateOnly(now).subtract(const Duration(days: 1))) return 'ayer';
  return DateFormat(d.year == now.year ? 'd MMM' : 'd MMM y', 'es').format(d);
}

class _SketchCard extends StatefulWidget {
  const _SketchCard({required this.s, required this.onTap, required this.onMenu, this.showFolder = false});
  final Sketch s;
  final VoidCallback onTap;
  final void Function(Offset at) onMenu;
  final bool showFolder;

  @override
  State<_SketchCard> createState() => _SketchCardState();
}

class _SketchCardState extends State<_SketchCard> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
        child: AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: _h ? C.s3 : C.s2,
            borderRadius: BorderRadius.circular(R.lg),
            border: Border.all(color: _h ? C.lineStrong : C.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                ClipRRect(borderRadius: BorderRadius.circular(R.lg - 6), child: _Thumb(s)),
                Positioned(
                  right: 6,
                  top: 6,
                  child: AnimatedOpacity(
                    opacity: _h ? 1 : 0,
                    duration: Mo.fast,
                    child: Builder(
                      builder: (ctx) => IconBtn(Ic.ellipsis, size: 28, iconSize: 16, fill: C.s5, color: C.text2, tip: 'Opciones', onTap: () {
                        final b = ctx.findRenderObject() as RenderBox;
                        widget.onMenu(b.localToGlobal(Offset(0, b.size.height + 4)));
                      }),
                    ),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.md - 2, Sp.sm, Sp.xs + 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (s.pinned) ...[const Icon(IcF.pin, size: 13, color: C.amber), const SizedBox(width: 6)],
                  Expanded(
                    child: Text(s.title.isEmpty ? 'Sin título' : s.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.md, height: 1.3)),
                  ),
                ]),
                const SizedBox(height: 3),
                Row(children: [
                  if (widget.showFolder && s.folder.isNotEmpty) ...[
                    const Icon(Ic.folder, size: 12, color: C.faint),
                    const SizedBox(width: 4),
                    Flexible(child: Text(s.folder, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
                    const Text('  ·  ', style: TextStyle(fontSize: Fs.xs, color: C.dim)),
                  ],
                  Text(_when(s.updated), maxLines: 1, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
