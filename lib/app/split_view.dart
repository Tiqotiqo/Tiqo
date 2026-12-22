import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../ui/common.dart';
import '../ui/kit.dart';
import '../ui/motion/motion.dart' show springTo;
import 'icons.dart';
import 'lang.dart';
import 'nav.dart';
import 'sidebar.dart' show destIcons;

/// Dos pantallas a la vez. Con [side] nulo es solo [main]; al abrir y cerrar, la de al lado entra y sale por la derecha.
class SplitView extends StatefulWidget {
  const SplitView({super.key, required this.main, required this.side, required this.sideDest});
  final Widget main;
  final Widget? side;
  final Dest? sideDest;

  static const minPane = 380.0;

  static const minWidth = minPane * 2 + _Divider.width;

  @override
  State<SplitView> createState() => _SplitViewState();
}

class _SplitViewState extends State<SplitView> with TickerProviderStateMixin {
  late final _open = AnimationController(vsync: this, value: widget.side == null ? 0 : 1, duration: Mo.panel, reverseDuration: Mo.base)
    ..addStatusListener((s) {
      if (s == AnimationStatus.dismissed && mounted) setState(() => _last = null);
    });
  late final _ratio = AnimationController.unbounded(vsync: this, value: Nav.instance.splitRatio);
  Widget? _last;
  Dest? _lastDest;
  bool _drag = false;
  double _raw = 0;

  static const _stops = [1 / 3, .5, 2 / 3];

  @override
  void initState() {
    super.initState();
    _keep();
  }

  void _keep() {
    if (widget.side != null) {
      _last = widget.side;
      _lastDest = widget.sideDest;
    }
  }

  @override
  void didUpdateWidget(SplitView old) {
    super.didUpdateWidget(old);
    final opened = old.side == null && widget.side != null;
    _keep();
    if (opened) {
      _ratio.value = Nav.instance.splitRatio;
      reduceMotion ? _open.value = 1 : _open.forward();
    } else if (old.side != null && widget.side == null) {
      reduceMotion ? _open.value = 0 : _open.reverse();
    } else if (!_drag && (Nav.instance.splitRatio - _ratio.value).abs() > .0005) {
      springTo(_ratio, Nav.instance.splitRatio, Spr.glide);
    }
  }

  @override
  void dispose() {
    _open.dispose();
    _ratio.dispose();
    super.dispose();
  }

  void _move(double dx, double total) {
    _raw += dx / total;
    final lo = SplitView.minPane / total;
    var r = _raw.clamp(lo, 1 - lo);
    for (final s in _stops) {
      if (s > lo && s < 1 - lo && (r - s).abs() * total < 12) r = s;
    }
    if (_stops.contains(r) && _ratio.value != r) haptic();
    _ratio.value = r;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final total = c.maxWidth - _Divider.width;
        final fits = c.maxWidth >= SplitView.minWidth;
        final side = fits ? _last : null;
        return AnimatedBuilder(
          animation: Listenable.merge([_open, _ratio]),
          builder: (context, _) {
            final left = (total * _ratio.value).clamp(SplitView.minPane, fits ? total - SplitView.minPane : double.infinity);
            final o = _open.status == AnimationStatus.reverse ? Mo.exit.flipped.transform(_open.value) : Mo.enter.transform(_open.value);
            final edge = side == null ? c.maxWidth : c.maxWidth + (left - c.maxWidth) * o;
            return Stack(clipBehavior: Clip.hardEdge, children: [
              Positioned(left: 0, top: 0, bottom: 0, width: edge, child: widget.main),
              if (side != null) ...[
                Positioned(
                  left: edge + _Divider.width,
                  top: 0,
                  bottom: 0,
                  width: total - left,
                  child: Opacity(opacity: _open.value.clamp(0.0, 1.0), child: _Side(dest: _lastDest, child: side)),
                ),
                Positioned(
                  left: edge,
                  top: 0,
                  bottom: 0,
                  width: _Divider.width,
                  child: _Divider(
                    drag: _drag,
                    onStart: () => setState(() {
                      _drag = true;
                      _raw = _ratio.value;
                    }),
                    onDrag: (dx) => _move(dx, total),
                    onEnd: () {
                      setState(() => _drag = false);
                      Nav.instance.setSplitRatio(_ratio.value);
                    },
                    onStep: (d) => Nav.instance.setSplitRatio(Nav.instance.splitRatio + d),
                    onReset: () => Nav.instance.setSplitRatio(.5),
                  ),
                ),
              ],
            ]);
          },
        );
      });
}

class _Side extends StatelessWidget {
  const _Side({required this.dest, required this.child});
  final Dest? dest;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: reduceMotion ? Duration.zero : Mo.page,
        switchInCurve: Mo.enter,
        layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(position: Tween(begin: const Offset(.02, 0), end: Offset.zero).animate(a), child: child),
        ),
        child: KeyedSubtree(key: ValueKey(dest), child: child),
      );
}

class _StepIntent extends Intent {
  const _StepIntent(this.by);
  final double by;
}

class _Divider extends StatefulWidget {
  const _Divider({required this.drag, required this.onStart, required this.onDrag, required this.onEnd, required this.onStep, required this.onReset});
  final bool drag;
  final VoidCallback onStart;
  final ValueChanged<double> onDrag;
  final VoidCallback onEnd;
  final ValueChanged<double> onStep;
  final VoidCallback onReset;

  static const width = 13.0;

  @override
  State<_Divider> createState() => _DividerState();
}

class _DividerState extends State<_Divider> {
  bool _hover = false, _focus = false;
  DateTime _tap = DateTime(0);

  /// El menú espera un poco: si llega un segundo toque, era para igualar los lados.
  void _tapped() {
    final now = DateTime.now();
    if (now.difference(_tap).inMilliseconds < 280) {
      _tap = DateTime(0);
      widget.onReset();
      return;
    }
    _tap = now;
    Future.delayed(const Duration(milliseconds: 290), () {
      if (mounted && _tap == now) splitMenu(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lit = _hover || widget.drag || _focus;
    return Tooltip(
      message: tr('Drag to resize, double-click to even out, click for options', 'Arrastra para cambiar el tamaño, doble clic para igualar, clic para opciones'),
      waitDuration: const Duration(milliseconds: 900),
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.resizeColumn,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowLeft): _StepIntent(-.04),
          SingleActivator(LogicalKeyboardKey.arrowRight): _StepIntent(.04),
        },
        actions: {
          _StepIntent: CallbackAction<_StepIntent>(onInvoke: (i) {
            widget.onStep(i.by);
            return null;
          }),
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            splitMenu(context);
            return null;
          }),
        },
        child: Semantics(
          button: true,
          label: tr('Resize the two sides', 'Cambiar el tamaño de los dos lados'),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => widget.onStart(),
            onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
            onHorizontalDragEnd: (_) => widget.onEnd(),
            onHorizontalDragCancel: () => widget.drag ? widget.onEnd() : null,
            onTap: _tapped,
            onSecondaryTapUp: (d) => splitMenu(context, at: d.globalPosition),
            child: Stack(alignment: Alignment.center, children: [
              const Positioned.fill(child: Center(child: SizedBox(width: 1, height: double.infinity, child: ColoredBox(color: C.line)))),
              TweenAnimationBuilder<double>(
                tween: Tween(end: widget.drag ? 1 : (lit ? .6 : 0)),
                duration: reduceMotion ? Duration.zero : Mo.base,
                curve: Mo.enter,
                builder: (_, v, _) => CustomPaint(size: Size(_Divider.width, 40 + 24 * v), painter: _GripPainter(v)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Cinco puntos en una cápsula: en reposo se intuyen; al coger el asa se separan y se encienden.
class _GripPainter extends CustomPainter {
  _GripPainter(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 7 + 4 * v, height: size.height), const Radius.circular(6)),
      Paint()..color = Color.lerp(C.s6, C.picked, v)!,
    );
    final p = Paint()..color = Color.lerp(C.dim, C.text, v)!;
    final gap = 5.5 + 3 * v;
    for (var i = -2; i <= 2; i++) {
      canvas.drawCircle(c + Offset(0, i * gap), 1.2 + .3 * v, p);
    }
  }

  @override
  bool shouldRepaint(_GripPainter o) => o.v != v;
}

String splitName(Dest a, Dest b, [Sel? sel]) {
  final left = a == Dest.tasks && sel != null ? AppState.instance.titleOf(sel) : destIcons[a]?.$2 ?? '';
  return '$left + ${destIcons[b]?.$2 ?? ''}';
}

String layoutLabel(SplitLayout l) => l.name.isEmpty ? splitName(l.left, l.right, l.sel) : l.name;

Future<void> saveSplitLayout(BuildContext context) async {
  final nav = Nav.instance;
  final side = nav.split;
  if (side == null) return;
  final name = await askText(context, tr('Save this split view', 'Guardar esta vista dividida'), initial: splitName(nav.dest, side, nav.sel), hint: tr('Name', 'Nombre'));
  if (name == null) return;
  if (nav.saveLayout(name) != null && context.mounted) toast(context, tr('Saved. Open it from the rail menu or Ctrl K', 'Guardada. Ábrela desde el menú del riel o con Ctrl K'));
}

void removeSplitLayout(BuildContext context, SplitLayout l) {
  final nav = Nav.instance;
  final at = nav.layouts.indexWhere((x) => x.id == l.id);
  nav.removeLayout(l.id);
  toast(context, tr('"${layoutLabel(l)}" removed', '«${layoutLabel(l)}» quitada'), onUndo: () => nav.insertLayout(at, l));
}

typedef SplitAct = void Function(BuildContext context);

List<MenuOpt<SplitAct>> _layoutOpts({bool divider = false}) {
  final nav = Nav.instance;
  final list = [for (final l in nav.layouts) if (l.usable) l];
  final cur = nav.currentLayout;
  return [
    if (list.isNotEmpty)
      MenuOpt((_) {}, tr('Saved views', 'Vistas guardadas'), icon: Ic.bookmark, divider: divider, children: [
        for (final (i, l) in list.indexed)
          MenuOpt((_) => nav.applyLayout(l), layoutLabel(l), icon: destIcons[l.right]!.$1, selected: cur?.id == l.id, keys: i < 9 ? 'Ctrl Alt ${i + 1}' : null),
        if (cur != null) ...[
          MenuOpt((c) async {
            final n = await askText(c, tr('Rename the view', 'Renombrar la vista'), initial: layoutLabel(cur));
            if (n != null) nav.renameLayout(cur.id, n);
          }, tr('Rename this one', 'Renombrar esta'), icon: Ic.pencil, divider: true),
          MenuOpt((c) => removeSplitLayout(c, cur), tr('Remove this one', 'Quitar esta'), icon: Ic.trash2, danger: true),
        ],
      ]),
  ];
}

List<MenuOpt<SplitAct>> _sizeOpts() {
  final nav = Nav.instance;
  bool near(double r) => (nav.splitRatio - r).abs() < .01;
  return [
    for (final (r, en, es) in const [(.5, 'Even', 'Iguales'), (2 / 3, 'Left bigger', 'Izquierda más grande'), (1 / 3, 'Right bigger', 'Derecha más grande')])
      MenuOpt((_) => nav.setSplitRatio(r), tr(en, es), selected: near(r)),
  ];
}

List<MenuOpt<SplitAct>> _destOpts() {
  final nav = Nav.instance;
  return [
    for (final d in Dest.values)
      if (destOn(d) && d != nav.dest && !Nav.noSplit.contains(d) && destIcons.containsKey(d)) MenuOpt((_) => nav.openSplit(d), destIcons[d]!.$2, icon: destIcons[d]!.$1, selected: nav.split == d),
  ];
}

/// Menú de la vista dividida ya abierta: lo que se puede hacer con los dos lados.
Future<void> splitMenu(BuildContext context, {Offset? at}) async {
  final nav = Nav.instance;
  if (nav.split == null) return pickSplit(context, at: at);
  final box = rectOf(context);
  final f = await menuAt<SplitAct>(context, at ?? box?.center ?? Offset.zero, [
    MenuOpt((_) => nav.swapSplit(), tr('Swap sides', 'Cambiar de lado'), icon: Ic.transfer, keys: 'Ctrl Alt S'),
    MenuOpt((_) {}, tr('Size', 'Tamaño'), icon: Ic.split, children: _sizeOpts()),
    MenuOpt((_) {}, tr('Show on the side', 'Mostrar al lado'), icon: Ic.layoutGrid, children: _destOpts()),
    ..._layoutOpts(divider: true),
    if (nav.currentLayout == null) MenuOpt(saveSplitLayout, tr('Save this view…', 'Guardar esta vista…'), icon: Ic.bookmark, divider: nav.layouts.isEmpty),
    MenuOpt((_) => nav.closeSplit(), tr('Close the side view', 'Cerrar la vista de al lado'), icon: Ic.x, divider: true, keys: 'Ctrl Alt D'),
  ]);
  final ctx = nav.navigatorKey.currentContext ?? (context.mounted ? context : null);
  if (f != null && ctx != null && ctx.mounted) f(ctx);
}

/// Elegir qué abrir al lado, con las vistas guardadas delante.
Future<void> pickSplit(BuildContext context, {Offset? at, Rect? anchor}) async {
  final nav = Nav.instance;
  final box = context.findRenderObject() as RenderBox?;
  final where = at ?? TapOrigin.recent ?? (box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero)));
  final saved = _layoutOpts();
  final dests = _destOpts();
  final f = await menuAt<SplitAct>(
    context,
    where,
    [
      ...saved,
      for (final (i, d) in dests.indexed) i == 0 && saved.isNotEmpty ? MenuOpt(d.value, d.label, icon: d.icon, selected: d.selected, divider: true) : d,
    ],
    title: tr('Open on the side', 'Abrir al lado'),
    anchor: anchor,
    maxHeight: 520,
  );
  final ctx = nav.navigatorKey.currentContext ?? (context.mounted ? context : null);
  if (f != null && ctx != null && ctx.mounted) f(ctx);
}

/// Opciones de vista dividida para el menú de una sección del riel.
List<MenuOpt<SplitAct>> splitOptsFor(Dest d) {
  final nav = Nav.instance;
  return [
    if (nav.split == d) ...[
      MenuOpt((_) => nav.swapSplit(), tr('Swap sides', 'Cambiar de lado'), icon: Ic.transfer, keys: 'Ctrl Alt S'),
      MenuOpt((_) => nav.closeSplit(), tr('Close the side view', 'Cerrar la vista de al lado'), icon: Ic.x),
    ] else if (nav.dest != d && !Nav.noSplit.contains(d))
      MenuOpt((_) => nav.openSplit(d), tr('Open on the side', 'Abrir al lado'), icon: Ic.split)
    else if (nav.dest == d && nav.split == null)
      MenuOpt((_) {}, tr('Split with', 'Dividir con'), icon: Ic.split, children: _destOpts()),
    ..._layoutOpts(),
    if (nav.split != null && nav.currentLayout == null) MenuOpt(saveSplitLayout, tr('Save this split view…', 'Guardar esta vista dividida…'), icon: Ic.bookmark),
  ];
}

void toggleSplit(BuildContext context) => Nav.instance.split != null ? Nav.instance.closeSplit() : pickSplit(context);
