part of 'calendar_view.dart';

/// De una escala a otra sin perder el día: la casilla crece hasta ser la vista nueva, o la vista se recoge
/// hasta su casilla. Entre periodos iguales, el contenido corre hacia donde vas.
class _ZoomSwitch extends StatefulWidget {
  const _ZoomSwitch({required this.id, required this.level, required this.order, required this.cell, required this.child});

  /// Qué se está viendo (modo y periodo).
  final String id;

  /// Lo lejos que se mira: 0 año, 1 mes, 2 semana…; las iguales se deslizan.
  final int level;
  final int order;

  /// Dónde cae el día elegido dentro de la vista, en el tamaño dado.
  final Rect? Function(Size) cell;
  final Widget child;

  @override
  State<_ZoomSwitch> createState() => _ZoomSwitchState();
}

class _ZoomSwitchState extends State<_ZoomSwitch> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 340), value: 1);
  _ZoomSwitch? _old;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _old = null);
    });
  }

  @override
  void didUpdateWidget(_ZoomSwitch old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    if (reduceMotion) return;
    _old = old;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final old = _old;
    return ClipRect(
      child: LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        return Stack(fit: StackFit.expand, children: [
          if (old != null && old.level <= widget.level) IgnorePointer(key: ValueKey(old.id), child: _leave(old, size)),
          KeyedSubtree(key: ValueKey(widget.id), child: old == null ? _still(widget.child) : _enter(old, size)),
          if (old != null && old.level > widget.level) IgnorePointer(key: ValueKey(old.id), child: _leave(old, size)),
        ]);
      }),
    );
  }

  Widget _still(Widget child) => _wrap(child, (_) => (1, Offset.zero, 1, null));

  /// (opacidad, desplazamiento, escala, recorte), siempre con la misma forma de árbol para no perder el estado.
  Widget _wrap(Widget child, (double, Offset, double, Rect?) Function(double) f, {Alignment at = Alignment.center}) => AnimatedBuilder(
        animation: _c,
        child: RepaintBoundary(child: child),
        builder: (_, child) {
          final (o, d, k, clip) = f(_c.value);
          return Opacity(
            opacity: o.clamp(0, 1),
            child: ClipRRect(
              clipper: _CellClip(clip, R.md * (1 - _c.value)),
              child: Transform(
                alignment: at,
                transform: Matrix4.identity()
                  ..translateByDouble(d.dx, d.dy, 0, 1)
                  ..scaleByDouble(k, k, 1, 1),
                child: child,
              ),
            ),
          );
        },
      );

  Alignment _at(Rect? r, Size s) => r == null ? Alignment.center : Alignment((r.center.dx / s.width * 2 - 1).clamp(-1, 1), (r.center.dy / s.height * 2 - 1).clamp(-1, 1));

  Widget _enter(_ZoomSwitch old, Size size) {
    final a = old.cell(size), b = widget.cell(size);
    if (old.level == widget.level) {
      final dir = widget.order >= old.order ? 1.0 : -1.0;
      return _wrap(widget.child, (t) => ((t * 1.6).clamp(0, 1).toDouble(), Offset(dir * 56 * (1 - Mo.enter.transform(t)), 0), 1, null));
    }
    if (widget.level > old.level && a != null) {
      final full = Offset.zero & size;
      return _wrap(widget.child, (t) {
        final e = Mo.enter.transform(t);
        final clip = Rect.lerp(a, full, e)!;
        final to = b ?? full;
        return ((t * 2.6).clamp(0, 1).toDouble(), Offset((a.left - to.left) * (1 - e), (a.top - to.top) * (1 - e)), 1, clip);
      });
    }
    return _wrap(widget.child, (t) => (Mo.ease.transform(((t - .1) / .7).clamp(0, 1)), Offset.zero, 1.05 - .05 * Mo.enter.transform(t), null), at: _at(b, size));
  }

  Widget _leave(_ZoomSwitch old, Size size) {
    final a = old.cell(size), b = widget.cell(size);
    if (old.level == widget.level) {
      final dir = widget.order >= old.order ? 1.0 : -1.0;
      return _wrap(old.child, (t) => (1 - (t * 2.2).clamp(0, 1).toDouble(), Offset(-dir * 40 * Mo.enter.transform(t), 0), 1, null));
    }
    if (old.level > widget.level && b != null) {
      final full = Offset.zero & size;
      final from = a ?? full;
      return _wrap(old.child, (t) {
        final e = Mo.enter.transform(t);
        return (1 - ((t - .15) / .5).clamp(0, 1).toDouble(), Offset((b.left - from.left) * e, (b.top - from.top) * e), 1, Rect.lerp(full, b, e));
      });
    }
    return _wrap(old.child, (t) => (1 - (t * 2).clamp(0, 1).toDouble(), Offset.zero, 1 + .06 * Mo.enter.transform(t), null), at: _at(a, size));
  }
}

class _CellClip extends CustomClipper<RRect> {
  _CellClip(this.r, this.radius);
  final Rect? r;
  final double radius;

  @override
  RRect getClip(Size size) => r == null ? RRect.fromRectAndRadius(Offset.zero & size, Radius.zero) : RRect.fromRectAndRadius(r!, Radius.circular(radius));

  @override
  bool shouldReclip(_CellClip o) => o.r != r || o.radius != radius;
}
