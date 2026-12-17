// Vista dividida: la sección principal a la izquierda y otra a la derecha, dentro de la misma tarjeta.
// En medio, una línea que se arrastra para repartir el ancho; al pasar por encima enseña cambiar de lado y cerrar.
import 'package:flutter/material.dart';

import '../ui/kit.dart';
import 'icons.dart';
import 'lang.dart';
import 'nav.dart';
import 'sidebar.dart' show destIcons;

class SplitView extends StatelessWidget {
  const SplitView({super.key, required this.main, required this.side, required this.sideDest});
  final Widget main;
  final Widget side;
  final Dest sideDest;

  /// Ancho mínimo de cada lado: menos no deja trabajar en ninguna sección.
  static const minPane = 380.0;

  /// Por debajo de este ancho de contenido no se divide: se ve solo la principal.
  static const minWidth = minPane * 2 + _Divider.width;

  @override
  Widget build(BuildContext context) {
    final nav = Nav.instance;
    return LayoutBuilder(builder: (context, c) {
      final total = c.maxWidth - _Divider.width;
      final leftW = (total * nav.splitRatio).clamp(minPane, total - minPane);
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: leftW, child: main),
        _Divider(
          onDrag: (dx) => nav.setSplitRatio((leftW + dx) / total),
          onReset: () => nav.setSplitRatio(.5),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: Mo.page,
            switchInCurve: Mo.enter,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(position: Tween(begin: const Offset(.02, 0), end: Offset.zero).animate(a), child: child),
            ),
            child: KeyedSubtree(key: ValueKey(sideDest), child: side),
          ),
        ),
      ]);
    });
  }
}

class _Divider extends StatefulWidget {
  const _Divider({required this.onDrag, required this.onReset});
  final ValueChanged<double> onDrag;
  final VoidCallback onReset;

  static const width = 13.0;

  @override
  State<_Divider> createState() => _DividerState();
}

class _DividerState extends State<_Divider> {
  bool _hover = false;
  bool _drag = false;

  @override
  Widget build(BuildContext context) {
    final lit = _hover || _drag;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: SizedBox(
        width: _Divider.width,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          // La línea y su asa: arrastrar reparte el ancho, doble clic lo deja a medias.
          Positioned.fill(
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => setState(() => _drag = true),
                onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
                onHorizontalDragEnd: (_) => setState(() => _drag = false),
                onDoubleTap: widget.onReset,
                child: Center(
                  child: AnimatedContainer(
                    duration: Mo.fast,
                    width: 1,
                    color: lit ? C.lineStrong : C.line,
                  ),
                ),
              ),
            ),
          ),
          // Cambiar de lado y cerrar, en una pastilla que aparece sobre la línea.
          IgnorePointer(
            ignoring: !lit,
            child: AnimatedOpacity(
              duration: Mo.fast,
              opacity: lit ? 1 : 0,
              child: OverflowBox(
                maxWidth: 34,
                child: Container(
                  width: 34,
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    RotatedBox(quarterTurns: 1, child: IconBtn(Ic.arrowDownUp, size: 28, iconSize: 14, tip: tr('Swap sides', 'Cambiar de lado'), onTap: Nav.instance.swapSplit)),
                    IconBtn(Ic.x, size: 28, iconSize: 14, tip: tr('Close the side view', 'Cerrar la vista de al lado'), onTap: Nav.instance.closeSplit),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Elegir qué sección abrir al lado de la actual.
Future<void> pickSplit(BuildContext context, {Offset? at}) async {
  final nav = Nav.instance;
  final box = context.findRenderObject() as RenderBox?;
  final where = at ?? (box == null ? (TapOrigin.last ?? Offset.zero) : box.localToGlobal(box.size.center(Offset.zero)));
  final options = [
    for (final d in Dest.values)
      if (destOn(d) && d != nav.dest && !Nav.noSplit.contains(d) && destIcons.containsKey(d)) d,
  ];
  final r = await menuAt<Dest>(context, where, [
    for (final d in options) MenuOpt(d, destIcons[d]!.$2, icon: destIcons[d]!.$1, selected: nav.split == d),
    if (nav.split != null) MenuOpt(Dest.home, tr('Close the side view', 'Cerrar la vista de al lado'), icon: Ic.x, divider: true),
  ], title: tr('Open on the side', 'Abrir al lado'));
  if (r == null) return;
  if (r == Dest.home) return nav.closeSplit();
  nav.openSplit(r);
}

/// Atajo y paleta: si hay vista dividida, la cierra; si no, pregunta cuál abrir.
void toggleSplit(BuildContext context) => Nav.instance.split != null ? Nav.instance.closeSplit() : pickSplit(context);
