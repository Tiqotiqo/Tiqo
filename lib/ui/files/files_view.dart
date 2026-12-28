import '../../mobile/m_kit.dart';
import 'dart:convert';
import 'dart:math';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/native/win_native.dart';
import '../../app/nav.dart';
import '../../app/nav_place.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../empty.dart';
import '../notes/md_blocks.dart';
import '../kit.dart';
import 'package:solar_icons/solar_icons.dart';
import '../../logic/csv.dart';
import '../../logic/csv_db.dart';
import '../../logic/office.dart' show peekExts;
import '../database/db_view.dart' show openDbPage;
import 'csv_sheet.dart';
import 'file_face.dart';
import 'file_kind.dart';
import 'file_info.dart';
import 'file_peek.dart';
import 'file_stat.dart';
import 'pdf_edit.dart';
import 'pdf_marks.dart';
import '../../app/lang.dart';
import '../../logic/tiqo_context.dart';
import '../tiqo/tiqo_files.dart' show readForTiqo, tiqoEats;
import '../tiqo/tiqo_ground.dart' show TiqoOff;
import '../tiqo/tiqo_talk.dart' show TiqoTalk;
import '../ai/ask_tiqo.dart';
import '../ai/tiqo_views.dart';

export 'file_kind.dart' show fileKind, fmtSize;

abstract final class FilesNav {
  static final asked = ValueNotifier<String?>(null);
  static String? get open => asked.value;
  static set open(String? path) => asked.value = path;
}

class FilesView extends StatefulWidget {
  const FilesView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<FilesView> createState() => _FilesViewState();
}

class _FilesViewState extends State<FilesView> with KeepsPlace {
  @override
  Dest get section => Dest.files;
  @override
  Object? readPlace() => (_bytes == null ? null : _path, _kind, _find.text);
  @override
  void restorePlace(Object place) {
    if (place case (final String? path, final String kind, final String find)) {
      _kind = kind;
      _find.text = find;
      if (path == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && FilesNav.open == null) _reopen({'name': path.split(RegExp(r'[\\/]')).last, 'path': path});
      });
    }
  }

  String? _name;
  String? _path;
  Uint8List? _bytes;
  final _find = TextEditingController();
  String get _q => _find.text.trim();
  String _kind = 'all';

  @override
  void initState() {
    super.initState();
    FilesNav.asked.addListener(_asked);
    _asked();
  }

  void _asked() {
    if (FilesNav.open == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = FilesNav.open;
      if (!mounted || p == null) return;
      FilesNav.open = null;
      _reopen({'name': p.split(RegExp(r'[\\/]')).last, 'path': p});
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    FilesNav.asked.removeListener(_asked);
    _find.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final r = await FilePicker.platform.pickFiles(withData: !isDesktop);
      final f = r?.files.single;
      if (f == null || !mounted) return;
      final path = isDesktop ? f.path : null, b = f.bytes ?? (path == null ? null : await _load(path));
      if (!mounted) return;
      if (b == null) return toast(context, tr('Couldn\'t open it', 'No se pudo abrir'), bad: true);
      Vault.instance.openedFile(f.name, path, f.size);
      setState(() {
        _name = f.name;
        _path = path;
        _bytes = b;
        _size = f.size;
      });
    } catch (e) {
      if (mounted) toast(context, tr('Couldn\'t open: $e', 'No se pudo abrir: $e'), bad: true);
    }
  }

  int _size = 0;

  Future<Uint8List?> _load(String path) async {
    final n = await fileLength(path);
    if (n == null) return null;
    return n > _heavy ? Uint8List(0) : readNativeFile(path);
  }

  Future<void> _reopen(Map<String, dynamic> e) async {
    final path = e['path'] as String?;
    Uint8List? b;
    try {
      b = path == null ? null : await _load(path);
      if (b != null) _size = max(b.length, await fileLength(path!) ?? 0);
    } catch (_) {}
    if (!mounted) return;
    if (b == null) {
      if (path != null && isDesktop) {
        await FileThere.check(path);
        if (!mounted) return;
        setState(() {});
        return toast(context, tr('It isn\'t where it was. Open it from its new place.', 'Ya no está donde estaba. Ábrelo desde su sitio nuevo.'), bad: true);
      }
      toast(context, tr('Choose it again to open it', 'Vuelve a elegirlo para abrirlo'));
      return _pick();
    }
    Vault.instance.openedFile(e['name'], path, _size);
    setState(() {
      _name = e['name'];
      _path = path;
      _bytes = b;
    });
  }

  Future<void> _menu(Map<String, dynamic> e, Offset at) async {
    final path = e['path'] as String?;
    final r = await menuAt(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      if (path != null) MenuOpt('system', tr('Open with the system app', 'Abrir con la app del sistema'), icon: Ic.appWindow),
      if (path != null) MenuOpt('folder', tr('Open its folder', 'Abrir su carpeta'), icon: Ic.folderOpen),
      if (path != null) MenuOpt('copy', tr('Copy path', 'Copiar la ruta'), icon: Ic.copy),
      MenuOpt('forget', tr('Remove from recent', 'Quitar de recientes'), icon: Ic.x, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'open':
        await _reopen(e);
      case 'system':
        await openExternal(path!);
      case 'folder':
        final i = max(path!.lastIndexOf('\\'), path.lastIndexOf('/'));
        await openExternal(i > 0 ? path.substring(0, i) : path);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: path!));
        if (mounted) toast(context, tr('Path copied', 'Ruta copiada'));
      case 'forget':
        final v = Vault.instance, before = [...v.recentFiles];
        v.forgetFile(e);
        toast(context, tr('Removed from recent', 'Quitado de recientes'), onUndo: () => v.putFiles(before));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return OpenZoom(key: ValueKey(_path ?? _name), child: BackLayer(onBack: () => setState(() => _bytes = null), child: FileViewer(
        name: _name!,
        bytes: _bytes!,
        path: _path,
        size: _size,
        onBack: () => setState(() => _bytes = null),
        onOpenOther: _pick,
      )));
    }
    final v = context.watch<Vault>();
    final st = context.watch<AppState>();
    final grid = st.setting('filesGrid', true);
    final all = v.recentFiles;
    final list = all.where((e) => (e['name'] as String).toLowerCase().contains(_q.toLowerCase()) && (_kind == 'all' || kindOf(e['name']) == _kind)).toList();
    int count(String k) => all.where((e) => kindOf(e['name']) == k).length;
    return _dropZone(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FabClaim(onTap: _pick),
      PageHead(
        title: tr('Files', 'Archivos'),
        sub: all.isEmpty ? tr('PDF, documents, images, audio and code', 'PDF, documentos, imágenes, audio y código') : '${all.length} ${all.length == 1 ? tr('recent', 'reciente') : tr('recent', 'recientes')}',
        phoneSub: all.isEmpty ? tr('PDF, documents and photos', 'PDF, documentos y fotos') : '${all.length} ${all.length == 1 ? tr('recent', 'reciente') : tr('recent', 'recientes')}',
        onMenu: widget.onMenu,
        actions: [
          if (all.isNotEmpty) ...[
            SizedBox(width: 200, child: Field(controller: _find, hint: tr('Search', 'Buscar'), icon: Ic.search, dense: true, onChanged: (_) => setState(() {}))),
            const SizedBox(width: 8),
            Btn(tr('Open file', 'Abrir archivo'), icon: Ic.folderOpen, onTap: _pick),
          ],
        ],
      ),
      if (all.isEmpty)
        Expanded(
          child: EmptyHero(
            icon: Ic.folderOpen,
            title: tr('Your files, at hand', 'Tus archivos, a mano'),
            body: tr('See, mark up and write on them without leaving here.', 'Míralos, subráyalos y escribe encima, sin salir de aquí.'),
            action: tr('Open file', 'Abrir archivo'),
            actionIcon: Ic.folderOpen,
            onAction: _pick,
            hint: tr('PDF · Word · Excel · images · Markdown · audio · code', 'PDF · Word · Excel · imágenes · Markdown · audio · código'),
          ),
        )
      else ...[
        Padding(
          padding: EdgeInsets.fromLTRB(_narrow(context) ? 0 : kSide, 0, _narrow(context) ? 0 : kSide, Sp.md),
          child: Row(children: [
            Expanded(
              child: EdgeFade(horizontal: true, top: 24, bottom: 40, child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: _narrow(context) ? M.side : 0),
                child: Row(children: [
                  for (final (k, l) in [('all', tr('All', 'Todos')), ('pdf', 'PDF'), ('img', tr('Images', 'Imágenes')), ('doc', tr('Documents', 'Documentos')), ('code', tr('Code', 'Código')), ('audio', 'Audio'), ('other', tr('Other', 'Otros'))])
                    if (k == 'all' || count(k) > 0) Padding(padding: EdgeInsets.only(right: _narrow(context) ? 6 : 2), child: TabChip(l, count: k == 'all' ? all.length : count(k), on: _kind == k, onTap: () => setState(() => _kind = k))),
                ]),
              )),
            ),
            if (!_narrow(context)) ...[
              Btn(tr('Clear list', 'Vaciar lista'), ghost: true, onTap: () async {
                if (await confirmSq(context, tr('Clear recent?', '¿Vaciar recientes?'), tr('Only the list is cleared; the files aren\'t touched.', 'Solo se quita la lista; los archivos no se tocan.'), ok: tr('Clear', 'Vaciar'))) {
                  final before = [...v.recentFiles];
                  v.clearFiles();
                  if (context.mounted) toast(context, tr('List cleared', 'Lista vacía'), onUndo: () => v.putFiles(before));
                }
              }),
              const SizedBox(width: 6),
              IconBtn(Ic.layoutGrid, size: 32, iconSize: 16, tip: tr('Grid', 'Cuadrícula'), on: grid, onTap: () => st.setSetting('filesGrid', true)),
              IconBtn(Ic.list, size: 32, iconSize: 16, tip: tr('List', 'Lista'), on: !grid, onTap: () => st.setSetting('filesGrid', false)),
            ],
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? EmptyState(icon: Ic.search, title: _q.isEmpty ? tr('Nothing here', 'Nada por aquí') : tr('Nothing for "$_q"', 'Nada con «$_q»'), subtitle: _q.isEmpty ? null : tr('Try another word', 'Prueba con otra palabra'))
              : _narrow(context)
                  ? ListView(key: const PageStorageKey('files-phone'), padding: EdgeInsets.fromLTRB(M.side, 0, M.side, MediaQuery.paddingOf(context).bottom + Sp.xl), children: [
                      MGroup(children: [
                        for (final e in list)
                          Builder(builder: (rc) {
                            final (icon, c) = fileKind(e['name']);
                            return MRow(
                              leading: SizedBox(width: 26, child: Icon(icon, size: 22, color: c)),
                              title: e['name'],
                              sub: '${fileExt(e['name']).isEmpty ? '' : '${fileExt(e['name']).toUpperCase()} · '}${fmtSize((e['size'] as num?)?.toInt() ?? 0)} · ${_when(e['at'])}',
                              chevron: false,
                              onTap: () => _reopen(e),
                              onLongPress: () {
                                final box = rc.findRenderObject() as RenderBox;
                                _menu(e, box.localToGlobal(Offset(box.size.width - 40, box.size.height / 2)));
                              },
                            );
                          }),
                      ]),
                    ])
                  : grid
                  ? LayoutBuilder(builder: (context, c) {
                      final cols = max(1, ((c.maxWidth - kSide * 2) / 200).floor());
                      return EdgeFade(child: GridView.builder(
                        key: const PageStorageKey('files-grid'),
                        padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 40),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: Sp.md, crossAxisSpacing: Sp.md, childAspectRatio: 1.1),
                        itemCount: list.length,
                        itemBuilder: (_, i) => _FileCard(e: list[i], onTap: () => _reopen(list[i]), onMenu: (at) => _menu(list[i], at)),
                      ));
                    })
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: kSide),
                      child: Container(
                        decoration: BoxDecoration(color: C.s1, borderRadius: BorderRadius.circular(R.lg)),
                        child: Column(children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                            child: Row(children: [
                              Expanded(flex: 6, child: Text(tr('Name', 'Nombre'), style: _h)),
                              if (!_narrow(context)) ...[
                                Expanded(flex: 2, child: Text(tr('Type', 'Tipo'), style: _h)),
                                Expanded(flex: 2, child: Text(tr('Size', 'Tamaño'), style: _h)),
                              ],
                              Expanded(flex: _narrow(context) ? 3 : 2, child: Text(tr('Opened', 'Abierto'), style: _h, textAlign: TextAlign.end)),
                              SizedBox(width: touchUI(context) ? 44 : 32),
                            ]),
                          ),
                          Expanded(
                            child: ListView.builder(
                              key: const PageStorageKey('files-list'),
                              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                              itemCount: list.length,
                              itemBuilder: (_, i) => _FileRow(e: list[i], onTap: () => _reopen(list[i]), onMenu: (at) => _menu(list[i], at)),
                            ),
                          ),
                        ]),
                      ),
                    ),
        ),
        const SizedBox(height: 16),
      ],
    ]));
  }

  bool _over = false;

  void _hover(bool on) {
    final v = on && !TiqoTalk.takes;
    if (mounted && v != _over) setState(() => _over = v);
  }

  Future<void> _dropped(DropDoneDetails d) async {
    _hover(false);
    if (TiqoTalk.takes) return;
    final got = <Map<String, dynamic>>[];
    for (final f in d.files) {
      try {
        final n = await f.length();
        Vault.instance.openedFile(f.name, f.path, n);
        got.add({'name': f.name, 'path': f.path});
      } catch (_) {
        continue;
      }
    }
    if (!mounted) return;
    if (got.isEmpty) return toast(context, tr('Couldn\'t read that. Drop files, not folders.', 'No se ha podido leer. Suelta archivos, no carpetas.'), bad: true);
    if (got.length == 1) await _reopen(got.first);
  }

  Widget _dropZone(Widget child) {
    if (!isDesktop) return child;
    return DropTarget(
      onDragEntered: (_) => _hover(true),
      onDragUpdated: (_) => _hover(true),
      onDragExited: (_) => _hover(false),
      onDragDone: _dropped,
      child: Stack(children: [
        Positioned.fill(child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _over ? 1 : 0,
              duration: Mo.base,
              child: !_over
                  ? null
                  : ColoredBox(
                      color: C.bg.withValues(alpha: .82),
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const EmptyArt(icon: Ic.files, size: 176),
                          const SizedBox(height: Sp.xl),
                          Text(tr('Drop to open', 'Suelta para abrir'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4)),
                        ]),
                      ),
                    ),
            ),
          ),
        ),
      ]),
    );
  }
}

TextStyle get _h => TextStyle(fontSize: Fs.xs, color: kFaint, fontWeight: FontWeight.w500);

bool _narrow(BuildContext c) => MediaQuery.sizeOf(c).width < 600;

String get _gone => tr('Not where it was', 'Ya no está ahí');

String _when(String? iso) {
  final d = DateTime.tryParse(iso ?? '') ?? DateTime.now();
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) return '${tr('today', 'hoy')}, ${fmtTime(d)}';
  return DateFormat(sameSeason(d, now) ? 'd MMM, $hourFmt' : 'd MMM y', Lang.code).format(d);
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.e, required this.onTap, required this.onMenu});
  final Map<String, dynamic> e;
  final VoidCallback onTap;
  final void Function(Offset) onMenu;
  static TextStyle get _meta => TextStyle(fontSize: Fs.xs, color: kMuted, fontFeatures: [FontFeature.tabularFigures()]);
  @override
  Widget build(BuildContext context) {
    final (icon, c) = fileKind(e['name']);
    final narrow = _narrow(context), touch = touchUI(context);
    return GestureDetector(
      onSecondaryTapUp: (d) => onMenu(d.globalPosition),
      onLongPressStart: (d) => onMenu(d.globalPosition),
      child: Hover(
        onTap: onTap,
        r: R.sm,
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm - 2),
        builder: (h) => SizedBox(
          height: touch ? 40 : 32,
          child: Row(children: [
            Expanded(
              flex: 6,
              child: Row(children: [
                Container(width: 28, height: 28, alignment: Alignment.center, decoration: BoxDecoration(color: tintBg(c), borderRadius: BorderRadius.circular(R.xs + 1)), child: Icon(icon, size: 16, color: c)),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(e['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.sm))),
              ]),
            ),
            if (!narrow) ...[
              Expanded(flex: 2, child: Text(fileExt(e['name']).toUpperCase(), maxLines: 1, style: _meta)),
              Expanded(flex: 2, child: Text(fmtSize((e['size'] as num?)?.toInt() ?? 0), maxLines: 1, style: _meta)),
            ],
            Expanded(flex: narrow ? 3 : 2, child: MissingCheck(path: isDesktop ? e['path'] as String? : null, builder: (_, gone) => Text(gone ? _gone : _when(e['at']), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: _meta.copyWith(color: kFaint)))),
            SizedBox(
              width: touch ? 44 : 36,
              child: Align(
                alignment: Alignment.centerRight,
                child: AnimatedOpacity(
                  opacity: h || touch ? 1 : 0,
                  duration: Mo.fast,
                  child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: 28, iconSize: 15, tip: tr('More', 'Más'), onTap: () {
                        final box = b.findRenderObject() as RenderBox;
                        onMenu(box.localToGlobal(Offset(0, box.size.height + 4)));
                      })),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _FileCard extends StatefulWidget {
  const _FileCard({required this.e, required this.onTap, required this.onMenu});
  final Map<String, dynamic> e;
  final VoidCallback onTap;
  final void Function(Offset) onMenu;
  @override
  State<_FileCard> createState() => _FileCardState();
}

class _FileCardState extends State<_FileCard> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    final tone = fileKind(e['name']).$2;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
        onLongPressStart: (d) => widget.onMenu(d.globalPosition),
        child: AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          padding: const EdgeInsets.all(Sp.xs + 2),
          decoration: BoxDecoration(
            color: _h ? (C.light ? C.s6 : C.s4) : C.s3,
            borderRadius: BorderRadius.circular(R.lg),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(color: Color.alphaBlend(tintBg(tone, _h ? .12 : .07), C.s1), borderRadius: BorderRadius.circular(R.sm + 2)),
                child: Stack(children: [
                  Positioned.fill(child: ClipRRect(borderRadius: BorderRadius.circular(R.sm + 2), child: FileFace(name: '${e['name']}', path: e['path'] as String?, hot: _h))),
                  if (fileExt(e['name']).isNotEmpty) Positioned(
                    left: Sp.sm,
                    top: Sp.sm,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Color.alphaBlend(tintBg(tone, .24), C.s1), borderRadius: BorderRadius.circular(R.xs - 1)),
                      child: Text(fileExt(e['name']).toUpperCase(), style: TextStyle(fontSize: Fs.xxs, color: tintInk(tone), fontWeight: FontWeight.w600, height: 1.2)),
                    ),
                  ),
                  Positioned(
                    right: Sp.xs,
                    top: Sp.xs,
                    child: AnimatedOpacity(
                      opacity: _h || touchUI(context) ? 1 : 0,
                      duration: Mo.fast,
                      child: Builder(
                        builder: (ctx) => IconBtn(Ic.ellipsis, size: 28, iconSize: 15, fill: C.s5, color: C.text2, tip: tr('More', 'Más'), onTap: () {
                          final b = ctx.findRenderObject() as RenderBox;
                          widget.onMenu(b.localToGlobal(Offset(0, b.size.height + 4)));
                        }),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.xs + 2, Sp.sm + 2, Sp.xs + 2, Sp.xs),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: kText, fontSize: Fs.md)),
                const SizedBox(height: 2),
                MissingCheck(
                  path: isDesktop ? e['path'] as String? : null,
                  builder: (_, gone) => Text(gone ? _gone : '${fmtSize((e['size'] as num?)?.toInt() ?? 0)} · ${_when(e['at'])}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class FileViewer extends StatefulWidget {
  const FileViewer({super.key, required this.name, required this.bytes, this.path, required this.onBack, this.onOpenOther, this.page, this.backTip, this.size});

  final String? backTip;
  final int? page;

  final int? size;
  final String name;
  final Uint8List bytes;
  final String? path;
  final VoidCallback onBack;
  final VoidCallback? onOpenOther;

  @override
  State<FileViewer> createState() => _FileViewerState();
}

class _FileViewerState extends State<FileViewer> {
  final _pdf = PdfViewerController();
  PdfTextSearcher? _search;
  final _keys = FocusNode(debugLabel: 'file');
  bool _badPicture = false;
  final _imgCtl = TransformationController();
  final _query = TextEditingController();
  PdfDocument? _doc;
  int _page = 1;
  bool? _thumbs;
  bool get _showThumbs => _thumbs ?? MediaQuery.sizeOf(context).width >= 700;
  bool _searching = false;
  bool _wrap = false;
  bool _plain = false;
  late final bool _isCsv = const {'csv', 'tsv'}.contains(fileExt(widget.name));
  late final List<List<String>> _sheet = _isCsv ? parseCsv(_text) : const [];
  late Uint8List _now = widget.bytes;

  static const _maxText = 2 << 20;
  late final bool _long = widget.bytes.length > _maxText;
  late final String _text = utf8.decode(_long ? Uint8List.sublistView(widget.bytes, 0, _maxText) : widget.bytes, allowMalformed: true);
  late final bool _heavyFile = (widget.size ?? 0) > max(widget.bytes.length, _heavy);
  String? _pass;
  bool _asked = false;

  void _toDatabase() {
    final d = dbFromCsv(utf8.decode(_now, allowMalformed: true), name: widget.name.replaceAll(RegExp(r'\.(csv|tsv)$', caseSensitive: false), ''));
    if (d == null) return;
    Vault.instance.saveDb(d);
    toast(context, tr('Database created with ${d.rows.length} rows', 'Base de datos creada con ${d.rows.length} filas'));
    openDbPage(d.id);
  }
  PdfInk? _ink;
  bool _saving = false;

  List<PdfMark> get _marks => _ink?.book.marks ?? const [];

  void _repaint() {
    if (!mounted) return;
    setState(() {});
    if (_pdf.isReady) _pdf.invalidate();
  }

  Future<void> _saveCopy() => FilePicker.platform.saveFile(fileName: widget.name, bytes: _now);

  void _toVault() {
    Vault.instance.newNote(title: widget.name.replaceAll(RegExp(r'\.(md|markdown)$', caseSensitive: false), ''), body: utf8.decode(_now, allowMalformed: true).replaceAll('\r\n', '\n'));
    toast(context, tr('Note created in the vault', 'Nota creada en la bóveda'));
  }

  Widget _none(String title, String body, {Widget? action}) => action != null ? EmptyState(icon: Ic.file, title: title, subtitle: body, action: action) : NoPreview(name: widget.name, path: widget.path, onSave: _heavyFile ? null : _saveCopy, title: title, body: body);

  Widget _damaged(BuildContext _) => _none(tr('This file seems damaged', 'Este archivo parece dañado'), tr('Its own app may manage to open it.', 'Quizá su programa sí consiga abrirlo.'));

  Widget _noPicture(BuildContext c) {
    if (!_badPicture) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted && !_badPicture ? setState(() => _badPicture = true) : null);
    }
    return _damaged(c);
  }

  Future<String?> _askPass() async {
    if (!mounted) return null;
    final p = await askText(context, _asked ? tr('That\'s not it. Try again', 'No es esa. Prueba otra vez') : tr('This PDF has a password', 'Este PDF tiene contraseña'), hint: tr('Password', 'Contraseña'), ok: tr('Open', 'Abrir'));
    _asked = true;
    return _pass = p;
  }

  Future<void> _saveMarked() async {
    if (_saving) return;
    _ink?.commitText();
    if (_marks.isEmpty) return;
    setState(() => _saving = true);
    try {
      final out = await exportMarked(widget.bytes, widget.name, List.of(_marks), password: _pass);
      final base = widget.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      final r = await FilePicker.platform.saveFile(fileName: '$base (${tr('marked', 'marcado')}).pdf', bytes: out);
      if (r != null && mounted) toast(context, tr('Copy with marks saved', 'Copia con marcas guardada'));
    } catch (_) {
      if (mounted) toast(context, tr('Couldn\'t save the copy', 'No se pudo guardar la copia'), bad: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool get _isPdf => fileExt(widget.name) == 'pdf';

  void _changed() {
    if (mounted) setState(() {});
  }

  int _readPage = 0;
  String? _pageText;

  Future<void> _readText() async {
    final d = _doc, p = _page;
    if (d == null || _readPage == p || p < 1 || p > d.pages.length) return;
    _readPage = p;
    _pageText = null;
    try {
      final t = (await d.pages[p - 1].loadText())?.fullText;
      if (_readPage == p) _pageText = t;
    } catch (_) {}
  }

  TiqoView? _view() {
    if (_isPdf) return fileView(widget.name, text: _pageText ?? '', page: _page);
    if (imgExts.contains(fileExt(widget.name)) || !tiqoEats(widget.name)) return null;
    return fileView(widget.name, bytes: _now);
  }

  Future<void> _ask() async {
    final (f, bad) = await readForTiqo(widget.name, _now);
    if (!mounted) return;
    f == null ? toast(context, bad!, bad: true) : await askTiqo(context, files: [f]);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && FocusManager.instance.primaryFocus?.context?.widget is! EditableText) (_ink?.focus ?? _keys).requestFocus();
    });
    _pdf.addListener(_changed);
    _imgCtl.addListener(_changed);
    if (_isPdf) {
      _ink = PdfInk(MarkBook.of(widget.bytes), (n) {
        final p = _doc!.pages[n - 1];
        return Size(p.width, p.height);
      })..addListener(_repaint);
    }
    TiqoContext.show(this, _view);
  }

  @override
  void dispose() {
    _keys.dispose();
    TiqoContext.hide(this);
    _search?.removeListener(_changed);
    _search?.dispose();
    _pdf.removeListener(_changed);
    _ink?.dispose();
    _imgCtl.dispose();
    _query.dispose();
    super.dispose();
  }

  double get _zoom => _isPdf ? (_pdf.isReady ? _pdf.currentZoom : 1) : _imgCtl.value.getMaxScaleOnAxis();

  void _zoomBy(bool up) {
    if (_isPdf) {
      if (!_pdf.isReady) return;
      up ? _pdf.zoomUp() : _pdf.zoomDown();
    } else {
      final s = (_zoom * (up ? 1.25 : .8)).clamp(.2, 8.0);
      _imgCtl.value = Matrix4.diagonal3Values(s, s, 1);
    }
  }

  void _fit() {
    if (_isPdf) {
      if (!_pdf.isReady) return;
      _pdf.goTo(_pdf.calcMatrixFitWidthForPage(pageNumber: _page));
    } else {
      _imgCtl.value = Matrix4.identity();
    }
  }

  void _goPage(int p) {
    if (!_pdf.isReady) return;
    _pdf.goToPage(pageNumber: p.clamp(1, _pdf.pageCount));
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color) = fileKind(widget.name);
    final e = fileExt(widget.name);
    final zoomable = !_heavyFile && !_badPicture && (_isPdf || imgExts.contains(e) || rareImages.contains(e));
    final pages = _isPdf && _pdf.isReady ? _pdf.pageCount : 0;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          if (_isPdf) setState(() => _searching = true);
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_ink?.letGo() ?? false) return;
          if (_searching) {
            setState(() => _searching = false);
            _search?.resetTextSearch();
          } else {
            widget.onBack();
          }
        },
      },
      child: Focus(
        autofocus: true,
        focusNode: _ink?.focus ?? _keys,
        onKeyEvent: _ink == null ? null : (_, e) => _ink!.key(e),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.md),
            child: SizedBox(
              height: 36,
              child: Row(children: [
                MediaQuery.sizeOf(context).width < 600 ? MRound(Ic.chevronLeft, size: 36, tip: widget.backTip ?? tr('Back to Files', 'Volver a Archivos'), onTap: widget.onBack) : IconBtn(Ic.chevronLeft, size: 32, iconSize: 17, tip: widget.backTip ?? tr('Back to Files (Esc)', 'Volver a Archivos (Esc)'), onTap: widget.onBack),
                const SizedBox(width: Sp.sm),
                Container(width: 32, height: 32, alignment: Alignment.center, decoration: BoxDecoration(color: C.fill, borderRadius: BorderRadius.circular(R.sm)), child: Icon(icon, size: 16, color: color)),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Tooltip(
                      message: widget.name,
                      waitDuration: const Duration(milliseconds: 600),
                      child: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: kText, fontSize: Fs.md, height: 1.25)),
                    ),
                    Text([if (e.isNotEmpty) e.toUpperCase(), fmtSize(max(_now.length, widget.size ?? 0)), if (pages > 0) '$pages ${pages == 1 ? tr('page', 'página') : tr('pages', 'páginas')}'].join(' · '),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: kFaint, height: 1.3, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                ),
                const SizedBox(width: Sp.md),
                if (_isPdf && pages > 0) IconBtn(Ic.panelLeft, iconSize: 16, tip: _showThumbs ? tr('Hide thumbnails', 'Ocultar miniaturas') : tr('Show thumbnails', 'Ver miniaturas'), on: _showThumbs, onTap: () => setState(() => _thumbs = !_showThumbs)),
                if (_sheet.length > 1) IconBtn(_plain ? Ic.table : Ic.fileText, iconSize: 16, tip: _plain ? tr('See as a table', 'Ver como tabla') : tr('See as text', 'Ver como texto'), onTap: () => setState(() => _plain = !_plain)),
                if (!_heavyFile && textExts.contains(e) && e != 'md' && (_plain || _sheet.length < 2)) IconBtn(Ic.alignLeft, iconSize: 16, tip: tr('Wrap lines', 'Ajustar líneas'), on: _wrap, onTap: () => setState(() => _wrap = !_wrap)),
                if (_isPdf && pages > 0) ...[
                  ..._inkBtns(narrow),
                  const SizedBox(width: Sp.xs),
                ],
                if (_isPdf) IconBtn(Ic.search, iconSize: 16, tip: tr('Search (Ctrl+F)', 'Buscar (Ctrl+F)'), on: _searching, onTap: () => setState(() => _searching = !_searching)),
                Builder(
                  builder: (b) => IconBtn(Ic.ellipsis, iconSize: 16, tip: tr('More', 'Más'), onTap: () async {
                    final box = b.findRenderObject() as RenderBox;
                    final r = await menuAt(b, box.localToGlobal(Offset(0, box.size.height + 4)), [
                      if (tiqoEats(widget.name)) MenuOpt('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi),
                      if (widget.path != null) MenuOpt('system', tr('Open with the system app', 'Abrir con la app del sistema'), icon: Ic.appWindow),
                      if (_marks.isNotEmpty) MenuOpt('marked', tr('Save copy with your notes…', 'Guardar copia con lo tuyo…'), icon: Ic.download),
                      if (!_heavyFile) MenuOpt('save', tr('Save an unchanged copy…', 'Guardar una copia sin cambios…'), icon: Ic.download),
                      MenuOpt('info', tr('File info', 'Ver información del archivo'), icon: Ic.info),
                      if (_marks.isNotEmpty) MenuOpt('clear', tr('Remove everything you added', 'Quitar todo lo que has puesto'), icon: Ic.x),
                      if (_sheet.length > 1 && destOn(Dest.data)) MenuOpt('db', tr('Turn into a database', 'Convertir en base de datos'), icon: Ic.database),
                      if (e == 'md' || e == 'markdown') MenuOpt('vault', tr('Send to the vault', 'Pasar a la bóveda'), icon: Ic.notebook),
                      if (widget.onOpenOther != null) MenuOpt('other', tr('Open another file', 'Abrir otro archivo'), icon: Ic.folderOpen, divider: true),
                    ]);
                    if (!mounted) return;
                    switch (r) {
                      case 'ask':
                        await _ask();
                      case 'system':
                        await openExternal(widget.path!);
                      case 'save':
                        await _saveCopy();
                      case 'marked':
                        await _saveMarked();
                      case 'info':
                        if (context.mounted) await showFileInfo(context, name: widget.name, bytes: _now, path: widget.path, pages: pages, size: fmtSize(max(_now.length, widget.size ?? 0)));
                      case 'clear':
                        _ink!.clear();
                        if (context.mounted) toast(context, tr('The page is clean again', 'La página vuelve a estar limpia'), onUndo: _ink!.undo);
                      case 'db':
                        _toDatabase();
                      case 'vault':
                        _toVault();
                      case 'other':
                        widget.onOpenOther!();
                    }
                  }),
                ),
              ]),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(R.md),
                child: ColoredBox(
                  color: _isPdf || kindOf(widget.name) == 'img' ? C.bg : (C.light ? C.s3 : C.paper),
                  child: Stack(children: [
                    Positioned.fill(child: _body(e)),
                    if (zoomable && (!_isPdf || pages > 0))
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: Sp.lg,
                        child: Center(
                          child: _FloatBar(children: [
                            if (_isPdf && pages > 0) ...[
                              IconBtn(Ic.chevronLeft, size: 30, iconSize: 15, tip: tr('Previous page', 'Página anterior'), onTap: _page > 1 ? () => _goPage(_page - 1) : null),
                              _PageBox(page: _page, count: pages, onSubmit: _goPage),
                              IconBtn(Ic.chevronRight, size: 30, iconSize: 15, tip: tr('Next page', 'Página siguiente'), onTap: _page < pages ? () => _goPage(_page + 1) : null),
                              const _BarGap(),
                            ],
                            if (!(_isPdf && pages > 0 && MediaQuery.sizeOf(context).width < 480)) ...[
                              IconBtn(Ic.minus, size: 30, iconSize: 15, tip: tr('Zoom out', 'Alejar'), onTap: () => _zoomBy(false)),
                              SizedBox(
                                width: 50,
                                child: Text('${(_zoom * 100).round()} %',
                                    textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, color: kText2, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
                              ),
                              IconBtn(Ic.plus, size: 30, iconSize: 15, tip: tr('Zoom in', 'Acercar'), onTap: () => _zoomBy(true)),
                              const _BarGap(),
                            ],
                            IconBtn(Ic.maximize2, size: 30, iconSize: 15, tip: _isPdf ? tr('Fit width', 'Ajustar al ancho') : tr('Original size', 'Tamaño original'), onTap: _fit),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  List<Widget> _inkBtns(bool narrow) {
    final ink = _ink!, tools = [
      (MarkKind.text, SolarIconsOutline.text, tr('Write on the page', 'Escribir en la página')),
      (MarkKind.box, SolarIconsOutline.textUnderline, tr('Highlight', 'Subrayar')),
      (MarkKind.ink, SolarIconsOutline.pen2, tr('Draw', 'Dibujar')),
      (MarkKind.frame, Ic.square, tr('Frame', 'Enmarcar')),
    ];
    if (narrow) {
      return [
        if (_marks.isNotEmpty) IconBtn(Ic.download, iconSize: 16, tip: tr('Save copy', 'Guardar copia'), onTap: _saving ? null : _saveMarked),
        Builder(
          builder: (b) => IconBtn(SolarIconsOutline.pen2, iconSize: 16, on: ink.tool != null, tip: tr('Write and draw', 'Escribir y dibujar'), onTap: () async {
            final box = b.findRenderObject() as RenderBox;
            final r = await menuAt(b, box.localToGlobal(Offset(0, box.size.height + 4)), [for (final (k, i, l) in tools) MenuOpt(k.name, l, icon: i)]);
            if (mounted && r != null && ink.tool?.name != r) ink.useTool(MarkKind.values.byName(r));
          }),
        ),
      ];
    }
    return [
      if (ink.book.canUndo || ink.book.canRedo) ...[
        IconBtn(Ic.undo2, iconSize: 16, tip: tr('Undo (Ctrl+Z)', 'Deshacer (Ctrl+Z)'), onTap: ink.book.canUndo ? ink.undo : null),
        IconBtn(Ic.redo2, iconSize: 16, tip: tr('Redo (Ctrl+Y)', 'Rehacer (Ctrl+Y)'), onTap: ink.book.canRedo ? ink.redo : null),
      ],
      for (final (k, i, l) in tools) IconBtn(i, iconSize: 16, tip: l, on: ink.tool == k, onTap: () => ink.useTool(k)),
      if (_marks.isNotEmpty) ...[
        const SizedBox(width: Sp.xs),
        Tooltip(
          message: tr('What you add stays here on its own. This makes a PDF with it.', 'Lo que pones se queda aquí solo. Esto hace un PDF con ello.'),
          child: Btn(_saving ? tr('Saving…', 'Guardando…') : tr('Save copy', 'Guardar copia'), icon: Ic.download, dense: true, primary: true, onTap: _saving ? null : _saveMarked),
        ),
      ],
    ];
  }

  List<List<TextSpan>>? _lines;
  bool? _linesLight;
  Uint8List? _linesOf;

  List<List<TextSpan>> _codeLines(String text, String e) {
    if (_lines == null || _linesLight != C.light || !identical(_linesOf, widget.bytes)) {
      _linesOf = widget.bytes;
      _linesLight = C.light;
      _lines = highlightLines(text.replaceAll('\r\n', '\n'), text.length > 200000 || const {'txt', 'log', 'csv', 'tsv'}.contains(e) ? '' : e);
    }
    return _lines!;
  }

  Widget _body(String e) {
    if (_heavyFile) return _none(tr('Too big to show here', 'Demasiado grande para verlo aquí'), tr('Opening it here would slow everything down.', 'Abrirlo aquí lo pondría todo lento.'));
    if (widget.bytes.isEmpty) return _none(tr('This file is empty', 'Este archivo está vacío'), tr('It has nothing inside yet.', 'Todavía no tiene nada dentro.'));
    if (_isPdf) return _pdfBody();
    if (imgExts.contains(e) || rareImages.contains(e)) return PictureFile(name: widget.name, bytes: widget.bytes, zoom: _imgCtl, onBroken: _noPicture);
    if (peekExts.contains(e)) return FilePeek(name: widget.name, bytes: widget.bytes, path: widget.path, onSave: _saveCopy, onOpen: (n, b) => openBytes(context, n, b));
    if (audioExts.contains(e)) return SoundFile(name: widget.name, bytes: widget.bytes, path: widget.path, onBroken: _damaged);
    if (bookExts.contains(e) && destOn(Dest.library)) {
      return _none(tr('This is a book', 'Esto es un libro'), tr('Add it to the Library and read it there, with your page saved.', 'Añádelo a la Biblioteca y léelo allí, con tu página guardada.'),
          action: Btn(tr('Go to the Library', 'Ir a la Biblioteca'), icon: Ic.book, primary: true, onTap: () {
            if (widget.onOpenOther == null) Navigator.of(context).maybePop();
            Nav.instance.go(Dest.library);
          }));
    }
    if (oldOffice.contains(e)) return _none(tr('An old Office format', 'Un formato antiguo de Office'), tr('Save it as .docx, .xlsx or .pptx and you\'ll see it here.', 'Guárdalo como .docx, .xlsx o .pptx y lo verás aquí.'));
    if (videoExts.contains(e)) return _none(tr('Videos don\'t play here', 'Los vídeos no se ven aquí'), tr('Your video player will do it better.', 'Tu reproductor lo hará mejor.'));
    if (e == 'md' || e == 'markdown') return MdFile(bytes: _now, path: widget.path, onBytes: (b) => _now = b, onVault: destOn(Dest.notes) ? _toVault : null);
    final text = _text;
    if (_sheet.length > 1 && !_plain) return _long ? Column(children: [Expanded(child: CsvSheet(rows: _sheet)), const CutNote()]) : CsvSheet(rows: _sheet);
    if (!text.substring(0, min(text.length, 8000)).contains('\u0000')) {
      final lines = _codeLines(text, e);
      Widget line(int i) => SelectableText.rich(TextSpan(children: lines[i]), style: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.sm, color: kText2, height: 1.65));
      final list = ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 16),
        itemCount: lines.length + (_long ? 1 : 0),
        itemBuilder: (_, i) => i == lines.length ? const CutNote() : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 56, child: Text('${i + 1}', textAlign: TextAlign.end, style: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.xs, color: C.dim, height: 1.65))),
          const SizedBox(width: 18),
          if (_wrap)
            Expanded(child: line(i))
          else
            line(i),
        ]),
      );
      return Scrollbar(
        child: _wrap
            ? list
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(width: max(1200, lines.fold<int>(0, (a, l) => max(a, l.fold(0, (n, s) => n + s.text!.length))) * 8.2 + 120), child: list),
              ),
      );
    }
    return _none(tr('No preview for this format', 'Formato sin vista previa'), tr('Its own app will know what to do with it.', 'Su programa sabrá qué hacer con él.'));
  }

  Widget _pdfBody() {
    final viewer = PdfViewer.data(
      widget.bytes,
      sourceName: widget.name,
      controller: _pdf,
      passwordProvider: _askPass,
      params: PdfViewerParams(
        backgroundColor: C.bg,
        margin: Sp.xl,
        pageDropShadow: BoxShadow(color: C.light ? const Color(0x2E111118) : const Color(0x59000000), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -4),
        errorBannerBuilder: (_, e, _, _) => e is PdfPasswordException ? _none(tr('It has a password', 'Tiene contraseña'), tr('Go back and open it again to write it.', 'Vuelve atrás y ábrelo otra vez para escribirla.')) : _damaged(context),
        loadingBannerBuilder: (_, _, _) => const Center(child: BlockLoader.page()),
        textSelectionParams: PdfTextSelectionParams(enableSelectionHandles: touchUI(context) ? true : null),
        pagePaintCallbacks: [
          (c, r, p) => _search?.pageTextMatchPaintCallback(c, r, p),
          (c, r, p) => paintMarks(c, r, p.pageNumber, p.height, _marks, hide: _ink!.draft?.id),
        ],
        onViewerReady: (doc, c) => setState(() {
          _doc = doc;
          _page = c.pageNumber ?? 1;
          _readText();
          _search ??= PdfTextSearcher(_pdf)..addListener(_changed);
          Future.delayed(const Duration(milliseconds: 80), () {
            if (!mounted) return;
            _fit();
            final start = widget.page;
            if (start != null && start > 1) _goPage(start);
          });
        }),
        onPageChanged: (p) {
          if (p != null && p != _page) setState(() => _page = p);
          _readText();
        },
        viewerOverlayBuilder: (context, size, handleLinkTap) => [
          PdfViewerScrollThumb(
            controller: _pdf,
            orientation: ScrollbarOrientation.right,
            thumbSize: const Size(40, 24),
            thumbBuilder: (context, thumbSize, pageNumber, controller) => Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.xs), border: Border.all(color: C.line)),
              child: Text('${pageNumber ?? ''}', style: TextStyle(fontSize: Fs.xxs, color: kText2, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ),
        ],
      ),
    );
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_showThumbs && _doc != null)
        Container(
          width: 148,
          color: C.s1,
          child: EdgeFade(
            top: 12,
            bottom: 24,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.xl),
              itemCount: _doc!.pages.length,
              itemBuilder: (_, i) => _Thumb(
                doc: _doc!,
                n: i + 1,
                on: _page == i + 1,
                onTap: () => _goPage(i + 1),
              ),
            ),
          ),
        ),
      Expanded(
        child: LayoutBuilder(builder: (context, box) => Stack(children: [
          TiqoOff(child: viewer),
          if (_doc != null) Positioned.fill(child: PdfEditLayer(ink: _ink!, pdf: _pdf)),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Align(
              alignment: Alignment.topLeft,
              child: AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : Mo.base,
                child: _ink!.busy && !(_searching && box.maxWidth < 760) ? PdfPill(ink: _ink!, narrow: box.maxWidth < 560) : const SizedBox.shrink(),
              ),
            ),
          ),
          if (_searching)
            Positioned(
              top: 12,
              right: box.maxWidth < 400 ? 12 : 22,
              child: Container(
                width: min(340.0, box.maxWidth - 24),
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
                decoration: BoxDecoration(
                  color: C.s5,
                  borderRadius: BorderRadius.circular(R.md - 2),
                  border: Border.all(color: C.line),
                  boxShadow: Sh.float,
                ),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _query,
                      autofocus: true,
                      onChanged: (t) => t.trim().isEmpty ? _search?.resetTextSearch() : _search?.startTextSearch(t.trim(), goToFirstMatch: true),
                      onSubmitted: (_) => _search?.goToNextMatch(),
                      style: TextStyle(fontSize: Fs.sm, color: kText),
                      cursorColor: C.text,
                      decoration: InputDecoration(
                        hintText: tr('Search the PDF', 'Buscar en el PDF'),
                        hintStyle: TextStyle(color: kFaint, fontSize: Fs.sm),
                        prefixIcon: Icon(Ic.search, size: 15, color: kFaint),
                        prefixIconConstraints: BoxConstraints(minWidth: 32),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  Text(
                    _search == null
                        ? ''
                        : _search!.isSearching && _search!.matches.isEmpty
                            ? '…'
                            : (_search!.matches.isEmpty ? (_query.text.isEmpty ? '' : '0') : '${(_search!.currentIndex ?? 0) + 1}/${_search!.matches.length}'),
                    style: TextStyle(fontSize: Fs.xs, color: kMuted, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                  const SizedBox(width: Sp.xs),
                  IconBtn(Ic.chevronLeft, size: 26, iconSize: 13, tip: tr('Previous', 'Anterior'), onTap: _search?.hasMatches == true ? () => _search!.goToPrevMatch() : null),
                  IconBtn(Ic.chevronRight, size: 26, iconSize: 13, tip: tr('Next', 'Siguiente'), onTap: _search?.hasMatches == true ? () => _search!.goToNextMatch() : null),
                  IconBtn(Ic.x, size: 26, iconSize: 13, tip: tr('Close', 'Cerrar'), onTap: () {
                    _search?.resetTextSearch();
                    _query.clear();
                    setState(() => _searching = false);
                  }),
                ]),
              ),
            ),
        ])),
      ),
    ]);
  }
}

class _FloatBar extends StatelessWidget {
  const _FloatBar({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
        decoration: BoxDecoration(
          color: C.s5.withValues(alpha: .96),
          borderRadius: BorderRadius.circular(R.md),
          border: Border.all(color: C.line),
          boxShadow: Sh.lifted,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: children),
      );
}

class _BarGap extends StatelessWidget {
  const _BarGap();
  @override
  Widget build(BuildContext context) => Container(width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: Sp.xs + 2), color: C.line);
}

class _Thumb extends StatefulWidget {
  const _Thumb({required this.doc, required this.n, required this.on, required this.onTap});
  final PdfDocument doc;
  final int n;
  final bool on;
  final VoidCallback onTap;
  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.doc.pages[widget.n - 1];
    final on = widget.on;
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.md + 2),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Column(children: [
            AnimatedContainer(
              duration: Mo.fast,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(R.xs + 1),
                border: Border.all(color: on ? C.text2 : (_h ? C.lineStrong : Colors.transparent), width: 1.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(R.xs - 3),
                child: AspectRatio(
                  aspectRatio: p.width / p.height,
                  child: Opacity(opacity: on || _h ? 1 : .82, child: PdfPageView(document: widget.doc, pageNumber: widget.n, maximumDpi: 60, backgroundColor: Colors.white)),
                ),
              ),
            ),
            const SizedBox(height: Sp.xs + 2),
            Text('${widget.n}', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: on ? kText : kFaint, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
      ),
    );
  }
}

class _PageBox extends StatefulWidget {
  const _PageBox({required this.page, required this.count, required this.onSubmit});
  final int page;
  final int count;
  final ValueChanged<int> onSubmit;
  @override
  State<_PageBox> createState() => _PageBoxState();
}

class _PageBoxState extends State<_PageBox> {
  late final _c = TextEditingController(text: '${widget.page}');
  final _f = FocusNode();

  @override
  void didUpdateWidget(_PageBox old) {
    super.didUpdateWidget(old);
    if (!_f.hasFocus && old.page != widget.page) _c.text = '${widget.page}';
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 34,
          child: TextField(
            controller: _c,
            focusNode: _f,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            onSubmitted: (t) {
              final p = int.tryParse(t);
              if (p != null) widget.onSubmit(p);
              _f.unfocus();
            },
            cursorColor: C.text,
            style: TextStyle(fontSize: Fs.xs, color: kText, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()]),
            decoration: const InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 6)),
          ),
        ),
        Text('/ ${widget.count}', style: TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()])),
        const SizedBox(width: Sp.xs + 2),
      ]);
}

const _heavy = 300 << 20;

void openBytes(BuildContext context, String name, Uint8List bytes, {int? page}) {
  Navigator.of(context).push(PageRouteBuilder(
    transitionDuration: Mo.page,
    reverseTransitionDuration: Mo.fast,
    pageBuilder: (ctx, _, _) => Scaffold(
      backgroundColor: kContent,
      body: SafeArea(child: FileViewer(name: name, bytes: bytes, page: page, onBack: () => Navigator.pop(ctx))),
    ),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Mo.ease), child: child),
  ));
}
