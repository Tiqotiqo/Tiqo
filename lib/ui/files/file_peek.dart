import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart' show ZipDecoder;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart';
import '../../data/vault.dart';
import '../../logic/epub.dart' show imageSize;
import '../../logic/note_blocks.dart';
import '../../logic/note_inks.dart' show footnotesOf;
import '../../logic/office.dart';
import '../common.dart';
import '../kit.dart';
import '../notes/note_columns.dart' show rawBlock, toggledCheck;
import '../notes/note_md.dart';
import '../notes/note_paint.dart' show NoteFeet;
import '../notes/notes_view.dart' show mdStyle;
import 'csv_sheet.dart';
import 'file_kind.dart';
import 'file_stat.dart';

const _page = 780.0;

EdgeInsets _room(BuildContext context) {
  final narrow = MediaQuery.sizeOf(context).width < 600;
  return EdgeInsets.fromLTRB(narrow ? Sp.lg : Sp.x2, narrow ? Sp.lg : Sp.x2, narrow ? Sp.lg : Sp.x2, Sp.x3 + Sp.lg);
}

class MdFile extends StatefulWidget {
  const MdFile({super.key, required this.bytes, this.path, required this.onBytes, this.onVault});
  final Uint8List bytes;
  final String? path;
  final ValueChanged<Uint8List> onBytes;
  final VoidCallback? onVault;

  @override
  State<MdFile> createState() => _MdFileState();
}

class _MdFileState extends State<MdFile> {
  static const _max = 400000;
  static final _box = RegExp(r'^\s*(?:>\s?)*\s*(?:[-*+]|\d+[.)]) \[[ xX]\] ', multiLine: true);
  static final _wiki = RegExp(r'`[^`\n]*`|!?\[\[([^\]|#]+)(?:#[^\]|]*)?(?:\|([^\]]*))?\]\]');

  late Uint8List _bytes = widget.bytes;
  late String _text;
  late List<NoteBlock> _blocks;
  bool _crlf = false, _bom = false, _exact = false, _cut = false;

  bool? _can;
  Future<void> _turn = Future.value();

  @override
  void initState() {
    super.initState();
    _read();
    if (widget.path != null && _exact && !_cut) {
      canWrite(widget.path!).then((ok) {
        if (mounted) setState(() => _can = ok);
      });
    } else {
      _can = false;
    }
  }

  void _read() {
    var t = utf8.decode(_bytes, allowMalformed: true);
    _bom = _bytes.length > 2 && _bytes[0] == 0xEF && _bytes[1] == 0xBB && _bytes[2] == 0xBF;
    _crlf = t.contains('\r\n');
    t = t.replaceAll('\r\n', '\n');
    _text = t;
    _exact = _same(_pack(t), _bytes);
    _cut = t.length > _max;
    _blocks = splitBlocks(_cut ? t.substring(0, t.lastIndexOf('\n', _max).clamp(0, _max)) : t).where((b) => b.source.trim().isNotEmpty).toList();
  }

  Uint8List _pack(String t) {
    final b = utf8.encode(_crlf ? t.replaceAll('\n', '\r\n') : t);
    return _bom ? Uint8List.fromList([0xEF, 0xBB, 0xBF, ...b]) : b;
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _check(int block, int i) => _turn = _turn.then((_) => _mark(block, i));

  Future<void> _mark(int block, int i) async {
    if (!mounted || block >= _blocks.length) return;
    final b = _blocks[block], next = toggledCheck(b.source, i);
    if (next == null) return;
    haptic();
    final was = _bytes, path = widget.path!, out = _pack(_text.replaceRange(b.start, b.end, next));
    setState(() {
      _bytes = out;
      _read();
    });
    final disk = await readNativeFile(path);
    String? bad;
    if (disk != null && !_same(disk, was)) {
      _bytes = disk;
      bad = tr('The file had changed outside. Here it is as it is now.', 'El archivo había cambiado fuera. Aquí está como es ahora.');
    } else if (disk == null || !await writeFile(path, out)) {
      _bytes = was;
      bad = tr('Couldn\'t save the file', 'No se pudo guardar el archivo');
    }
    if (!mounted) return;
    widget.onBytes(_bytes);
    if (bad == null) return;
    setState(_read);
    toast(context, bad, bad: true);
  }

  static String _links(NoteBlock b) => rawBlock(b)
      ? b.source
      : b.source.replaceAllMapped(_wiki, (m) => m[1] == null || Vault.instance.byTitle(m[1]!.trim()) != null ? m[0]! : (m[2] ?? m[1]!).trim());

  @override
  Widget build(BuildContext context) {
    final locked = _can == false && _box.hasMatch(_text), top = locked ? 1 : 0;
    return NoteFeet(
      notes: footnotesOf(_text),
      child: SelectionArea(
        child: _Column(
          count: top + _blocks.length + (_cut ? 1 : 0),
          builder: (i) {
            if (i < top) return _ReadOnly(onVault: widget.onVault);
            if (i - top >= _blocks.length) return const CutNote();
            final b = _blocks[i - top];
            return Padding(
              key: ValueKey(i - top),
              padding: EdgeInsets.only(top: b.kind == BlockKind.heading && i > top ? Sp.lg : 0, bottom: b.kind == BlockKind.item ? 4 : Sp.md),
              child: b.kind == BlockKind.front ? NoteProps(b.source) : NoteMd(_links(b), raw: rawBlock(b), onCheck: _can == true ? (n) => _check(i - top, n) : null),
            );
          },
        ),
      ),
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({required this.count, required this.builder});
  final int count;
  final Widget Function(int i) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final pad = _room(context), side = max(0.0, (box.maxWidth - _page) / 2);
        return ListView.builder(
          padding: pad + EdgeInsets.symmetric(horizontal: side),
          itemCount: count,
          itemBuilder: (_, i) => builder(i),
        );
      });
}

class _ReadOnly extends StatelessWidget {
  const _ReadOnly({this.onVault});
  final VoidCallback? onVault;

  @override
  Widget build(BuildContext context) => SelectionContainer.disabled(
        child: Padding(
          padding: const EdgeInsets.only(bottom: Sp.xl),
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: Sp.sm, runSpacing: Sp.xs, children: [
            Icon(Ic.lock, size: 14, color: C.faint),
            Text(tr('Read only: the boxes can\'t be ticked here.', 'Solo lectura: aquí las casillas no se marcan.'), style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
            if (onVault != null)
              Padding(
                padding: EdgeInsets.only(left: MediaQuery.sizeOf(context).width < 600 ? 14 + Sp.sm - Sp.md : 0),
                child: Btn(tr('Send to the vault', 'Pasar a la bóveda'), dense: true, ghost: true, onTap: onVault),
              ),
          ]),
        ),
      );
}

class CutNote extends StatelessWidget {
  const CutNote({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.lg),
        child: Text(tr('The preview ends here: the file goes on.', 'La vista previa acaba aquí: el archivo sigue.'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
      );
}

class NoPreview extends StatelessWidget {
  const NoPreview({super.key, required this.name, this.path, this.onSave, required this.title, required this.body});
  final String name, title, body;
  final String? path;
  final VoidCallback? onSave;

  static String why(PeekFault f) => switch (f) {
        PeekFault.broken => tr('This file seems damaged', 'Este archivo parece dañado'),
        PeekFault.tooBig => tr('Too big to show here', 'Demasiado grande para verlo aquí'),
        PeekFault.locked => tr('It has a password', 'Tiene contraseña'),
        PeekFault.empty => tr('There\'s nothing to show inside', 'Dentro no hay nada que enseñar'),
      };

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Ic.file,
        title: title,
        subtitle: body,
        action: path != null && isDesktop
            ? Btn(tr('Open with its app', 'Abrir con su programa'), icon: Ic.appWindow, primary: true, onTap: () async {
                if (!await openExternal(path!) && context.mounted) toast(context, tr('No app could open it', 'Ningún programa ha podido abrirlo'), bad: true);
              })
            : onSave == null
                ? null
                : Btn(tr('Save a copy', 'Guardar una copia'), icon: Ic.download, primary: true, onTap: onSave),
      );
}

class FilePeek extends StatefulWidget {
  const FilePeek({super.key, required this.name, required this.bytes, this.path, this.onSave, required this.onOpen});
  final String name;
  final Uint8List bytes;
  final String? path;
  final VoidCallback? onSave;
  final void Function(String name, Uint8List bytes) onOpen;

  @override
  State<FilePeek> createState() => _FilePeekState();
}

class _FilePeekState extends State<FilePeek> {
  late final Future<Peek> _peek = compute(readPeek, (fileExt(widget.name), widget.bytes));
  int _sheet = 0;

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _peek,
        builder: (context, s) => switch (s.data) {
          null => s.hasError ? _none(PeekFault.broken) : const Center(child: BlockLoader.page()),
          PeekNone(:final why) => _none(why),
          PeekText(:final markdown) => MdFile(bytes: utf8.encode(markdown), onBytes: (_) {}),
          final PeekDoc d => SelectionArea(child: _Column(count: d.blocks.length + (d.cut ? 1 : 0), builder: (i) => i < d.blocks.length ? _Block(d.blocks[i], first: i == 0) : const CutNote())),
          final PeekSheets d => _sheets(d),
          final PeekZip d => _zip(d),
        },
      );

  Widget _none(PeekFault f) => NoPreview(
        name: widget.name,
        path: widget.path,
        onSave: widget.onSave,
        title: NoPreview.why(f),
        body: f == PeekFault.empty ? tr('It may have pictures or something only its app can show.', 'Puede llevar imágenes o algo que solo enseña su programa.') : tr('Its own app may manage to open it.', 'Quizá su programa sí consiga abrirlo.'),
      );

  Widget _sheets(PeekSheets d) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (d.sheets.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, Sp.xs),
            child: Row(children: [
              for (final (i, (n, _)) in d.sheets.indexed)
                Padding(padding: const EdgeInsets.only(right: 2), child: TabChip(n.isEmpty ? '${i + 1}' : n, on: i == _sheet, onTap: () => setState(() => _sheet = i))),
            ]),
          ),
        Expanded(child: CsvSheet(key: ValueKey(_sheet), rows: d.sheets[_sheet].$2)),
        if (d.cut) const CutNote(),
      ]);

  Widget _zip(PeekZip d) {
    final total = d.files.fold(0, (a, f) => a + f.$2);
    return _Column(
      count: d.files.length + 1 + (d.cut ? 1 : 0),
      builder: (i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: Sp.md, left: Sp.sm),
            child: Text('${d.files.length}${d.cut ? '+' : ''} ${d.files.length == 1 ? tr('file inside', 'archivo dentro') : tr('files inside', 'archivos dentro')} · ${fmtSize(total)}', style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
          );
        }
        if (i > d.files.length) return const CutNote();
        final (path, size) = d.files[i - 1];
        final cut = path.lastIndexOf('/') + 1;
        final (icon, tone) = fileKind(path);
        return Hover(
          onTap: () => _inside(path, size),
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
          builder: (_) => SizedBox(
            height: touchUI(context) ? 44 : 36,
            child: Row(children: [
              Icon(icon, size: 16, color: tone),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    if (cut > 0) TextSpan(text: path.substring(0, cut), style: TextStyle(color: C.faint)),
                    TextSpan(text: path.substring(cut)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Fs.sm, color: C.text, fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(width: Sp.md),
              Text(fmtSize(size), style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
        );
      },
    );
  }

  Future<void> _inside(String path, int size) async {
    if (size > 60 << 20) return toast(context, tr('Too big to open from here', 'Demasiado grande para abrirlo desde aquí'), bad: true);
    final b = await compute(_unzip, (widget.bytes, path));
    if (!mounted) return;
    b == null ? toast(context, tr('Couldn\'t open it: it may have a password', 'No se pudo abrir: puede tener contraseña'), bad: true) : widget.onOpen(fileName(path), b);
  }
}

Uint8List? _unzip((Uint8List, String) p) {
  try {
    for (final f in ZipDecoder().decodeBytes(p.$1).files) {
      if (f.isFile && f.name.replaceAll('\\', '/') == p.$2) return f.readBytes();
    }
  } catch (_) {}
  return null;
}

class _Block extends StatefulWidget {
  const _Block(this.b, {this.first = false});
  final DocBlock b;
  final bool first;

  @override
  State<_Block> createState() => _BlockState();
}

class _BlockState extends State<_Block> {
  late final _taps = [
    for (final s in widget.b.spans)
      if (s.href case final h? when RegExp(r'^(https?|mailto):', caseSensitive: false).hasMatch(h)) TapGestureRecognizer()..onTap = (() => openExternal(h)) else null,
  ];

  @override
  void dispose() {
    for (final t in _taps) {
      t?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.b, md = mdStyle(context);
    Widget words(TextStyle? st) => Text.rich(
          TextSpan(style: st, children: [
            for (final (i, s) in b.spans.indexed)
              TextSpan(
                text: s.text,
                recognizer: _taps[i],
                style: TextStyle(
                  fontWeight: s.bold ? FontWeight.w700 : null,
                  fontStyle: s.italic ? FontStyle.italic : null,
                  decoration: TextDecoration.combine([if (s.under) TextDecoration.underline, if (s.struck) TextDecoration.lineThrough]),
                ).merge(_taps[i] == null ? null : md.a),
              ),
          ]),
        );
    switch (b.kind) {
      case DocKind.title:
        return Padding(padding: const EdgeInsets.only(bottom: Sp.lg), child: words(md.h1?.copyWith(fontSize: Fs.x3, letterSpacing: -1, height: 1.2)));
      case DocKind.heading:
        return Padding(padding: EdgeInsets.only(top: widget.first ? 0 : Sp.md, bottom: Sp.sm), child: words(switch (b.level) { 1 => md.h1, 2 => md.h2, 3 => md.h3, _ => md.h4 }));
      case DocKind.text:
        return Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: words(md.p));
      case DocKind.item:
        return Padding(
          padding: EdgeInsets.only(left: Sp.xl * b.level.clamp(0, 6), bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ConstrainedBox(constraints: const BoxConstraints(minWidth: Sp.xl), child: Text(b.marker, style: md.p?.copyWith(color: C.muted, fontFeatures: const [FontFeature.tabularFigures()]))),
            const SizedBox(width: Sp.xs),
            Expanded(child: words(md.p)),
          ]),
        );
      case DocKind.slide:
        return Padding(
          padding: EdgeInsets.only(top: widget.first ? 0 : Sp.x2, bottom: Sp.md),
          child: Row(children: [
            Text('${tr('Slide', 'Diapositiva')} ${b.text}', style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w600)),
            const SizedBox(width: Sp.md),
            Expanded(child: Container(height: 1, color: C.line)),
          ]),
        );
      case DocKind.table:
        final cols = b.rows.fold(0, (a, r) => max(a, r.length));
        if (cols == 0) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: Sp.xs, bottom: Sp.lg),
          child: LayoutBuilder(builder: (context, box) {
            final wide = max(box.maxWidth, cols * 120.0);
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: wide,
                child: Table(border: TableBorder(horizontalInside: BorderSide(color: C.line)), children: [
                  for (final (i, r) in b.rows.indexed)
                    TableRow(children: [
                      for (var c = 0; c < cols; c++)
                        Padding(padding: const EdgeInsets.fromLTRB(0, 9, Sp.lg, 9), child: Text(c < r.length ? r[c] : '', style: (i == 0 && b.rows.length > 1 ? md.tableHead : md.p?.copyWith(fontSize: Fs.md, height: 1.45)))),
                    ]),
                ]),
              ),
            );
          }),
        );
    }
  }
}

class PictureFile extends StatefulWidget {
  const PictureFile({super.key, required this.name, required this.bytes, required this.zoom, required this.onBroken});
  final String name;
  final Uint8List bytes;
  final TransformationController zoom;
  final WidgetBuilder onBroken;

  @override
  State<PictureFile> createState() => _PictureFileState();
}

class _PictureFileState extends State<PictureFile> {
  late final Future<Uint8List?> _png = rareImages.contains(fileExt(widget.name)) ? compute(_toPng, widget.bytes) : Future.value(widget.bytes);
  late final int? _wide = () {
    final s = imageSize(widget.bytes);
    if (s == null || s.$1 * s.$2 < 40000000) return null;
    return (s.$1 * sqrt(24000000 / (s.$1 * s.$2))).round();
  }();

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _png,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: BlockLoader.page());
          final b = s.data;
          if (b == null) return widget.onBroken(context);
          return InteractiveViewer(
            transformationController: widget.zoom,
            minScale: .2,
            maxScale: 8,
            boundaryMargin: const EdgeInsets.all(400),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.x3 + Sp.xl),
                child: Image.memory(b, cacheWidth: _wide, filterQuality: FilterQuality.medium, errorBuilder: (c, _, _) => widget.onBroken(c)),
              ),
            ),
          );
        },
      );
}

Uint8List? _toPng(Uint8List b) {
  try {
    final i = img.decodeImage(b);
    return i == null ? null : img.encodePng(i);
  } catch (_) {
    return null;
  }
}

class SoundFile extends StatefulWidget {
  const SoundFile({super.key, required this.name, required this.bytes, this.path, required this.onBroken});
  final String name;
  final Uint8List bytes;
  final String? path;
  final WidgetBuilder onBroken;

  @override
  State<SoundFile> createState() => _SoundFileState();
}

class _SoundFileState extends State<SoundFile> {
  AudioPlayer? _p;
  final _subs = <StreamSubscription<dynamic>>[];
  String? _temp;
  Duration _pos = Duration.zero, _len = Duration.zero;
  double? _drag;
  double _rate = 1;
  bool _on = false, _bad = false, _busy = false;

  Future<AudioPlayer?> _ready() async {
    if (_p != null) return _p;
    final path = kIsWeb ? null : (widget.path ?? (_temp = await tempFile(widget.name, widget.bytes)));
    if (path == null || !mounted) return null;
    final p = AudioPlayer();
    _subs
      ..add(p.onPositionChanged.listen((d) => mounted ? setState(() => _pos = d) : null))
      ..add(p.onDurationChanged.listen((d) => mounted && d > Duration.zero ? setState(() => _len = d) : null))
      ..add(p.onPlayerStateChanged.listen((s) => mounted ? setState(() => _on = s == PlayerState.playing) : null))
      ..add(p.onPlayerComplete.listen((_) => mounted ? setState(() => _pos = Duration.zero) : null))
      ..add(p.eventStream.listen((_) {}, onError: (_) => mounted ? setState(() => _bad = true) : null));
    await p.setReleaseMode(ReleaseMode.stop);
    await p.setSourceDeviceFile(path).timeout(const Duration(seconds: 12));
    return _p = p;
  }

  Future<void> _do(Future<void> Function(AudioPlayer p) f) async {
    if (_busy) return;
    _busy = true;
    try {
      final p = await _ready();
      p == null ? _fail() : await f(p);
    } catch (_) {
      _fail();
    }
    _busy = false;
  }

  void _fail() {
    if (mounted) setState(() => _bad = true);
  }

  Future<void> _toggle() => _do((p) async {
        if (_on) return p.pause();
        await p.setPlaybackRate(_rate);
        await p.resume();
      });

  Future<void> _seek(double f) => _do((p) async {
        if (_len == Duration.zero) return;
        final to = _len * f.clamp(0.0, 1.0);
        setState(() => _pos = to);
        await p.seek(to);
      });

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    final t = _temp, p = _p;
    unawaited(() async {
      try {
        await p?.dispose();
      } catch (_) {}
      if (t != null) dropTemp(t);
    }());
    super.dispose();
  }

  static String _clock(Duration d) => '${d.inHours > 0 ? '${d.inHours}:${'${d.inMinutes % 60}'.padLeft(2, '0')}' : d.inMinutes}:${'${d.inSeconds % 60}'.padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (_bad) return widget.onBroken(context);
    final at = _drag ?? (_len == Duration.zero ? 0.0 : (_pos.inMilliseconds / _len.inMilliseconds).clamp(0.0, 1.0)), small = TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()]);
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        margin: const EdgeInsets.all(Sp.lg),
        padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.md),
        decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            IconBtn(_on ? IcF.pause : IcF.play, size: 44, iconSize: 20, color: C.onPrimary, fill: C.primary, tip: _on ? tr('Pause', 'Pausar') : tr('Play', 'Reproducir'), onTap: _toggle),
            const SizedBox(width: Sp.md),
            Expanded(child: Text(widget.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, color: C.text, fontWeight: FontWeight.w600, height: 1.35))),
            const SizedBox(width: Sp.sm),
            Btn('${_rate == _rate.roundToDouble() ? _rate.round() : _rate}x', dense: true, ghost: true, onTap: () {
              setState(() => _rate = switch (_rate) { 1 => 1.5, 1.5 => 2, 2 => .5, _ => 1 });
              if (_p != null && _on) _do((p) => p.setPlaybackRate(_rate));
            }),
          ]),
          const SizedBox(height: Sp.sm),
          Row(children: [
            SizedBox(width: 48, child: Text(_clock(_drag == null ? _pos : _len * _drag!), style: small)),
            Expanded(
              child: SliderTheme(
                data: SliderThemeData(trackHeight: 4, activeTrackColor: C.primary, inactiveTrackColor: C.line, thumbColor: C.primary, overlayShape: SliderComponentShape.noOverlay, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6, elevation: 0, pressedElevation: 0)),
                child: Slider(
                  value: at,
                  onChanged: _len == Duration.zero ? null : (v) => setState(() => _drag = v),
                  onChangeEnd: (v) {
                    _seek(v);
                    setState(() => _drag = null);
                  },
                ),
              ),
            ),
            SizedBox(width: 48, child: Text(_len == Duration.zero ? '' : _clock(_len), textAlign: TextAlign.end, style: small)),
          ]),
        ]),
      ),
    );
  }
}
