import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/note_inks.dart' show stripInk;
import '../../logic/graph_model.dart';
import '../common.dart';
import '../dots.dart' show pigment;
import '../kit.dart';
import 'note_face.dart' show folderColor;
import 'notes_view.dart';
import '../../app/lang.dart';

abstract final class _G {
  static Color get bg => C.s2;
  static Color get line => C.light ? C.ghost : C.s7;
  static Color get node => C.muted;
  static Color get ghost => C.dim;
  static Color get tag => pigment(C.green);
  static Color get text => C.text2;
  static Color get panel => C.s5;
  static Color get field => C.s4;
  static Color get panelLine => C.line;
  static Color get muted => C.muted;
  static Color get faint => C.faint;
}

const _groupColors = [0xFF4F90EC, 0xFF98A2B3, 0xFFEC7096, 0xFFF2675A, 0xFFEFA03E, 0xFFF0C64C, 0xFF4DBD72, 0xFF45BFB4];
const _palette = [
  ..._groupColors,
  0xFFA3A3A3,
  0xFFFFFFFF, 0xFFD4D4D4, 0xFFA3A3A3, 0xFF6F6F6F, 0xFF333333, 0xFF1E2230, 0xFF1B1B1B, 0xFF000000,
];

int coverColor(Note n) => coverColors(n.cover.abs()).first.toARGB32();

class NoteGraph extends StatefulWidget {
  const NoteGraph({super.key});

  static bool debugPanel = false;

  @override
  State<NoteGraph> createState() => _NoteGraphState();
}

class _NoteGraphState extends State<NoteGraph> with SingleTickerProviderStateMixin {
  late GraphSettings _s = GraphSettings.fromJson(_loadSettings());
  late final Ticker _ticker = createTicker(_onTick);
  GraphSim? _sim;
  final Map<String, Offset> _keepPos = {};
  String _signature = '', _shape = '';

  double _scale = 1;
  Offset _pan = Offset.zero;
  Size _size = Size.zero;
  bool _fitted = false;

  bool _follow = false;

  String? _hover;
  String? _dragNode;
  Offset? _downAt;
  bool _moved = false;
  bool _panning = false;
  bool _panel = NoteGraph.debugPanel;
  final Set<String> _sections = {
    if (NoteGraph.debugPanel) ...['groups', 'more'],
  };
  final _focus = FocusNode();

  final Map<int, Offset> _pointers = {};
  double _pinchDist = 1;
  double _pinchScale = 1;
  Offset _pinchWorld = Offset.zero;
  Timer? _longPress;

  int _frame = 0;

  int _resetGen = 0;

  double? _reveal;
  List<GraphNode> _chrono = [];
  double? _intro;
  Map<String, double> _grow = const {};
  Map<String, int> _order = const {};

  void _stepIntro() {
    final t = _intro!;
    final n = _order.length;
    _grow = {
      for (final e in _order.entries)
        e.key: () {
          final x = ((t - (n <= 1 ? 0 : e.value / (n - 1)) * .65) / .35).clamp(0.0, 1.0);
          return 1 - pow(1 - x, 3).toDouble();
        }(),
    };
  }

  static Map? _loadSettings() {
    final raw = AppState.instance.setting<String?>('graph', null);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map;
    } catch (_) {
      return null;
    }
  }

  void _saveSettings() => AppState.instance.setSetting('graph', jsonEncode(_s.toJson()));

  void _wake() {
    if (!_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _longPress?.cancel();
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  String? get _focusNote => NoteNav.instance.open ?? NoteNav.instance.lastNote;

  void _rebuild(Vault v) {
    var h = v.notes.length;
    for (final n in v.notes.values) {
      h = h * 31 ^ n.updated.millisecondsSinceEpoch;
    }
    final sig = '$h|${jsonEncode(_s.toJson())}|${_s.local ? _focusNote : ''}';
    if (sig == _signature && _sim != null) return;
    _signature = sig;
    final shape = '$h|${_s.search}|${_s.tags}|${_s.existingOnly}|${_s.orphans}|${_s.local}|${_s.depth}|${_s.local ? _focusNote : ''}';
    final same = shape == _shape && _sim != null, warm = _sim?.alpha ?? 0;
    _shape = shape;
    for (final n in _sim?.nodes ?? const <GraphNode>[]) {
      _keepPos[n.id] = n.pos;
    }
    final (nodes, edges) = buildGraph(v.notes.values, _s, focus: _focusNote);
    _frame++;
    final ids = {for (final n in nodes) n.id};
    _keepPos.removeWhere((id, _) => !ids.contains(id));
    if (_hover != null && !ids.contains(_hover)) _hover = null;
    if (_dragNode != null && !ids.contains(_dragNode)) {
      _dragNode = null;
      _downAt = null;
    }
    if (_s.coverColors) {
      for (final n in nodes) {
        final note = n.noteId == null ? null : v.notes[n.noteId];
        if (note != null) n.tint = coverColor(note);
      }
    } else {
      for (final n in nodes) {
        final note = n.noteId == null ? null : v.notes[n.noteId];
        if (note == null || note.folder.isEmpty) continue;
        n.tint = folderColor(note.folder).toARGB32();
      }
    }
    var fresh = 0;
    for (final n in nodes) {
      final p = _keepPos[n.id];
      if (p != null) {
        n.pos = p;
      } else {
        fresh++;
      }
    }
    final first = _sim == null;
    _sim = GraphSim(nodes, edges, _s);
    if (fresh > nodes.length / 2) {
      _sim!.warmUp(first && !reduceMotion ? 160 : 400);
      _fitted = false;
      if (first && !reduceMotion && nodes.length > 1) {
        final byDeg = [...nodes]..sort((a, b) => b.degree.compareTo(a.degree));
        _order = {for (final (i, n) in byDeg.indexed) n.id: i};
        _intro = 0;
        _stepIntro();
      }
    } else {
      _sim!.alpha = same ? warm : .35;
    }
    _wake();
  }

  ({Offset from, double zoom, double to, GraphNode node, bool open})? _trip;
  Duration? _tripAt;
  String? _lastFocus;

  void _travel(GraphNode n, {bool open = true}) {
    if (reduceMotion || _size == Size.zero) {
      if (open) _openNode(n);
      return;
    }
    _follow = false;
    _tripAt = null;
    _trip = (from: _toWorld(_size.center(Offset.zero)), zoom: _scale, to: open ? (_scale * 1.7).clamp(1.5, 4.0) : _scale, node: n, open: open);
    _wake();
    setState(() {});
  }

  void _stepTrip(Duration at) {
    final trip = _trip!;
    final start = _tripAt ??= at;
    final t = ((at - start).inMilliseconds / 420).clamp(0.0, 1.0);
    final e = Mo.move.transform(t);
    _scale = trip.zoom * pow(trip.to / trip.zoom, e);
    _pan = _size.center(Offset.zero) - Offset.lerp(trip.from, trip.node.pos, e)! * _scale;
    if (t < 1) return;
    _trip = _tripAt = null;
    if (trip.open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openNode(trip.node);
      });
    }
  }

  void _onTick(Duration at) {
    final sim = _sim;
    if (sim == null || !mounted) return;
    var changed = false;
    if (_trip != null) {
      _stepTrip(at);
      changed = true;
    }
    if (sim.active) {
      sim.tick();
      changed = true;
    }
    if (_intro != null) {
      _intro = _intro! + 1 / 75;
      if (_intro! >= 1) {
        _intro = null;
        _grow = const {};
      } else {
        _stepIntro();
      }
      changed = true;
    }
    if (_reveal != null) {
      _reveal = _reveal! + 1 / 360;
      if (_reveal! >= 1) _reveal = null;
      changed = true;
    }
    if (!_fitted && _size != Size.zero && sim.nodes.isNotEmpty) {
      _fit();
      _fitted = _follow = true;
      changed = true;
    } else if (_follow && _trip == null) {
      if (_fit(reduceMotion ? 1 : .1)) {
        changed = true;
      } else if (!changed) {
        _follow = false;
      }
    }
    if (changed) {
      _frame++;
      setState(() {});
    } else {
      _ticker.stop();
    }
  }

  bool _fit([double k = 1]) {
    final ns = _sim?.nodes ?? const <GraphNode>[];
    if (ns.isEmpty || _size == Size.zero) return false;
    var r = Rect.fromCircle(center: ns.first.pos, radius: 1);
    for (final n in ns) {
      r = r.expandToInclude(Rect.fromCircle(center: n.pos, radius: 1));
    }
    r = r.inflate(_size.width < 600 ? 44 : 90);
    final to = min(_size.width / r.width, _size.height / r.height).clamp(.15, 1.6);
    final middle = _size.center(Offset.zero), eye = Offset.lerp(_toWorld(middle), r.center, k)!;
    final left = (to / _scale - 1).abs() > .004 || (eye - r.center).distance * to > .5;
    _scale += (to - _scale) * k;
    _pan = middle - eye * _scale;
    return left;
  }

  Offset _toWorld(Offset p) => (p - _pan) / _scale;

  double _radius(GraphNode n) => min(18.0, 4.5 + 2.2 * sqrt(n.degree.toDouble())) * _s.nodeSize;

  List<GraphNode> get _visible {
    final ns = _sim?.nodes ?? const <GraphNode>[];
    if (_reveal == null) return ns;
    final shown = _chrono.take((_chrono.length * _reveal!).ceil()).map((n) => n.id).toSet();
    return ns.where((n) => shown.contains(n.id)).toList();
  }

  GraphNode? _hit(Offset screen) {
    final w = _toWorld(screen);
    GraphNode? best;
    var bestD = double.infinity;
    for (final n in _visible) {
      final d = (n.pos - w).distance;
      if (d <= _radius(n) + 6 / _scale && d < bestD) {
        best = n;
        bestD = d;
      }
    }
    return best;
  }

  GraphNode? _byId(String? id) => id == null ? null : _sim?.nodes.where((x) => x.id == id).firstOrNull;

  void _zoomAt(Offset at, double factor) {
    _follow = false;
    final w = _toWorld(at);
    setState(() {
      _scale = (_scale * factor).clamp(.08, 6.0);
      _pan = at - w * _scale;
    });
  }

  void _endDrag() {
    final n = _byId(_dragNode);
    if (n != null) {
      n.fixed = false;
      _sim?.alphaTarget = 0;
    }
    _dragNode = null;
    _panning = false;
    _downAt = null;
    _longPress?.cancel();
  }

  void _startPinch() {
    final ps = _pointers.values.take(2).toList();
    _pinchDist = max(1.0, (ps[0] - ps[1]).distance);
    _pinchScale = _scale;
    _pinchWorld = _toWorld((ps[0] + ps[1]) / 2);
  }

  void _updatePinch() {
    final ps = _pointers.values.take(2).toList();
    final mid = (ps[0] + ps[1]) / 2;
    final d = max(1.0, (ps[0] - ps[1]).distance);
    setState(() {
      _scale = (_pinchScale * d / _pinchDist).clamp(.08, 6.0);
      _pan = mid - _pinchWorld * _scale;
    });
  }

  void _openNode(GraphNode n) {
    if (n.kind == GraphKind.note) {
      NoteNav.instance.openNote(n.noteId);
    } else if (n.kind == GraphKind.tag) {
      NoteNav.instance.filter(tag: n.label.substring(1));
    } else {
      NoteNav.instance.openNote(Vault.instance.newNote(title: n.label).id);
    }
  }

  Future<void> _menu(GraphNode n, Offset at) async {
    _longPress?.cancel();
    final r = await menuAt<String>(context, at, [
      MenuOpt('open', n.kind == GraphKind.ghost ? tr('Create note', 'Crear nota') : (n.kind == GraphKind.tag ? tr('See notes with this tag', 'Ver notas con la etiqueta') : tr('Open', 'Abrir')),
          icon: n.kind == GraphKind.ghost ? Ic.plus : (n.kind == GraphKind.tag ? Ic.hash : Ic.maximize2)),
      if (n.kind == GraphKind.note) ...[
        MenuOpt('local', tr('See its local graph', 'Ver su grafo local'), icon: Ic.graph),
        MenuOpt('link', tr('Copy link', 'Copiar enlace'), icon: Ic.link),
        MenuOpt('delete', tr('Delete note', 'Borrar nota'), icon: Ic.trash2, danger: true, divider: true),
      ],
    ], title: n.label);
    if (!mounted || r == null) return;
    switch (r) {
      case 'open':
        _openNode(n);
      case 'local':
        NoteNav.instance.lastNote = n.noteId;
        _set(() {
          _s.local = true;
          _fitted = false;
        }, forces: true);
      case 'link':
        Clipboard.setData(ClipboardData(text: '[[${n.label}]]'));
      case 'delete':
        final note = Vault.instance.notes[n.noteId];
        if (note == null) return;
        final ok = await confirmSq(context, tr('Delete "${note.title.isEmpty ? 'Untitled' : note.title}"?', '¿Borrar «${note.title.isEmpty ? 'Sin título' : note.title}»?'), tr('The note is deleted from the vault.', 'La nota se borra de la bóveda.'));
        if (!mounted || !ok) return;
        if (Vault.instance.notes[note.id] == null) return;
        if (NoteNav.instance.lastNote == note.id) NoteNav.instance.lastNote = null;
        _keepPos.remove(n.id);
        Vault.instance.deleteNote(note);
    }
  }

  void _animate() {
    final ns = [...?_sim?.nodes]..sort((a, b) => (a.created ?? DateTime(2000)).compareTo(b.created ?? DateTime(2000)));
    setState(() {
      _chrono = ns;
      _reveal = 0;
    });
    _wake();
  }

  void _reset() {
    final before = jsonEncode(_s.toJson());
    void put(GraphSettings to) => _set(() {
          _s = to;
          _fitted = false;
          _resetGen++;
        }, forces: true);
    put(GraphSettings()..groups = _s.groups);
    toast(context, tr('Graph settings reset', 'Ajustes del grafo restablecidos'), onUndo: () {
      if (mounted) put(GraphSettings.fromJson(jsonDecode(before) as Map));
    });
  }

  bool get _changed {
    final now = _s.toJson()..remove('groups'), base = GraphSettings().toJson()..remove('groups');
    return jsonEncode(now) != jsonEncode(base);
  }

  void _set(VoidCallback f, {bool forces = false}) {
    setState(f);
    _saveSettings();
    if (forces) _sim?.reheat(.6);
    _wake();
  }

  KeyEventResult _key(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final step = HardwareKeyboard.instance.isShiftPressed ? 140.0 : 40.0;
    final c = Offset(_size.width / 2, _size.height / 2);
    final k = e.logicalKey;
    if (const [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown].contains(k)) _follow = false;
    if (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd) {
      _zoomAt(c, 1.2);
    } else if (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract) {
      _zoomAt(c, 1 / 1.2);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      setState(() => _pan += Offset(step, 0));
    } else if (k == LogicalKeyboardKey.arrowRight) {
      setState(() => _pan -= Offset(step, 0));
    } else if (k == LogicalKeyboardKey.arrowUp) {
      setState(() => _pan += Offset(0, step));
    } else if (k == LogicalKeyboardKey.arrowDown) {
      setState(() => _pan -= Offset(0, step));
    } else if (k == LogicalKeyboardKey.escape && _panel) {
      setState(() => _panel = false);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    context.watch<NoteNav>();
    final accent = _s.colors['accent'] != null ? Color(_s.colors['accent']!) : Tq.of(context).accent;
    _rebuild(v);
    final sim = _sim!;
    final here = _s.local ? _focusNote : null;
    if (here != _lastFocus) {
      final to = _lastFocus == null ? null : _byId(here);
      _lastFocus = here;
      if (to != null && _fitted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _travel(to, open: false);
        });
      }
    }
    final hovered = (_trip?.open ?? false) ? _trip!.node.id : _hover ?? _dragNode;
    final neighbors = <String>{if (hovered != null) hovered};
    if (hovered != null) {
      for (final e in sim.edges) {
        if (e.a == hovered) neighbors.add(e.b);
        if (e.b == hovered) neighbors.add(e.a);
      }
    }
    final hoverNode = _byId(_hover);
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.lg),
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: (_, e) => _key(e),
        child: Stack(
          children: [
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, c) {
                  _size = c.biggest;
                  return MouseRegion(
                    cursor: _dragNode != null ? SystemMouseCursors.grabbing : (_hover != null ? SystemMouseCursors.click : SystemMouseCursors.basic),
                    onHover: (e) {
                      final h = _hit(e.localPosition)?.id;
                      if (h != _hover) setState(() => _hover = h);
                    },
                    onExit: (_) => setState(() => _hover = null),
                    child: Listener(
                      onPointerSignal: (e) {
                        if (e is PointerScrollEvent && _trip == null) _zoomAt(e.localPosition, e.scrollDelta.dy > 0 ? 1 / 1.12 : 1.12);
                      },
                      onPointerDown: (e) {
                        _focus.requestFocus();
                        _follow = false;
                        if (_trip?.open ?? false) return;
                        _trip = null;
                        final n = _hit(e.localPosition);
                        if (e.buttons == kSecondaryMouseButton) {
                          if (n != null) _menu(n, e.position);
                          return;
                        }
                        _pointers[e.pointer] = e.localPosition;
                        if (_pointers.length >= 2) {
                          _endDrag();
                          _startPinch();
                          return;
                        }
                        _downAt = e.localPosition;
                        _longPress?.cancel();
                        if (n != null && e.kind == PointerDeviceKind.touch) {
                          final at = e.position;
                          _longPress = Timer(const Duration(milliseconds: 500), () {
                            if (!mounted || _moved || _pointers.length != 1) return;
                            _endDrag();
                            _menu(n, at);
                          });
                        }
                        _moved = false;
                        if (n != null) {
                          _dragNode = n.id;
                          n.fixed = true;
                          sim.alphaTarget = .3;
                          sim.reheat(.3);
                          _wake();
                        } else {
                          _panning = true;
                        }
                      },
                      onPointerMove: (e) {
                        if (_pointers.containsKey(e.pointer)) _pointers[e.pointer] = e.localPosition;
                        if (_pointers.length >= 2) {
                          _updatePinch();
                          return;
                        }
                        if (_downAt == null) return;
                        if ((e.localPosition - _downAt!).distance > (e.kind == PointerDeviceKind.touch ? 10 : 4)) {
                          _moved = true;
                          _longPress?.cancel();
                        }
                        final n = _byId(_dragNode);
                        if (n != null) {
                          n.pos = _toWorld(e.localPosition);
                          n.vel = Offset.zero;
                          _frame++;
                          setState(() {});
                        } else if (_panning) {
                          setState(() => _pan += e.delta);
                        }
                      },
                      onPointerUp: (e) {
                        final wasPinch = _pointers.length >= 2;
                        _pointers.remove(e.pointer);
                        if (wasPinch) {
                          _downAt = null;
                          return;
                        }
                        final n = _byId(_dragNode);
                        final tap = n != null && !_moved && _downAt != null;
                        _endDrag();
                        if (tap) _travel(n);
                      },
                      onPointerCancel: (e) {
                        _pointers.remove(e.pointer);
                        _endDrag();
                      },
                      child: RepaintBoundary(
                        child: CustomPaint(
                        size: Size.infinite,
                        painter: _GraphPainter(
                          frame: _frame,
                          nodes: _visible,
                          edges: sim.edges,
                          grow: _grow,
                          scale: _scale,
                          pan: _pan,
                          s: _s,
                          accent: accent,
                          hovered: hovered,
                          neighbors: neighbors,
                          focus: _s.local ? _focusNote : NoteNav.instance.open,
                          radius: _radius,
                        ),
                      ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: _panel
                  ? _settingsPanel(sim, accent)
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconBtn(Ic.maximize2, tip: tr('Fit', 'Encuadrar'), size: 40, iconSize: 17, onTap: () => setState(() => _fit())),
                        IconBtn(Ic.settings, tip: tr('Graph settings', 'Ajustes del grafo'), size: 40, iconSize: 17, onTap: () => setState(() => _panel = true)),
                      ],
                    ),
            ),
            if (_s.local)
              Positioned(
                left: 14,
                bottom: 12,
                child: IgnorePointer(
                  child: Text(tr('Local graph · depth ${_s.depth} · ${sim.nodes.length} notes', 'Grafo local · profundidad ${_s.depth} · ${sim.nodes.length} notas'), style: TextStyle(fontSize: Fs.xs, color: _G.faint, fontFeatures: [FontFeature.tabularFigures()])),
                ),
              ),
            if (hoverNode != null && hoverNode.kind == GraphKind.note && !(_panel && _size.width < 600))
              Positioned(left: 14, top: 12, child: IgnorePointer(child: _preview(hoverNode))),
            if (sim.nodes.isEmpty)
              EmptyState(icon: Ic.graph, title: tr('Nothing to show', 'Nada que mostrar'), subtitle: tr('No note matches these filters. Try removing one in Graph settings.', 'Ninguna nota cumple estos filtros. Prueba a quitar alguno en Ajustes del grafo.')),
          ],
        ),
      ),
    );
  }

  Widget _preview(GraphNode n) {
    final note = Vault.instance.notes[n.noteId];
    if (note == null) return const SizedBox();
    final body = stripInk(note.body).replaceAll(Note.linkRe, '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return Container(
      width: min(248.0, max(160.0, _size.width - 28)),
      padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md - 2, Sp.md, Sp.md - 2),
      decoration: BoxDecoration(
        color: _G.panel,
        borderRadius: BorderRadius.circular(R.md),
        border: Border.all(color: _G.panelLine),
        boxShadow: Sh.float,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            n.label,
            style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (note.folder.isNotEmpty) Text(note.folder, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: _G.faint)),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              body,
              style: TextStyle(fontSize: Fs.xs, height: 1.4, color: _G.muted),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 6),
          Text(tr('${n.degree} connections · ${note.words} words', '${n.degree} conexiones · ${note.words} palabras'), style: TextStyle(fontSize: Fs.xs, color: _G.faint, fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }

  Widget _colorRow(String label, String key, Color def) {
    final cur = _s.colors[key] != null ? Color(_s.colors[key]!) : def;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: _G.text))),
          Builder(
            builder: (ctx) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _pickColor(ctx, key, cur),
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(color: cur, shape: BoxShape.circle, border: Border.all(color: C.lineStrong)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickColor(BuildContext ctx, String key, Color cur) async {
    final box = ctx.findRenderObject() as RenderBox;
    final at = box.localToGlobal(Offset(box.size.width, box.size.height + 4));
    final size = MediaQuery.sizeOf(context);
    final r = await showMenu<int>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx - 196, at.dy, size.width - at.dx, size.height - at.dy),
      color: _G.panel,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.md - 2), side: BorderSide(color: _G.panelLine)),
      items: [
        PopupMenuItem<int>(
          enabled: false,
          padding: const EdgeInsets.all(10),
          child: Builder(
            builder: (mctx) => SizedBox(
              width: 176,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final c in _palette)
                    GestureDetector(
                      onTap: () => Navigator.pop(mctx, c),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(color: c == cur.toARGB32() ? C.text : C.line, width: c == cur.toARGB32() ? 2 : 1),
                          ),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => Navigator.pop(mctx, -1),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Text(tr('Default', 'Por defecto'), style: TextStyle(fontSize: Fs.sm, color: _G.muted)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ],
    );
    if (r == null) return;
    _set(() => r == -1 ? _s.colors.remove(key) : _s.colors[key] = r);
  }

  Widget _section(String key, String title, List<Widget> children) {
    final open = _sections.contains(key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => open ? _sections.remove(key) : _sections.add(key)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Sp.md - 2),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: open ? 0 : -.25,
                    duration: Mo.fast,
                    curve: Mo.ease,
                    child: Icon(Ic.mExpandMoreRounded, size: 14, color: _G.faint),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: Mo.base,
          curve: Mo.ease,
          alignment: Alignment.topCenter,
          child: open
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                )
              : const SizedBox(width: double.infinity),
        ),
        Container(height: 1, color: C.lineSoft),
      ],
    );
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged, Color accent) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            Expanded(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: _G.text)),
            ),
            const SizedBox(width: Sp.sm),
            AnimatedContainer(
              duration: Mo.fast,
              curve: Mo.ease,
              width: 30,
              height: 17,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(color: value ? accent : C.s7, borderRadius: BorderRadius.circular(9)),
              child: AnimatedAlign(
                duration: Mo.fast,
                curve: Mo.ease,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(color: value ? onAccent(accent) : C.faint, shape: BoxShape.circle),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _slider(String label, double value, double lo, double hi, ValueChanged<double> onChanged, Color accent, {int? steps, (String, String)? ends}) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: _G.text))),
          if (ends != null) Text(value <= lo + (hi - lo) * .4 ? ends.$1 : (value >= lo + (hi - lo) * .85 ? ends.$2 : ''), style: TextStyle(fontSize: Fs.xs, color: _G.faint)),
        ]),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 3,
            activeTrackColor: accent,
            inactiveTrackColor: C.s7,
            thumbColor: C.text,
            overlayColor: Colors.transparent,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            padding: EdgeInsets.zero,
          ),
          child: SizedBox(
            height: 32,
            child: Slider(value: value.clamp(lo, hi), min: lo, max: hi, divisions: steps, onChanged: onChanged),
          ),
        ),
      ],
    ),
  );

  InputDecoration _field(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: _G.faint, fontSize: Fs.sm),
    isDense: true,
    filled: true,
    fillColor: _G.field,
    contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(R.xs),
      borderSide: BorderSide(color: _G.panelLine),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(R.xs),
      borderSide: BorderSide(color: _G.panelLine),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(R.xs),
      borderSide: BorderSide(color: C.lineStrong),
    ),
  );

  Widget _settingsPanel(GraphSim sim, Color accent) {
    return Container(
      width: min(272.0, max(200.0, _size.width - 24)),
      constraints: BoxConstraints(maxHeight: max(200, _size.height - 24)),
      decoration: BoxDecoration(
        color: _G.panel,
        borderRadius: BorderRadius.circular(R.md),
        border: Border.all(color: _G.panelLine),
        boxShadow: Sh.modal,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.sm, Sp.sm, Sp.xs),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Graph settings', 'Ajustes del grafo'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text),
                  ),
                ),
                IconBtn(Ic.x, tip: tr('Close', 'Cerrar'), size: 40, iconSize: 15, onTap: () => setState(() => _panel = false)),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegTabs<bool>(
                    dense: true,
                    items: [(false, tr('All notes', 'Todas'), null), (true, tr('Around this one', 'Alrededor de esta'), null)],
                    value: _s.local,
                    onChanged: (v) => _set(() {
                      _s.local = v;
                      _fitted = false;
                    }, forces: true),
                  ),
                  if (_s.local) _slider(tr('How far: ${_s.depth} ${_s.depth == 1 ? 'step' : 'steps'}', 'Hasta dónde: ${_s.depth} ${_s.depth == 1 ? 'salto' : 'saltos'}'), _s.depth.toDouble(), 1, 5, (v) => v.round() == _s.depth ? null : _set(() => _s.depth = v.round(), forces: true), accent, steps: 4),
                  const SizedBox(height: Sp.md),
                  TextFormField(
                    key: ValueKey('q$_resetGen'),
                    initialValue: _s.search,
                    style: TextStyle(fontSize: Fs.sm, color: _G.text),
                    cursorColor: C.text,
                    decoration: _field(tr('Only notes that say…', 'Solo notas que digan…')),
                    onChanged: (t) => _set(() => _s.search = t, forces: true),
                  ),
                  const SizedBox(height: Sp.sm),
                  _toggle(tr('Tags', 'Etiquetas'), _s.tags, (v) => _set(() => _s.tags = v, forces: true), accent),
                  _toggle(tr('Notes without links', 'Notas sin enlaces'), _s.orphans, (v) => _set(() => _s.orphans = v, forces: true), accent),
                  _toggle(tr('Notes not created yet', 'Notas aún sin crear'), !_s.existingOnly, (v) => _set(() => _s.existingOnly = !v, forces: true), accent),
                  _toggle(tr('Arrows', 'Flechas'), _s.arrows, (v) => _set(() => _s.arrows = v), accent),
                  const SizedBox(height: Sp.sm),
                  _slider(tr('Space between notes', 'Espacio entre notas'), _s.repelForce / 10, .3, 2, (v) => _set(() {
                    _s
                      ..repelForce = v * 10
                      ..linkDistance = v * 250;
                    _follow = true;
                  }, forces: true), accent),
                  _slider(tr('Dot size', 'Tamaño de los puntos'), _s.nodeSize, .4, 2.5, (v) => _set(() => _s.nodeSize = v), accent),
                  _slider(tr('Names', 'Nombres'), _s.textFade, -3, 3, (v) => _set(() => _s.textFade = v), accent, ends: (tr('up close', 'de cerca'), tr('always', 'siempre'))),
                  const SizedBox(height: Sp.sm),
                  Container(height: 1, color: C.lineSoft),
                  _section('groups', tr('Paint by group', 'Pintar por grupos'), [
                    if (_s.groups.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Sp.sm),
                        child: Text(tr('Give a color to the notes that say something, have a tag (tag:exam) or live in a folder (path:maths).', 'Da un color a las notas que digan algo, lleven una etiqueta (tag:examen) o estén en una carpeta (path:mates).'), style: TextStyle(fontSize: Fs.xs, height: 1.4, color: _G.faint)),
                      ),
                    for (var i = 0; i < _s.groups.length; i++)
                      Padding(
                        key: ObjectKey(_s.groups[i]),
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            PopupMenuButton<int>(
                              tooltip: 'Color',
                              color: _G.panel,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.md - 2), side: BorderSide(color: _G.panelLine)),
                              onSelected: (c) => _set(() => _s.groups[i].color = c),
                              itemBuilder: (_) => [
                                for (final c in _groupColors)
                                  PopupMenuItem(
                                    value: c,
                                    height: 32,
                                    child: CircleAvatar(radius: 8, backgroundColor: Color(c)),
                                  ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: CircleAvatar(radius: 8, backgroundColor: Color(_s.groups[i].color)),
                              ),
                            ),
                            Expanded(
                              child: TextFormField(
                                initialValue: _s.groups[i].query,
                                style: TextStyle(fontSize: Fs.sm, color: _G.text),
                                cursorColor: C.text,
                                decoration: _field(tr('tag:#x, path:folder…', 'tag:#x, path:carpeta…')),
                                onChanged: (t) => _set(() => _s.groups[i].query = t),
                              ),
                            ),
                            const SizedBox(width: 2),
                            IconBtn(Ic.x, tip: tr('Remove group', 'Quitar grupo'), size: 40, iconSize: 14, onTap: () => _set(() => _s.groups.removeAt(i))),
                          ],
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Btn(tr('New group', 'Nuevo grupo'), icon: Ic.plus, dense: true, ghost: true,
                          onTap: () => _set(() => _s.groups.add(GraphGroup('', _groupColors[_s.groups.length % _groupColors.length])))),
                    ),
                  ]),
                  _section('more', tr('Colors and lines', 'Colores y líneas'), [
                    _toggle(tr('Color of each cover', 'Color de cada portada'), _s.coverColors, (v) => _set(() => _s.coverColors = v), accent),
                    _slider(tr('Line thickness', 'Grosor de las líneas'), _s.linkThickness, .4, 3, (v) => _set(() => _s.linkThickness = v), accent),
                    const SizedBox(height: 4),
                    _colorRow(tr('Lines', 'Líneas'), 'line', _G.line),
                    _colorRow(tr('Tags', 'Etiquetas'), 'tag', _G.tag),
                    _colorRow(tr('Highlight', 'Resaltado'), 'accent', Tq.of(context).accent),
                    _colorRow(tr('Text', 'Texto'), 'text', _G.text),
                    _colorRow(tr('Background', 'Fondo'), 'bg', _G.bg),
                  ]),
                  const SizedBox(height: Sp.md),
                  Row(children: [
                    Expanded(child: Btn(tr('See it grow', 'Ver cómo creció'), icon: IcF.play, dense: true, onTap: _animate)),
                    const SizedBox(width: Sp.sm),
                    Btn(tr('Reset', 'Restablecer'), dense: true, ghost: true, onTap: _changed ? _reset : null),
                  ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.frame,
    required this.nodes,
    required this.edges,
    this.grow = const {},
    required this.scale,
    required this.pan,
    required this.s,
    required this.accent,
    required this.hovered,
    required this.neighbors,
    required this.focus,
    required this.radius,
  });

  final int frame;
  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final Map<String, double> grow;
  final double scale;
  final Offset pan;
  final GraphSettings s;
  final Color accent;
  final String? hovered;
  final Set<String> neighbors;
  final String? focus;
  final double Function(GraphNode) radius;

  static final Map<String, TextPainter> _labels = {};

  Color _c(String k, Color d) => s.colors[k] != null ? Color(s.colors[k]!) : d;

  TextPainter _label(String text, double alpha) {
    final base = _c('text', _G.text);
    final color = base.withValues(alpha: base.a * (alpha * 8).ceil() / 8);
    if (_labels.length > 3000) _labels.clear();
    return _labels.putIfAbsent(
    '${color.toARGB32()}|$text',
    () => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: appFont, fontSize: Fs.xs, color: color),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 200),
  );
  }

  Color _nodeColor(GraphNode n) {
    if (n.group != null && n.group! < s.groups.length) return Color(s.groups[n.group!].color);
    if (n.tint != null && n.kind == GraphKind.note) return Color(n.tint!);
    return switch (n.kind) {
      GraphKind.tag => _c('tag', _G.tag),
      GraphKind.ghost => _c('ghost', _G.ghost),
      GraphKind.note => _c('node', _G.node),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bg = _c('bg', _G.bg);
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    canvas.save();
    canvas.translate(pan.dx, pan.dy);
    canvas.scale(scale);
    final byId = {for (final n in nodes) n.id: n};
    final highlight = hovered != null;
    final thick = s.linkThickness / scale.clamp(.5, 2.5);
    final edgePaint = Paint()..strokeCap = StrokeCap.round;
    for (final e in edges) {
      final a = byId[e.a], b = byId[e.b];
      if (a == null || b == null) continue;
      final ga = grow[a.id] ?? 1, gb = grow[b.id] ?? 1;
      final g = min(ga, gb);
      if (g <= 0) continue;
      final on = highlight && (e.a == hovered || e.b == hovered);
      final d = b.pos - a.pos;
      final l = d.distance;
      if (l < .1) continue;
      final u = d / l;
      final base = _c('line', _G.line).withValues(alpha: highlight ? .35 : 1);
      edgePaint
        ..color = on ? accent : base.withValues(alpha: base.a * g)
        ..strokeWidth = (on ? 1.5 : 1) * thick;
      final start = a.pos + u * radius(a);
      final full = b.pos - u * (radius(b) + (s.arrows ? 1 : 0));
      final end = g >= 1 ? full : Offset.lerp(start, full, g)!;
      canvas.drawLine(start, end, edgePaint);
      if (g < 1) continue;
      if (s.arrows) {
        final ah = 4 + 3 * thick;
        final side = Offset(-u.dy, u.dx) * ah * .5;
        final back = end - u * ah;
        canvas.drawPath(
          Path()
            ..moveTo(end.dx, end.dy)
            ..lineTo((back + side).dx, (back + side).dy)
            ..lineTo((back - side).dx, (back - side).dy)
            ..close(),
          Paint()..color = edgePaint.color,
        );
      }
    }
    final seen = (_seenRect(size)).inflate(40 / scale);
    final names = <(GraphNode, double, double, bool)>[];
    final textOpacity = ((scale - .3 + s.textFade * .12) / .25).clamp(0.0, 1.0);
    final hubs = textOpacity >= .9 ? const <GraphNode>{} : ([for (final n in nodes) if (n.degree > 2 && n.kind != GraphKind.ghost) n]..sort((a, b) => b.degree.compareTo(a.degree))).take(8).toSet();
    final fill = Paint();
    for (final n in nodes) {
      final gn = grow[n.id] ?? 1;
      if (gn <= 0 || !seen.contains(n.pos)) continue;
      final r = radius(n) * (gn < 1 ? .4 + .6 * gn : 1);
      final isHover = n.id == hovered;
      final near = neighbors.contains(n.id);
      final dim = highlight && !near;
      var c = _nodeColor(n);
      if (isHover || (n.id == focus && !highlight)) c = accent;
      if (dim) c = c.withValues(alpha: .22);
      if (gn < 1) c = c.withValues(alpha: c.a * gn);
      if (n.kind == GraphKind.ghost) {
        canvas.drawCircle(n.pos, r, fill..color = bg);
        canvas.drawCircle(
          n.pos,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2 / scale.clamp(.5, 2)
            ..color = c,
        );
      } else {
        if (isHover) canvas.drawCircle(n.pos, r + 5, fill..color = accent.withValues(alpha: .18));
        canvas.drawCircle(n.pos, r, fill..color = c);
      }
      final alpha = (isHover || (highlight && near) ? 1.0 : (dim ? textOpacity * .15 : (hubs.contains(n) ? .9 : textOpacity))) * gn;
      if (alpha <= .02) continue;
      names.add((n, r, alpha, isHover || n.id == focus || (highlight && near)));
    }
    _names(canvas, names);
    canvas.restore();
  }

  Rect _seenRect(Size size) => Rect.fromPoints(-pan / scale, (size.bottomRight(Offset.zero) - pan) / scale);

  void _names(Canvas canvas, List<(GraphNode, double, double, bool)> names) {
    final inv = 1 / scale.clamp(.2, 10);
    names.sort((a, b) {
      if (a.$4 != b.$4) return a.$4 ? -1 : 1;
      final d = b.$1.degree.compareTo(a.$1.degree);
      return d != 0 ? d : a.$1.id.compareTo(b.$1.id);
    });
    final taken = [for (final n in names) Rect.fromCircle(center: n.$1.pos, radius: n.$2)];
    final own = taken.length;
    final named = {for (final n in names) n.$1};
    final mute = own > 40 ? const <Rect>[] : [for (final n in nodes) if (!named.contains(n)) Rect.fromCircle(center: n.pos, radius: radius(n))];
    for (final (i, (n, r, alpha, must)) in names.indexed) {
      final tp = _label(n.label, alpha);
      final w = tp.width * inv, h = tp.height * inv;
      final spots = [
        Offset(n.pos.dx - w / 2, n.pos.dy + r + 4) & Size(w, h),
        Offset(n.pos.dx - w / 2, n.pos.dy - r - 4 - h) & Size(w, h),
        Offset(n.pos.dx + r + 5, n.pos.dy - h / 2) & Size(w, h),
        Offset(n.pos.dx - r - 5 - w, n.pos.dy - h / 2) & Size(w, h),
      ];
      bool free(Rect s) {
        for (var k = 0; k < taken.length; k++) {
          if (k != i && taken[k].overlaps(s.deflate(k < own ? 0 : -2 * inv))) return false;
        }
        return true;
      }

      final fits = spots.where(free).toList();
      final spot = fits.where((s) => !mute.any(s.overlaps)).firstOrNull ?? fits.firstOrNull ?? (must ? spots.first : null);
      if (spot == null) continue;
      taken.add(spot);
      canvas.save();
      canvas.translate(spot.left, spot.top);
      canvas.scale(inv);
      tp.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_GraphPainter o) =>
      o.frame != frame ||
      !identical(o.grow, grow) ||
      o.scale != scale ||
      o.pan != pan ||
      o.hovered != hovered ||
      o.focus != focus ||
      o.accent != accent ||
      !identical(o.nodes, nodes) ||
      !identical(o.edges, edges) ||
      !identical(o.s, s) ||
      o.neighbors.length != neighbors.length;
}
