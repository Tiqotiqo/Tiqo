import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../app/icons.dart';
import '../app/lang.dart';
import '../mobile/m_sheet.dart' show mSheets, showMActions, MAction;
import 'common.dart' show EdgeFade;
import 'kit.dart';

class MenuOpt<T> {
  const MenuOpt(this.value, this.label, {this.icon, this.danger = false, this.divider = false, this.color, this.selected = false, this.keys, this.children = const []});
  final T value;
  final String label;
  final IconData? icon;
  final bool danger;

  final Color? color;

  final bool selected;

  final bool divider;

  /// Atajo que hace lo mismo, a la derecha («Ctrl D»).
  final String? keys;

  /// Opciones que salen al lado. Con hijos, [value] no se devuelve nunca.
  final List<MenuOpt<T>> children;
}

const _pad = Sp.xs;
const _dividerH = 9.0;

Future<T?> menuAt<T>(BuildContext context, Offset at, List<MenuOpt<T>> opts, {String? title, String? sub, Rect? anchor, double? maxHeight}) async {
  if (mSheets(context)) {
    var g = 0;
    final i = await showMActions<int>(context, [
      for (final (i, o) in opts.indexed) MAction(i, o.label, icon: o.icon, danger: o.danger, group: o.divider ? ++g : g, color: o.color, selected: o.selected),
    ], title: title, sub: sub);
    if (i == null) return null;
    final o = opts[i];
    if (o.children.isEmpty) return o.value;
    return context.mounted ? menuAt<T>(context, at, o.children, title: o.label) : null;
  }
  if (opts.isEmpty) return null;
  final nav = Navigator.of(context);
  final touch = touchUI(context);
  final box = nav.context.findRenderObject() as RenderBox?;
  final shift = box == null ? Offset.zero : box.localToGlobal(Offset.zero);
  return nav.push(_MenuRoute<T>(
    opts: opts,
    at: at - shift,
    anchor: anchor?.shift(-shift),
    maxHeight: maxHeight ?? (touch ? 480.0 : 396.0),
    row: touch ? 44.0 : 32.0,
    themes: InheritedTheme.capture(from: context, to: nav.context),
  ));
}

class _MenuRoute<T> extends PopupRoute<T> {
  _MenuRoute({required this.opts, required this.at, required this.anchor, required this.maxHeight, required this.row, required this.themes});
  final List<MenuOpt<T>> opts;
  final Offset at;
  final Rect? anchor;
  final double maxHeight;
  final double row;
  final CapturedThemes themes;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => tr('Close the menu', 'Cerrar el menú');
  @override
  Duration get transitionDuration => reduceMotion ? Mo.fast : Mo.panel;
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 110);

  @override
  Widget buildPage(BuildContext context, Animation<double> a, Animation<double> b) => themes.wrap(_MenuLayer<T>(route: this, a: a));

  @override
  Widget buildTransitions(BuildContext context, Animation<double> a, Animation<double> b, Widget child) => child;
}

double _widthOf(BuildContext context, List<MenuOpt<Object?>> opts, {double atLeast = 0}) {
  final scaler = MediaQuery.textScalerOf(context), base = DefaultTextStyle.of(context).style;
  double text(String s, double size) {
    final t = TextPainter(text: TextSpan(text: s, style: base.merge(TextStyle(fontSize: size, fontWeight: FontWeight.w500))), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout();
    final w = t.width;
    t.dispose();
    return w;
  }

  var w = 0.0;
  for (final o in opts) {
    var x = text(o.label, Fs.sm) + (o.icon == null ? 0 : 25);
    if (o.keys != null) x += 24 + text(o.keys!, Fs.xs);
    if (o.selected || o.children.isNotEmpty) x += 24;
    w = max(w, x);
  }
  final cap = min(320.0, MediaQuery.sizeOf(context).width - 16);
  return (w.ceilToDouble() + 24 + _pad * 2).clamp(min(max(168.0, atLeast), cap), cap);
}

double _heightOf(List<MenuOpt<Object?>> opts, double row) => opts.fold(_pad * 2, (a, o) => a + row + (o.divider ? _dividerH : 0));

class _MenuLayer<T> extends StatefulWidget {
  const _MenuLayer({required this.route, required this.a});
  final _MenuRoute<T> route;
  final Animation<double> a;

  @override
  State<_MenuLayer<T>> createState() => _MenuLayerState<T>();
}

class _Level<T> {
  _Level(this.opts, this.rect, this.origin, this.index);
  final List<MenuOpt<T>> opts;
  final Rect rect;
  final Alignment origin;
  final scroll = ScrollController();
  int index;
}

class _MenuLayerState<T> extends State<_MenuLayer<T>> {
  final _node = FocusNode(debugLabel: 'menu');
  final _levels = <_Level<T>>[];
  Timer? _hoverT;
  String _typed = '';
  Timer? _typedT;
  bool _keys = false;

  double get _row => widget.route.row;

  @override
  void dispose() {
    _hoverT?.cancel();
    _typedT?.cancel();
    _node.dispose();
    for (final l in _levels) {
      l.scroll.dispose();
    }
    super.dispose();
  }

  _Level<T> _root(Size size, EdgeInsets safe) {
    final r = widget.route, an = r.anchor;
    final w = _widthOf(context, r.opts, atLeast: an == null ? 0 : min(an.width, 260));
    final full = _heightOf(r.opts, _row);
    final lim = min(r.maxHeight, size.height - safe.vertical - 16);
    final top = safe.top + 8, bottom = size.height - safe.bottom - 8;
    double x, y, h;
    if (an != null) {
      x = an.left + w <= size.width - 8 || an.left < size.width - an.right ? an.left : an.right - w;
      final below = bottom - an.bottom - 4, above = an.top - 4 - top;
      final up = full > below && above > below;
      h = min(min(full, lim), max(up ? above : below, _row * 3));
      y = up ? an.top - 4 - h : an.bottom + 4;
    } else {
      x = r.at.dx + w <= size.width - 8 ? r.at.dx : r.at.dx - w;
      h = min(full, lim);
      y = r.at.dy;
    }
    x = x.clamp(8.0, max(8.0, size.width - w - 8));
    y = y.clamp(top, max(top, bottom - h));
    final rect = Rect.fromLTWH(x, y, w, h);
    final from = an == null ? r.at : Offset(an.center.dx, y >= an.center.dy ? an.bottom : an.top);
    return _Level(r.opts, rect, _towards(rect, from), -1);
  }

  Alignment _towards(Rect r, Offset p) => Alignment(((p.dx - r.left) / r.width * 2 - 1).clamp(-1.0, 1.0), ((p.dy - r.top) / r.height * 2 - 1).clamp(-1.0, 1.0));

  double _topOf(List<MenuOpt<T>> opts, int i) {
    var y = _pad;
    for (var k = 0; k <= i; k++) {
      if (opts[k].divider) y += _dividerH;
      if (k < i) y += _row;
    }
    return y;
  }

  void _openSub(int level, int i, {bool keyboard = false}) {
    final p = _levels[level], o = p.opts[i];
    if (o.children.isEmpty) return;
    if (_levels.length > level + 1 && identical(_levels[level + 1].opts, o.children)) {
      if (keyboard) setState(() => _levels[level + 1].index = 0);
      return;
    }
    final size = MediaQuery.sizeOf(context);
    final w = _widthOf(context, o.children);
    final h = min(_heightOf(o.children, _row), size.height - 16);
    final rowTop = p.rect.top + _topOf(p.opts, i) - (p.scroll.hasClients ? p.scroll.offset : 0.0);
    final right = p.rect.right + 2 + w <= size.width - 8;
    final x = right ? p.rect.right + 2 : max(8.0, p.rect.left - 2 - w);
    final double y = (rowTop - _pad).clamp(8.0, max(8.0, size.height - h - 8));
    final rect = Rect.fromLTWH(x, y, w, h);
    setState(() {
      _trim(level);
      _levels.add(_Level(o.children, rect, _towards(rect, Offset(right ? rect.left : rect.right, rowTop + _row / 2)), keyboard ? 0 : -1));
    });
  }

  void _trim(int level) {
    while (_levels.length > level + 1) {
      final l = _levels.removeLast();
      WidgetsBinding.instance.addPostFrameCallback((_) => l.scroll.dispose());
    }
  }

  void _point(int level, int i) {
    _keys = false;
    final l = _levels[level];
    if (l.index != i) setState(() => l.index = i);
    _hoverT?.cancel();
    final o = l.opts[i];
    if (_levels.length > level + 1 && identical(_levels[level + 1].opts, o.children)) return;
    if (o.children.isEmpty && _levels.length == level + 1) return;
    _hoverT = Timer(const Duration(milliseconds: 130), () {
      if (!mounted || l.index != i) return;
      o.children.isEmpty ? setState(() => _trim(level)) : _openSub(level, i);
    });
  }

  void _pick(int level, int i) {
    final o = _levels[level].opts[i];
    if (o.children.isNotEmpty) return _openSub(level, i);
    if (!widget.route.isCurrent) return;
    Navigator.of(context).pop(o.value);
  }

  void _step(int d) {
    final l = _levels.last;
    _keys = true;
    setState(() => l.index = l.index < 0 ? (d > 0 ? max(0, l.opts.indexWhere((o) => o.selected)) : l.opts.length - 1) : (l.index + d) % l.opts.length);
    _reveal(l);
  }

  void _reveal(_Level<T> l) {
    if (!l.scroll.hasClients || l.index < 0) return;
    final y = _topOf(l.opts, l.index), view = l.scroll.position.viewportDimension, at = l.scroll.offset;
    final to = y - 40 < at ? y - 40 : (y + _row + 40 > at + view ? y + _row + 40 - view : at);
    if (to != at) l.scroll.jumpTo(to.clamp(0.0, l.scroll.position.maxScrollExtent));
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final l = _levels.last;
    switch (k) {
      case LogicalKeyboardKey.arrowDown:
        _step(1);
      case LogicalKeyboardKey.arrowUp:
        _step(-1);
      case LogicalKeyboardKey.home:
        l.index = l.opts.length - 1;
        _step(1);
      case LogicalKeyboardKey.end:
        l.index = 0;
        _step(-1);
      case LogicalKeyboardKey.arrowRight:
        if (l.index >= 0) _openSub(_levels.length - 1, l.index, keyboard: true);
      case LogicalKeyboardKey.arrowLeft:
        if (_levels.length > 1) setState(() => _trim(_levels.length - 2));
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter || LogicalKeyboardKey.space:
        if (l.index < 0) return KeyEventResult.handled;
        l.opts[l.index].children.isEmpty ? _pick(_levels.length - 1, l.index) : _openSub(_levels.length - 1, l.index, keyboard: true);
      case LogicalKeyboardKey.escape:
        _levels.length > 1 ? setState(() => _trim(_levels.length - 2)) : Navigator.of(context).pop();
      default:
        final ch = e.character;
        if (ch == null || ch.trim().isEmpty || HardwareKeyboard.instance.isControlPressed) return KeyEventResult.ignored;
        _typed += ch.toLowerCase();
        _typedT?.cancel();
        _typedT = Timer(const Duration(milliseconds: 700), () => _typed = '');
        final i = l.opts.indexWhere((o) => o.label.toLowerCase().startsWith(_typed));
        if (i >= 0) {
          _keys = true;
          setState(() => l.index = i);
          _reveal(l);
        }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (_levels.isEmpty) {
      final root = _root(size, MediaQuery.paddingOf(context));
      _levels.add(root);
      final sel = root.opts.indexWhere((o) => o.selected);
      if (sel > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !root.scroll.hasClients) return;
          root.scroll.jumpTo((_topOf(root.opts, sel) - root.rect.height / 3).clamp(0.0, root.scroll.position.maxScrollExtent));
        });
      }
    }
    return Focus(
      focusNode: _node,
      autofocus: true,
      onKeyEvent: _key,
      child: Stack(children: [
        for (final (i, l) in _levels.indexed)
          Positioned.fromRect(
            rect: l.rect,
            child: i == 0
                ? _Grow(a: widget.a, origin: l.origin, child: _panel(i, l))
                : TweenAnimationBuilder<double>(
                    key: ObjectKey(l),
                    tween: Tween(begin: 0, end: 1),
                    duration: reduceMotion ? Duration.zero : Mo.base,
                    builder: (_, v, child) => _Grow(a: AlwaysStoppedAnimation(v), origin: l.origin, child: child!),
                    child: _panel(i, l),
                  ),
          ),
      ]),
    );
  }

  Widget _panel(int level, _Level<T> l) {
    final scrolls = _heightOf(l.opts, _row) > l.rect.height + .5;
    final hot = l.index < 0 ? null : _topOf(l.opts, l.index) - _pad;
    final child = Stack(children: [
      if (hot != null)
        AnimatedPositioned(
          duration: reduceMotion || _keys ? Duration.zero : const Duration(milliseconds: 90),
          curve: Mo.enter,
          top: hot,
          left: 0,
          right: 0,
          height: _row,
          child: DecoratedBox(decoration: BoxDecoration(color: l.opts[l.index].danger ? C.red.withValues(alpha: .12) : C.active, borderRadius: BorderRadius.circular(R.sm))),
        ),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (final (i, o) in l.opts.indexed) ...[
          if (o.divider) const SizedBox(height: _dividerH, child: Center(child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: C.line)))),
          _MenuRow<T>(o: o, height: _row, on: l.index == i, onHover: () => _point(level, i), onTap: () => _pick(level, i)),
        ],
      ]),
    ]);
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.sm + _pad), border: Border.all(color: C.line), boxShadow: Sh.float),
        child: Padding(
          padding: const EdgeInsets.all(_pad),
          child: scrolls
              ? EdgeFade(
                  top: 40,
                  bottom: 56,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                    child: SingleChildScrollView(controller: l.scroll, primary: false, child: child),
                  ),
                )
              : child,
        ),
      ),
    );
  }
}

/// Crece desde la esquina que tocaste con muelle y se va sin él.
class _Grow extends StatelessWidget {
  const _Grow({required this.a, required this.origin, required this.child});
  final Animation<double> a;
  final Alignment origin;
  final Widget child;

  static final _sim = SpringSimulation(Spr.snap, 0, 1, 0);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        child: child,
        builder: (_, child) {
          final v = a.value;
          final out = a.status == AnimationStatus.reverse;
          final s = reduceMotion || v >= 1 ? 1.0 : (out ? .96 + .04 * v : .8 + .2 * _sim.x(v * .34).clamp(0.0, 1.0));
          return Opacity(opacity: out ? v : (v * 3).clamp(0.0, 1.0), child: Transform.scale(scale: s, alignment: origin, child: child));
        },
      );
}

class _MenuRow<T> extends StatelessWidget {
  const _MenuRow({required this.o, required this.height, required this.on, required this.onHover, required this.onTap});
  final MenuOpt<T> o;
  final double height;
  final bool on;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: o.selected,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => onHover(),
          onHover: (_) => on ? null : onHover(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              height: height,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(children: [
                  if (o.icon != null) ...[Icon(o.icon, size: 15, color: o.danger ? C.red : (o.color ?? (on ? C.text : C.faint))), const SizedBox(width: 10)],
                  Expanded(
                    child: Text(o.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: o.danger ? C.red : (on || o.selected ? C.text : C.text2), height: 1.25, leadingDistribution: TextLeadingDistribution.even)),
                  ),
                  if (o.keys != null) ...[const SizedBox(width: Sp.lg), Text(o.keys!, maxLines: 1, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))],
                  if (o.selected) ...[const SizedBox(width: 10), const Icon(Ic.check, size: 14, color: C.text)],
                  if (o.children.isNotEmpty) ...[const SizedBox(width: 10), Icon(Ic.chevronRight, size: 14, color: on ? C.text : C.faint)],
                ]),
              ),
            ),
          ),
        ),
      );
}
