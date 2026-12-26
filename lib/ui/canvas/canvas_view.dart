import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:markdraw/markdraw.dart' as md;
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/nav_place.dart';
import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart' show dateOnly;
import '../../data/vault.dart';
import '../../logic/plain.dart' show plain;
import '../common.dart';
import '../empty.dart';
import '../kit.dart';
import '../../mobile/m_kit.dart' show M;
import 'draw_board.dart';
import 'sketch_folder.dart';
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

class _CanvasViewState extends State<CanvasView> with OpensInside {
  @override
  Dest get section => Dest.canvas;

  @override
  String? takeAsked() {
    final id = CanvasNav.open;
    CanvasNav.open = null;
    return id;
  }

  String? get _id => inside;

  String? _folder;
  String _q = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  AppState get _st => AppState.instance;
  bool get _grid => _st.setting('canvasGrid', true);
  String get _sort => _st.setting('canvasSort', 'recent');

  void _new() {
    final f = _folder == null || _folder == '★' ? '' : _folder!;
    openInside(Vault.instance.newSketch(folder: f).id);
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
    if (mounted) toast(context, n == 0 ? tr('Couldn\'t read any drawing', 'No se pudo leer ningún dibujo') : '$n ${n == 1 ? tr('drawing imported', 'dibujo importado') : tr('drawings imported', 'dibujos importados')}', bad: n == 0);
  }

  Future<void> _export(Sketch s) async {
    final text = s.scene ?? '{"type":"excalidraw","version":2,"elements":[],"appState":{},"files":{}}';
    await FilePicker.platform.saveFile(fileName: '${s.title.trim().isEmpty ? 'lienzo' : s.title.trim()}.excalidraw', bytes: utf8.encode(text));
  }

  Future<void> _newFolder() async {
    final name = await askFolder(context);
    if (name == null || !mounted) return;
    final v = Vault.instance;
    v.setSketchFolders({...v.sketchFolders, name}.toList());
  }

  void _in(String? f) => setState(() {
        _folder = f;
        _q = '';
        _search.clear();
      });

  Future<void> _folderMenu(String f, Offset at) async {
    final r = await menuAt(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.folderOpen),
      MenuOpt('new', tr('New sketch here', 'Nuevo lienzo aquí'), icon: Ic.plus),
      MenuOpt('rename', tr('Rename folder', 'Renombrar carpeta'), icon: Ic.pencil),
      MenuOpt('delete', tr('Remove folder', 'Quitar carpeta'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    final v = Vault.instance;
    final inside = v.sketches.values.where((s) => s.folder == f).toList();
    void put(String to, List<String> folders) {
      for (final s in inside) {
        if (v.sketches[s.id] == null) continue;
        s.folder = to;
        v.restoreSketch(s);
      }
      v.setSketchFolders(folders);
    }

    switch (r) {
      case 'open':
        _in(f);
      case 'new':
        openInside(v.newSketch(folder: f).id);
      case 'rename':
        final name = await askFolder(context, from: f);
        if (name == null || !mounted) return;
        put(name, [for (final x in v.sketchFolders) x == f ? name : x]);
        if (_folder == f) setState(() => _folder = name);
      case 'delete':
        final before = v.sketchFolders;
        put('', [for (final x in before) if (x != f) x]);
        if (_folder == f) setState(() => _folder = null);
        toast(context, inside.isEmpty ? tr('Folder removed', 'Carpeta quitada') : tr('Folder removed; its drawings are still here', 'Carpeta quitada; sus dibujos siguen aquí'), onUndo: () => put(f, {...v.sketchFolders, f}.toList()));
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
        openInside(s.id);
      case 'pin':
        s.pinned = !s.pinned;
        v.restoreSketch(s);
      case 'rename':
        final t = await askText(context, tr('Rename drawing', 'Renombrar dibujo'), initial: s.title);
        if (t != null) {
          s.title = t;
          v.restoreSketch(s);
        }
      case 'dup':
        v.duplicateSketch(s);
      case 'move':
        if (!mounted) return;
        final f = await menuAt(context, at, [
          MenuOpt('', tr('No folder', 'Sin carpeta'), icon: Ic.file, selected: s.folder.isEmpty),
          for (final f in folders) MenuOpt(f, f, icon: Ic.folder, selected: s.folder == f),
          MenuOpt('\u0000new', tr('New folder…', 'Nueva carpeta…'), icon: Ic.plus, divider: true),
        ]);
        if (f == null || !mounted) return;
        final dest = f == '\u0000new' ? await askFolder(context) : f;
        if (dest != null && mounted) moveSketch(context, s, dest);
      case 'export':
        await _export(s);
      case 'delete':
        v.deleteSketch(s);
        toast(context, tr('Drawing deleted', 'Dibujo borrado'), onUndo: () => v.restoreSketch(s));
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
          onBack: closeInside,
          child: DrawBoard(sketch: sk, onBack: closeInside),
        ),
      );
    }
    final phone = MediaQuery.sizeOf(context).width < 600;
    final folders = v.sketchFolders;
    if (_folder != null && _folder != '★' && !folders.contains(_folder)) _folder = null;
    final all = v.sketches.values.toList();
    final q = plain(_q.trim()), root = _folder == null && q.isEmpty;
    var list = all.where((s) {
      if (q.isNotEmpty) return plain('${s.title} ${s.folder}').contains(q);
      return _folder == null ? s.folder.isEmpty || s.pinned : (_folder == '★' ? s.pinned : s.folder == _folder);
    }).toList();
    final cards = [if (q.isNotEmpty) for (final f in folders) if (plain(f).contains(q)) f, if (root) ...folders];
    List<Sketch> within(String f) => all.where((s) => s.folder == f).toList()..sort((a, b) => b.updated.compareTo(a.updated));
    final inFolder = _folder != null && _folder != '★';
    final none = all.isEmpty && folders.isEmpty;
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
          sub: all.isEmpty ? tr('Hand-drawn sketches and diagrams', 'Dibujos y esquemas a mano') : '${all.length} ${all.length == 1 ? tr('drawing', 'dibujo') : tr('drawings', 'dibujos')}',
          onMenu: widget.onMenu,
          actions: [
            if (!none) ...[
              SizedBox(
                width: 200,
                child: Field(controller: _search, hint: tr('Search drawings', 'Buscar dibujo'), icon: Ic.search, dense: true, onChanged: (t) => setState(() => _q = t)),
              ),
              const SizedBox(width: 8),
              Btn(tr('Import', 'Importar'), icon: Ic.upload, onTap: _import),
              if (!_grid) ...[const SizedBox(width: 8), Btn(tr('New sketch', 'Nuevo lienzo'), icon: Ic.plus, onTap: _new)],
            ],
          ],
        ),
        if (inFolder && q.isEmpty) BackLayer(hideDock: false, onBack: () => _in(null), child: const SizedBox.shrink()),
        if (!none)
          Padding(
            padding: MediaQuery.sizeOf(context).width < 600 ? const EdgeInsets.fromLTRB(0, 0, M.side, Sp.md) : const EdgeInsets.fromLTRB(kSide, 0, kSide, Sp.lg),
            child: Row(
              children: [
                if (inFolder) ...[
                  if (phone) const SizedBox(width: M.side),
                  IconBtn(Ic.chevronLeft, tip: tr('Out of the folder', 'Salir de la carpeta'), onTap: () => _in(null)),
                  const SizedBox(width: Sp.xs),
                ],
                Expanded(
                  child: EdgeFade(horizontal: true, top: 24, bottom: 40, child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.only(left: phone && !inFolder ? M.side : 0),
                    child: Row(
                      spacing: MediaQuery.sizeOf(context).width < 600 ? 6 : 2,
                      children: [
                        SketchDrop(folder: '', builder: (_, over) => TabChip(over ? tr('Out of the folder', 'Fuera de la carpeta') : tr('All', 'Todos'), count: over ? null : all.length, on: _folder == null || over, onTap: () => _in(null))),
                        if (all.any((s) => s.pinned)) TabChip(tr('Pinned', 'Fijados'), icon: IcF.pin, tint: C.amber, count: all.where((s) => s.pinned).length, on: _folder == '★', onTap: () => _in('★')),
                        for (final f in folders)
                          SketchDrop(folder: f, builder: (_, over) => TabChip(f, icon: over ? IcF.folderOpen : IcF.folder, tint: sketchFolderColor(f), count: all.where((s) => s.folder == f).length, on: _folder == f || over, onTap: () => _in(f), onMenu: (at) => _folderMenu(f, at))),
                        Btn(tr('Folder', 'Carpeta'), icon: Ic.plus, ghost: true, onTap: _newFolder),
                      ],
                    ),
                  )),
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
          child: none
              ? EmptyHero(
                  icon: Ic.sketch,
                  title: tr('Draw to understand', 'Dibuja para entender'),
                  body: tr('Freehand diagrams and sketches.', 'Esquemas y bocetos a mano alzada.'),
                  action: tr('New sketch', 'Nuevo lienzo'),
                  onAction: _new,
                  secondary: tr('Import .excalidraw', 'Importar .excalidraw'),
                  onSecondary: _import,
                )
              : list.isEmpty && cards.isEmpty && q.isNotEmpty
              ? EmptyState(icon: Ic.search, title: tr('Nothing for "$_q"', 'Nada con «$_q»'), subtitle: tr('Try another word', 'Prueba con otra palabra'))
              : inFolder && list.isEmpty
              ? EmptyState(
                  icon: Ic.folderOpen,
                  title: tr('This folder is empty', 'Esta carpeta está vacía'),
                  subtitle: touchUI(context) ? tr('Move a drawing here from its menu, or start a new one', 'Trae un dibujo desde su menú o empieza uno nuevo') : tr('Drag a drawing onto it, or start a new one', 'Arrastra un dibujo hasta ella o empieza uno nuevo'),
                  action: Btn(tr('New sketch here', 'Nuevo lienzo aquí'), icon: Ic.plus, onTap: _new),
                )
              : (_grid || phone)
              ? LayoutBuilder(
                  builder: (context, c) {
                    final cols = phone ? 2 : max(1, ((c.maxWidth - 2 * (Sp.xl + 2)) / 250).floor());
                    final side = pageSide(context);
                    final lead = phone || q.isNotEmpty ? 0 : 1, n = cards.length;
                    return GridView.builder(
                      padding: EdgeInsets.fromLTRB(side, 0, side, Sp.x3),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: phone ? 10 : Sp.lg,
                        crossAxisSpacing: phone ? 10 : Sp.lg,
                        childAspectRatio: phone ? .92 : 1.12,
                      ),
                      itemCount: lead + n + list.length,
                      itemBuilder: (_, j) {
                        final i = j - lead;
                        if (i < 0) return NewTile(label: tr('New sketch', 'Nuevo lienzo'), onTap: _new);
                        if (i < n) {
                          final f = cards[i];
                          return SketchFolder(key: ValueKey('f$f'), name: f, inside: within(f), thumb: (s) => _Thumb(s), onTap: () => _in(f), onMenu: (at) => _folderMenu(f, at));
                        }
                        final s = list[i - n];
                        return SketchDrag(
                          key: ValueKey(s.id),
                          s: s,
                          thumb: _Thumb(s),
                          child: _SketchCard(s: s, showFolder: !inFolder, onTap: () => openInside(s.id), onMenu: (at) => _menu(s, at)),
                        );
                      },
                    );
                  },
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(kSide - Sp.sm, 0, kSide - Sp.sm, Sp.x3),
                  itemCount: cards.length + list.length,
                  itemBuilder: (_, i) {
                    if (i < cards.length) {
                      final f = cards[i];
                      return SketchFolderRow(name: f, count: within(f).length, onTap: () => _in(f), onMenu: (at) => _folderMenu(f, at));
                    }
                    final s = list[i - cards.length];
                    return SketchDrag(key: ValueKey(s.id), s: s, thumb: _Thumb(s), child: _SketchRow(s: s, onTap: () => openInside(s.id), onMenu: (at) => _menu(s, at)));
                  },
                ),
        ),
      ],
    );
  }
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
  const _Thumb(this.s, {this.pad = 10});
  final Sketch s;
  final double pad;

  @override
  Widget build(BuildContext context) {
    if (s.thumb != null) {
      final sheet = ColoredBox(
        color: sheetColor(s),
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Image.memory(b64Bytes(s.thumb!), cacheWidth: 512, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium),
        ),
      );
      return C.light ? sheet : ColorFiltered(colorFilter: md.exDarkFilter, child: sheet);
    }
    if (s.elements.isNotEmpty) {
      return ColoredBox(
        color: C.s2,
        child: CustomPaint(painter: _SketchPainter(s.elements, null, Matrix4.identity(), fit: true), size: Size.infinite),
      );
    }
    return ColoredBox(
      color: C.s1,
      child: CustomPaint(
        painter: _Dots(),
        child: Center(child: Icon(Ic.sketch, size: 20, color: C.dim)),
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
  if (dateOnly(d) == dateOnly(now)) return tr('today, ${fmtTime(d)}', 'hoy, ${fmtTime(d)}');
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
          decoration: BoxDecoration(color: _h ? Color.alphaBlend(C.hover, C.s3) : C.s3, borderRadius: BorderRadius.circular(R.lg)),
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
                        if (s.pinned) ...[Icon(IcF.pin, size: 13, color: C.muted), const SizedBox(width: 6)],
                        Expanded(
                          child: Text(
                            s.title.isEmpty ? tr('Untitled', 'Sin título') : s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (widget.showFolder && s.folder.isNotEmpty) ...[
                          Icon(Ic.folder, size: 12, color: C.faint),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              s.folder,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: Fs.xs, color: C.faint),
                            ),
                          ),
                          Text(
                            '  ·  ',
                            style: TextStyle(fontSize: Fs.xs, color: C.dim),
                          ),
                        ],
                        Text(
                          _when(s.updated),
                          maxLines: 1,
                          style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]),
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
                child: RepaintBoundary(child: _Thumb(s, pad: 3)),
              ),
            ),
            const SizedBox(width: Sp.md + 2),
            if (s.pinned) ...[Icon(IcF.pin, size: 13, color: C.muted), const SizedBox(width: 6)],
            Expanded(
              child: Text(
                s.title.isEmpty ? tr('Untitled', 'Sin título') : s.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.md),
              ),
            ),
            if (!narrow)
              SizedBox(
                width: 160,
                child: Text(
                  s.folder.isEmpty ? '' : s.folder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Fs.sm, color: kMuted),
                ),
              ),
            SizedBox(
              width: narrow ? 76 : 110,
              child: Text(
                _when(s.updated),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()]),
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
  final Color accent = C.text;
  final light = C.light;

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
    final raw = Color(e['c'] as int);
    final color = light && HSLColor.fromColor(raw).lightness > .8 ? C.text : raw;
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
  bool shouldRepaint(_SketchPainter o) => !identical(o.els, els) || o.els.length != els.length || o.selected != selected || o.fit != fit || o.m != m || o.light != light;
}
