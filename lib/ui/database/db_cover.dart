import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../dots.dart' show pigment;
import '../files/file_face.dart';
import '../files/files_view.dart' show openBytes;
import '../kit.dart';
import '../photo_frame.dart';
import '../stats/brush.dart';
import '../tiqo/tiqo_files.dart' show pastedImage;
import 'db_cells.dart';
import 'db_file.dart';

const _side = 1100;

@visibleForTesting
(Uint8List, int, int, int)? coverBytes(Uint8List raw) {
  try {
    final x = img.decodeImage(raw);
    if (x == null) return null;
    final flat = img.bakeOrientation(x);
    final small = max(flat.width, flat.height) <= _side
        ? flat
        : img.copyResize(flat, width: flat.width >= flat.height ? _side : null, height: flat.height > flat.width ? _side : null, interpolation: img.Interpolation.average);
    final dot = img.copyResize(small, width: 1, height: 1, interpolation: img.Interpolation.average).getPixel(0, 0);
    int byte(num v) => (v / dot.maxChannelValue * 255).round().clamp(0, 255);
    final tone = 0xFF000000 | byte(dot.r) << 16 | byte(dot.g) << 8 | byte(dot.b);
    return (small.hasAlpha ? img.encodePng(small) : img.encodeJpg(small, quality: 86), small.width, small.height, tone);
  } catch (_) {
    return null;
  }
}

Future<Map<String, Object?>?> keepImage(String name, Uint8List raw) async {
  final got = await compute(coverBytes, raw);
  if (got == null) return null;
  final k = 'dbfile:${dbId()}';
  Vault.instance.setBlob(k, base64Encode(got.$1));
  return {...fileCell(name, size: got.$1.length, blob: k), 'w': got.$2, 'h': got.$3, 'tone': got.$4};
}

void _letGo(Object? v) {
  final k = v is Map ? v['blob'] as String? : null;
  if (k == null) return;
  Timer(const Duration(seconds: 25), () {
    final used = Vault.instance.dbs.values.any((d) => d.rows.any((r) => r.cells.values.any((c) => c is Map && c['blob'] == k)));
    if (used) return;
    Vault.instance.setBlob(k, null);
    if (Vault.instance.blob('frame:$k') != null) Vault.instance.setBlob('frame:$k', null);
  });
}

void setCover(BuildContext context, Database db, DbRow r, DbProp p, Map<String, Object?>? v) {
  final old = r.cells[p.id];
  void put(Object? x) {
    x == null ? r.cells.remove(p.id) : r.cells[p.id] = x;
    saveDb(db, r);
  }

  put(v);
  if (old == null) return;
  _letGo(old);
  toast(context, v == null ? tr('Image removed', 'Imagen quitada') : tr('Image changed', 'Imagen cambiada'), onUndo: () => put(old));
}

Future<Map<String, Object?>?> _pick(BuildContext context) async {
  try {
    final f = (await FilePicker.platform.pickFiles(type: FileType.image, withData: true))?.files.single;
    if (f?.bytes == null) return null;
    final v = await keepImage(f!.name, f.bytes!);
    if (v == null && context.mounted) _unread(context);
    return v;
  } catch (_) {
    if (context.mounted) _unread(context);
    return null;
  }
}

void _unread(BuildContext context) => toast(context, tr('That image can\'t be read. Try a JPG or a PNG.', 'Esa imagen no se puede leer. Prueba con un JPG o un PNG.'), bad: true);

Future<bool> pasteCover(BuildContext context, Database db, DbRow r, DbProp p, {bool quiet = false}) async {
  final f = await pastedImage();
  final v = f?.bytes == null ? null : await keepImage(f!.name, f.bytes!);
  if (!context.mounted) return false;
  if (v == null) {
    if (!quiet) toast(context, tr('There is no copied image', 'No hay ninguna imagen copiada'), bad: true);
    return false;
  }
  setCover(context, db, r, p, v);
  return true;
}

Future<void> coverMenu(BuildContext context, Database db, DbRow r, DbProp p, Offset at, {bool place = false}) async {
  final v = r.cells[p.id], has = v is Map, kept = has ? v['blob'] as String? : null;
  if (!has && !isDesktop) {
    final f = await _pick(context);
    if (f != null && context.mounted) setCover(context, db, r, p, f);
    return;
  }
  final how = await menuAt<String>(context, at, [
    if (has) MenuOpt('see', tr('See it whole', 'Verla entera'), icon: Ic.maximize2),
    MenuOpt('pick', has ? tr('Choose another…', 'Elegir otra…') : tr('Choose an image…', 'Elegir una imagen…'), icon: Ic.imagePlus),
    if (place && kept != null) MenuOpt('place', tr('Reposition', 'Recolocar'), icon: Ic.gallery),
    if (isDesktop) MenuOpt('paste', tr('Paste the copied one', 'Pegar la copiada'), icon: Ic.clipboard),
    if (has) MenuOpt('clear', tr('Remove', 'Quitar'), icon: Ic.x, divider: true),
  ], title: p.name, sub: has || !isDesktop ? null : tr('You can also drop it on the card', 'También puedes soltarla en la ficha'));
  if (how == null || !context.mounted) return;
  switch (how) {
    case 'see':
      final b = keptBytes(v);
      if (b != null) return openBytes(context, '${(v! as Map)['name'] ?? 'x.jpg'}', b);
      await openDbFile(context, v);
    case 'place':
      final b = keptBytes(v);
      if (b == null) return;
      await placePhoto(context, id: kept!, image: MemoryImage(b), from: coverFrame(kept), onDone: (f) {
        PhotoFrame.save(kept, f);
        saveDb(db, r);
      });
    case 'paste':
      await pasteCover(context, db, r, p);
    case 'clear':
      setCover(context, db, r, p, null);
    default:
      final f = await _pick(context);
      if (f != null && context.mounted) setCover(context, db, r, p, f);
  }
}

double? coverRatio(Object? v) {
  if (v is! Map || v['w'] is! num || v['h'] is! num || (v['h'] as num) <= 0) return null;
  return ((v['w'] as num) / (v['h'] as num)).clamp(.6, 1.9);
}

PhotoFrame coverFrame(String id) {
  final f = PhotoFrame.of(id);
  return f.isCenter ? const PhotoFrame(0, -.35) : f;
}

int _step(double wide) => const [128, 384, 768].where((s) => s >= wide).firstOrNull ?? _side;

class CoverFace extends StatelessWidget {
  const CoverFace({super.key, required this.value, required this.tone, this.seed = 0, this.main = false, this.radius = R.sm});
  final Object? value;
  final Color tone;
  final int seed;

  final bool main;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final v = value;
    if (v is Map) {
      final b = keptBytes(v), id = v['blob'];
      if (b != null && id is String && isImageName('${v['name']}')) {
        return LayoutBuilder(builder: (context, c) {
          final wide = max(c.maxWidth, c.maxHeight.isFinite ? c.maxHeight * .7 : 0) * MediaQuery.devicePixelRatioOf(context) * coverFrame(id).zoom * 1.3;
          return FramedPhoto(id: id, image: ResizeImage.resizeIfNeeded(_step(wide), null, MemoryImage(b)), frame: coverFrame(id), banner: main, radius: radius, meanwhile: v['tone'] is int ? Color(v['tone'] as int) : pigment(tone));
        });
      }
      if (v['path'] is String && !kIsWeb) return FileFace(name: '${v['name'] ?? ''}', path: v['path'] as String);
    }
    return _Bare(tone, seed);
  }
}

class _Bare extends StatelessWidget {
  const _Bare(this.tone, this.seed);
  final Color tone;
  final int seed;

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _BarePainter(pigment(tone), seed % 3, C.light)));
}

class _BarePainter extends CustomPainter {
  const _BarePainter(this.tone, this.seed, this.light);
  final Color tone;
  final int seed;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) => paintStrokes(canvas, size, tone, seed, 40 + seed);

  @override
  bool shouldRepaint(_BarePainter o) => o.tone != tone || o.seed != seed || o.light != light;
}

int coverSeed(DbRow r) => r.id.codeUnits.fold(0, (a, c) => a + c);

class CoverDrop extends StatefulWidget {
  const CoverDrop({super.key, required this.db, required this.view, required this.child, this.onNew});
  final Database db;
  final DbView view;
  final Widget child;
  final ValueChanged<DbRow>? onNew;

  static CoverDropState? of(BuildContext context) => context.getInheritedWidgetOfExactType<_DropScope>()?.state;

  @override
  State<CoverDrop> createState() => CoverDropState();
}

class CoverDropState extends State<CoverDrop> {
  final _spots = <String, _CoverSpotState>{};
  bool _over = false;
  String? _on;

  String? _at(Offset global) {
    for (final e in _spots.entries) {
      final b = e.value.context.findRenderObject();
      if (b is RenderBox && b.attached && b.hasSize && (Offset.zero & b.size).contains(b.globalToLocal(global))) return e.key;
    }
    return null;
  }

  bool get _covered => !(ModalRoute.of(context)?.isCurrent ?? true);

  void _hover(Offset global) {
    if (_covered) return;
    final on = _at(global);
    if (_over && on == _on) return;
    final was = _on;
    setState(() {
      _over = true;
      _on = on;
    });
    _spots[was]?.lit(false);
    _spots[on]?.lit(true);
  }

  void _leave() {
    _spots[_on]?.lit(false);
    setState(() {
      _over = false;
      _on = null;
    });
  }

  Future<void> _take(Offset global, List<DropItem> files) async {
    final on = _at(global);
    _leave();
    if (_covered) return;
    await drop(on, [for (final f in files) (f.name.isEmpty ? f.path.split(RegExp(r'[\\/]')).last : f.name, await f.readAsBytes())]);
  }

  @visibleForTesting
  Future<void> drop(String? on, List<(String, Uint8List)> files) async {
    final db = widget.db;
    var p = db.coverOf(widget.view) ?? db.firstImage;
    var bad = 0;
    var target = on == null ? null : db.row(on);
    for (final (name, bytes) in files) {
      final v = isImageName(name) ? await keepImage(name, bytes) : null;
      if (!mounted) return;
      if (v == null) {
        bad++;
        continue;
      }
      p ??= db.addProp(PropType.image, name: tr('Cover', 'Portada'));
      if (target != null) {
        setCover(context, db, target, p, v);
        target = null;
        continue;
      }
      final r = db.addRow(cells: {db.titleProp.id: coverTitle(name), p.id: v});
      widget.onNew?.call(r);
      saveDb(db, r);
    }
    if (bad > 0 && mounted) _unread(context);
  }

  @override
  Widget build(BuildContext context) {
    final body = _DropScope(state: this, child: widget.child);
    if (!isDesktop) return body;
    return DropTarget(
      onDragEntered: (d) => _hover(d.globalPosition),
      onDragUpdated: (d) => _hover(d.globalPosition),
      onDragExited: (_) => _leave(),
      onDragDone: (d) => _take(d.globalPosition, d.files),
      child: Stack(children: [
        Positioned.fill(child: body),
        Positioned(
          left: 0,
          right: 0,
          bottom: Sp.xl,
          child: IgnorePointer(
            child: Center(
              child: AnimatedOpacity(
                duration: Mo.base,
                opacity: _over ? 1 : 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.sm + 2),
                  decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.pill), border: Border.all(color: C.line), boxShadow: Sh.float),
                  child: Text(_on == null ? tr('Drop it for a new card', 'Suéltala y será una ficha nueva') : tr('Drop it and it will be its cover', 'Suéltala y será su portada'),
                      style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text)),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

@visibleForTesting
String coverTitle(String file) {
  final t = file.replaceFirst(RegExp(r'\.[A-Za-z0-9]+$'), '').replaceAll(RegExp(r'[_\-]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.isEmpty ? tr('Untitled', 'Sin título') : t[0].toUpperCase() + t.substring(1);
}

class _DropScope extends InheritedWidget {
  const _DropScope({required this.state, required super.child});
  final CoverDropState state;

  @override
  bool updateShouldNotify(_DropScope o) => false;
}

class CoverSpot extends StatefulWidget {
  const CoverSpot({super.key, required this.row, required this.child, this.r = R.md});
  final DbRow row;
  final Widget child;
  final double r;

  @override
  State<CoverSpot> createState() => _CoverSpotState();
}

class _CoverSpotState extends State<CoverSpot> {
  CoverDropState? _home;
  bool _lit = false;

  void lit(bool v) {
    if (mounted) setState(() => _lit = v);
  }

  @override
  void initState() {
    super.initState();
    _home = CoverDrop.of(context);
    _home?._spots[widget.row.id] = this;
  }

  @override
  void didUpdateWidget(CoverSpot old) {
    super.didUpdateWidget(old);
    if (old.row.id == widget.row.id) return;
    if (_home?._spots[old.row.id] == this) _home?._spots.remove(old.row.id);
    _home?._spots[widget.row.id] = this;
  }

  @override
  void dispose() {
    if (_home?._spots[widget.row.id] == this) _home?._spots.remove(widget.row.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _home == null || !isDesktop
      ? widget.child
      : AnimatedContainer(
          duration: Mo.fast,
          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(widget.r), border: Border.all(color: _lit ? C.text2 : C.text2.withValues(alpha: 0), width: 2)),
          child: widget.child,
        );
}
