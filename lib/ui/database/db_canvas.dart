import 'dart:convert';
import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/db_spread.dart';
import '../common.dart';
import '../kit.dart';
import 'db_actions.dart';
import 'db_card.dart';
import 'db_cells.dart';
import 'db_cover.dart';

const double _o = 100000;
const double _edge = 14;
const _least = .2, _most = 2.0;

class DbCanvas extends StatefulWidget {
  const DbCanvas({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  State<DbCanvas> createState() => _DbCanvasState();
}

class _DbCanvasState extends State<DbCanvas> with SingleTickerProviderStateMixin {
  late final AnimationController _cam;
  final _focus = FocusNode(debugLabel: 'lienzo de fichas');
  final _tall = <String, double>{};
  final _faces = <String, (Object, Widget)>{};
  final _sel = <String>{};
  final _undo = <String>[], _redo = <String>[];

  Offset _pan = Offset.zero;
  double _zoom = 1, _z0 = 1;
  Size _view = Size.zero;
  bool _ready = false, _moved = false, _due = false, _guessed = false, _shown = true;
  VoidCallback? _step;

  String? _hot;

  String? _pull;
  Set<String> _held = {};
  String? _heldZone;
  Offset _raw = Offset.zero, _given = Offset.zero;
  Offset? _finger;
  String _before = '';
  List<(Offset, Offset)> _guides = const [];

  String? _from;
  Offset? _tip;
  Offset? _m0, _m1;

  Database get db => widget.db;
  DbView get view => widget.view;
  DbSpread get s => view.spread;

  @override
  void initState() {
    super.initState();
    _cam = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
    if (s.cam case (final x, final y, final z) when !widget.embedded) {
      _pan = Offset(x, y);
      _zoom = z.clamp(_least, _most);
      _ready = true;
    }
  }

  @override
  void dispose() {
    if (!widget.embedded && _moved) {
      s.cam = (_pan.dx, _pan.dy, _zoom);
      Vault.instance.keepDb(db);
    }
    _cam.dispose();
    _focus.dispose();
    super.dispose();
  }

  double _high(DbRow r, double wide) => _tall[r.id] ?? guessTall(db, view, r, wide);

  void _sized(String id, double h) {
    if (((_tall[id] ?? 0) - h).abs() < .5) return;
    _tall[id] = h;
    if (_due) return;
    _due = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _due = false;
      if (!mounted) return;
      setState(() {
        if (!_guessed || _undo.isNotEmpty || _held.isNotEmpty) return;
        _guessed = false;
        s.places.clear();
        placeNew(s, widget.rows, _high);
        if (!_moved) _open();
      });
    });
  }

  Rect _rect(DbRow r) => cardRect(s, r, _high);
  Offset _scene(Offset p) => (p - _pan) / _zoom;
  Offset get _middle => _scene(_view.center(Offset.zero));
  Rect get _seen => Rect.fromPoints(_scene(Offset.zero), _scene(_view.bottomRight(Offset.zero))).inflate(200 / _zoom);


  void _halt() {
    _cam.stop();
    if (_step != null) _cam.removeListener(_step!);
    _step = null;
  }

  void _glide(double zoom, Offset pan) {
    _halt();
    _moved = true;
    if (reduceMotion) {
      return setState(() {
        _zoom = zoom;
        _pan = pan;
      });
    }
    final z0 = _zoom, half = _view.center(Offset.zero), c0 = _middle, c1 = (half - pan) / zoom;
    _step = () => setState(() {
          final t = Mo.settle.transform(_cam.value);
          _zoom = z0 * pow(zoom / z0, t);
          _pan = half - Offset.lerp(c0, c1, t)! * _zoom;
        });
    _cam
      ..addListener(_step!)
      ..forward(from: 0);
  }

  void _zoomAt(double z, Offset at) {
    final to = z.clamp(_least, _most), p = _scene(at);
    _moved = true;
    setState(() {
      _zoom = to;
      _pan = at - p * to;
    });
  }

  void _zoomBy(double k) {
    final z = (_zoom * k).clamp(_least, _most);
    _glide(z, _view.center(Offset.zero) - _middle * z);
  }

  (double, Offset) _whole() {
    final b = spreadBounds(s, widget.rows, _high);
    if (b == null) return (1, _view.center(Offset.zero));
    final low = widget.embedded ? 16.0 : 84.0, side = _view.width < 600 ? 16.0 : 40.0;
    final z = min((_view.width - side * 2) / b.width, (_view.height - 24 - low) / b.height).clamp(_least, 1.0);
    return (z, Offset(_view.width / 2, 24 + (_view.height - 24 - low) / 2) - b.center * z);
  }

  void _open() {
    final (z, pan) = _whole();
    _zoom = max(z, _view.width < 600 ? .75 : .45);
    _pan = z < _zoom ? const Offset(Sp.xl, Sp.xl) - spreadBounds(s, widget.rows, _high)!.topLeft * _zoom : pan;
  }


  String _snap() => jsonEncode(s.toJson()..remove('cam'));

  void _change(VoidCallback f) {
    _before = _snap();
    f();
    _keep();
  }

  void _keep() {
    if (_before != _snap()) {
      _undo.add(_before);
      if (_undo.length > 60) _undo.removeAt(0);
      _redo.clear();
      saveDb(db);
    }
    setState(() {});
  }

  void _back(List<String> from, List<String> to) {
    if (from.isEmpty) return;
    to.add(_snap());
    s.take(DbSpread.fromJson(jsonDecode(from.removeLast())));
    saveDb(db);
    setState(() {});
  }

  void _grab({String? id, DbZone? zone}) {
    _halt();
    _focus.requestFocus();
    _before = _snap();
    _raw = _given = Offset.zero;
    setState(() {
      _heldZone = zone?.id;
      if (zone != null) {
        final z = zoneRect(zone);
        _held = {for (final r in db.rows) if (s.places.containsKey(r.id) && z.contains(_rect(r).center)) r.id};
      } else {
        if (!_sel.contains(id)) _sel.clear();
        _held = {..._sel, id!};
      }
    });
  }

  void _drag(Offset by) {
    _raw += by;
    var to = _raw;
    _guides = const [];
    if (_heldZone == null && !HardwareKeyboard.instance.isAltPressed) {
      Rect? box;
      final others = <Rect>[];
      for (final r in widget.rows) {
        final q = _rect(r);
        if (_held.contains(r.id)) {
          box = box?.expandToInclude(q) ?? q;
        } else if (q.overlaps(_seen)) {
          others.add(q);
        }
      }
      if (box != null) {
        final (fix, lines) = snapBox(box.shift(_raw - _given), others, 6 / _zoom);
        to = _raw + fix;
        _guides = lines;
      }
    }
    final d = to - _given;
    _given = to;
    setState(() {
      for (final id in _held) {
        final p = s.places[id];
        if (p != null) s.places[id] = (p.$1 + d.dx, p.$2 + d.dy, p.$3);
      }
      for (final z in s.zones) {
        if (z.id != _heldZone) continue;
        z.x += d.dx;
        z.y += d.dy;
      }
    });
  }

  void _drop() {
    _guides = const [];
    _held = {};
    _heldZone = null;
    _finger = null;
    _keep();
  }

  DbRow? _under(Offset p, {String? not}) => widget.rows.reversed.where((r) => r.id != not && _rect(r).inflate(8).contains(p)).firstOrNull;

  void _join(String a, String? b) {
    setState(() => _from = _tip = null);
    if (b == null || a == b) return;
    if (s.links.any((l) => l.from == a && l.to == b || l.from == b && l.to == a)) return;
    haptic();
    _change(() => s.links.add(DbLink(a, b)));
  }

  void _tapCard(DbRow r) {
    if (_from case final a?) return _join(a, r.id);
    final k = HardwareKeyboard.instance;
    if (k.isShiftPressed || k.isControlPressed || k.isMetaPressed) {
      _focus.requestFocus();
      return setState(() => _sel.contains(r.id) ? _sel.remove(r.id) : _sel.add(r.id));
    }
    openRow(context, db, r, among: widget.rows);
  }

  void _addAt(Offset p) {
    addRow(context, db, view);
    s.places[db.rows.last.id] = ((p.dx - DbSpread.wide / 2).roundToDouble(), (p.dy - 24).roundToDouble(), DbSpread.wide);
    saveDb(db);
  }

  Future<void> _newZone() async {
    final mine = [for (final r in widget.rows) if (_sel.contains(r.id)) _rect(r)];
    final name = await askText(context, tr('New zone', 'Nueva zona'), hint: tr('Name', 'Nombre'), ok: tr('Create', 'Crear'));
    if (name == null || !mounted) return;
    final b = mine.isEmpty ? Rect.fromCenter(center: _middle, width: 520, height: 320) : mine.reduce((a, b) => a.expandToInclude(b));
    _change(() => s.zones.add(mine.isEmpty
        ? DbZone(id: dbId(), name: name.trim(), x: b.left, y: b.top, w: b.width, h: b.height)
        : DbZone(id: dbId(), name: name.trim(), x: b.left - 20, y: b.top - 52, w: b.width + 40, h: b.height + 72)));
  }

  Future<void> _zoneMenu(DbZone z, Offset at) async {
    final r = await menuAt<Object>(context, at, [
      MenuOpt('name', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      MenuOpt('color', tr('Color', 'Color'), icon: Ic.palette, children: [
        MenuOpt(0, tr('No color', 'Sin color'), selected: z.color == null),
        for (final (i, c) in optionColors.indexed) MenuOpt(c, optionColorName(i), icon: Ic.dot, color: Color(c), selected: z.color == c),
      ]),
      MenuOpt('gone', tr('Remove the zone', 'Quitar la zona'), icon: Ic.x, divider: true),
    ], title: z.name.isEmpty ? tr('Zone', 'Zona') : z.name);
    if (r == null || !mounted) return;
    if (r is int) return _change(() => z.color = r == 0 ? null : r);
    if (r == 'gone') return _change(() => s.zones.remove(z));
    final n = await askText(context, tr('Rename zone', 'Renombrar zona'), initial: z.name, hint: tr('Name', 'Nombre'));
    if (n != null && mounted) _change(() => z.name = n.trim());
  }

  Future<void> _linkMenu(DbLink l, Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('text', l.label.isEmpty ? tr('Write on it…', 'Escribir en ella…') : tr('Change the text…', 'Cambiar el texto…'), icon: Ic.pencil),
      MenuOpt('gone', tr('Remove', 'Quitar'), icon: Ic.x, divider: true),
    ], title: tr('Line', 'Línea'));
    if (r == null || !mounted) return;
    if (r == 'gone') return _change(() => s.links.remove(l));
    final t = await askText(context, tr('What joins them?', '¿Qué las une?'), initial: l.label, hint: tr('For example: sequel', 'Por ejemplo: segunda parte'));
    if (t != null && mounted) _change(() => l.label = t.trim());
  }

  Future<void> _cardMenu(DbRow r, Offset at) async {
    final cover = db.coverOf(view);
    final v = await menuAt<String>(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      MenuOpt('join', tr('Join to another…', 'Unir con otra…'), icon: Ic.link),
      if (cover != null) MenuOpt('cover', r.cells[cover.id] is Map ? tr('Change the cover', 'Cambiar la portada') : tr('Add a cover', 'Poner portada'), icon: Ic.imagePlus),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy, divider: true),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true),
    ], title: rowName(db, r));
    if (v == null || !mounted) return;
    switch (v) {
      case 'open':
        await openRow(context, db, r, among: widget.rows);
      case 'join':
        _focus.requestFocus();
        setState(() => _from = r.id);
      case 'cover':
        await coverMenu(context, db, r, cover!, at);
      case 'copy':
        final c = db.copyRow(r), p = s.places[r.id];
        if (p != null) s.places[c.id] = (p.$1 + spreadGap, p.$2 + spreadGap, p.$3);
        saveDb(db);
      case 'delete':
        deleteRows(context, db, [r]);
    }
  }

  Future<void> _tidyMenu(Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('', tr('In a grid', 'En cuadrícula'), icon: Ic.layoutGrid),
      for (final (i, p) in db.props.where(groupable).indexed) MenuOpt(p.id, tr('By ${p.name.toLowerCase()}, with zones', 'Por ${p.name.toLowerCase()}, con zonas'), icon: propIcon(p.type), divider: i == 0),
    ], title: tr('Tidy up', 'Ordenar'));
    if (r == null || !mounted) return;
    final p = db.prop(r);
    _change(() => p == null ? tidy(s, widget.rows, _high) : tidyBy(s, p, widget.rows, _high));
    final (z, pan) = _whole();
    _glide(z, pan);
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent || !n.hasPrimaryFocus) return KeyEventResult.ignored;
    final k = e.logicalKey, hw = HardwareKeyboard.instance, ctrl = hw.isControlPressed || hw.isMetaPressed;
    if (k == LogicalKeyboardKey.escape && (_from != null || _sel.isNotEmpty)) {
      setState(() {
        _from = _tip = null;
        _sel.clear();
      });
      return KeyEventResult.handled;
    }
    if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) && _sel.isNotEmpty) {
      deleteRows(context, db, [for (final r in db.rows) if (_sel.contains(r.id)) r]);
      setState(_sel.clear);
      return KeyEventResult.handled;
    }
    if (!ctrl) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.keyZ) {
      hw.isShiftPressed ? _back(_redo, _undo) : _back(_undo, _redo);
    } else if (k == LogicalKeyboardKey.keyY) {
      _back(_redo, _undo);
    } else if (k == LogicalKeyboardKey.keyA) {
      setState(() => _sel.addAll([for (final r in widget.rows) r.id]));
    } else if (k == LogicalKeyboardKey.digit0) {
      final (z, pan) = _whole();
      _glide(z, pan);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }


  Widget _face(DbRow r, {required bool hot, required bool picked, required bool lifted}) {
    final look = (r, r.updated, db.updated, hot, picked, lifted, C.light, view.shape, view.cover, Lang.code);
    final had = _faces[r.id];
    if (had != null && had.$1 == look) return had.$2;
    final w = RepaintBoundary(child: SizedBox(width: double.infinity, child: DbCard(db: db, view: view, row: r, hot: hot, picked: picked, lifted: lifted)));
    _faces[r.id] = (look, w);
    return w;
  }

  Widget _card(DbRow r, bool touch) {
    final id = r.id, p = s.places[id]!, held = _held.contains(id) && _heldZone == null;
    final aimed = _from != null && _from != id && _tip != null && _under(_tip!, not: _from)?.id == id;
    final face = AnimatedScale(
      scale: held && !reduceMotion ? 1.02 : 1,
      duration: Mo.fast,
      curve: Mo.ease,
      child: _face(r, hot: _hot == id, picked: _sel.contains(id) || _from == id || aimed, lifted: held),
    );
    return Positioned(
      key: ValueKey(id),
      left: _o + p.$1 - _edge,
      top: _o + p.$2 - _edge,
      width: p.$3 + _edge * 2,
      child: MouseRegion(
        cursor: _from != null ? SystemMouseCursors.precise : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hot = id),
        onExit: (_) => setState(() => _hot = _hot == id ? null : _hot),
        child: Stack(clipBehavior: Clip.none, children: [
          Padding(
            padding: const EdgeInsets.all(_edge),
            child: _Measured(
              onSize: (h) => _sized(id, h),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _tapCard(r),
                onSecondaryTapUp: (d) => _cardMenu(r, d.globalPosition),
                onPanStart: touch ? null : (_) => _grab(id: id),
                onPanUpdate: touch ? null : (d) => _drag(d.delta),
                onPanEnd: touch ? null : (_) => _drop(),
                onPanCancel: touch ? null : (() => _held.isEmpty ? null : _drop()),
                onLongPressStart: !touch
                    ? null
                    : (d) {
                        haptic(true);
                        _finger = d.localPosition;
                        _grab(id: id);
                      },
                onLongPressMoveUpdate: !touch
                    ? null
                    : (d) {
                        _drag(d.localPosition - (_finger ?? d.localPosition));
                        _finger = d.localPosition;
                      },
                onLongPressEnd: !touch
                    ? null
                    : (d) {
                        final still = _raw.distance < 6;
                        _drop();
                        if (still) _cardMenu(r, d.globalPosition);
                      },
                child: CoverSpot(row: r, child: face),
              ),
            ),
          ),
          if (!touch && (_pull ?? _hot) == id && _held.isEmpty && !widget.embedded) ...[
            for (final a in const [Alignment.topCenter, Alignment.centerRight, Alignment.bottomCenter, Alignment.centerLeft])
              Positioned.fill(
                child: Align(
                  alignment: a,
                  child: Tooltip(
                    message: tr('Drag a line to another card', 'Arrastra una línea hasta otra ficha'),
                    waitDuration: const Duration(milliseconds: 700),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onPanStart: (_) => setState(() {
                        _pull = _from = id;
                        _tip = a.withinRect(_rect(r));
                      }),
                      onPanUpdate: (d) => setState(() => _tip = _tip! + d.delta),
                      onPanEnd: (_) {
                        _pull = null;
                        _join(id, _tip == null ? null : _under(_tip!, not: id)?.id);
                      },
                      onPanCancel: () => _pull = null,
                      child: SizedBox.square(
                        dimension: _edge * 2,
                        child: Center(child: Container(width: 10, height: 10, decoration: BoxDecoration(color: C.s2, shape: BoxShape.circle, border: Border.all(color: C.text2, width: 1.5)))),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              right: 0,
              bottom: 0,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) {
                    _pull = id;
                    _before = _snap();
                  },
                  onPanCancel: () => _pull = null,
                  onPanUpdate: (d) => setState(() {
                    final q = s.places[id]!;
                    s.places[id] = (q.$1, q.$2, (q.$3 + d.delta.dx).clamp(140, 560));
                  }),
                  onPanEnd: (_) {
                    _pull = null;
                    _keep();
                  },
                  child: const SizedBox.square(dimension: _edge * 2),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _zone(DbZone z, bool touch) {
    final color = z.color == null ? null : Color(z.color!), held = _heldZone == z.id;
    final name = z.name.isEmpty ? tr('Zone', 'Zona') : z.name;
    return Positioned(
      key: ValueKey('z${z.id}'),
      left: _o + z.x,
      top: _o + z.y,
      width: z.w,
      height: z.h,
      child: GestureDetector(
        onPanStart: touch ? null : (_) => _grab(zone: z),
        onPanUpdate: touch ? null : (d) => _drag(d.delta),
        onPanEnd: touch ? null : (_) => _drop(),
        onSecondaryTapUp: (d) => _zoneMenu(z, d.globalPosition),
        onLongPressStart: !touch
            ? null
            : (d) {
                haptic(true);
                _finger = d.localPosition;
                _grab(zone: z);
              },
        onLongPressMoveUpdate: !touch
            ? null
            : (d) {
                _drag(d.localPosition - (_finger ?? d.localPosition));
                _finger = d.localPosition;
              },
        onLongPressEnd: !touch ? null : (_) => _drop(),
        child: MouseRegion(
          cursor: held ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
          child: Stack(children: [
            Positioned.fill(
              child: AnimatedContainer(
                duration: Mo.fast,
                decoration: BoxDecoration(
                  color: color == null ? C.veil(.03) : tintBg(color, C.light ? .1 : .055),
                  borderRadius: BorderRadius.circular(R.xl),
                  border: Border.all(color: held ? C.lineStrong : (color == null ? C.line : C.vivid(color).withValues(alpha: .2))),
                ),
              ),
            ),
            Positioned(
              left: 14,
              top: 11,
              right: 14,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Builder(
                  builder: (bc) => Hover(
                    r: R.sm,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    onTap: widget.embedded ? null : () => _zoneMenu(z, belowOf(bc)),
                    builder: (_) => Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: color == null ? C.text2 : tintInk(color))),
                  ),
                ),
              ),
            ),
            if (!widget.embedded)
              Positioned(
                right: 0,
                bottom: 0,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeDownRight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) => _before = _snap(),
                    onPanUpdate: (d) => setState(() {
                      z.w = max(140, z.w + d.delta.dx);
                      z.h = max(100, z.h + d.delta.dy);
                    }),
                    onPanEnd: (_) => _keep(),
                    child: SizedBox.square(dimension: 30, child: CustomPaint(painter: _Corner(C.dim))),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _knot(DbLink l, Offset m) {
    return Positioned(
      left: _o + m.dx,
      top: _o + m.dy,
      child: FractionalTranslation(
        translation: const Offset(-.5, -.5),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: widget.embedded ? null : (d) => _linkMenu(l, d.globalPosition),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: l.label.isEmpty
                ? SizedBox.square(dimension: 26, child: Center(child: Container(width: 6, height: 6, decoration: BoxDecoration(color: C.dim, shape: BoxShape.circle))))
                : Container(
                    constraints: const BoxConstraints(maxWidth: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.pill), border: Border.all(color: C.line)),
                    child: Text(l.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.text2)),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _surface(bool touch) {
    final seen = _seen;
    final shown = {for (final r in widget.rows) r.id: r};
    final top = [for (final r in widget.rows) if (_held.contains(r.id)) r], flat = [for (final r in widget.rows) if (!_held.contains(r.id) && _rect(r).overlaps(seen)) r];
    final links = [for (final l in s.links) if (shown[l.from] != null && shown[l.to] != null) (l, shown[l.from]!, shown[l.to]!)];
    final cards = links.isEmpty ? const <Rect>[] : [for (final r in flat) _rect(r)];
    final knots = [
      for (final (l, a, b) in links)
        if (_Lines.spot(_rect(a), _rect(b), cards, l.label.isEmpty ? const Size.square(10) : Size(min(180, 24 + l.label.length * 6.5), 24)) case final m when seen.contains(m)) (l, m),
    ];
    final m = Matrix4.identity()
      ..translateByDouble(_pan.dx - _o * _zoom, _pan.dy - _o * _zoom, 0, 1)
      ..scaleByDouble(_zoom, _zoom, 1, 1);
    return Listener(
      onPointerDown: (_) => _halt(),
      onPointerSignal: (e) {
        if (e is! PointerScrollEvent) return;
        final ctrl = HardwareKeyboard.instance.isControlPressed;
        if (widget.embedded && !ctrl) return;
        GestureBinding.instance.pointerSignalResolver.register(e, (_) {
          _halt();
          if (ctrl) return _zoomAt(_zoom * (e.scrollDelta.dy > 0 ? .9 : 1.1), e.localPosition);
          _moved = true;
          setState(() => _pan -= HardwareKeyboard.instance.isShiftPressed ? Offset(e.scrollDelta.dy, 0) : e.scrollDelta);
        });
      },
      onPointerPanZoomStart: (_) => _z0 = _zoom,
      onPointerPanZoomUpdate: (e) {
        if (widget.embedded) return;
        if (e.scale != 1) return _zoomAt(_z0 * e.scale, e.localPosition);
        _moved = true;
        setState(() => _pan += e.panDelta);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _focus.requestFocus();
          setState(() {
            _sel.clear();
            _from = _tip = null;
          });
        },
        onDoubleTapDown: widget.embedded ? null : (d) => _addAt(_scene(d.localPosition)),
        onDoubleTap: widget.embedded ? null : () {},
        onScaleStart: (d) {
          _z0 = _zoom;
          if (!touch && HardwareKeyboard.instance.isShiftPressed) _m0 = _m1 = _scene(d.localFocalPoint);
        },
        onScaleUpdate: (d) {
          _moved = true;
          if (_m0 case final a?) {
            return setState(() {
              _m1 = _scene(d.localFocalPoint);
              final box = Rect.fromPoints(a, _m1!);
              _sel
                ..clear()
                ..addAll([for (final r in widget.rows) if (_rect(r).overlaps(box)) r.id]);
            });
          }
          if (d.pointerCount > 1 && d.scale != 1) {
            final at = d.localFocalPoint, p = _scene(at - d.focalPointDelta), z = (_z0 * d.scale).clamp(_least, _most);
            return setState(() {
              _zoom = z;
              _pan = at - p * z;
            });
          }
          setState(() => _pan += d.focalPointDelta);
        },
        onScaleEnd: (_) {
          if (_m0 == null) return;
          _focus.requestFocus();
          setState(() => _m0 = _m1 = null);
        },
        child: CustomPaint(
          painter: _Ground(_pan, _zoom, C.light),
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: _o * 2,
              maxWidth: _o * 2,
              minHeight: _o * 2,
              maxHeight: _o * 2,
              child: AnimatedOpacity(
                opacity: _shown ? 1 : 0,
                duration: reduceMotion || !_shown ? Duration.zero : Mo.fast,
                child: Transform(
                  transform: m,
                  child: Stack(clipBehavior: Clip.none, children: [
                    for (final z in s.zones) if (zoneRect(z).overlaps(seen)) _zone(z, touch),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _Lines(
                            () => [for (final (_, a, b) in links) (_rect(a), _rect(b))],
                            () => _from == null || _tip == null || shown[_from] == null ? null : (_rect(shown[_from]!), _tip!),
                            _guides,
                            _m0 == null ? null : Rect.fromPoints(_m0!, _m1!),
                            _zoom,
                          ),
                        ),
                      ),
                    ),
                    for (final (l, m) in knots) if (l.label.isEmpty) _knot(l, m),
                    for (final r in flat) _card(r, touch),
                    for (final (l, m) in knots) if (l.label.isNotEmpty) _knot(l, m),
                    for (final r in top) _card(r, touch),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tools(bool phone) {
    Widget line() => Container(width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: 6), color: C.line);
    final big = touchUI(context) ? 40.0 : 34.0;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: sqBox(color: C.s5, r: R.md + 2, border: C.line, shadow: Sh.float),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (!phone) IconBtn(Ic.plus, size: big, iconSize: 17, tip: tr('New card (double-click the canvas)', 'Nueva ficha (doble clic en el lienzo)'), onTap: () => _addAt(_middle)),
        IconBtn(Ic.layers, size: big, iconSize: 17, tip: _sel.isEmpty ? tr('Zone: Shift + drag picks the cards it goes around', 'Zona: con Mayús y arrastrando eliges las fichas que rodea') : tr('Zone around the selected cards', 'Zona alrededor de las elegidas'), onTap: _newZone),
        Builder(builder: (bc) => IconBtn(Ic.layoutGrid, size: big, iconSize: 17, tip: tr('Tidy up', 'Ordenar'), onTap: () => _tidyMenu(belowOf(bc)))),
        line(),
        IconBtn(Ic.undo2, size: big, iconSize: 17, tip: tr('Undo (Ctrl Z)', 'Deshacer (Ctrl Z)'), onTap: _undo.isEmpty ? null : () => _back(_undo, _redo)),
        IconBtn(Ic.redo2, size: big, iconSize: 17, tip: tr('Redo (Ctrl Shift Z)', 'Rehacer (Ctrl Mayús Z)'), onTap: _redo.isEmpty ? null : () => _back(_redo, _undo)),
        line(),
        if (!phone) ...[
          IconBtn(Ic.minus, size: big, iconSize: 17, tip: tr('Zoom out', 'Alejar'), onTap: () => _zoomBy(.8)),
          SizedBox(
            width: 46,
            child: Text('${(_zoom * 100).round()} %', textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, color: C.text2, fontWeight: FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          IconBtn(Ic.plus, size: big, iconSize: 17, tip: tr('Zoom in', 'Acercar'), onTap: () => _zoomBy(1.25)),
        ],
        IconBtn(Ic.maximize2, size: big, iconSize: 16, tip: tr('See everything (Ctrl 0)', 'Ver todo (Ctrl 0)'), onTap: () {
          final (z, pan) = _whole();
          _glide(z, pan);
        }),
      ]),
    );
  }

  String? _hint(bool touch) {
    if (_from != null && _tip == null) return tr('Now touch the card you want to join it to', 'Ahora toca la ficha con la que quieres unirla');
    if (db.rows.isEmpty) return touch ? tr('Double-tap to add the first card', 'Toca dos veces para poner la primera ficha') : tr('Double-click to add the first card', 'Doble clic para poner la primera ficha');
    if (widget.rows.isEmpty) return tr('No row fits what you asked for.', 'Ninguna fila cumple lo que pides.');
    if (_undo.isEmpty && s.links.isEmpty && s.zones.isEmpty) {
      return touch ? tr('Hold a card to move it. Let go without moving for more.', 'Mantén pulsada una ficha para moverla. Suéltala sin mover para ver más.') : tr('Put the cards where you like. From the edge of one, drag a line to another.', 'Pon las fichas donde quieras. Del borde de una, arrastra una línea hasta otra.');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context), phone = MediaQuery.sizeOf(context).width < 600;
    if (s.places.isEmpty && s.zones.isEmpty && widget.rows.isNotEmpty) {
      _guessed = true;
      if (_tall.isEmpty) _shown = false;
    }
    if (!_shown) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_shown) setState(() => _shown = true);
      });
    }
    placeNew(s, widget.rows, _high);
    final side = widget.embedded || phone ? 0.0 : pageSide(context);
    final hint = widget.embedded ? null : _hint(touch);
    final canvas = LayoutBuilder(builder: (context, c) {
      _view = c.biggest;
      if (!_ready && _view.shortestSide > 0) {
        _ready = true;
        _open();
      }
      return Stack(children: [
        Positioned.fill(child: _surface(touch)),
        if (!widget.embedded)
          Positioned(
            left: Sp.sm,
            right: Sp.sm,
            bottom: phone ? 104 + MediaQuery.viewPaddingOf(context).bottom : Sp.lg,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              IgnorePointer(
                child: AnimatedSwitcher(
                  duration: Mo.base,
                  child: hint == null
                      ? const SizedBox.shrink()
                      : Padding(
                          key: ValueKey(hint),
                          padding: const EdgeInsets.only(bottom: Sp.md),
                          child: Text(hint, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: _from == null ? C.faint : C.text)),
                        ),
                ),
              ),
              _tools(phone),
            ]),
          ),
      ]);
    });
    final framed = ClipRRect(borderRadius: BorderRadius.circular(phone ? 0 : R.lg), child: widget.embedded ? SizedBox(height: 380, child: canvas) : canvas);
    return Focus(focusNode: _focus, onKeyEvent: _key, child: Padding(padding: EdgeInsets.fromLTRB(side, 0, side, widget.embedded || phone ? 0 : Sp.md), child: framed));
  }
}

class _Measured extends SingleChildRenderObjectWidget {
  const _Measured({required this.onSize, required super.child});
  final ValueChanged<double> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) => _MeasuredBox(onSize);

  @override
  void updateRenderObject(BuildContext context, _MeasuredBox box) => box.onSize = onSize;
}

class _MeasuredBox extends RenderProxyBox {
  _MeasuredBox(this.onSize);
  ValueChanged<double> onSize;

  @override
  void performLayout() {
    super.performLayout();
    onSize(size.height);
  }
}

class _Ground extends CustomPainter {
  const _Ground(this.pan, this.zoom, this.light);
  final Offset pan;
  final double zoom;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = light ? C.s3 : C.s1);
    var g = 28.0 * zoom;
    while (g < 16) {
      g *= 2;
    }
    final dots = [for (var x = pan.dx % g; x < size.width; x += g) for (var y = pan.dy % g; y < size.height; y += g) Offset(x, y)];
    canvas.drawPoints(
      PointMode.points,
      dots,
      Paint()
        ..color = light ? C.ghost : C.s6
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Ground o) => o.pan != pan || o.zoom != zoom || o.light != light;
}

class _Corner extends CustomPainter {
  const _Corner(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromLTRB(size.width - 26, size.height - 26, size.width - 8, size.height - 8), .25, pi / 2 - .5, false, p);
  }

  @override
  bool shouldRepaint(_Corner o) => o.color != color;
}

class _Lines extends CustomPainter {
  _Lines(this.pairs, this.loose, this.guides, this.box, this.zoom);
  final List<(Rect, Rect)> Function() pairs;
  final (Rect, Offset)? Function() loose;
  final List<(Offset, Offset)> guides;
  final Rect? box;
  final double zoom;

  static (Offset, Offset) _out(Rect r, Offset to) {
    final d = to - r.center;
    if (d.dx.abs() * r.height > d.dy.abs() * r.width) return d.dx > 0 ? (r.centerRight, const Offset(1, 0)) : (r.centerLeft, const Offset(-1, 0));
    return d.dy > 0 ? (r.bottomCenter, const Offset(0, 1)) : (r.topCenter, const Offset(0, -1));
  }

  static (Offset, Offset, Offset, Offset) _curve(Rect a, Rect b) {
    final (p0, d0) = _out(a, b.center);
    final (p3, d3) = _out(b, a.center);
    final k = ((p3 - p0).distance * .4).clamp(10.0, 140.0);
    return (p0, p0 + d0 * k, p3 + d3 * k, p3);
  }

  static Offset spot(Rect a, Rect b, Iterable<Rect> cards, Size text) {
    final (p0, p1, p2, p3) = _curve(a, b);
    Offset at(double t) {
      final u = 1 - t;
      return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t);
    }

    var best = at(.5), least = double.infinity;
    for (final t in const [.5, .42, .58, .34, .66, .26, .74, .18, .82]) {
      final box = Rect.fromCenter(center: at(t), width: text.width, height: text.height);
      var over = 0.0;
      for (final c in cards) {
        if (c.overlaps(box)) over += c.intersect(box).size.width * c.intersect(box).size.height;
      }
      if (over == 0) return at(t);
      if (over < least) (best, least) = (at(t), over);
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(_o, _o);
    final p = Paint()
      ..color = C.dim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void curve(Offset a, Offset b, Offset c, Offset d) {
      canvas.drawPath(
          Path()
            ..moveTo(a.dx, a.dy)
            ..cubicTo(b.dx, b.dy, c.dx, c.dy, d.dx, d.dy),
          p);
      final back = c - d, u = back / max(back.distance, .001), n = Offset(-u.dy, u.dx);
      canvas.drawPath(
          Path()
            ..moveTo((d + u * 7 + n * 5).dx, (d + u * 7 + n * 5).dy)
            ..lineTo(d.dx, d.dy)
            ..lineTo((d + u * 7 - n * 5).dx, (d + u * 7 - n * 5).dy),
          p);
    }

    for (final (a, b) in pairs()) {
      final (p0, p1, p2, p3) = _curve(a, b);
      curve(p0, p1, p2, p3 + (p2 - p3) / max((p2 - p3).distance, .001) * 3);
    }
    if (loose() case (final a, final to)) {
      p.color = C.text2;
      final (p0, d0) = _out(a, to);
      curve(p0, p0 + d0 * max(24, (to - p0).distance * .35), Offset.lerp(p0, to, .75)!, to);
    }
    if (guides.isNotEmpty) {
      final g = Paint()
        ..color = C.muted
        ..strokeWidth = 1 / zoom;
      for (final (a, b) in guides) {
        canvas.drawLine(a, b, g);
      }
    }
    if (box case final b?) {
      final r = RRect.fromRectAndRadius(b, Radius.circular(R.xs / zoom));
      canvas.drawRRect(r, Paint()..color = C.veil(.05));
      canvas.drawRRect(
          r,
          Paint()
            ..color = C.muted
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1 / zoom);
    }
  }

  @override
  bool shouldRepaint(_Lines o) => true;
}
