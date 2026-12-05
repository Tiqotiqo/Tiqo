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
          _ZoomField(percent: zoomPercent, onSubmit: (v) => controller.setZoom(v / 100, getCanvasSize()), onReset: controller.resetZoom),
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

class _ZoomField extends StatefulWidget {
  const _ZoomField({required this.percent, required this.onSubmit, required this.onReset});
  final int percent;
  final ValueChanged<double> onSubmit;
  final VoidCallback onReset;

  @override
  State<_ZoomField> createState() => _ZoomFieldState();
}

class _ZoomFieldState extends State<_ZoomField> {
  bool _edit = false;
  final _c = TextEditingController();
  final _f = FocusNode();

  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (!_f.hasFocus && _edit) _done();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _done() {
    final v = double.tryParse(_c.text.replaceAll('%', '').replaceAll(',', '.').trim());
    if (v != null && v > 0) widget.onSubmit(v);
    setState(() => _edit = false);
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ExColors.onSurface);
    if (_edit) {
      return SizedBox(
        height: 36,
        width: 64,
        child: Center(
          child: TextField(
            controller: _c,
            focusNode: _f,
            autofocus: true,
            textAlign: TextAlign.center,
            style: style,
            cursorColor: ExColors.primary,
            keyboardType: TextInputType.number,
            onSubmitted: (_) => _done(),
            decoration: const InputDecoration(isDense: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero, suffixText: '%'),
          ),
        ),
      );
    }
    return Tooltip(
      message: 'Clic para escribir el zoom · doble clic para 100 %',
      child: GestureDetector(
        onDoubleTap: widget.onReset,
        child: ExHover(
          onTap: () {
            _c.text = '${widget.percent}';
            _c.selection = TextSelection(baseOffset: 0, extentOffset: _c.text.length);
            setState(() => _edit = true);
          },
          radius: BorderRadius.zero,
          child: SizedBox(height: 36, width: 64, child: Center(child: Text('${widget.percent}%', style: style))),
        ),
      ),
    );
  }
}
