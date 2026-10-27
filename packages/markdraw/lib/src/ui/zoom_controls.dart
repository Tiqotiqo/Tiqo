library;

import 'package:flutter/material.dart';

import 'markdraw_controller.dart';
import 'excalidraw_look.dart';

/// Abajo a la izquierda, como Excalidraw sin minimapa: isla de zoom (− | 100% | +) y isla de deshacer y rehacer.
class ZoomControls extends StatelessWidget {
  final MarkdrawController controller;
  final Size Function() getCanvasSize;

  const ZoomControls({
    super.key,
    required this.controller,
    required this.getCanvasSize,
  });

  @override
  Widget build(BuildContext context) {
    final zoomPercent = (controller.editorState.viewport.zoom * 100).round();
    final h = controller.historyManager;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      ExIsland(
        flat: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ExIconButton(icon: 'ZoomOutIcon', tooltip: 'Alejar — Ctrl −', iconSize: 16, onTap: () => controller.zoomOut(getCanvasSize()), radius: BorderRadius.zero),
          Tooltip(
            message: 'Restablecer el zoom — Shift 0',
            child: ExHover(
              onTap: controller.resetZoom,
              radius: BorderRadius.zero,
              child: SizedBox(
                height: 36,
                width: 60,
                child: Center(child: Text('$zoomPercent%', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ExColors.onSurface))),
              ),
            ),
          ),
          ExIconButton(icon: 'ZoomInIcon', tooltip: 'Acercar — Ctrl +', iconSize: 16, onTap: () => controller.zoomIn(getCanvasSize()), radius: BorderRadius.zero),
        ]),
      ),
      const SizedBox(width: 10),
      ExIsland(
        flat: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ExIconButton(icon: 'UndoIcon', tooltip: 'Deshacer — Ctrl Z', iconSize: 16, onTap: h.canUndo ? controller.undo : null, radius: BorderRadius.zero),
          ExIconButton(icon: 'RedoIcon', tooltip: 'Rehacer — Ctrl Shift Z', iconSize: 16, onTap: h.canRedo ? controller.redo : null, radius: BorderRadius.zero),
        ]),
      ),
    ]);
  }
}
