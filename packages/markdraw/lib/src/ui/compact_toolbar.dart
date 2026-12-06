library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../markdraw.dart' hide TextAlign;
import 'excalidraw_look.dart';

const _bar = Color(0xFF222222);
const _on = Color(0x24FFFFFF);
const _ink = Color(0xFFF5F5F7);
const _dim = Color(0xFF9A9A9A);

const _names = {
  ToolType.hand: 'Mover',
  ToolType.select: 'Seleccionar',
  ToolType.rectangle: 'Rectángulo',
  ToolType.diamond: 'Rombo',
  ToolType.ellipse: 'Elipse',
  ToolType.arrow: 'Flecha',
  ToolType.line: 'Línea',
  ToolType.freedraw: 'Lápiz',
  ToolType.text: 'Texto',
  ToolType.eraser: 'Borrador',
};

class CompactToolbar extends StatefulWidget {
  final MarkdrawController controller;

  const CompactToolbar({super.key, required this.controller});

  @override
  State<CompactToolbar> createState() => _CompactToolbarState();
}

class _CompactToolbarState extends State<CompactToolbar> {
  double _a = 0, _z = 1;

  bool _onScroll(ScrollMetrics m) {
    final a = (m.extentBefore / 24).clamp(0.0, 1.0);
    final z = (m.extentAfter / 24).clamp(0.0, 1.0);
    if ((a - _a).abs() > .02 || (z - _z).abs() > .02) {
      setState(() {
        _a = a;
        _z = z;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final active = c.editorState.activeToolType;
    return FocusTraversalGroup(
      child: Container(
        height: 54,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _bar,
          borderRadius: BorderRadius.circular(27),
          border: Border.all(color: const Color(0x0FFFFFFF)),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -6)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 5),
          _Btn(icon: Icons.undo_rounded, tip: 'Deshacer', onTap: c.undo),
          _Btn(icon: Icons.redo_rounded, tip: 'Rehacer', onTap: c.redo),
          Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 4), color: const Color(0x1AFFFFFF)),
          Flexible(
            child: ClipRRect(
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(27)),
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (n) => _onScroll(n.metrics),
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) => _onScroll(n.metrics),
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (r) => LinearGradient(
                      colors: [Colors.black.withValues(alpha: 1 - _a), Colors.black, Colors.black, Colors.black.withValues(alpha: 1 - _z)],
                      stops: [0, 44 / r.width, 1 - 44 / r.width, 1],
                    ).createShader(r),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(right: 5),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        for (final type in ToolType.values)
                          if (_names.containsKey(type))
                            _Btn(
                              tip: _names[type]!,
                              on: active == type,
                              onTap: () => c.switchTool(type),
                              child: iconWidgetFor(type, color: active == type ? _ink : _dim, size: 21, isActive: active == type),
                            ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  const _Btn({this.icon, this.child, required this.tip, required this.onTap, this.on = false});
  final IconData? icon;
  final Widget? child;
  final String tip;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) => Semantics(
        label: tip,
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: 44,
            height: 54,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: on ? _on : Colors.transparent, shape: BoxShape.circle),
                child: Center(child: child ?? XIcon(icon, size: 21, color: _dim)),
              ),
            ),
          ),
        ),
      );
}
