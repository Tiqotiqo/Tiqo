import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/native/win_native.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import '../notes/notes_view.dart' show mdStyle;

const _img = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};
const _doc = {'md', 'markdown', 'txt', 'log', 'csv', 'rtf'};
const _text = {'txt', 'log', 'csv', 'json', 'yaml', 'yml', 'xml', 'html', 'css', 'js', 'ts', 'dart', 'py', 'java', 'c', 'cpp', 'h', 'cs', 'go', 'rs', 'kt', 'swift', 'sh', 'ps1', 'ini', 'toml', 'sql'};

String _ext(String n) => n.contains('.') ? n.split('.').last.toLowerCase() : '';

(IconData, Color) fileKind(String name) {
  final e = _ext(name);
  if (e == 'pdf') return (Ic.pdf, C.red);
  if (_img.contains(e)) return (Ic.imagePlus, C.green);
  if (e == 'md' || e == 'markdown') return (Ic.notebook, C.slate);
  if (_text.contains(e)) return (Ic.code, C.blue);
  return (Ic.file, C.muted);
}

String fmtSize(int b) => b < 1024 ? '$b B' : b < 1 << 20 ? '${(b / 1024).toStringAsFixed(0)} KB' : '${(b / (1 << 20)).toStringAsFixed(1)} MB';

String _kindOf(String name) {
  final e = _ext(name);
  if (e == 'pdf') return 'pdf';
  if (_img.contains(e)) return 'img';
  if (_doc.contains(e)) return 'doc';
  if (_text.contains(e)) return 'code';
  return 'other';
}

abstract final class FilesNav {
  static String? open;
}

class FilesView extends StatefulWidget {
  const FilesView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<FilesView> createState() => _FilesViewState();
}

class _FilesViewState extends State<FilesView> {
  String? _name;
  String? _path;
  Uint8List? _bytes;
  String _q = '';
  String _kind = 'all';

  @override
  void initState() {
    super.initState();
    final p = FilesNav.open;
    FilesNav.open = null;
    if (p != null) {
      final name = p.split(RegExp(r'[\\/]')).last;
      WidgetsBinding.instance.addPostFrameCallback((_) => _reopen({'name': name, 'path': p}));
    }
  }

  Future<void> _pick() async {
    try {
      final r = await FilePicker.platform.pickFiles(withData: true);
      final f = r?.files.single;
      if (f == null || f.bytes == null) return;
      Vault.instance.openedFile(f.name, isWindowsDesktop ? f.path : null, f.size);
      setState(() {
        _name = f.name;
        _path = isWindowsDesktop ? f.path : null;
        _bytes = f.bytes;
      });
    } catch (e) {
      if (mounted) toast(context, 'No se pudo abrir: $e');
    }
  }

  Future<void> _reopen(Map<String, dynamic> e) async {
    final path = e['path'] as String?;
    final b = path == null ? null : await readNativeFile(path);
    if (b == null) {
      if (mounted) toast(context, 'No lo encuentro: vuelve a elegirlo');
      return _pick();
    }
    Vault.instance.openedFile(e['name'], path, b.length);
    setState(() {
      _name = e['name'];
      _path = path;
      _bytes = b;
    });
  }

  Future<void> _menu(Map<String, dynamic> e, Offset at) async {
    final path = e['path'] as String?;
    final r = await menuAt(context, at, [
      const MenuOpt('open', 'Abrir', icon: Ic.maximize2),
      if (path != null) const MenuOpt('system', 'Abrir con la app del sistema', icon: Ic.appWindow),
      if (path != null) const MenuOpt('folder', 'Abrir su carpeta', icon: Ic.folderOpen),
      if (path != null) const MenuOpt('copy', 'Copiar la ruta', icon: Ic.copy),
      const MenuOpt('forget', 'Quitar de recientes', icon: Ic.x, divider: true),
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
        if (mounted) toast(context, 'Ruta copiada');
      case 'forget':
        Vault.instance.forgetFile(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return FileViewer(
        name: _name!,
        bytes: _bytes!,
        path: _path,
        onBack: () => setState(() => _bytes = null),
        onOpenOther: _pick,
      );
    }
    final v = context.watch<Vault>();
    final st = context.watch<AppState>();
    final grid = st.setting('filesGrid', false);
    final all = v.recentFiles;
    final list = all.where((e) => (e['name'] as String).toLowerCase().contains(_q.toLowerCase()) && (_kind == 'all' || _kindOf(e['name']) == _kind)).toList();
    int count(String k) => all.where((e) => _kindOf(e['name']) == k).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: 'Archivos',
        sub: 'PDF, imágenes, Markdown, texto y código · ${all.length} recientes',
        onMenu: widget.onMenu,
        actions: [
          if (all.isNotEmpty) ...[
            SizedBox(width: 200, child: Field(hint: 'Buscar', icon: Ic.search, dense: true, onChanged: (t) => setState(() => _q = t))),
            const SizedBox(width: 8),
            Btn('Abrir archivo', icon: Ic.folderOpen, onTap: _pick),
          ],
        ],
      ),
      if (all.isEmpty)
        Expanded(
          child: CreateEmpty(label: 'Abrir archivo', sub: 'Lo que abras se queda aquí para volver rápido.', onTap: _pick),
        )
      else ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
          child: Row(children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final (k, l) in [('all', 'Todos'), ('pdf', 'PDF'), ('img', 'Imágenes'), ('doc', 'Documentos'), ('code', 'Código'), ('other', 'Otros')])
                    if (k == 'all' || count(k) > 0) _Pill(l, count: k == 'all' ? all.length : count(k), on: _kind == k, onTap: () => setState(() => _kind = k)),
                ]),
              ),
            ),
            Btn('Vaciar', dense: true, ghost: true, onTap: () async {
              if (await confirmSq(context, '¿Vaciar recientes?', 'Solo se quita la lista; los archivos no se tocan.', ok: 'Vaciar')) v.clearFiles();
            }),
            const SizedBox(width: 6),
            IconBtn(Ic.layoutGrid, size: 30, iconSize: 15, tip: 'Cuadrícula', on: grid, onTap: () => st.setSetting('filesGrid', true)),
            IconBtn(Ic.list, size: 30, iconSize: 15, tip: 'Lista', on: !grid, onTap: () => st.setSetting('filesGrid', false)),
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('Nada por aquí', style: TextStyle(color: kFaint)))
              : grid
                  ? LayoutBuilder(builder: (context, c) {
                      final cols = max(1, ((c.maxWidth - 44) / 200).floor());
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 40),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.15),
                        itemCount: list.length,
                        itemBuilder: (_, i) => _FileCard(e: list[i], onTap: () => _reopen(list[i]), onMenu: (at) => _menu(list[i], at)),
                      );
                    })
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 0),
                      child: Container(
                        decoration: BoxDecoration(color: C.s2, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                        child: Column(children: [
                          const Padding(
                            padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
                            child: Row(children: [
                              Expanded(flex: 6, child: Text('Nombre', style: _h)),
                              Expanded(flex: 2, child: Text('Tipo', style: _h)),
                              Expanded(flex: 2, child: Text('Tamaño', style: _h)),
                              Expanded(flex: 2, child: Text('Abierto', style: _h, textAlign: TextAlign.end)),
                              SizedBox(width: 32),
                            ]),
                          ),
                          Expanded(
                            child: ListView.builder(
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
    ]);
  }
}

const _h = TextStyle(fontSize: 12, color: kFaint, fontWeight: FontWeight.w500);

String _when(String? iso) {
  final d = DateTime.tryParse(iso ?? '') ?? DateTime.now();
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) return 'hoy, ${DateFormat('HH:mm').format(d)}';
  return DateFormat(d.year == now.year ? 'd MMM, HH:mm' : 'd MMM y', 'es').format(d);
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.e, required this.onTap, required this.onMenu});
  final Map<String, dynamic> e;
  final VoidCallback onTap;
  final void Function(Offset) onMenu;
  static const _meta = TextStyle(fontSize: Fs.xs, color: kMuted, fontFeatures: [FontFeature.tabularFigures()]);
  @override
  Widget build(BuildContext context) {
    final (icon, c) = fileKind(e['name']);
    return GestureDetector(
      onSecondaryTapUp: (d) => onMenu(d.globalPosition),
      child: Hover(
        onTap: onTap,
        r: R.sm,
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm - 2),
        builder: (h) => SizedBox(
          height: 32,
          child: Row(children: [
            Expanded(
              flex: 6,
              child: Row(children: [
                Container(width: 28, height: 28, alignment: Alignment.center, decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.xs + 1)), child: Icon(icon, size: 15, color: c)),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(e['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.sm))),
              ]),
            ),
            Expanded(flex: 2, child: Text(_ext(e['name']).toUpperCase(), maxLines: 1, style: _meta)),
            Expanded(flex: 2, child: Text(fmtSize((e['size'] as num?)?.toInt() ?? 0), maxLines: 1, style: _meta)),
            Expanded(flex: 2, child: Text(_when(e['at']), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: _meta.copyWith(color: kFaint))),
            SizedBox(
              width: 36,
              child: Align(
                alignment: Alignment.centerRight,
                child: AnimatedOpacity(
                  opacity: h ? 1 : 0,
                  duration: Mo.fast,
                  child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: 28, iconSize: 15, tip: 'Más', onTap: () {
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
