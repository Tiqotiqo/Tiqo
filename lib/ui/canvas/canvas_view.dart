import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:markdraw/markdraw.dart' as md;
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart' show dateOnly;
import '../../data/vault.dart';
import '../common.dart';
import '../empty.dart';
import '../kit.dart';
import 'draw_board.dart';
import '../../app/lang.dart';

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
        Vault.instance.newSketch(scene: text, title: f.name.replaceAll(RegExp(r'\.(excalidraw|json)$'), ''), folder: _folder == null || _folder == '★' ? '' : _folder!);
        n++;
      } catch (_) {}
    }
    if (mounted) toast(context, n == 0 ? tr('Couldn\'t read any drawing', 'No se pudo leer ningún dibujo') : '$n ${n == 1 ? tr('drawing imported', 'dibujo importado') : tr('drawings imported', 'dibujos importados')}');
  }

  Future<void> _export(Sketch s) async {
    final text = s.scene ?? '{"type":"excalidraw","version":2,"elements":[],"appState":{},"files":{}}';
    await FilePicker.platform.saveFile(fileName: '${s.title.trim().isEmpty ? 'lienzo' : s.title.trim()}.excalidraw', bytes: utf8.encode(text));
  }

  Future<void> _newFolder() async {
    final name = await askText(context, tr('New folder', 'Nueva carpeta'), hint: tr('Class notes, Projects…', 'Apuntes, Proyectos…'), ok: tr('Create', 'Crear'));
    if (name == null) return;
    final v = Vault.instance;
    v.setSketchFolders({...v.sketchFolders, name}.toList());
    setState(() => _folder = name);
  }

  Future<void> _folderMenu(String f, Offset at) async {
    final r = await menuAt(context, at, [MenuOpt('rename', tr('Rename folder', 'Renombrar carpeta'), icon: Ic.pencil), MenuOpt('delete', tr('Remove folder', 'Quitar carpeta'), icon: Ic.trash2, danger: true, divider: true)]);
    if (!mounted || r == null) return;
    final v = Vault.instance;
    if (r == 'rename') {
      final name = await askText(context, tr('Rename folder', 'Renombrar carpeta'), initial: f);
      if (name == null || name == f) return;
      for (final s in v.sketches.values.where((s) => s.folder == f)) {
        s.folder = name;
        v.saveSketch(s, notify: false);
      }
      v.setSketchFolders([for (final x in v.sketchFolders) x == f ? name : x]);
      setState(() => _folder = name);
    } else {
      if (!await confirmSq(context, tr('Remove "$f"', 'Quitar «$f»'), tr('The drawings aren\'t deleted: they move to "No folder".', 'Los dibujos no se borran: pasan a «Sin carpeta».'), ok: tr('Remove', 'Quitar'))) return;
      for (final s in v.sketches.values.where((s) => s.folder == f)) {
        s.folder = '';
        v.saveSketch(s, notify: false);
      }
      v.setSketchFolders([
        for (final x in v.sketchFolders)
          if (x != f) x,
      ]);
      setState(() => _folder = null);
    }
  }

  Future<void> _menu(Sketch s, Offset at) async {
    final v = Vault.instance;
    final folders = v.sketchFolders;
    final r = await menuAt(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      MenuOpt('pin', s.pinned ? tr('Unpin', 'Quitar de fijados') : tr('Pin', 'Fijar'), icon: Ic.pin),
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      MenuOpt('dup', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('move', tr('Move to folder…', 'Mover a carpeta…'), icon: Ic.folderInput),
      MenuOpt('export', tr('Export .excalidraw', 'Exportar .excalidraw'), icon: Ic.download, divider: true),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'open':
        setState(() => _id = s.id);
      case 'pin':
        s.pinned = !s.pinned;
        v.saveSketch(s);
      case 'rename':
        final t = await askText(context, tr('Rename drawing', 'Renombrar dibujo'), initial: s.title);
        if (t != null) {
          s.title = t;
          v.saveSketch(s);
        }
      case 'dup':
        v.duplicateSketch(s);
      case 'move':
        if (!mounted) return;
        final f = await menuAt(context, at, [
          MenuOpt('', tr('No folder', 'Sin carpeta'), icon: Ic.file),
          for (final f in folders) MenuOpt(f, f, icon: Ic.folder),
          MenuOpt('\u0000new', tr('New folder…', 'Nueva carpeta…'), icon: Ic.plus, divider: true),
        ]);
        if (f == null || !mounted) return;
        var dest = f;
        if (f == '\u0000new') {
          final n = await askText(context, tr('New folder', 'Nueva carpeta'), ok: tr('Create', 'Crear'));
          if (n == null) return;
          v.setSketchFolders({...folders, n}.toList());
          dest = n;
        }
        s.folder = dest;
        v.saveSketch(s);
      case 'export':
        await _export(s);
      case 'delete':
        if (await confirmSq(context, tr('Delete "${s.title}"?', '¿Borrar «${s.title}»?'), tr('The drawing will be deleted forever.', 'El dibujo se borrará para siempre.'))) v.deleteSketch(s);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    context.watch<AppState>();
    final sk = _id == null ? null : v.sketches[_id];
    if (sk != null) {
      return OpenZoom(
        key: ValueKey(sk.id),
        child: BackLayer(
          onBack: () => setState(() => _id = null),
          child: DrawBoard(sketch: sk, onBack: () => setState(() => _id = null)),
        ),
      );
    }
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FabClaim(onTap: _new),
        PageHead(
          title: tr('Sketch', 'Lienzo'),
          phoneSub: all.isEmpty ? tr('Hand-drawn sketches and diagrams', 'Dibujos y esquemas a mano') : '${all.length} ${all.length == 1 ? tr('drawing', 'dibujo') : tr('drawings', 'dibujos')}',
          sub: tr('${all.length} ${all.length == 1 ? 'drawing' : 'drawings'} · .excalidraw format', '${all.length} ${all.length == 1 ? 'dibujo' : 'dibujos'} · formato .excalidraw'),
          onMenu: widget.onMenu,
          actions: [
            if (all.isNotEmpty) ...[
              SizedBox(
                width: 200,
                child: Field(hint: tr('Search drawings', 'Buscar dibujo'), icon: Ic.search, dense: true, onChanged: (t) => setState(() => _q = t)),
              ),
              const SizedBox(width: 8),
              Btn(tr('Import', 'Importar'), icon: Ic.upload, onTap: _import),
              if (!_grid) ...[const SizedBox(width: 8), Btn(tr('New sketch', 'Nuevo lienzo'), icon: Ic.plus, onTap: _new)],
            ],
          ],
        ),
        if (all.isNotEmpty)
          Padding(
            padding: MediaQuery.sizeOf(context).width < 600 ? const EdgeInsets.fromLTRB(16, 0, 10, Sp.md) : const EdgeInsets.fromLTRB(Sp.xl + 2, 0, Sp.lg + 2, Sp.lg),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _Tab(tr('All', 'Todos'), count: all.length, on: _folder == null, onTap: () => setState(() => _folder = null)),
                        if (all.any((s) => s.pinned)) _Tab(tr('Pinned', 'Fijados'), icon: Ic.pin, count: all.where((s) => s.pinned).length, on: _folder == '★', onTap: () => setState(() => _folder = '★')),
                        for (final f in folders)
                          _Tab(f, icon: Ic.folder, count: all.where((s) => s.folder == f).length, on: _folder == f, onTap: () => setState(() => _folder = f), onMenu: (at) => _folderMenu(f, at)),
                        Btn(tr('Folder', 'Carpeta'), icon: Ic.plus, ghost: true, dense: true, onTap: _newFolder),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _SortBtn(value: _sort, onChanged: (v) => _st.setSetting('canvasSort', v)),
                if (MediaQuery.sizeOf(context).width >= 600) ...[
                  const SizedBox(width: 4),
                  IconBtn(Ic.layoutGrid, size: 32, iconSize: 16, tip: tr('Grid', 'Cuadrícula'), on: _grid, onTap: () => _st.setSetting('canvasGrid', true)),
                  IconBtn(Ic.list, size: 32, iconSize: 16, tip: tr('List', 'Lista'), on: !_grid, onTap: () => _st.setSetting('canvasGrid', false)),
                ],
              ],
            ),
          ),
        Expanded(
          child: all.isEmpty
              ? EmptyHero(
                  icon: Ic.pencilLine,
                  title: tr('Draw to understand', 'Dibuja para entender'),
                  body: tr('Freehand diagrams and sketches.', 'Esquemas y bocetos a mano alzada.'),
                  action: tr('New sketch', 'Nuevo lienzo'),
                  onAction: _new,
                  secondary: tr('Import .excalidraw', 'Importar .excalidraw'),
                  onSecondary: _import,
                )
              : list.isEmpty
              ? EmptyState(
                  icon: _q.isEmpty ? Ic.folderOpen : Ic.search,
                  title: _q.isEmpty ? tr('This folder is empty', 'Esta carpeta está vacía') : tr('Nothing for "$_q"', 'Nada con «$_q»'),
                  subtitle: _q.isEmpty ? tr('Move a drawing here from its menu or create a new one', 'Mueve un dibujo aquí desde su menú o crea uno nuevo') : tr('Try another word', 'Prueba con otra palabra'),
                )
              : (_grid || MediaQuery.sizeOf(context).width < 600)
              ? LayoutBuilder(
                  builder: (context, c) {
                    final phone = c.maxWidth < 600;
                    final cols = phone ? 2 : max(1, ((c.maxWidth - 2 * (Sp.xl + 2)) / 250).floor());
                    final side = phone ? 16.0 : Sp.xl + 2;
                    return GridView.builder(
                      padding: EdgeInsets.fromLTRB(side, 0, side, Sp.x3),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: phone ? 10 : Sp.lg,
                        crossAxisSpacing: phone ? 10 : Sp.lg,
                        childAspectRatio: phone ? .92 : 1.12,
                      ),
                      itemCount: list.length + (!phone || (cols > 1 && list.length.isOdd) ? 1 : 0),
                      itemBuilder: (_, j) {
                        final i = j == list.length ? 0 : j + 1;
                        return i == 0
                            ? NewTile(label: tr('New sketch', 'Nuevo lienzo'), onTap: _new)
                            : _SketchCard(s: list[i - 1], showFolder: _folder == null, onTap: () => setState(() => _id = list[i - 1].id), onMenu: (at) => _menu(list[i - 1], at));
                      },
                    );
                  },
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(Sp.lg + 2, 0, Sp.lg + 2, Sp.x3),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _SketchRow(s: list[i], onTap: () => setState(() => _id = list[i].id), onMenu: (at) => _menu(list[i], at)),
                ),
        ),
      ],
    );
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
      onLongPressStart: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
      child: AnimatedContainer(
        duration: Mo.fast,
        curve: Mo.ease,
        margin: const EdgeInsets.only(right: Sp.xs),
        height: touchUI(context) ? 40 : 30,
        padding: const EdgeInsets.only(left: 10, right: 6),
        decoration: BoxDecoration(
          color: widget.on ? C.s7 : (_h ? C.hover : Colors.transparent),
          borderRadius: BorderRadius.circular(R.sm),
          border: Border.all(color: widget.on ? C.lineSoft : Colors.transparent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.icon != null) ...[
              Icon(widget.on ? (widget.icon == Ic.folder ? IcF.folder : (widget.icon == Ic.pin ? IcF.pin : widget.icon)) : widget.icon, size: 14, color: widget.on ? kText : C.faint),
              const SizedBox(width: 6),
            ],
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: widget.on || _h ? kText : kMuted),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              constraints: const BoxConstraints(minWidth: 20),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: widget.on ? C.s4 : C.lineSoft, borderRadius: BorderRadius.circular(R.xs)),
              child: Text(
                '${widget.count}',
                style: const TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, color: C.muted, height: 1, fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SortBtn extends StatelessWidget {
  const _SortBtn({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  static final _labels = {'recent': tr('Edited', 'Editados'), 'created': tr('Created', 'Creados'), 'name': tr('Name', 'Nombre')};

  @override
  Widget build(BuildContext context) => Builder(
    builder: (ctx) => Btn(
      _labels[value] ?? tr('Edited', 'Editados'),
      icon: Ic.arrowDownUp,
      dense: true,
      ghost: true,
      onTap: () async {
        final box = ctx.findRenderObject() as RenderBox;
        final at = box.localToGlobal(Offset(0, box.size.height + 4));
        final r = await menuAt(ctx, at, [for (final e in _labels.entries) MenuOpt(e.key, e.value, selected: e.key == value)]);
        if (r != null) onChanged(r);
      },
    ),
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
            child: Image.memory(b64Bytes(s.thumb!), cacheWidth: 256, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium),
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
      child: CustomPaint(
        painter: _Dots(),
        child: Center(child: Icon(Ic.pencilLine, size: 20, color: C.dim)),
      ),
    );
  }
}

class _Dots extends CustomPainter {
  const _Dots();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = C.active;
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
  if (diff.inMinutes < 1) return tr('now', 'ahora');
  if (diff.inHours < 1) return tr('${diff.inMinutes} min ago', 'hace ${diff.inMinutes} min');
  if (dateOnly(d) == dateOnly(now)) return tr('today, ${DateFormat('HH:mm').format(d)}', 'hoy, ${DateFormat('HH:mm').format(d)}');
  if (dateOnly(d) == DateTime(now.year, now.month, now.day - 1)) return tr('yesterday', 'ayer');
  return DateFormat(d.year == now.year ? 'd MMM' : 'd MMM y', Lang.code).format(d);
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
        onLongPressStart: (d) {
          HapticFeedback.mediumImpact();
          widget.onMenu(d.globalPosition);
        },
        child: AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          padding: const EdgeInsets.all(Sp.sm),
          decoration: BoxDecoration(color: _h ? C.hover : C.s3, borderRadius: BorderRadius.circular(R.lg)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(R.md - 2),
                      child: RepaintBoundary(child: _Thumb(s)),
                    ),
                    if (!touchUI(context))
                      Positioned(
                        right: 6,
                        top: 6,
                        child: AnimatedOpacity(
                          opacity: _h ? 1 : 0,
                          duration: Mo.fast,
                          child: Builder(
                            builder: (ctx) => IconBtn(
                              Ic.ellipsis,
                              size: 28,
                              iconSize: 16,
                              fill: C.s5,
                              color: C.text2,
                              tip: tr('Options', 'Opciones'),
                              onTap: () {
                                final b = ctx.findRenderObject() as RenderBox;
                                widget.onMenu(b.localToGlobal(Offset(0, b.size.height + 4)));
                              },
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.xs + 2, Sp.md, Sp.xs, Sp.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (s.pinned) ...[const Icon(IcF.pin, size: 13, color: C.amber), const SizedBox(width: 6)],
                        Expanded(
                          child: Text(
                            s.title.isEmpty ? tr('Untitled', 'Sin título') : s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (widget.showFolder && s.folder.isNotEmpty) ...[
                          const Icon(Ic.folder, size: 12, color: C.faint),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              s.folder,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: Fs.xs, color: C.faint),
                            ),
                          ),
                          const Text(
                            '  ·  ',
                            style: TextStyle(fontSize: Fs.xs, color: C.dim),
                          ),
                        ],
                        Text(
                          _when(s.updated),
                          maxLines: 1,
                          style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewCard extends StatefulWidget {
  const _NewCard({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_NewCard> createState() => _NewCardState();
}

class _NewCardState extends State<_NewCard> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: Mo.fast,
        curve: Mo.ease,
        decoration: BoxDecoration(
          color: _h ? C.hover : Colors.transparent,
          borderRadius: BorderRadius.circular(R.lg),
          border: Border.all(color: _h ? C.lineStrong : C.line),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: Mo.fast,
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _h ? C.s7 : C.s4,
                shape: BoxShape.circle,
                border: Border.all(color: C.lineSoft),
              ),
              child: Icon(Ic.plus, size: 18, color: _h ? kText : kMuted),
            ),
            const SizedBox(height: Sp.md),
            Text(
              tr('New sketch', 'Nuevo lienzo'),
              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: _h ? kText : kMuted),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SketchRow extends StatelessWidget {
  const _SketchRow({required this.s, required this.onTap, required this.onMenu});
  final Sketch s;
  final VoidCallback onTap;
  final void Function(Offset at) onMenu;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return GestureDetector(
      onSecondaryTapUp: (d) => onMenu(d.globalPosition),
      onLongPressStart: (d) => onMenu(d.globalPosition),
      child: Hover(
        onTap: onTap,
        r: R.md,
        padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 6),
        builder: (h) => Row(
          children: [
            SizedBox(
              width: 64,
              height: 44,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(R.xs),
                child: RepaintBoundary(child: _Thumb(s)),
              ),
            ),
            const SizedBox(width: Sp.md + 2),
            if (s.pinned) ...[const Icon(IcF.pin, size: 13, color: C.amber), const SizedBox(width: 6)],
            Expanded(
              child: Text(
                s.title.isEmpty ? tr('Untitled', 'Sin título') : s.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.md),
              ),
            ),
            if (!narrow)
              SizedBox(
                width: 160,
                child: Text(
                  s.folder.isEmpty ? '' : s.folder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: Fs.sm, color: kMuted),
                ),
              ),
            SizedBox(
              width: narrow ? 76 : 110,
              child: Text(
                _when(s.updated),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: const TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
            const SizedBox(width: 6),
            Opacity(
              opacity: h || touch ? 1 : 0,
              child: Builder(
                builder: (ctx) => IconBtn(
                  Ic.ellipsis,
                  size: 28,
                  iconSize: 15,
                  onTap: () {
                    final b = ctx.findRenderObject() as RenderBox;
                    onMenu(b.localToGlobal(Offset(0, b.size.height + 4)));
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Rect _bounds(Map<String, dynamic> e) {
  switch (e['t']) {
    case 'pen':
      final p = (e['p'] as List).cast<num>();
      var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
      for (var i = 0; i + 1 < p.length; i += 2) {
        l = min(l, p[i].toDouble());
        r = max(r, p[i].toDouble());
        t = min(t, p[i + 1].toDouble());
        b = max(b, p[i + 1].toDouble());
      }
      return l.isFinite ? Rect.fromLTRB(l, t, r, b) : Rect.zero;
    case 'text':
      final lines = (e['v'] as String).split('\n');
      final sz = (e['sz'] as num).toDouble();
      return Rect.fromLTWH((e['x'] as num).toDouble(), (e['y'] as num).toDouble(), lines.map((l) => l.length).reduce(max) * sz * .55, lines.length * sz * 1.3);
    default:
      return Rect.fromPoints(Offset((e['x1'] as num).toDouble(), (e['y1'] as num).toDouble()), Offset((e['x2'] as num).toDouble(), (e['y2'] as num).toDouble()));
  }
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(this.els, this.selected, this.m, {this.fit = false});
  final List<Map<String, dynamic>> els;
  final int? selected;
  final Matrix4 m;
  final bool fit;
  final Color accent = Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (fit) {
      if (els.isEmpty) {
        canvas.restore();
        return;
      }
      var r = _bounds(els.first);
      for (final e in els) {
        r = r.expandToInclude(_bounds(e));
      }
      r = r.inflate(20);
      final s = min(size.width / max(r.width, 1), size.height / max(r.height, 1));
      canvas.translate(size.width / 2, size.height / 2);
      canvas.scale(s);
      canvas.translate(-r.center.dx, -r.center.dy);
    } else {
      canvas.transform(m.storage);
    }
    for (var i = 0; i < els.length; i++) {
      _draw(canvas, els[i]);
      if (i == selected) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(_bounds(els[i]).inflate(8), const Radius.circular(6)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = accent,
        );
      }
    }
    canvas.restore();
  }

  void _draw(Canvas c, Map<String, dynamic> e) {
    final color = Color(e['c'] as int);
    final w = (e['w'] as num?)?.toDouble() ?? 2;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final rnd = Random((e['s'] as int?) ?? 1);
    double j() => (rnd.nextDouble() - .5) * 2.2;
    switch (e['t']) {
      case 'pen':
        final pts = (e['p'] as List).cast<num>();
        if (pts.length < 4) {
          c.drawCircle(Offset(pts[0].toDouble(), pts[1].toDouble()), w / 2, p..style = PaintingStyle.fill);
          return;
        }
        final path = Path()..moveTo(pts[0].toDouble(), pts[1].toDouble());
        for (var i = 2; i + 3 < pts.length; i += 2) {
          final mx = (pts[i] + pts[i + 2]) / 2, my = (pts[i + 1] + pts[i + 3]) / 2;
          path.quadraticBezierTo(pts[i].toDouble(), pts[i + 1].toDouble(), mx.toDouble(), my.toDouble());
        }
        path.lineTo(pts[pts.length - 2].toDouble(), pts.last.toDouble());
        c.drawPath(path, p);
      case 'text':
        final tp = TextPainter(
          text: TextSpan(
            text: e['v'],
            style: TextStyle(color: color, fontSize: (e['sz'] as num).toDouble(), fontWeight: FontWeight.w500, fontFamily: appFont, height: 1.3),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, Offset((e['x'] as num).toDouble(), (e['y'] as num).toDouble()));
      default:
        final r = Rect.fromPoints(Offset((e['x1'] as num).toDouble(), (e['y1'] as num).toDouble()), Offset((e['x2'] as num).toDouble(), (e['y2'] as num).toDouble()));
        final fill = e['f'] == true;
        final fp = Paint()..color = color.withValues(alpha: .16);
        Path shape;
        switch (e['t']) {
          case 'rect':
            shape = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(min(12, r.shortestSide / 4))));
          case 'ellipse':
            shape = Path()..addOval(r);
          case 'diamond':
            shape = Path()
              ..moveTo(r.center.dx, r.top)
              ..lineTo(r.right, r.center.dy)
              ..lineTo(r.center.dx, r.bottom)
              ..lineTo(r.left, r.center.dy)
              ..close();
          default:
            final a = Offset((e['x1'] as num).toDouble(), (e['y1'] as num).toDouble());
            final b = Offset((e['x2'] as num).toDouble(), (e['y2'] as num).toDouble());
            for (var k = 0; k < 2; k++) {
              final mid = Offset.lerp(a, b, .5)! + Offset(j() * 2, j() * 2);
              c.drawPath(
                Path()
                  ..moveTo(a.dx + j(), a.dy + j())
                  ..quadraticBezierTo(mid.dx, mid.dy, b.dx + j(), b.dy + j()),
                p..strokeWidth = k == 0 ? w : w * .6,
              );
            }
            if (e['t'] == 'arrow') {
              final ang = atan2(b.dy - a.dy, b.dx - a.dx);
              final len = 12 + w * 2.5;
              for (final s in [-.45, .45]) {
                c.drawLine(b, b - Offset(cos(ang + s), sin(ang + s)) * len, p..strokeWidth = w);
              }
            }
            return;
        }
        if (fill) c.drawPath(shape, fp);
        for (var k = 0; k < 2; k++) {
          c.save();
          c.translate(j(), j());
          c.drawPath(shape, p..strokeWidth = k == 0 ? w : w * .55);
          c.restore();
        }
    }
  }

  @override
  bool shouldRepaint(_SketchPainter o) => !identical(o.els, els) || o.els.length != els.length || o.selected != selected || o.fit != fit || o.m != m;
}
