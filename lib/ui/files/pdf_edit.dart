import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../kit.dart';
import 'pdf_marks.dart';

const _frame = Color(0xFF2F5C9E);

class PdfInk extends ChangeNotifier {
  PdfInk(this.book, this.pageSize) {
    book.addListener(notifyListeners);
  }
  final MarkBook book;
  final Size Function(int page) pageSize;

  final focus = FocusNode(debugLabel: 'pdf');
  final field = TextEditingController();
  final fieldFocus = FocusNode(debugLabel: 'pdf-text');

  MarkKind? _tool;
  int? _sel;
  PdfMark? _draft;
  static Color _hue = markColors[0], _ink = inkColors[0];
  static double _size = 14;

  MarkKind? get tool => _tool;
  PdfMark? get picked => book.byId(_sel);

  PdfMark? get draft => _draft;
  PdfMark? get _now => _draft ?? picked;
  bool get busy => _tool != null || _now != null;

  MarkKind? get kind => _now?.kind ?? _tool;
  Color get color => _now?.color ?? (_tool == MarkKind.box ? _hue : _ink);
  double get size => _now?.size ?? _size;

  @override
  void dispose() {
    book.removeListener(notifyListeners);
    if (_draft case final d? when field.text.trim().isNotEmpty) {
      final b = book, next = d.copy(text: field.text.trimRight()).fit(limit(d));
      scheduleMicrotask(() => b.put(next));
    }
    focus.dispose();
    field.dispose();
    fieldFocus.dispose();
    super.dispose();
  }

  void useTool(MarkKind? t) {
    commitText();
    _tool = t == _tool ? null : t;
    _sel = null;
    focus.requestFocus();
    notifyListeners();
  }

  void pick(int? id) {
    commitText();
    _sel = id;
    focus.requestFocus();
    notifyListeners();
  }

  double limit(PdfMark m) => m.fixed ? m.rect.width : max(24, pageSize(m.page).width - m.rect.left - 6);

  void write(int page, Offset at) {
    commitText();
    final s = pageSize(page), line = _size * 1.25;
    final spot = Offset(at.dx.clamp(6, max(6, s.width - _size * 6)).toDouble(), (at.dy - line / 2).clamp(0, max(0, s.height - line)).toDouble());
    _edit(PdfMark(id: PdfMark.freshId(), page: page, kind: MarkKind.text, rect: spot & Size(4, line), color: _ink, size: _size));
  }

  void rewrite(PdfMark m) {
    if (m.kind != MarkKind.text) return;
    commitText();
    _edit(m);
  }

  void _edit(PdfMark m) {
    _draft = m;
    _sel = null;
    field.value = TextEditingValue(text: m.text, selection: TextSelection(baseOffset: 0, extentOffset: m.text.length));
    fieldFocus.requestFocus();
    notifyListeners();
  }

  void commitText() {
    final d = _draft;
    if (d == null) return;
    final was = book.byId(d.id), text = field.text.trimRight();
    _draft = null;
    _tool = null;
    if (text.trim().isEmpty) {
      _sel = null;
      if (was != null) book.remove(d.id);
    } else {
      final next = d.copy(text: text).fit(limit(d)), size = pageSize(d.page);
      final placed = next.movedTo(next.rect.topLeft, size);
      _sel = d.id;
      if (was == null || was.text != text || was.color != d.color || was.size != d.size) book.put(placed);
    }
    notifyListeners();
  }

  void cancelText() {
    if (_draft == null) return;
    final id = _draft!.id;
    _draft = null;
    _tool = null;
    _sel = book.byId(id)?.id;
    focus.requestFocus();
    notifyListeners();
  }

  void paint(Color c) {
    if ((_now?.kind ?? _tool) == MarkKind.box) {
      _hue = c;
    } else {
      _ink = c;
    }
    if (_draft case final d?) {
      _draft = d.copy(color: c);
    } else if (picked case final m? when m.color != c) {
      book.put(m.copy(color: c));
    }
    notifyListeners();
  }

  void resize(double by) {
    _size = (size + by).clamp(PdfMark.minSize, PdfMark.maxSize).roundToDouble();
    if (_draft case final d?) {
      _draft = d.copy(size: _size);
    } else if (picked case final m? when m.kind == MarkKind.text) {
      final wide = m.fixed ? m.rect.width : limit(m), next = m.copy(size: _size).fit(wide);
      book.put(next.movedTo(next.rect.topLeft, pageSize(m.page)));
    }
    notifyListeners();
  }

  void duplicate() {
    commitText();
    final m = picked;
    if (m == null) return;
    final next = m.copy(id: PdfMark.freshId()).movedTo(m.rect.topLeft + const Offset(14, 14), pageSize(m.page));
    _sel = next.id;
    book.put(next);
  }

  void delete() {
    final m = picked;
    if (m == null) return;
    _sel = null;
    book.remove(m.id);
  }

  void clear() {
    cancelText();
    _sel = null;
    book.commit(const []);
  }

  void nudge(Offset by) {
    final m = picked;
    if (m != null) book.put(m.movedTo(m.rect.topLeft + by, pageSize(m.page)));
  }

  void undo() {
    if (_draft != null) return cancelText();
    book.undo();
  }

  void redo() {
    commitText();
    book.redo();
  }

  bool letGo() {
    if (_draft != null) {
      commitText();
      focus.requestFocus();
      return true;
    }
    if (_sel != null && picked != null) {
      pick(null);
      return true;
    }
    if (_tool != null) {
      useTool(null);
      return true;
    }
    return false;
  }

  KeyEventResult key(KeyEvent e) {
    if (e is KeyUpEvent || _draft != null || FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) return KeyEventResult.ignored;
    final hw = HardwareKeyboard.instance, k = e.logicalKey, ctrl = hw.isControlPressed || hw.isMetaPressed, step = hw.isShiftPressed ? 10.0 : 1.0;
    if (ctrl) {
      if (k == LogicalKeyboardKey.keyZ) {
        hw.isShiftPressed ? redo() : undo();
      } else if (k == LogicalKeyboardKey.keyY) {
        redo();
      } else if (k == LogicalKeyboardKey.keyD && picked != null) {
        duplicate();
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    final m = picked;
    if (m == null) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      delete();
    } else if (k == LogicalKeyboardKey.enter && m.kind == MarkKind.text) {
      rewrite(m);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      nudge(Offset(-step, 0));
    } else if (k == LogicalKeyboardKey.arrowRight) {
      nudge(Offset(step, 0));
    } else if (k == LogicalKeyboardKey.arrowUp) {
      nudge(Offset(0, -step));
    } else if (k == LogicalKeyboardKey.arrowDown) {
      nudge(Offset(0, step));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }
}

class _Grip extends OneSequenceGestureRecognizer {
  bool Function(PointerDownEvent e) wants = (_) => false;
  bool Function(PointerDownEvent e) drags = (_) => false;
  void Function(PointerDownEvent e)? onDown;
  void Function(Offset at, Offset from)? onMove;
  void Function(Offset at, bool moved, PointerDownEvent from)? onUp;
  VoidCallback? onCancel;

  PointerDownEvent? _from;
  bool _moved = false, _won = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) => _from != null || ((event.buttons == kPrimaryButton || event.buttons == kSecondaryButton) && wants(event));

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_from != null) {
      if (!_won) resolve(GestureDisposition.rejected);
      return;
    }
    super.addAllowedPointer(event);
    _from = event;
    _moved = false;
    if (event.kind == PointerDeviceKind.mouse) resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    final f = _from;
    if (f == null || event.pointer != f.pointer) return;
    if (event is PointerMoveEvent) {
      if (!_moved && (event.localPosition - f.localPosition).distance > (f.kind == PointerDeviceKind.mouse ? 3 : kTouchSlop)) {
        if (!drags(f)) {
          if (!_won) resolve(GestureDisposition.rejected);
          return;
        }
        _moved = true;
        if (!_won) resolve(GestureDisposition.accepted);
        onDown?.call(f);
      }
      if (_moved) onMove?.call(event.localPosition, f.localPosition);
    } else if (event is PointerUpEvent) {
      if (!_won) resolve(GestureDisposition.accepted);
      final moved = _moved;
      _from = null;
      onUp?.call(event.localPosition, moved, f);
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      _drop();
      stopTrackingPointer(event.pointer);
    }
  }

  void _drop() {
    if (_from == null) return;
    final moved = _moved;
    _from = null;
    if (moved) onCancel?.call();
  }

  @override
  void acceptGesture(int pointer) => _won = true;

  @override
  void rejectGesture(int pointer) {
    _drop();
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _won = false;
    _from = null;
  }

  @override
  String get debugDescription => 'pdf grip';
}

enum _Corner { tl, tr, bl, br, l, r }

class PdfEditLayer extends StatefulWidget {
  const PdfEditLayer({super.key, required this.ink, required this.pdf});
  final PdfInk ink;
  final PdfViewerController pdf;

  @override
  State<PdfEditLayer> createState() => _PdfEditLayerState();
}

class _PdfEditLayerState extends State<PdfEditLayer> {
  Offset? _mouse;
  bool _touch = false;
  PdfMark? _held;
  _Corner? _corner;
  Offset _grab = Offset.zero;
  List<PdfMark>? _before;
  int _drawPage = 0;
  List<Offset> _trail = const [];
  DateTime _lastTap = DateTime(0);
  int? _lastId;

  PdfInk get _ink => widget.ink;
  PdfViewerController get _pdf => widget.pdf;

  Rect _pageRect(int n) => MatrixUtils.transformRect(_pdf.value, _pdf.layout.pageLayouts[n - 1]);

  (int, Offset)? _at(Offset o) {
    if (!_pdf.isReady) return null;
    final l = _pdf.layout.pageLayouts, zoom = _pdf.value.getMaxScaleOnAxis(), t = _pdf.value.getTranslation();
    final d = Offset((o.dx - t.x) / zoom, (o.dy - t.y) / zoom);
    for (var i = 0; i < l.length; i++) {
      if (l[i].contains(d)) return (i + 1, _inPage(i + 1, o));
    }
    return null;
  }

  double _scale(int n) => _pageRect(n).height / _pdf.pages[n - 1].height;
  Offset _inPage(int n, Offset o) => (o - _pageRect(n).topLeft) / _scale(n);
  Rect _onScreen(PdfMark m) {
    final r = _pageRect(m.page), k = _scale(m.page);
    return Rect.fromLTWH(r.left + m.rect.left * k, r.top + m.rect.top * k, m.rect.width * k, m.rect.height * k);
  }

  static Map<_Corner, Offset> _corners(Rect r, MarkKind kind) {
    final b = r.inflate(4);
    return {
      _Corner.tl: b.topLeft,
      _Corner.tr: b.topRight,
      _Corner.bl: b.bottomLeft,
      _Corner.br: b.bottomRight,
      if (kind == MarkKind.text) ...{_Corner.l: b.centerLeft, _Corner.r: b.centerRight},
    };
  }

  _Corner? _cornerAt(Offset o, {required bool touch}) {
    final m = _ink.picked;
    if (m == null) return null;
    final reach = touch ? 22.0 : 9.0;
    _Corner? best;
    var near = reach;
    for (final e in _corners(_onScreen(m), m.kind).entries) {
      final d = (e.value - o).distance;
      if (d < near) (best, near) = (e.key, d);
    }
    if (touch && best != null && _onScreen(m).deflate(2).contains(o) && near > 12) return null;
    return best;
  }

  PdfMark? _markAt(Offset o, {required bool touch}) {
    final h = _at(o);
    if (h == null) return null;
    final slack = (touch ? 12 : 4) / _scale(h.$1), sel = _ink.picked;
    if (sel != null && sel.page == h.$1 && sel.rect.inflate(slack).contains(h.$2)) return sel;
    for (final m in _ink.book.marks.reversed) {
      if (m.page == h.$1 && m.hit(h.$2, slack)) return m;
    }
    return null;
  }

  bool _wants(PointerDownEvent e) {
    if (!_pdf.isReady) return false;
    final touch = e.kind != PointerDeviceKind.mouse, o = e.localPosition;
    if (e.buttons == kSecondaryButton) return _ink.draft == null && _markAt(o, touch: false) != null;
    return _ink.busy || _cornerAt(o, touch: touch) != null || _markAt(o, touch: touch) != null;
  }

  bool _drags(PointerDownEvent e) {
    if (e.buttons == kSecondaryButton || _ink.draft != null) return false;
    final touch = e.kind != PointerDeviceKind.mouse, o = e.localPosition;
    if (_ink.tool != null && _ink.tool != MarkKind.text) return _at(o) != null;
    return _cornerAt(o, touch: touch) != null || _markAt(o, touch: touch) != null;
  }

  void _down(PointerDownEvent e) {
    final touch = e.kind != PointerDeviceKind.mouse, o = e.localPosition, t = _ink.tool;
    if (t != null && t != MarkKind.text) {
      final h = _at(o)!;
      _drawPage = h.$1;
      _trail = [h.$2];
      return;
    }
    _corner = _cornerAt(o, touch: touch);
    final m = _corner != null ? _ink.picked! : _markAt(o, touch: touch)!;
    if (_ink.picked?.id != m.id) _ink.pick(m.id);
    _held = m;
    _before = _ink.book.marks;
    _grab = _inPage(m.page, o) - m.rect.topLeft;
  }

  void _move(Offset o, Offset from) {
    if (_trail.isNotEmpty) {
      final s = _ink.pageSize(_drawPage), p = _inPage(_drawPage, o);
      final q = Offset(p.dx.clamp(0, s.width).toDouble(), p.dy.clamp(0, s.height).toDouble());
      setState(() => _trail = _ink.tool == MarkKind.ink ? [..._trail, if ((q - _trail.last).distance > .8) q] : [_trail.first, q]);
      return;
    }
    final m = _held;
    if (m == null) return;
    final next = _corner == null ? _carried(m, o) : _stretched(m, _corner!, _inPage(m.page, o));
    _ink.book.show([for (final x in _ink.book.marks) x.id == m.id ? next : x]);
  }

  PdfMark _carried(PdfMark m, Offset o) {
    final page = _at(o)?.$1 ?? _ink.book.byId(m.id)!.page;
    return m.copy(page: page).movedTo(_inPage(page, o) - _grab, _ink.pageSize(page));
  }

  PdfMark _stretched(PdfMark m, _Corner c, Offset p) {
    final r = m.rect, s = _ink.pageSize(m.page);
    final left = c == _Corner.tl || c == _Corner.bl || c == _Corner.l, top = c == _Corner.tl || c == _Corner.tr;
    final x = p.dx.clamp(0, s.width).toDouble(), y = p.dy.clamp(0, s.height).toDouble();
    if (m.kind == MarkKind.text) {
      final w = max(left ? r.right - x : x - r.left, 16.0);
      if (c == _Corner.l || c == _Corner.r) {
        final f = m.copy(fixed: true).fit(w);
        return f.copy(rect: Rect.fromLTWH(left ? r.right - w : r.left, r.top, w, f.rect.height));
      }
      final h = max(top ? r.bottom - y : y - r.top, 4.0);
      final size = (m.size * max(w / r.width, h / r.height)).clamp(PdfMark.minSize, PdfMark.maxSize).toDouble(), k = size / m.size;
      final f = m.copy(size: size).fit(r.width * k + 1);
      return f.copy(rect: Rect.fromLTWH(left ? r.right - f.rect.width : r.left, top ? r.bottom - f.rect.height : r.top, f.rect.width, f.rect.height));
    }
    final l = left ? min(x, r.right - 6) : r.left, t = top ? min(y, r.bottom - 6) : r.top;
    return m.copy(rect: Rect.fromLTRB(l, t, left ? r.right : max(x, r.left + 6), top ? r.bottom : max(y, r.top + 6)));
  }

  void _drop() => setState(() {
        if (_before case final b? when _held != null) _ink.book.show(b);
        _held = _before = _corner = null;
        _trail = const [];
      });

  void _up(Offset o, bool moved, PointerDownEvent e) {
    if (e.buttons == kSecondaryButton) {
      final m = _markAt(o, touch: false);
      if (m != null) _menu(m, e.position);
      return;
    }
    if (moved) return _finish();
    _tap(o, touch: e.kind != PointerDeviceKind.mouse);
  }

  void _finish() {
    final trail = _trail, m = _held, before = _before;
    setState(() {
      _held = _before = _corner = null;
      _trail = const [];
    });
    if (trail.length > 1) {
      if (_ink.tool == MarkKind.ink) {
        _ink.book.put(PdfMark.stroke(_drawPage, trail, _ink.color));
      } else {
        final r = Rect.fromPoints(trail.first, trail.last);
        if (r.width < 3 && r.height < 3) return;
        _ink.book.put(PdfMark(id: PdfMark.freshId(), page: _drawPage, kind: _ink.tool!, rect: Rect.fromLTWH(r.left, r.top, max(r.width, 4), max(r.height, 4)), color: _ink.color));
      }
      return;
    }
    final now = m == null ? null : _ink.book.byId(m.id);
    if (now != null && before != null) _ink.book.put(now, before: before);
  }

  void _tap(Offset o, {required bool touch}) {
    final m = _markAt(o, touch: touch), h = _at(o), writing = _ink.draft != null;
    final again = m != null && m.id == _lastId && DateTime.now().difference(_lastTap) < const Duration(milliseconds: 400);
    _lastTap = DateTime.now();
    _lastId = m?.id;
    if (m != null && _ink.tool == null || (m?.kind == MarkKind.text && _ink.tool == MarkKind.text)) {
      if (m!.kind == MarkKind.text && (again || _ink.tool == MarkKind.text)) return _write(() => _ink.rewrite(m));
      if (_ink.picked?.id != m.id || writing) _ink.pick(m.id);
      return;
    }
    if (writing) {
      _ink.commitText();
      return _ink.pick(null);
    }
    if (_ink.tool == MarkKind.text && h != null) return _write(() => _ink.write(h.$1, h.$2));
    if (_ink.tool == null) _ink.pick(null);
  }

  void _write(VoidCallback go) {
    go();
    if (!touchUI(context)) return;
    Future.delayed(const Duration(milliseconds: 400), () {
      final d = _ink.draft;
      if (!mounted || d == null || !_pdf.isReady) return;
      final page = _pdf.layout.pageLayouts[d.page - 1], k = page.height / _ink.pageSize(d.page).height;
      _pdf.ensureVisible(Rect.fromLTWH(page.left + d.rect.left * k, page.top + d.rect.top * k, 40, d.size * 2 * k), margin: 60 / _pdf.currentZoom);
    });
  }

  Future<void> _menu(PdfMark m, Offset at) async {
    _ink.pick(m.id);
    final r = await menuAt(context, at, [
      if (m.kind == MarkKind.text) MenuOpt('edit', tr('Edit text', 'Editar el texto'), icon: Ic.pencil),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('del', tr('Delete', 'Borrar'), icon: Ic.trash2, divider: true),
    ]);
    if (!mounted || _ink.picked?.id != m.id) return;
    switch (r) {
      case 'edit':
        _ink.rewrite(m);
      case 'copy':
        _ink.duplicate();
      case 'del':
        _ink.delete();
    }
  }

  MouseCursor get _cursor {
    final o = _mouse;
    if (o == null || !_pdf.isReady) return MouseCursor.defer;
    if (_held != null && _corner == null) return SystemMouseCursors.grabbing;
    final c = _corner ?? _cornerAt(o, touch: false);
    if (c != null && _ink.draft == null) {
      return switch (c) {
        _Corner.tl || _Corner.br => SystemMouseCursors.resizeUpLeftDownRight,
        _Corner.tr || _Corner.bl => SystemMouseCursors.resizeUpRightDownLeft,
        _ => SystemMouseCursors.resizeLeftRight,
      };
    }
    final t = _ink.tool, m = t == null || t == MarkKind.text ? _markAt(o, touch: false) : null;
    if (t == MarkKind.text) return _at(o) == null ? MouseCursor.defer : SystemMouseCursors.text;
    if (m != null) return SystemMouseCursors.move;
    if (t != null) return _at(o) == null ? MouseCursor.defer : SystemMouseCursors.precise;
    return MouseCursor.defer;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([_ink, _pdf, _ink.field]),
        builder: (context, _) {
          final ready = _pdf.isReady, d = ready ? _ink.draft : null, sel = ready && d == null ? _ink.picked : null;
          final h = ready && _mouse != null && !_touch && _ink.tool == MarkKind.text && d == null ? _at(_mouse!) : null;
          return Stack(fit: StackFit.expand, clipBehavior: Clip.hardEdge, children: [
            MouseRegion(
              cursor: _cursor,
              opaque: false,
              onHover: (e) => setState(() => _mouse = e.localPosition),
              onExit: (_) => setState(() => _mouse = null),
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) => _touch = e.kind != PointerDeviceKind.mouse,
                child: RawGestureDetector(
                  behavior: HitTestBehavior.translucent,
                  gestures: {
                    _Grip: GestureRecognizerFactoryWithHandlers<_Grip>(
                      _Grip.new,
                      (g) => g
                        ..wants = _wants
                        ..drags = _drags
                        ..onDown = _down
                        ..onMove = _move
                        ..onUp = _up
                        ..onCancel = _drop,
                    ),
                  },
                  child: CustomPaint(
                    painter: _LayerPaint(
                      sel: sel == null ? null : _onScreen(sel),
                      corners: sel == null ? const [] : [for (final e in _corners(_onScreen(sel), sel.kind).entries) (e.value, e.key == _Corner.l || e.key == _Corner.r)],
                      touch: touchUI(context),
                      origin: _trail.isEmpty ? Offset.zero : _pageRect(_drawPage).topLeft,
                      scale: _trail.isEmpty ? 1 : _scale(_drawPage),
                      trail: _trail,
                      kind: _ink.tool,
                      color: _ink.color,
                      ghost: h == null ? null : Offset(_mouse!.dx, _mouse!.dy - _ink.size * 1.25 * _scale(h.$1) / 2),
                      ghostSize: h == null ? 0 : _ink.size * _scale(h.$1),
                    ),
                  ),
                ),
              ),
            ),
            if (d != null) _editor(d),
          ]);
        },
      );

  Widget _editor(PdfMark d) {
    final r = _pageRect(d.page), k = _scale(d.page), wide = _ink.limit(d);
    final tp = PdfMark.painter(_ink.field.text.isEmpty ? _hint : _ink.field.text, d.size, d.color, wide);
    final seen = d.fixed ? wide : min(wide, max(tp.width + d.size, d.size * 6)), tall = max(tp.height, d.size * 1.25), caret = 2 / k;
    tp.dispose();
    return Positioned(
      left: r.left + d.rect.left * k,
      top: r.top + d.rect.top * k,
      width: seen + 1.5 + caret,
      child: Transform.scale(
        scale: k,
        alignment: Alignment.topLeft,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: -6 / k,
            top: -4 / k,
            width: seen + 12 / k,
            height: tall + 8 / k,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: d.color.computeLuminance() > .8 ? 0 : .72),
                borderRadius: BorderRadius.circular(4 / k),
                border: Border.all(color: _frame, width: 1.5 / k),
              ),
            ),
          ),
          MediaQuery.withNoTextScaling(
            child: TextField(
              key: const ValueKey('pdf-text'),
              controller: _ink.field,
              focusNode: _ink.fieldFocus,
              maxLines: null,
              onTapOutside: (_) {},
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: PdfMark.style(d.size, d.color),
              strutStyle: StrutStyle.disabled,
              cursorColor: _frame,
              cursorWidth: caret,
              decoration: InputDecoration(
                isCollapsed: true,
                contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: _hint,
                hintStyle: PdfMark.style(d.size, d.color.withValues(alpha: .45)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

String get _hint => tr('Write here', 'Escribe aquí');

class _LayerPaint extends CustomPainter {
  _LayerPaint({required this.sel, required this.corners, required this.touch, required this.origin, required this.scale, required this.trail, required this.kind, required this.color, required this.ghost, required this.ghostSize});
  final Rect? sel;
  final List<(Offset, bool)> corners;
  final bool touch;
  final Offset origin;
  final double scale, ghostSize;
  final List<Offset> trail;
  final MarkKind? kind;
  final Color color;
  final Offset? ghost;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = _frame;
    if (ghost case final g?) {
      final tp = PdfMark.painter(_hint, ghostSize, color.withValues(alpha: .5), double.infinity)..paint(canvas, g);
      canvas.drawRRect(RRect.fromRectAndRadius((g & tp.size).inflate(5), const Radius.circular(4)), line..color = _frame.withValues(alpha: .55));
      tp.dispose();
    }
    if (trail.length > 1) {
      final at = [for (final o in trail) origin + o * scale];
      if (kind == MarkKind.ink) {
        canvas.drawPath(
            strokePath(at),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = PdfMark.pen * scale
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = color);
      } else {
        final r = RRect.fromRectAndRadius(Rect.fromPoints(at.first, at.last), Radius.circular((kind == MarkKind.box ? 2 : 3) * scale));
        canvas.drawRRect(
            r,
            kind == MarkKind.box
                ? (Paint()
                  ..color = color.withValues(alpha: .42)
                  ..blendMode = BlendMode.multiply)
                : (Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = PdfMark.pen * scale
                  ..color = color));
      }
    }
    if (sel case final r?) {
      canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(4), const Radius.circular(3)), line..color = _frame);
      final k = touch ? 6.5 : 4.5;
      for (final (o, side) in corners) {
        final h = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: side ? k : k * 2, height: side ? k * 2.6 : k * 2), Radius.circular(side ? k / 2 : 2.5));
        canvas.drawRRect(h, Paint()..color = const Color(0xFFFFFFFF));
        canvas.drawRRect(h, line);
      }
    }
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_LayerPaint o) => true;
}

class PdfPill extends StatelessWidget {
  const PdfPill({super.key, required this.ink, required this.narrow});
  final PdfInk ink;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context), m = ink.picked, d = ink.draft, kind = ink.kind;
    final hint = d != null
        ? tr('Write and press outside when you\'re done', 'Escribe y pulsa fuera al acabar')
        : m != null
            ? (m.kind == MarkKind.text ? (touch ? tr('Drag to move it · tap twice to edit', 'Arrastra para moverlo · toca dos veces para editar') : tr('Drag to move it · double-click to edit', 'Arrastra para moverlo · doble clic para editar')) : tr('Drag to move it, corners to resize', 'Arrastra para moverlo, esquinas para el tamaño'))
            : switch (kind) {
                MarkKind.text => touch ? tr('Tap where you want to write', 'Toca donde quieras escribir') : tr('Click where you want to write', 'Pulsa donde quieras escribir'),
                MarkKind.box => tr('Drag over what matters', 'Arrastra sobre lo importante'),
                MarkKind.ink => tr('Draw on the page', 'Dibuja sobre la página'),
                _ => tr('Drag to frame something', 'Arrastra para enmarcar algo'),
              };
    final n = ink.size.round();
    final steps = [
      if (narrow && d == null && (ink.book.canUndo || ink.book.canRedo)) ...[
        IconBtn(Ic.undo2, size: 28, iconSize: 15, tip: tr('Undo', 'Deshacer'), onTap: ink.book.canUndo ? ink.undo : null),
        IconBtn(Ic.redo2, size: 28, iconSize: 15, tip: tr('Redo', 'Rehacer'), onTap: ink.book.canRedo ? ink.redo : null),
      ],
      if (!narrow || (m == null && d == null))
        Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.sm), child: Text(hint, style: TextStyle(fontSize: Fs.xs, color: C.text2, fontWeight: FontWeight.w500))),
    ];
    final look = [
      for (final c in kind == MarkKind.box ? markColors : inkColors) _Dot(color: c, on: ink.color == c, onTap: () => ink.paint(c)),
      if (kind == MarkKind.text) ...[
        const SizedBox(width: Sp.xs),
        IconBtn(Ic.minus, size: 28, iconSize: 14, tip: tr('Smaller text', 'Letra más pequeña'), onTap: () => ink.resize(-2)),
        SizedBox(width: 24, child: Text('$n', textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, color: C.text2, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]))),
        IconBtn(Ic.plus, size: 28, iconSize: 14, tip: tr('Bigger text', 'Letra más grande'), onTap: () => ink.resize(2)),
      ],
    ];
    final acts = [
      if (m != null && d == null) ...[
        if (m.kind == MarkKind.text) IconBtn(Ic.pencil, size: 28, iconSize: 14, tip: tr('Edit text (Enter)', 'Editar el texto (Intro)'), onTap: () => ink.rewrite(m)),
        IconBtn(Ic.copy, size: 28, iconSize: 14, tip: tr('Duplicate (Ctrl+D)', 'Duplicar (Ctrl+D)'), onTap: ink.duplicate),
        IconBtn(Ic.trash2, size: 28, iconSize: 14, tip: tr('Delete (Del)', 'Borrar (Supr)'), onTap: ink.delete),
      ],
      IconBtn(d != null ? Ic.check : Ic.x, size: 28, iconSize: 14, tip: tr('Done (Esc)', 'Listo (Esc)'), onTap: ink.letGo),
    ];
    Widget line(List<Widget> it) => SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(mainAxisSize: MainAxisSize.min, children: it));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.xs),
      decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line), boxShadow: Sh.float),
      child: narrow && d == null
          ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [line([...steps, ...acts]), line(look)])
          : line([...steps, ...look, ...acts]),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.on, required this.onTap});
  final Color color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final side = touchUI(context) ? 34.0 : 24.0;
    return Semantics(
      button: true,
      selected: on,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: side,
            height: side,
            child: Center(
              child: AnimatedContainer(
                duration: Mo.fast,
                width: 20,
                height: 20,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? C.text : Colors.transparent, width: 1.5)),
                child: DecoratedBox(decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: C.lineStrong))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
