import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show FontFeature, PointMode;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/back_layer.dart';
import '../../app/nav.dart';
import '../../app/nav_place.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../data/vault.dart';
import '../common.dart';
import '../../mobile/m_kit.dart' show M, MPress, MRound, MenuDots;
import '../../mobile/m_sheet.dart' show showMActions, MAction;
import '../empty.dart';
import '../notes/md_blocks.dart';
import '../kit.dart';
import '../notes/notes_view.dart' show mdStyle, NoteNav;
import '../library/book_blocks.dart' show BookBlock;
import '../library/book_editor.dart' show editBook;
import '../library/book_links.dart' show bookFence, fencedBook, pickBook;
import '../files/file_kind.dart' show fileKind;
import 'live_card.dart';
import 'live_data.dart';
import 'live_picker.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' show PdfDocument;
import '../../logic/canvas_import.dart';
import '../../logic/note_gaps.dart';
import '../../logic/tiqo_context.dart';
import '../ai/ask_tiqo.dart';
import '../ai/tiqo_views.dart';
import '../color_picker.dart';
import '../dots.dart' show pigment;
import '../today/day_strip.dart' show nowColor;
import '../notes/note_md.dart' show CheckMark;
import '../../app/lang.dart';

abstract final class BoardNav {
  static String? open;
}

const _presets = <String, Color>{'1': Dk.red, '2': Dk.sand, '3': Dk.amber, '4': Dk.green, '5': Dk.teal, '6': Dk.violet};

Color? _color(Object? v) => switch (_rawColor(v)) { final c? => pigment(c), _ => null };

Color? _rawColor(Object? v) {
  if (v is! String || v.isEmpty) return null;
  if (_presets.containsKey(v)) return _presets[v];
  final h = v.replaceAll('#', '');
  final n = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
  return n == null ? null : Color(n);
}

Color? _edgeColor(Object? v) => _color(v);

String _id() {
  final r = Random();
  return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
}

String _wiki(String t) => t.replaceAllMapped(RegExp(r'\[\[([^\]|]+)(\|([^\]]+))?\]\]'), (m) => '[${m[3] ?? m[1]}](tiqo:${Uri.encodeComponent(m[1]!)})');

final _pair = RegExp(r'^(?!\s*[|`])(.+?)\s*::\s*(\S.*)$', multiLine: true);

String _asked(String t) => t.replaceAllMapped(_pair, (m) => '**${m[1]!.trim()}**  \n${m[2]!.trim()}\n');

Widget _check(bool on) => Padding(padding: const EdgeInsets.only(right: 9, top: 3), child: CheckMark(on));

const _imgExt = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};
bool _isImage(String f) => _imgExt.contains(f.split('.').last.toLowerCase());

class BoardView extends StatefulWidget {
  const BoardView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> with OpensInside {
  @override
  Dest get section => Dest.board;

  @override
  String? takeAsked() {
    final id = BoardNav.open;
    BoardNav.open = null;
    return id;
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final b = inside == null ? null : v.boards[inside];
    return AnimatedSwitcher(
      duration: Mo.page,
      child: b != null
          ? OpenZoom(
              key: ValueKey(b.id),
              child: BackLayer(
                onBack: closeInside,
                child: BoardEditor(board: b, onBack: closeInside),
              ),
            )
          : _Gallery(key: const ValueKey('gallery'), onMenu: widget.onMenu, onOpen: openInside),
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({super.key, this.onMenu, required this.onOpen});
  final VoidCallback? onMenu;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final side = pageSide(context);
    final items = v.boards.values.toList()..sort((a, b) => a.pinned != b.pinned ? (a.pinned ? -1 : 1) : b.updated.compareTo(a.updated));
    void create() => onOpen(v.newBoard().id);
    void start(String title, Map<String, dynamic> canvas) {
      final b = v.newBoard(title: title)..canvas = canvas;
      v.saveBoard(b);
      onOpen(b.id);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FabClaim(onTap: create),
        PageHead(
          title: tr('Canvas', 'Tablero'),
          phoneSub: items.isEmpty ? tr('Free-form idea board', 'Tablero libre de ideas') : null,
          sub: items.isEmpty ? tr('Cards, notes and images connected on a free-form board', 'Tarjetas, notas e imágenes unidas en un tablero libre') : '${items.length} ${items.length == 1 ? tr('board', 'tablero') : tr('boards', 'tableros')}',
          onMenu: onMenu,
          actions: [
            IconBtn(Ic.upload, tip: tr('Import .canvas', 'Importar .canvas'), onTap: () async {
              final b = await importCanvas(context);
              if (b != null) onOpen(b.id);
            }),
          ],
        ),
        Expanded(
          child: items.isEmpty
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: EmptyHero(
                  icon: Ic.board,
                  title: tr('Think big', 'Piensa en grande'),
                  body: tr('Notes, tasks, images and links on an infinite board.', 'Notas, tareas, imágenes y enlaces en un tablero infinito.'),
                  action: tr('New board', 'Nuevo tablero'),
                  onAction: create,
                )),
                Padding(padding: EdgeInsets.fromLTRB(side, 0, side, touchUI(context) ? 120 : Sp.x2), child: BoardShelf(onStart: start)),
              ])
              : EdgeFade(
                  child: CustomScrollView(slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(side, 0, side, 0),
                      sliver: SliverGrid.builder(
                  // Por ancho máximo también en táctil: en un móvil salen dos columnas, en una tableta las que quepan,
                  // y un solo tablero no ocupa media pantalla.
                  gridDelegate: touchUI(context) && MediaQuery.sizeOf(context).width < 600
                      ? const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .92)
                      : const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 340, mainAxisSpacing: Sp.lg, crossAxisSpacing: Sp.lg, childAspectRatio: 1.12),
                  itemCount: items.length + (!touchUI(context) || items.length.isOdd ? 1 : 0),
                  itemBuilder: (context, j) {
                    final i = j == items.length ? 0 : j + 1;
                    return i == 0
                        ? NewTile(label: tr('New board', 'Nuevo tablero'), sub: touchUI(context) ? tr('Double-tap inside to write', 'Toca dos veces dentro para escribir') : tr('Double-click inside to write', 'Doble clic dentro para escribir'), onTap: create)
                        : Entrance(
                            delay: Duration(milliseconds: min(i, 8) * 30),
                            child: _BoardCard(board: items[i - 1], onTap: () => onOpen(items[i - 1].id)),
                          );
                  },
                ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(side, Sp.x2, side, touchUI(context) ? 120 : Sp.x2),
                      sliver: SliverToBoxAdapter(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: Sp.md),
                            child: Text(tr('Ready to use', 'Listos para usar'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
                          ),
                          BoardShelf(onStart: start),
                        ]),
                      ),
                    ),
                  ]),
                ),
        ),
      ],
    );
  }
}

String? Function(String) canvasFiles(String? canvasPath) => (rel) {
      if (canvasPath == null) return null;
      try {
        final home = File(canvasPath).absolute.parent;
        final roots = [home];
        for (var d = home; d.parent.path != d.path; d = d.parent) {
          if (Directory('${d.path}/.obsidian').existsSync()) {
            roots.add(d);
            break;
          }
        }
        for (final d in roots) {
          final f = File('${d.path}/$rel');
          if (!f.existsSync()) continue;
          final real = f.resolveSymbolicLinksSync(), base = d.resolveSymbolicLinksSync();
          if (real.startsWith('$base${Platform.pathSeparator}')) return real;
        }
      } catch (_) {}
      return null;
    };

Future<Board?> importCanvas(BuildContext context) async {
  FilePickerResult? r;
  try {
    r = await FilePicker.platform.pickFiles(withData: true);
  } catch (_) {}
  final f = r?.files.firstOrNull, bytes = f?.bytes;
  if (f == null || bytes == null) return null;
  final canvas = f.name.toLowerCase().endsWith('.canvas') || f.name.toLowerCase().endsWith('.json') ? parseCanvas(bytes, resolve: canvasFiles(f.path)) : null;
  if (canvas == null) {
    if (context.mounted) toast(context, tr('That file isn\'t a canvas', 'Ese archivo no es un lienzo'), bad: true);
    return null;
  }
  final v = Vault.instance;
  final name = f.name.replaceAll(RegExp(r'\.(canvas|json)$', caseSensitive: false), '').trim();
  final b = v.newBoard(title: name.isEmpty ? null : name)..canvas = canvas;
  v.saveBoard(b);
  if (context.mounted) toast(context, tr('Canvas imported', 'Tablero importado'));
  return b;
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.board, required this.onTap});
  final Board board;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = board.nodes.length;
    Future<void> menu() async {
      final box = context.findRenderObject() as RenderBox;
      final r = await menuAt<String>(context, box.localToGlobal(box.size.center(Offset.zero)), [
        MenuOpt('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi),
        MenuOpt('pin', board.pinned ? tr('Unpin', 'Desfijar') : tr('Pin', 'Fijar'), icon: board.pinned ? IcF.pin : Ic.pin),
        MenuOpt('del', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
      ]);
      if (r == 'ask' && context.mounted) {
        await askTiqo(context, view: boardView(board));
      } else if (r == 'pin') {
        board.pinned = !board.pinned;
        Vault.instance.saveBoard(board);
      } else if (r == 'del' && context.mounted) {
        Vault.instance.deleteBoard(board);
        toast(context, tr('Canvas deleted', 'Tablero borrado'), onUndo: () => Vault.instance.restoreBoard(board));
      }
    }

    return Hover(
      onTap: onTap,
      onSecondaryTap: menu,
      onLongPress: () {
        HapticFeedback.mediumImpact();
        menu();
      },
      r: R.lg,
      color: C.s3,
      hoverColor: C.hover,
      scale: .98,
      depth: true,
      padding: const EdgeInsets.all(Sp.sm),
      builder: (h) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(R.md - 2),
              child: CustomPaint(painter: BoardPreview(board.nodes, board.edges), child: const SizedBox.expand()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs + 2, Sp.md, Sp.xs, Sp.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (board.pinned)
                      Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(IcF.pin, size: 12, color: C.text2),
                      ),
                    Expanded(
                      child: Text(
                        board.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '$n ${n == 1 ? tr('card', 'tarjeta') : tr('cards', 'tarjetas')} · ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(board.updated)}',
                  style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BoardPreview extends CustomPainter {
  BoardPreview(this.nodes, this.edges);
  final List<Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> edges;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = C.light ? C.s6 : C.bg);
    final dots = <Offset>[];
    for (var x = 7.0; x < size.width; x += 12) {
      for (var y = 7.0; y < size.height; y += 12) {
        dots.add(Offset(x, y));
      }
    }
    canvas.drawPoints(
      PointMode.points,
      dots,
      Paint()
        ..color = C.light ? C.picked : C.s7
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
    if (nodes.isEmpty) return;
    var b = _rectOf(nodes.first);
    for (final n in nodes) {
      b = b.expandToInclude(_rectOf(n));
    }
    final s = min((size.width - 28) / max(b.width, 1), (size.height - 28) / max(b.height, 1)).clamp(.02, .6);
    final o = Offset((size.width - b.width * s) / 2, (size.height - b.height * s) / 2) - b.topLeft * s;
    Rect map(Rect r) => Rect.fromLTWH(r.left * s + o.dx, r.top * s + o.dy, r.width * s, r.height * s);
    final byId = {for (final n in nodes) n['id']: n};
    // Uniones en curva suave, como en el tablero de verdad.
    final line = Paint()
      ..color = C.dim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final e in edges) {
      final a = byId[e['fromNode']], z = byId[e['toNode']];
      if (a == null || z == null) continue;
      final p0 = map(_rectOf(a)).center, p1 = map(_rectOf(z)).center;
      final mx = (p0.dx + p1.dx) / 2;
      canvas.drawPath(Path()..moveTo(p0.dx, p0.dy)..cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy), line);
    }
    final ink = Paint();
    for (final n in nodes.where((n) => n['type'] == 'group')) {
      final r = RRect.fromRectAndRadius(map(_rectOf(n)), const Radius.circular(5));
      final c = _color(n['color']) ?? C.muted;
      canvas.drawRRect(r, Paint()..color = C.vivid(c).withValues(alpha: C.light ? .12 : .06));
      canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = c.withValues(alpha: .28));
    }
    for (final n in nodes.where((n) => n['type'] != 'group')) {
      final rect = map(_rectOf(n));
      final r = RRect.fromRectAndRadius(rect, Radius.circular(min(5.0, rect.shortestSide / 4)));
      final c = _color(n['color']);
      if (LiveRef.of(n) case final live?) {
        canvas.drawRRect(r, ink..color = C.light ? C.s4 : C.s6);
        paintLive(canvas, rect, live);
        continue;
      }
      // Tarjeta: color propio si lo tiene (como notas adhesivas), si no gris claro; y unas líneas que sugieren texto.
      canvas.drawRRect(r, ink..color = c == null ? (C.light ? C.s4 : C.s7) : Color.lerp(C.vivid(c), C.light ? C.s4 : C.bg, C.light ? .55 : .25)!);
      final lines = rect.height > 22 ? 3 : (rect.height > 12 ? 1 : 0);
      final tone = c == null ? C.ghost : (C.light ? c.withValues(alpha: .55) : Color.lerp(c, C.bg, .6)!);
      for (var k = 0; k < lines; k++) {
        final y = rect.top + 6 + k * 5.0;
        if (y + 2 > rect.bottom - 3) break;
        final w = (rect.width - 12) * (k == 0 ? .7 : (k == 1 ? .9 : .5));
        if (w < 4) break;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.left + 6, y, w, 2), const Radius.circular(1)), ink..color = tone);
      }
    }
  }

  @override
  bool shouldRepaint(BoardPreview o) => true;
}

Rect _rectOf(Map n) => Rect.fromLTWH((n['x'] as num).toDouble(), (n['y'] as num).toDouble(), (n['width'] as num).toDouble(), (n['height'] as num).toDouble());

const double _o = 100000;

const double _hit = 12;

class BoardEditor extends StatefulWidget {
  const BoardEditor({super.key, required this.board, required this.onBack});
  final Board board;
  final VoidCallback onBack;

  @override
  State<BoardEditor> createState() => _BoardEditorState();
}

class _BoardEditorState extends State<BoardEditor> with SingleTickerProviderStateMixin {
  late final AnimationController _cam;
  Set<String> _moving = {};

  bool _shift = false;
  VoidCallback? _camStep;

  void _glide(double zoom, Offset pan) {
    _halt();
    if (reduceMotion || _exporting) {
      setState(() {
        _zoom = zoom;
        _pan = pan;
      });
      return;
    }
    final z0 = _zoom, c0 = _center, half = Offset(_view.width / 2, _view.height / 2), c1 = (half - pan) / zoom;
    _camStep = () => setState(() {
          final t = Mo.settle.transform(_cam.value);
          _zoom = z0 * pow(zoom / z0, t);
          _pan = half - Offset.lerp(c0, c1, t)! * _zoom;
        });
    _cam
      ..addListener(_camStep!)
      ..forward(from: 0);
  }

  void _halt() {
    _cam.stop();
    if (_camStep != null) _cam.removeListener(_camStep!);
    _camStep = null;
  }

  void _stepZoom(double by) {
    final z = (_zoom * by).clamp(.15, 2.5), half = Offset(_view.width / 2, _view.height / 2);
    _glide(z, half - _center * z);
  }

  Offset _raw = Offset.zero, _given = Offset.zero;
  final _guides = <(Offset, Offset)>[];

  Offset _snapTo(Set<String> moving, Offset raw) {
    _guides.clear();
    if (HardwareKeyboard.instance.isAltPressed) return raw;
    final mine = _nodes.where((n) => moving.contains(n['id'])).map(_rectOf);
    if (mine.isEmpty) return raw;
    final box = mine.reduce((a, b) => a.expandToInclude(b)).shift(raw - _given);
    final view = Rect.fromPoints(_toScene(Offset.zero), _toScene(Offset(_view.width, _view.height)));
    final others = [for (final n in _nodes) if (!moving.contains(n['id']) && n['type'] != 'group' && _rectOf(n).overlaps(view)) _rectOf(n)];
    final near = 6 / _zoom;
    (double, double, Rect)? bx, by;
    for (final o in others) {
      for (final a in [box.left, box.center.dx, box.right]) {
        for (final b in [o.left, o.center.dx, o.right]) {
          if ((b - a).abs() < (bx?.$1.abs() ?? near)) bx = (b - a, b, o);
        }
      }
      for (final a in [box.top, box.center.dy, box.bottom]) {
        for (final b in [o.top, o.center.dy, o.bottom]) {
          if ((b - a).abs() < (by?.$1.abs() ?? near)) by = (b - a, b, o);
        }
      }
    }
    final d = Offset(bx?.$1 ?? 0, by?.$1 ?? 0), at = box.shift(d);
    if (bx case (_, final x, final o)) _guides.add((Offset(x, min(at.top, o.top)), Offset(x, max(at.bottom, o.bottom))));
    if (by case (_, final y, final o)) _guides.add((Offset(min(at.left, o.left), y), Offset(max(at.right, o.right), y)));
    return raw + d;
  }

  Offset? _grabAt;
  String? _held;
  late final List<Map<String, dynamic>> _nodes = widget.board.nodes;
  late final List<Map<String, dynamic>> _edges = widget.board.edges;
  late final _title = TextEditingController(text: widget.board.title);
  final _focus = FocusNode();
  Offset _pan = Offset.zero;
  double _zoom = 1;
  Size _view = Size.zero;
  final Set<String> _sel = {};
  String? _selEdge;
  String? _editing;
  String? _hover;
  (String, String)? _linkFrom;
  Offset? _linkTo;
  Timer? _save;
  bool _fitted = false;
  double _z0 = 1;
  late final List<String> _undo = [_snap()];
  final List<String> _redo = [];

  @override
  void initState() {
    super.initState();
    _cam = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
    TiqoContext.show(this, () => boardView(widget.board, nodes: _nodes, edges: _edges));
  }

  String _snap() => jsonEncode({'nodes': _nodes, 'edges': _edges});

  void _restore(String snap) {
    final m = jsonDecode(snap) as Map;
    _nodes
      ..clear()
      ..addAll([for (final n in m['nodes'] as List) Map<String, dynamic>.from(n as Map)]);
    _edges
      ..clear()
      ..addAll([for (final e in m['edges'] as List) Map<String, dynamic>.from(e as Map)]);
    _sel.removeWhere((id) => _node(id) == null);
    _selEdge = null;
    _editing = null;
    setState(() {});
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 400), () => _flush(record: false));
  }

  void _undoStep() {
    _flush();
    if (_undo.length < 2) return;
    _redo.add(_undo.removeLast());
    _restore(_undo.last);
  }

  void _redoStep() {
    if (_redo.isEmpty) return;
    final s = _redo.removeLast();
    _undo.add(s);
    _restore(s);
  }

  @override
  void dispose() {
    TiqoContext.hide(this);
    _cam.dispose();
    if (_snap() != _undo.last || _title.text.trim() != widget.board.title || (_save?.isActive ?? false)) _flush();
    _save?.cancel();
    _title.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 400), () {
      _flush();
      if (mounted) setState(() {});
    });
  }

  void _flush({bool record = true}) {
    _save?.cancel();
    if (!Vault.instance.boards.containsKey(widget.board.id)) return;
    if (record) {
      final now = _snap();
      if (now != _undo.last) {
        _undo.add(now);
        if (_undo.length > 100) _undo.removeAt(0);
        _redo.clear();
      }
    }
    widget.board.canvas = {'nodes': _nodes, 'edges': _edges};
    widget.board.title = _title.text.trim().isEmpty ? tr('Untitled', 'Sin título') : _title.text.trim();
    Vault.instance.saveBoard(widget.board, notify: false);
  }

  Map<String, dynamic>? _node(String? id) => id == null ? null : _nodes.where((n) => n['id'] == id).firstOrNull;

  Offset _toScene(Offset local) => (local - _pan) / _zoom;
  Offset get _center => _toScene(Offset(_view.width / 2, _view.height / 2));

  void _zoomAt(double z, Offset at) {
    final nz = z.clamp(.15, 2.5);
    final s = _toScene(at);
    setState(() {
      _zoom = nz;
      _pan = at - s * nz;
    });
  }

  final _shot = GlobalKey();
  bool _exporting = false;

  Future<void> _export(String kind) async {
    final name = (_title.text.trim().isEmpty ? tr('Untitled', 'Sin título') : _title.text.trim()).replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    if (kind == 'canvas') {
      final data = utf8.encode(const JsonEncoder.withIndent('  ').convert({'nodes': _nodes, 'edges': _edges}));
      final r = await FilePicker.platform.saveFile(fileName: '$name.canvas', bytes: Uint8List.fromList(data));
      if (r != null && mounted) toast(context, tr('Canvas exported', 'Tablero exportado'));
      return;
    }
    setState(() => _exporting = true);
    final z = _zoom, p = _pan;
    final sel = Set.of(_sel), edge = _selEdge, editing = _editing;
    try {
      setState(() {
        _sel.clear();
        _selEdge = null;
        _editing = null;
      });
      _fit();
      await WidgetsBinding.instance.endOfFrame;
      await Future.delayed(const Duration(milliseconds: 60));
      await WidgetsBinding.instance.endOfFrame;
      final rb = _shot.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (rb == null) throw StateError(tr('no preview', 'sin vista'));
      const ratio = 2.5;
      final im = await rb.toImage(pixelRatio: ratio);
      Uint8List out;
      String ext;
      if (kind == 'png') {
        out = (await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
        ext = 'png';
      } else {
        final raw = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final jpg = img.encodeJpg(img.Image.fromBytes(width: im.width, height: im.height, bytes: raw.buffer, numChannels: 4, order: img.ChannelOrder.rgba), quality: 92);
        if (kind == 'jpg') {
          out = jpg;
          ext = 'jpg';
        } else {
          final doc = await PdfDocument.createFromJpegData(jpg, width: im.width / ratio * .75, height: im.height / ratio * .75, sourceName: 'canvas:${DateTime.now().microsecondsSinceEpoch}');
          out = await doc.encodePdf();
          await doc.dispose();
          ext = 'pdf';
        }
      }
      im.dispose();
      final r = await FilePicker.platform.saveFile(fileName: '$name.$ext', bytes: out);
      if (r != null && mounted) toast(context, tr('Canvas exported', 'Tablero exportado'));
    } catch (_) {
      if (mounted) toast(context, tr('Couldn\'t export', 'No se pudo exportar'), bad: true);
    } finally {
      if (mounted) {
        setState(() {
          _zoom = z;
          _pan = p;
          _sel
            ..clear()
            ..addAll(sel);
          _selEdge = edge;
          _editing = editing;
          _exporting = false;
        });
      }
    }
  }

  /// Encaja todo el tablero. Al abrirlo en una pantalla estrecha no aleja más de lo que se puede leer:
  /// si no cabe legible, empieza por la esquina de arriba a la izquierda y el resto se ve arrastrando.
  void _fit({bool open = false}) {
    if (_nodes.isEmpty || _view == Size.zero) {
      setState(() {
        _zoom = 1;
        _pan = Offset(_view.width / 2, _view.height / 2);
      });
      return;
    }
    var b = _rectOf(_nodes.first);
    for (final n in _nodes) {
      b = b.expandToInclude(_rectOf(n));
    }
    final narrow = _view.width < 600;
    final z = min((_view.width - (narrow ? 32 : 160)) / b.width, (_view.height - (narrow ? 180 : 200)) / b.height).clamp(.15, 1.2);
    const readable = .6;
    if (open && narrow && z < readable) {
      setState(() {
        _zoom = readable;
        _pan = const Offset(Sp.lg, 96) - b.topLeft * readable;
      });
      return;
    }
    final pan = Offset(_view.width / 2, _view.height / 2 - 20) - b.center * z;
    if (!open) return _glide(z, pan);
    setState(() {
      _zoom = z;
      _pan = pan;
    });
  }

  Map<String, dynamic> _add(Map<String, dynamic> n, {Offset? at}) {
    final w = (n['width'] as num).toDouble(), h = (n['height'] as num).toDouble();
    final c = at ?? _center;
    n['id'] = _id();
    n['x'] = (c.dx - w / 2).round();
    n['y'] = (c.dy - h / 2).round();
    if (n['type'] == 'group') {
      _nodes.insert(0, n);
    } else {
      _nodes.add(n);
    }
    _sel
      ..clear()
      ..add(n['id'] as String);
    _changed();
    return n;
  }

  void _keepEditingVisible() {
    final id = _editing;
    if (id == null || _view == Size.zero) return;
    final n = _node(id);
    if (n == null) return;
    final r = _rectOf(n);
    const m = 16.0;
    final bar = touchUI(context) ? 76.0 : m;
    final top = _pan.dy + r.top * _zoom;
    final bottom = _pan.dy + r.bottom * _zoom;
    final left = _pan.dx + r.left * _zoom;
    final right = _pan.dx + r.right * _zoom;
    var dx = 0.0, dy = 0.0;
    if (bottom > _view.height - bar) dy = _view.height - bar - bottom;
    if (top + dy < m) dy = m - top;
    if (right > _view.width - m) dx = _view.width - m - right;
    if (left + dx < m) dx = m - left;
    if (dx.abs() > .5 || dy.abs() > .5) setState(() => _pan += Offset(dx, dy));
  }

  void _addText({Offset? at}) {
    final n = _add({'type': 'text', 'text': '', 'width': 260, 'height': 140}, at: at);
    setState(() => _editing = n['id'] as String);
  }

  Future<void> _addNote() async {
    final v = Vault.instance;
    final notes = v.notes.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
    final q = TextEditingController();
    final picked = await showSqDialog<String>(
      context,
      width: 440,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final f = q.text.trim().toLowerCase();
          final list = notes.where((n) => f.isEmpty || n.title.toLowerCase().contains(f)).take(40).toList();
          return Padding(
            padding: const EdgeInsets.all(Sp.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('Add a note', 'Añadir una nota'),
                  style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3),
                ),
                const SizedBox(height: Sp.md),
                Field(controller: q, hint: tr('Search the vault…', 'Buscar en la bóveda…'), icon: Ic.search, autofocus: true, onChanged: (_) => set(() {})),
                const SizedBox(height: Sp.sm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: list.isEmpty
                      ? Padding(
                          padding: EdgeInsets.all(Sp.lg),
                          child: Text(
                            tr('No note with that name', 'Ninguna nota con ese nombre'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: C.faint, fontSize: Fs.sm),
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          children: [
                            for (final n in list)
                              Hover(
                                onTap: () => Navigator.pop(ctx, n.title),
                                r: R.sm,
                                padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
                                builder: (h) => Row(
                                  children: [
                                    Icon(Ic.notebook, size: 15, color: h ? C.text : C.faint),
                                    const SizedBox(width: Sp.sm + 2),
                                    Expanded(
                                      child: Text(
                                        n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                    if (n.folder.isNotEmpty)
                                      Text(
                                        n.folder,
                                        style: TextStyle(color: C.faint, fontSize: Fs.xs),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    Future.delayed(const Duration(seconds: 1), q.dispose);
    if (picked == null || !mounted) return;
    _add({'type': 'file', 'file': '$picked.md', 'width': 320, 'height': 240});
  }

  Future<void> _addBook() async {
    final b = await pickBook(context);
    if (b != null && mounted) _add({'type': 'text', 'text': bookFence(b), 'width': 380, 'height': 132});
  }

  Future<void> _addLive() async {
    final l = await pickLive(context);
    if (l != null && mounted) _add(l.node());
  }

  Future<void> _attach() async {
    final f = await showMActions<Future<void> Function()>(context, [
      MAction(_addImage, tr('Image', 'Imagen'), icon: Ic.imagePlus),
      MAction(_addFile, tr('File', 'Archivo'), icon: Ic.file),
      MAction(_addLink, tr('Link', 'Enlace'), icon: Ic.link),
    ], title: tr('Attach', 'Adjuntar'));
    if (f != null && mounted) await f();
  }

  Future<void> _addImage() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image);
    final p = r?.files.single.path;
    if (p == null || !mounted) return;
    _add({'type': 'file', 'file': p, 'width': 300, 'height': 220});
  }

  Future<void> _addFile() async {
    final r = await FilePicker.platform.pickFiles();
    final p = r?.files.single.path;
    if (p == null || !mounted) return;
    _isImage(p) ? _add({'type': 'file', 'file': p, 'width': 300, 'height': 220}) : _add({'type': 'file', 'file': p, 'width': 300, 'height': 96});
  }

  Future<void> _addLink() async {
    final c = TextEditingController();
    final url = await showSqDialog<String>(
      context,
      width: 420,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Add a link', 'Añadir un enlace'),
              style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3),
            ),
            const SizedBox(height: Sp.md),
            Field(controller: c, hint: 'https://…', icon: Ic.link, autofocus: true, onSubmit: (t) => Navigator.pop(ctx, t.trim())),
            const SizedBox(height: Sp.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Btn(tr('Cancel', 'Cancelar'), ghost: true, onTap: () => Navigator.pop(ctx)),
                const SizedBox(width: Sp.sm),
                Btn(tr('Add', 'Añadir'), primary: true, onTap: () => Navigator.pop(ctx, c.text.trim())),
              ],
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 1), c.dispose);
    if (url == null || url.isEmpty || !mounted) return;
    _add({'type': 'link', 'url': url.contains('://') ? url : 'https://$url', 'width': 300, 'height': 96});
  }

  void _addGroup() {
    final chosen = _nodes.where((n) => _sel.contains(n['id']) && n['type'] != 'group').toList();
    if (chosen.isNotEmpty) {
      var b = _rectOf(chosen.first);
      for (final n in chosen) {
        b = b.expandToInclude(_rectOf(n));
      }
      b = b.inflate(36);
      final g = {'type': 'group', 'label': tr('Group', 'Grupo'), 'width': b.width.round(), 'height': (b.height + 8).round()};
      _add(g, at: b.center.translate(0, -4));
      return;
    }
    _add({'type': 'group', 'label': tr('Group', 'Grupo'), 'width': 520, 'height': 360});
  }

  void _delete() {
    if (_selEdge == null && _sel.isEmpty) return;
    final before = _snap(), board = widget.board;
    void undo() {
      if (!mounted) {
        if (!Vault.instance.boards.containsKey(board.id)) return;
        board.canvas = Map<String, dynamic>.from(jsonDecode(before) as Map);
        Vault.instance.saveBoard(board);
        return;
      }
      _restore(before);
      _flush();
    }

    if (_selEdge != null) {
      _edges.removeWhere((e) => e['id'] == _selEdge);
      _selEdge = null;
      _changed();
      toast(context, tr('Connection deleted', 'Unión borrada'), onUndo: undo);
      return;
    }
    final k = _sel.length;
    _nodes.removeWhere((n) => _sel.contains(n['id']));
    _edges.removeWhere((e) => _sel.contains(e['fromNode']) || _sel.contains(e['toNode']));
    _sel.clear();
    _editing = null;
    _changed();
    toast(context, k == 1 ? tr('Card deleted', 'Tarjeta borrada') : tr('$k cards deleted', '$k tarjetas borradas'), n: k, many: (n) => n == 1 ? tr('Card deleted', 'Tarjeta borrada') : tr('$n cards deleted', '$n tarjetas borradas'), onUndo: undo);
  }

  void _setColor(String? c) {
    for (final n in _nodes) {
      if (_sel.contains(n['id'])) c == null ? n.remove('color') : n['color'] = c;
    }
    for (final e in _edges) {
      if (e['id'] == _selEdge) c == null ? e.remove('color') : e['color'] = c;
    }
    _changed();
  }

  static Offset _anchor(Rect r, String side) => switch (side) {
    'top' => r.topCenter,
    'bottom' => r.bottomCenter,
    'left' => r.centerLeft,
    _ => r.centerRight,
  };

  static String _sideNear(Rect r, Offset p) {
    final d = {'top': (p - r.topCenter).distance, 'bottom': (p - r.bottomCenter).distance, 'left': (p - r.centerLeft).distance, 'right': (p - r.centerRight).distance};
    return d.entries.reduce((a, b) => a.value <= b.value ? a : b).key;
  }

  void _finishLink() {
    final from = _linkFrom, to = _linkTo;
    setState(() {
      _linkFrom = null;
      _linkTo = null;
    });
    if (from == null || to == null) return;
    final target =
        _nodes.reversed.where((n) => n['id'] != from.$1 && n['type'] != 'group' && _rectOf(n).inflate(12).contains(to)).firstOrNull ??
        _nodes.reversed.where((n) => n['id'] != from.$1 && _rectOf(n).contains(to)).firstOrNull;
    if (target == null) {
      final n = {'type': 'text', 'text': '', 'width': 260, 'height': 140};
      final side = from.$2;
      final off = switch (side) {
        'top' => const Offset(0, -90),
        'bottom' => const Offset(0, 90),
        'left' => const Offset(-150, 0),
        _ => const Offset(150, 0),
      };
      _add(n, at: to + off);
      _edges.add({
        'id': _id(),
        'fromNode': from.$1,
        'fromSide': side,
        'toNode': n['id'],
        'toSide': const {'top': 'bottom', 'bottom': 'top', 'left': 'right', 'right': 'left'}[side],
      });
      setState(() => _editing = n['id'] as String);
      _changed();
      return;
    }
    final side = _sideNear(_rectOf(target), to);
    _edges.add({'id': _id(), 'fromNode': from.$1, 'fromSide': from.$2, 'toNode': target['id'], 'toSide': side});
    _changed();
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent || _editing != null || FocusManager.instance.primaryFocus != n) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      _delete();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape) {
      if (_sel.isEmpty && _selEdge == null) {
        widget.onBack();
      } else {
        setState(() {
          _sel.clear();
          _selEdge = null;
        });
      }
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyZ) {
      HardwareKeyboard.instance.isShiftPressed ? _redoStep() : _undoStep();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyY) {
      _redoStep();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.digit0) {
      _fit();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyD) {
      _duplicate();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyA) {
      setState(() => _sel.addAll(_nodes.map((n) => n['id'] as String)));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (MediaQuery.sizeOf(context).width < 600)
            Padding(
              padding: const EdgeInsets.fromLTRB(M.side, M.top, M.side, 10),
              child: Row(
                children: [
                  MRound(Ic.chevronLeft, tip: tr('Back', 'Volver'), onTap: widget.onBack),
                  const SizedBox(width: Sp.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        EdgeFade(horizontal: true, top: 0, bottom: 28, child: TextField(
                          controller: _title,
                          onChanged: (_) => _changed(),
                          maxLines: 1,
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.5, height: 1.15, color: C.text),
                          cursorColor: C.text,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        )),
                        const SizedBox(height: 2),
                        Text('${_nodes.length} ${_nodes.length == 1 ? tr('card', 'tarjeta') : tr('cards', 'tarjetas')}', style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                      ],
                    ),
                  ),
                  const SizedBox(width: Sp.sm),
                  MenuDots(
                    onTap: _exporting
                        ? () {}
                        : () async {
                            final r = await showMActions<String>(context, [
                              MAction('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi, group: 0),
                              MAction('png', tr('Export as PNG', 'Exportar como PNG'), icon: Ic.imagePlus, group: 1),
                              MAction('jpg', tr('Export as JPG', 'Exportar como JPG'), icon: Ic.imagePlus, group: 1),
                              MAction('pdf', tr('Export as PDF', 'Exportar como PDF'), icon: Ic.pdf, group: 1),
                              MAction('canvas', tr('.canvas file', 'Archivo .canvas'), icon: Ic.code, group: 2),
                            ]);
                            if (r == 'ask') {
                              if (context.mounted) await askTiqo(context);
                            } else if (r != null) {
                              await _export(r);
                            }
                          },
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.sm),
              child: SizedBox(
                height: 36,
                child: Row(
                  children: [
                    IconBtn(Ic.chevronLeft, size: 32, iconSize: 17, tip: tr('Back to Canvas (Esc)', 'Volver al tablero (Esc)'), onTap: widget.onBack),
                    const SizedBox(width: Sp.xs),
                    Expanded(
                      child: TextField(
                        controller: _title,
                        onChanged: (_) => _changed(),
                        style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
                        cursorColor: C.text,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm),
                        ),
                      ),
                    ),
                    Text(
                      '${_nodes.length} ${_nodes.length == 1 ? tr('card', 'tarjeta') : tr('cards', 'tarjetas')}',
                      style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                    const SizedBox(width: Sp.sm),
                    Builder(builder: (b) => IconBtn(Ic.chatAi, size: 28, iconSize: 16, tip: tr('Ask Tiqo', 'Pregúntale a Tiqo'), onTap: () => askTiqo(b))),
                    Builder(
                      builder: (b) => Btn(
                        _exporting ? tr('Exporting…', 'Exportando…') : tr('Export', 'Exportar'),
                        icon: Ic.download,
                        dense: true,
                        ghost: true,
                        onTap: _exporting
                            ? null
                            : () async {
                                final box = b.findRenderObject() as RenderBox;
                                final r = await menuAt<String>(b, box.localToGlobal(Offset(0, box.size.height + 4)), [
                                  MenuOpt('png', tr('PNG image', 'Imagen PNG'), icon: Ic.imagePlus),
                                  MenuOpt('jpg', tr('JPG image', 'Imagen JPG'), icon: Ic.imagePlus),
                                  MenuOpt('pdf', tr('PDF document', 'Documento PDF'), icon: Ic.pdf),
                                  MenuOpt('canvas', tr('.canvas file (JSON Canvas)', 'Archivo .canvas (JSON Canvas)'), icon: Ic.code, divider: true),
                                ]);
                                if (r != null) await _export(r);
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(R.md),
                child: LayoutBuilder(
                  builder: (context, c) {
                    _view = c.biggest;
                    if (_editing != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _keepEditingVisible();
                      });
                    }
                    if (!_fitted) {
                      _fitted = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) => _fit(open: true));
                    }
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(key: _shot, child: _surface()),
                        ),
                        ?_selectionBar(),
                        if (MediaQuery.sizeOf(context).width < 600)
                          Positioned(left: 12, right: 12, bottom: 12 + MediaQuery.viewPaddingOf(context).bottom, child: _phoneToolbar())
                        else
                          Positioned(
                            left: Sp.sm,
                            right: Sp.sm,
                            bottom: Sp.lg,
                            child: Center(
                              child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: _toolbar()),
                            ),
                          ),
                        if (_nodes.isEmpty)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: Center(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: Sp.xl),
                                  child: Text(
                                    touchUI(context) ? tr('Double-tap to write a card, or use the bar below', 'Toca dos veces para escribir una tarjeta, o usa la barra de abajo') : tr('Double-click to write a card, or use the bar below', 'Doble clic para escribir una tarjeta, o usa la barra de abajo'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: C.faint, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _surface() {
    final m = Matrix4.identity()
      ..translateByDouble(_pan.dx - _o * _zoom, _pan.dy - _o * _zoom, 0, 1)
      ..scaleByDouble(_zoom, _zoom, 1, 1);
    return Listener(
      onPointerDown: (_) {
        _shift = HardwareKeyboard.instance.isShiftPressed;
        _halt();
      },
      onPointerSignal: (e) {
        if (e is PointerScrollEvent) {
          _halt();
          if (HardwareKeyboard.instance.isControlPressed) {
            _zoomAt(_zoom * (e.scrollDelta.dy > 0 ? .9 : 1.1), e.localPosition);
          } else {
            setState(() => _pan -= e.scrollDelta);
          }
        }
      },
      onPointerPanZoomStart: (_) => _z0 = _zoom,
      onPointerPanZoomUpdate: (e) {
        if (e.scale != 1) {
          _zoomAt(_z0 * e.scale, e.localPosition);
        } else {
          setState(() => _pan += e.panDelta);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _focus.requestFocus();
          setState(() {
            _sel.clear();
            _selEdge = null;
            _editing = null;
          });
        },
        onDoubleTapDown: (d) => _addText(at: _toScene(d.localPosition)),
        onDoubleTap: () {},
        onScaleStart: (_) => _z0 = _zoom,
        onScaleUpdate: (d) {
          if (d.pointerCount > 1 && d.scale != 1) {
            final at = d.localFocalPoint;
            final s = _toScene(at - d.focalPointDelta);
            final nz = (_z0 * d.scale).clamp(.15, 2.5);
            setState(() {
              _zoom = nz;
              _pan = at - s * nz;
            });
          } else {
            setState(() => _pan += d.focalPointDelta);
          }
        },
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _Dots(_pan, _zoom))),
            Positioned.fill(
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: _o * 2,
                  maxWidth: _o * 2,
                  minHeight: _o * 2,
                  maxHeight: _o * 2,
                  child: RepaintBoundary(
                    child: Transform(
                      transform: m,
                      child: SizedBox(
                        width: _o * 2,
                        height: _o * 2,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: IgnorePointer(child: CustomPaint(painter: _Edges(_nodes, _edges, _selEdge, _linkFrom, _linkTo))),
                            ),
                            for (final n in _nodes)
                              if (_seen(n)) _nodeWidget(n),
                            for (final e in _edges) ?_edgeHandle(e),
                            if (_guides.isNotEmpty) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Guides([..._guides], _zoom)))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _edgeHandle(Map<String, dynamic> e) {
    final a = _node(e['fromNode'] as String?), z = _node(e['toNode'] as String?);
    if (a == null || z == null) return null;
    final p = _Edges.mid(_rectOf(a), e['fromSide'] as String? ?? _sideNear(_rectOf(a), _rectOf(z).center), _rectOf(z), e['toSide'] as String? ?? _sideNear(_rectOf(z), _rectOf(a).center));
    if (!_exporting && _view != Size.zero && !_viewScene.contains(p)) return null;
    final label = (e['label'] as String?) ?? '';
    final on = _selEdge == e['id'];
    return Positioned(
      left: _o + p.dx,
      top: _o + p.dy,
      child: FractionalTranslation(
        translation: const Offset(-.5, -.5),
        child: GestureDetector(
          onTap: () => setState(() {
            _sel.clear();
            _selEdge = e['id'] as String;
            _focus.requestFocus();
          }),
          onDoubleTap: () => _editLabel(e),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: label.isEmpty
                ? _EdgeDot(on: on)
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: C.s5,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: on ? C.lineStrong : C.line),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(fontSize: Fs.xs, color: C.text2, fontWeight: FontWeight.w500),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _editLabel(Map<String, dynamic> e) async {
    final c = TextEditingController(text: e['label'] as String? ?? '');
    final r = await showSqDialog<String>(
      context,
      width: 380,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Arrow label', 'Etiqueta de la flecha'),
              style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
            ),
            const SizedBox(height: Sp.md),
            Field(controller: c, hint: tr('For example: depends on', 'Por ejemplo: depende de'), autofocus: true, onSubmit: (t) => Navigator.pop(ctx, t)),
            const SizedBox(height: Sp.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Btn(tr('Cancel', 'Cancelar'), ghost: true, onTap: () => Navigator.pop(ctx)),
                const SizedBox(width: Sp.sm),
                Btn(tr('Save', 'Guardar'), primary: true, onTap: () => Navigator.pop(ctx, c.text)),
              ],
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 1), c.dispose);
    if (r == null || !mounted) return;
    r.trim().isEmpty ? e.remove('label') : e['label'] = r.trim();
    _changed();
  }

  Widget _nodeWidget(Map<String, dynamic> n) {
    final id = n['id'] as String;
    final r = _rectOf(n);
    final on = _sel.contains(id);
    final group = n['type'] == 'group';
    final hover = _hover == id;
    final touch = touchUI(context);
    void select() {
      _focus.requestFocus();
      setState(() {
        _selEdge = null;
        if (_shift) {
          on ? _sel.remove(id) : _sel.add(id);
        } else if (!on) {
          _sel
            ..clear()
            ..add(id);
        }
        if (_editing != id) _editing = null;
      });
    }

    void grab() {
      _raw = _given = Offset.zero;
      setState(() {
        _held = id;
        if (!_sel.contains(id)) {
          _sel
            ..clear()
            ..add(id);
        }
      });
      _moving = {
        ..._sel,
        for (final g in _nodes)
          if (g['type'] == 'group' && _sel.contains(g['id']))
            for (final x in _nodes)
              if (x['type'] != 'group' && _rectOf(g).contains(_rectOf(x).center)) x['id'] as String,
      };
    }

    void move(Offset by) {
      final moving = _moving;
      _raw += by;
      final to = _snapTo(moving, _raw), delta = to - _given;
      _given = to;
      for (final x in _nodes) {
        if (moving.contains(x['id'])) {
          x['x'] = (x['x'] as num) + delta.dx;
          x['y'] = (x['y'] as num) + delta.dy;
        }
      }
      setState(() {});
    }

    void drop() {
      _grabAt = _held = null;
      _guides.clear();
      for (final x in _nodes) {
        x['x'] = (x['x'] as num).round();
        x['y'] = (x['y'] as num).round();
      }
      _changed();
    }

    return Positioned(
      key: ValueKey(id),
      left: _o + r.left - _hit,
      top: _o + r.top - _hit,
      width: r.width + _hit * 2,
      height: r.height + _hit * 2,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = id),
        onExit: (_) => setState(() => _hover = _hover == id ? null : _hover),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              left: _hit,
              top: _hit,
              right: _hit,
              bottom: _hit,
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: {
                  TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (r) {
                    r.onTapDown = touch ? null : (_) => select();
                    r.onTap = touch ? select : null;
                  }),
                  DoubleTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(DoubleTapGestureRecognizer.new, (r) {
                    r.onDoubleTap = () => _open(n);
                  }),
                  if (!touch)
                    PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
                      PanGestureRecognizer.new,
                      (r) => r
                        ..onStart = ((_) => grab())
                        ..onUpdate = ((d) => move(d.delta))
                        ..onEnd = ((_) => drop()),
                    ),
                  if (touch)
                    LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                      () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 550)),
                      (r) => r
                        ..onLongPressStart = (d) {
                          HapticFeedback.mediumImpact();
                          select();
                          _grabAt = d.localPosition;
                          grab();
                        }
                        ..onLongPressMoveUpdate = (d) {
                          final last = _grabAt ?? d.localPosition;
                          _grabAt = d.localPosition;
                          move(d.localPosition - last);
                        }
                        ..onLongPressEnd = (_) => drop(),
                    ),
                },
                child: group
                    ? _GroupFrame(node: n, on: on)
                    : AnimatedScale(
                        scale: _held != null && on ? 1.03 : 1,
                        duration: _held == null ? const Duration(milliseconds: 380) : Mo.fast,
                        curve: _held == null ? Mo.pop : Mo.ease,
                        child: RepaintBoundary(child: _cardOf(n, on)),
                      ),
              ),
            ),
            if ((hover || on || _linkFrom?.$1 == id) && _editing != id)
              for (final side in const ['top', 'right', 'bottom', 'left']) _linkHandle(id, side, r.size),
            if (on && _editing != id) _resizeHandle(n),
          ],
        ),
      ),
    );
  }

  final _faces = <String, (Object, Widget)>{};

  Widget _cardOf(Map<String, dynamic> n, bool on) {
    final id = n['id'] as String, file = n['file'] as String? ?? '';
    final note = file.endsWith('.md') ? Vault.instance.byTitle(file.split('/').last.replaceAll(RegExp(r'\.md$'), '')) : null;
    final look = (n, on, _editing == id, n['text'], n['color'], file, n['url'], note?.updated, C.light, Lang.code);
    final had = _faces[id];
    if (had != null && had.$1 == look) return had.$2;
    final face = _Card(
      node: n,
      on: on,
      editing: _editing == id,
      onText: (t) {
        n['text'] = t;
        _changed();
      },
      onDoneEditing: () => setState(() => _editing = null),
    );
    _faces[id] = (look, face);
    return face;
  }

  Rect get _viewScene => Rect.fromPoints(_toScene(Offset.zero), _toScene(Offset(_view.width, _view.height))).inflate(240 / _zoom);

  bool _seen(Map<String, dynamic> n) {
    if (_exporting || _view == Size.zero || _editing == n['id'] || _sel.contains(n['id'])) return true;
    return _viewScene.overlaps(_rectOf(n));
  }

  Widget _linkHandle(String id, String side, Size s) {
    final p = _anchor(Offset.zero & s, side) + const Offset(_hit, _hit);
    return Positioned(
      left: p.dx - 12,
      top: p.dy - 12,
      child: MouseRegion(
        cursor: SystemMouseCursors.precise,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => setState(() {
            _linkFrom = (id, side);
            _linkTo = _anchor(_rectOf(_node(id)!), side);
          }),
          onPanUpdate: (d) => setState(() => _linkTo = (_linkTo ?? Offset.zero) + d.delta),
          onPanEnd: (_) => _finishLink(),
          child: SizedBox(
            width: 24,
            height: 24,
            child: Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: C.s2,
                  shape: BoxShape.circle,
                  border: Border.all(color: C.text2, width: 1.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _resizeHandle(Map<String, dynamic> n) {
    final r = _rectOf(n);
    return Positioned(
      left: r.width - 14 + _hit,
      top: r.height - 14 + _hit,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeDownRight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => setState(() {
            final least = LiveRef.of(n)?.least ?? (140.0, 60.0);
            n['width'] = max(least.$1, (n['width'] as num) + d.delta.dx);
            n['height'] = max(least.$2, (n['height'] as num) + d.delta.dy);
          }),
          onPanEnd: (_) {
            n['width'] = (n['width'] as num).round();
            n['height'] = (n['height'] as num).round();
            _changed();
          },
          child: SizedBox(
            width: 26,
            height: 26,
            child: Padding(
              padding: EdgeInsets.only(left: 4, top: 4),
              child: Align(
                alignment: Alignment.topLeft,
                child: Icon(Icons.south_east_rounded, size: 11, color: C.faint),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _open(Map<String, dynamic> n) {
    switch (n['type']) {
      case 'text' when LiveRef.of(n) != null:
        _flush();
        openLive(context, LiveRef.of(n)!);
      case 'text':
        final b = Vault.instance.books[fencedBook('${n['text']}')];
        b != null ? editBook(context, b) : setState(() => _editing = n['id'] as String);
      case 'group':
        _renameGroup(n);
      case 'link':
        openExternal(n['url'] as String);
      case 'file':
        final f = n['file'] as String;
        if (_isImage(f) || !f.endsWith('.md')) {
          openExternal(f);
        } else {
          final note = Vault.instance.byTitle(f.split('/').last.replaceAll(RegExp(r'\.md$'), ''));
          if (note != null) {
            _flush();
            NoteNav.instance.openNote(note.id);
            Nav.instance.go(Dest.notes);
          }
        }
    }
  }

  Future<void> _renameGroup(Map<String, dynamic> n) async {
    final c = TextEditingController(text: n['label'] as String? ?? '');
    final r = await showSqDialog<String>(
      context,
      width: 380,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Group name', 'Nombre del grupo'),
              style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
            ),
            const SizedBox(height: Sp.md),
            Field(controller: c, autofocus: true, onSubmit: (t) => Navigator.pop(ctx, t)),
            const SizedBox(height: Sp.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Btn(tr('Cancel', 'Cancelar'), ghost: true, onTap: () => Navigator.pop(ctx)),
                const SizedBox(width: Sp.sm),
                Btn(tr('Save', 'Guardar'), primary: true, onTap: () => Navigator.pop(ctx, c.text)),
              ],
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 1), c.dispose);
    if (r == null || !mounted) return;
    n['label'] = r.trim();
    _changed();
  }

  Widget? _selectionBar() {
    if (_editing != null || _linkFrom != null) return null;
    final sel = _nodes.where((n) => _sel.contains(n['id'])).toList();
    Rect? box;
    if (sel.isNotEmpty) {
      box = _rectOf(sel.first);
      for (final n in sel) {
        box = box!.expandToInclude(_rectOf(n));
      }
    } else if (_selEdge != null) {
      final e = _edges.where((e) => e['id'] == _selEdge).firstOrNull;
      final a = _node(e?['fromNode'] as String?), z = _node(e?['toNode'] as String?);
      if (e == null || a == null || z == null) return null;
      final m = _Edges.mid(_rectOf(a), e['fromSide'] as String? ?? 'right', _rectOf(z), e['toSide'] as String? ?? 'left');
      box = Rect.fromCenter(center: m, width: 1, height: 1);
    }
    if (box == null) return null;
    final top = box.top * _zoom + _pan.dy - 52;
    final y = top < 8 ? box.bottom * _zoom + _pan.dy + 10 : top;
    final cx = box.center.dx * _zoom + _pan.dx;
    final text = sel.length == 1 && sel.first['type'] == 'text';
    Widget tool(IconData i, String tip, VoidCallback f) => IconBtn(i, size: 30, iconSize: 15, tip: tip, onTap: f);
    final w = min(340.0, max(0.0, _view.width - 16));
    return Positioned(
      left: (cx - w / 2).clamp(8.0, max(8.0, _view.width - w - 8)),
      top: y.clamp(8.0, max(8.0, _view.height - 60)),
      child: SizedBox(
        width: w,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            decoration: sqBox(
              color: C.s5,
              r: R.md,
              border: C.line,
              shadow: Sh.float,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final e in _presets.entries) _Swatch(color: pigment(e.value), onTap: () => _setColor(e.key)),
                Tooltip(
                  message: tr('Other color', 'Otro color'),
                  child: Hover(
                    onTap: () async {
                      final cur = sel.isNotEmpty ? _rawColor(sel.first['color']) : null;
                      final v = await pickColorSq(context, (cur ?? const Color(0xFFA8B4F5)).toARGB32());
                      if (v != null) _setColor(hexOf(v));
                    },
                    r: 999,
                    scale: .85,
                    builder: (h) => SizedBox.square(
                      dimension: 26,
                      child: Center(
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: rainbow),
                        ),
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: tr('No color', 'Sin color'),
                  child: _Swatch(color: null, onTap: () => _setColor(null)),
                ),
                if (sel.isNotEmpty) ...[
                  Container(width: 1, height: 16, margin: const EdgeInsets.symmetric(horizontal: 4), color: C.line),
                  if (text) tool(Ic.pencilLine, tr('Write (double-click)', 'Escribir (doble clic)'), () => setState(() => _editing = sel.first['id'] as String)),
                  tool(Ic.copy, tr('Duplicate (Ctrl D)', 'Duplicar (Ctrl D)'), _duplicate),
                  tool(Ic.layers, tr('Bring to front', 'Traer al frente'), _toFront),
                ],
                if (_selEdge != null) tool(Ic.pencilLine, tr('Tag', 'Etiqueta'), () => _editLabel(_edges.firstWhere((e) => e['id'] == _selEdge))),
                tool(Ic.trash2, tr('Delete (Del)', 'Borrar (Supr)'), _delete),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _duplicate() {
    final copies = <String>{};
    for (final n in _nodes.where((n) => _sel.contains(n['id'])).toList()) {
      final c = Map<String, dynamic>.from(n)
        ..['id'] = _id()
        ..['x'] = (n['x'] as num) + 30
        ..['y'] = (n['y'] as num) + 30;
      _nodes.add(c);
      copies.add(c['id'] as String);
    }
    _sel
      ..clear()
      ..addAll(copies);
    _changed();
  }

  void _toFront() {
    final moving = _nodes.where((n) => _sel.contains(n['id']) && n['type'] != 'group').toList();
    _nodes.removeWhere(moving.contains);
    _nodes.addAll(moving);
    _changed();
  }

  Widget _phoneToolbar() {
    Widget tool(IconData i, String tip, VoidCallback? f) => Semantics(
      label: tip,
      button: true,
      child: MPress(
        onTap: f,
        haptic: true,
        scale: .88,
        child: SizedBox(
          height: 54,
          child: Center(child: Icon(i, size: 21, color: f == null ? C.ghost : C.text2)),
        ),
      ),
    );
    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: M.card2,
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: C.line),
        boxShadow: Sh.float,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          for (final w in [
            tool(Ic.alignLeft, tr('Text card', 'Tarjeta de texto'), () => _addText()),
            tool(Ic.notebook, tr('Vault note', 'Nota de la bóveda'), _addNote),
            tool(Ic.book2, tr('Book', 'Libro'), _addBook),
            tool(Ic.lightning, tr('Something live', 'Algo vivo'), _addLive),
            tool(Ic.paperclip, tr('Attach', 'Adjuntar'), _attach),
            tool(Ic.layers, tr('Group', 'Grupo'), _addGroup),
            tool(Ic.undo2, tr('Undo', 'Deshacer'), _undo.length > 1 ? _undoStep : null),
            tool(Ic.maximize2, tr('Fit all', 'Ver todo'), _fit),
          ])
            Expanded(child: w),
        ],
      ),
    );
  }

  Widget _toolbar() {
    Widget tool(IconData i, String tip, VoidCallback f) => IconBtn(i, size: 34, iconSize: 17, tip: tip, onTap: f);
    Widget gap() => Container(
      width: 1,
      height: 18,
      margin: const EdgeInsets.symmetric(horizontal: Sp.xs + 2),
      color: C.line,
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: sqBox(
        color: C.s5,
        r: R.md + 2,
        border: C.line,
        shadow: Sh.float,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tool(Ic.alignLeft, tr('Text card (double-click the board)', 'Tarjeta de texto (doble clic en el tablero)'), () => _addText()),
          tool(Ic.notebook, tr('Vault note', 'Nota de la bóveda'), _addNote),
          tool(Ic.book2, tr('Book', 'Libro'), _addBook),
          tool(Ic.lightning, tr('Something live: tasks, a database, a countdown…', 'Algo vivo: tareas, una base, una cuenta atrás…'), _addLive),
          tool(Ic.imagePlus, tr('Image', 'Imagen'), _addImage),
          tool(Ic.file, tr('File (PDF, audio, document…)', 'Archivo (PDF, audio, documento…)'), _addFile),
          tool(Ic.link, tr('Link', 'Enlace'), _addLink),
          tool(Ic.layers, tr('Group (wraps the selection)', 'Grupo (rodea lo elegido)'), _addGroup),
          gap(),
          IconBtn(Ic.undo2, size: 34, iconSize: 17, tip: tr('Undo (Ctrl Z)', 'Deshacer (Ctrl Z)'), onTap: _undo.length > 1 ? _undoStep : null),
          IconBtn(Ic.redo2, size: 34, iconSize: 17, tip: tr('Redo (Ctrl Shift Z)', 'Rehacer (Ctrl Mayús Z)'), onTap: _redo.isNotEmpty ? _redoStep : null),
          gap(),
          if (!touchUI(context)) ...[
            tool(Ic.minus, tr('Zoom out', 'Alejar'), () => _stepZoom(.8)),
            SizedBox(
              width: 48,
              child: Text(
                '${(_zoom * 100).round()} %',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: Fs.xs, color: C.text2, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
            tool(Ic.plus, tr('Zoom in', 'Acercar'), () => _stepZoom(1.25)),
          ],
          tool(Ic.maximize2, tr('Fit all (Ctrl 0)', 'Ver todo (Ctrl 0)'), _fit),
        ],
      ),
    );
  }
}

class _EdgeDot extends StatefulWidget {
  const _EdgeDot({required this.on});
  final bool on;

  @override
  State<_EdgeDot> createState() => _EdgeDotState();
}

class _EdgeDotState extends State<_EdgeDot> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final show = widget.on || _h || touchUI(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: Container(
        width: 28,
        height: 28,
        color: Colors.transparent,
        alignment: Alignment.center,
        child: AnimatedContainer(
          duration: Mo.fast,
          width: widget.on ? 9 : (show ? 6 : 0),
          height: widget.on ? 9 : (show ? 6 : 0),
          decoration: BoxDecoration(color: widget.on ? C.text : C.dim, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

class _Guides extends CustomPainter {
  _Guides(this.lines, this.zoom);
  final List<(Offset, Offset)> lines;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(_o, _o);
    final p = Paint()
      ..color = nowColor
      ..strokeWidth = 1 / zoom;
    for (final (a, b) in lines) {
      canvas.drawLine(a, b, p);
    }
  }

  @override
  bool shouldRepaint(_Guides o) => true;
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.onTap});
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
    onTap: onTap,
    r: 999,
    scale: .85,
    builder: (h) => SizedBox.square(
      dimension: 26,
      child: Center(
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color ?? Colors.transparent,
            shape: BoxShape.circle,
            border: Border.all(color: color == null ? C.text2 : Colors.transparent, width: 1.4),
          ),
          child: color == null ? Icon(Icons.close_rounded, size: 9, color: C.text2) : null,
        ),
      ),
    ),
  );
}

class _Card extends StatefulWidget {
  const _Card({required this.node, required this.on, required this.editing, required this.onText, required this.onDoneEditing});
  final Map<String, dynamic> node;
  final bool on;
  final bool editing;
  final ValueChanged<String> onText;
  final VoidCallback onDoneEditing;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  late final _c = TextEditingController(text: widget.node['text'] as String? ?? '');
  final _f = FocusNode();

  @override
  void didUpdateWidget(_Card old) {
    super.didUpdateWidget(old);
    if (widget.editing && !old.editing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _f.requestFocus();
      });
    }
    final t = widget.node['text'] as String? ?? '';
    if (!widget.editing && _c.text != t) _c.text = t;
  }

  @override
  void initState() {
    super.initState();
    if (widget.editing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _f.requestFocus();
      });
    }
    _f.addListener(() {
      if (!_f.hasFocus && widget.editing) widget.onDoneEditing();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    final color = _color(n['color']);
    final type = n['type'] as String;
    final file = n['file'] as String? ?? '';
    final image = type == 'file' && _isImage(file);
    return AnimatedContainer(
      duration: Mo.fast,
      curve: Mo.ease,
      decoration: BoxDecoration(
        color: color == null ? C.s4 : Color.alphaBlend(color.withValues(alpha: C.light ? .2 : .16), C.s4),
        borderRadius: BorderRadius.circular(R.lg),
        border: Border.all(color: widget.on ? C.text.withValues(alpha: .75) : (C.light ? Colors.transparent : C.lineSoft), width: widget.on ? 1.5 : 1),
        boxShadow: C.light
            ? kDepthHot
            : const [
                BoxShadow(color: Color(0x59000000), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -10),
                BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1)),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: switch (type) {
        'link' => _link(n['url'] as String? ?? ''),
        'file' when image => _image(file),
        'file' when file.endsWith('.md') => _note(file),
        'file' => _file(file),
        _ => _text(),
      },
    );
  }

  Widget _text() {
    if (widget.editing) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md),
        child: TextField(
          controller: _c,
          focusNode: _f,
          maxLines: null,
          expands: true,
          onChanged: widget.onText,
          textAlignVertical: TextAlignVertical.top,
          style: TextStyle(fontSize: Fs.md, height: 1.5, color: C.text, fontWeight: FontWeight.w500),
          cursorColor: C.text,
          cursorWidth: 1.6,
          decoration: InputDecoration(
            hintText: tr('Write… (Markdown)', 'Escribe… (Markdown)'),
            hintStyle: TextStyle(color: C.faint),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isCollapsed: true,
          ),
        ),
      );
    }
    final t = widget.node['text'] as String? ?? '';
    if (t.trim().isEmpty) {
      return Center(
        child: Text(
          touchUI(context) ? tr('Double-tap to write', 'Toca dos veces para escribir') : tr('Double-click to write', 'Doble clic para escribir'),
          style: TextStyle(color: C.faint, fontSize: Fs.sm),
        ),
      );
    }
    if (LiveRef.parse(t) case final live?) return LiveCard(live: live, active: widget.on, onChanged: (l) => widget.onText(l.fence));
    if (fencedBook(t) case final id?) return IgnorePointer(child: BookBlock(id: id, bare: true));
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md),
      child: MarkdownBody(
        data: prepRich(t),
        builders: {
          'pre': RichBlockBuilder(styleSheet: mdStyle(context)),
          'math': InlineMathBuilder(),
          ...InkBuilder.both(),
        },
        inlineSyntaxes: [InlineMathSyntax(), GapSyntax(), MarkSyntax()],
        checkboxBuilder: _check,
        styleSheet: mdStyle(context),
      ),
    );
  }

  Widget _note(String file) {
    final title = file.split('/').last.replaceAll(RegExp(r'\.md$'), '');
    final note = Vault.instance.byTitle(title);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.md, Sp.sm),
          child: Row(
            children: [
              Icon(Ic.notebook, size: 15, color: C.text2),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md),
                ),
              ),
              if (note?.folder.isNotEmpty ?? false)
                Text(
                  note!.folder,
                  style: TextStyle(fontSize: Fs.xs, color: C.faint),
                ),
            ],
          ),
        ),
        Container(height: 1, color: C.lineSoft),
        Expanded(
          child: note == null
              ? Center(
                  child: Text(
                    tr('This note is no longer in the vault', 'Esta nota ya no está en la bóveda'),
                    style: TextStyle(color: C.faint, fontSize: Fs.sm),
                  ),
                )
              : ShaderMask(
                  shaderCallback: (r) =>
                      const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white, Colors.transparent], stops: [0, .78, 1]).createShader(r),
                  blendMode: BlendMode.dstIn,
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md),
                    child: MarkdownBody(
                      data: prepRich(_wiki(_asked(note.body.length > 1400 ? note.body.substring(0, 1400) : note.body))),
                      builders: {
                        'pre': RichBlockBuilder(styleSheet: mdStyle(context)),
                        'math': InlineMathBuilder(),
          ...InkBuilder.both(),
                      },
                      inlineSyntaxes: [InlineMathSyntax(), GapSyntax(), MarkSyntax()],
                      checkboxBuilder: _check,
                      styleSheet: mdStyle(context),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _image(String path) {
    final f = File(path);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: f.existsSync() ? Image.file(f, fit: BoxFit.cover, filterQuality: FilterQuality.medium) : Center(child: Icon(Ic.imagePlus, size: 22, color: C.faint)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, Sp.sm),
          child: Text(
            path.split(RegExp(r'[\\/]')).last,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  Widget _file(String path) {
    final (icon, color) = fileKind(path);
    final f = File(path);
    final size = f.existsSync() ? f.lengthSync() : null;
    return Padding(
      padding: const EdgeInsets.all(Sp.lg),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: sqBox(color: color.withValues(alpha: .12), r: R.sm, border: color.withValues(alpha: .25)),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  path.split(RegExp(r'[\/]')).last,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md),
                ),
                const SizedBox(height: 2),
                Text(
                  size == null
                      ? tr('File not found', 'No se encuentra el archivo')
                      : tr('${path.split('.').last.toUpperCase()} · ${size < 1024 * 1024 ? '${(size / 1024).ceil()} KB' : '${(size / 1048576).toStringAsFixed(1)} MB'} · ${touchUI(context) ? 'double-tap' : 'double-click'} to open', tr('${path.split('.').last.toUpperCase()} · ${size < 1024 * 1024 ? '${(size / 1024).ceil()} KB' : '${(size / 1048576).toStringAsFixed(1)} MB'} · ${touchUI(context) ? 'double-tap' : 'double-click'} to open', '${path.split('.').last.toUpperCase()} · ${size < 1024 * 1024 ? '${(size / 1024).ceil()} KB' : '${(size / 1048576).toStringAsFixed(1)} MB'} · ${touchUI(context) ? 'toca dos veces' : 'doble clic'} para abrir')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Fs.xs, color: C.faint),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _link(String url) {
    final u = Uri.tryParse(url);
    return Padding(
      padding: const EdgeInsets.all(Sp.lg),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: sqBox(color: C.s5, r: R.sm, border: C.line),
            child: Icon(Ic.link, size: 16, color: C.text2),
          ),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  u?.host.replaceFirst('www.', '') ?? url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md),
                ),
                const SizedBox(height: 2),
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Fs.xs, color: C.faint),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupFrame extends StatelessWidget {
  const _GroupFrame({required this.node, required this.on});
  final Map<String, dynamic> node;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final color = _color(node['color']);
    final label = (node['label'] as String?) ?? '';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: AnimatedContainer(
            duration: Mo.fast,
            decoration: BoxDecoration(
              color: color == null ? C.veil(.02) : tintBg(color, C.light ? .12 : .045),
              borderRadius: BorderRadius.circular(R.lg + 6),
              border: Border.all(color: on ? C.text.withValues(alpha: .6) : (color?.withValues(alpha: .22) ?? C.line), width: on ? 1.5 : 1),
            ),
          ),
        ),
        if (label.isNotEmpty)
          Positioned(
            left: 0,
            top: -30,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color == null ? C.s5 : Color.alphaBlend(tintBg(color, .16), C.light ? C.s4 : Colors.transparent),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: C.line),
              ),
              child: Text(
                label,
                style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: color == null ? C.text2 : C.ink(color)),
              ),
            ),
          ),
      ],
    );
  }
}

class _Dots extends CustomPainter {
  _Dots(this.pan, this.zoom);
  final Offset pan;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = C.light ? C.s3 : C.bg);
    if (!C.light) {
      canvas.drawRect(
        rect,
        Paint()..shader = RadialGradient(center: const Alignment(0, -.35), radius: 1.1, colors: [Colors.white.withValues(alpha: .035), Colors.white.withValues(alpha: 0)]).createShader(rect),
      );
    }
    var g = 28.0 * zoom;
    while (g < 16) {
      g *= 2;
    }
    final ox = pan.dx % g, oy = pan.dy % g;
    final pts = <Offset>[];
    for (var x = ox; x < size.width; x += g) {
      for (var y = oy; y < size.height; y += g) {
        pts.add(Offset(x, y));
      }
    }
    canvas.drawPoints(
      PointMode.points,
      pts,
      Paint()
        ..color = C.light ? C.ghost : C.s6
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Dots o) => o.pan != pan || o.zoom != zoom;
}

class _Edges extends CustomPainter {
  _Edges(this.nodes, this.edges, this.selected, this.linkFrom, this.linkTo);
  final List<Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> edges;
  final String? selected;
  final (String, String)? linkFrom;
  final Offset? linkTo;

  static Offset _dir(String side) => switch (side) {
    'top' => const Offset(0, -1),
    'bottom' => const Offset(0, 1),
    'left' => const Offset(-1, 0),
    _ => const Offset(1, 0),
  };

  static (Offset, Offset, Offset, Offset) _curve(Rect a, String sa, Rect b, String sb) {
    final p0 = _BoardEditorState._anchor(a, sa), p3 = _BoardEditorState._anchor(b, sb);
    final k = ((p3 - p0).distance * .4).clamp(12.0, 160.0);
    return (p0, p0 + _dir(sa) * k, p3 + _dir(sb) * k, p3);
  }

  static Offset mid(Rect a, String sa, Rect b, String sb) {
    final (p0, p1, p2, p3) = _curve(a, sa, b, sb);
    return (p0 + p1 * 3 + p2 * 3 + p3) / 8;
  }

  void _arrow(Canvas canvas, Offset tip, Offset from, Paint p) {
    final d = (tip - from);
    final u = d / max(d.distance, .001);
    final n = Offset(-u.dy, u.dx);
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((tip - u * 11 + n * 5.5).dx, (tip - u * 11 + n * 5.5).dy)
      ..lineTo((tip - u * 11 - n * 5.5).dx, (tip - u * 11 - n * 5.5).dy)
      ..close();
    canvas.drawPath(path, Paint()..color = p.color);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(_o, _o);
    final byId = {for (final n in nodes) n['id']: n};
    for (final e in edges) {
      final a = byId[e['fromNode']], b = byId[e['toNode']];
      if (a == null || b == null) continue;
      final ra = _rectOf(a), rb = _rectOf(b);
      final sa = e['fromSide'] as String? ?? _BoardEditorState._sideNear(ra, rb.center);
      final sb = e['toSide'] as String? ?? _BoardEditorState._sideNear(rb, ra.center);
      final (p0, p1, p2, p3) = _curve(ra, sa, rb, sb);
      final on = e['id'] == selected;
      final c = _edgeColor(e['color']) ?? (on ? C.text : (C.light ? C.dim : const Color(0xFF6A6A6A)));
      final paint = Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = on ? 2.2 : 1.6
        ..strokeCap = StrokeCap.round;
      final end = p3 + _dir(sb) * 2;
      canvas.drawPath(
        Path()
          ..moveTo(p0.dx, p0.dy)
          ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, end.dx, end.dy),
        paint,
      );
      if ((e['toEnd'] ?? 'arrow') == 'arrow') _arrow(canvas, end, p2, paint);
      if (e['fromEnd'] == 'arrow') _arrow(canvas, p0, p1, paint);
    }
    final lf = linkFrom, lt = linkTo;
    if (lf != null && lt != null && byId[lf.$1] != null) {
      final p0 = _BoardEditorState._anchor(_rectOf(byId[lf.$1]!), lf.$2);
      final p1 = p0 + _dir(lf.$2) * max(40.0, (lt - p0).distance * .4);
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..quadraticBezierTo(p1.dx, p1.dy, lt.dx, lt.dy);
      final paint = Paint()
        ..color = C.text2
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 10) {
          canvas.drawPath(m.extractPath(d, min(d + 6, m.length)), paint);
        }
      }
      canvas.drawCircle(lt, 4, Paint()..color = C.text2);
    }
  }

  @override
  bool shouldRepaint(_Edges o) => true;
}
