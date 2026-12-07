library;

import 'package:flutter/material.dart' hide Element, SelectionOverlay;

import 'package:markdraw/markdraw.dart' hide TextAlign;
import 'color_utils.dart';
import 'excalidraw_look.dart';

/// The main canvas area with pointer/gesture handling.
class EditorCanvas extends StatefulWidget {
  final MarkdrawController controller;

  const EditorCanvas({super.key, required this.controller});

  @override
  State<EditorCanvas> createState() => _EditorCanvasState();
}

class _EditorCanvasState extends State<EditorCanvas> {
  MarkdrawController get controller => widget.controller;

  List<LinkIconInfo>? _buildLinkIcons() {
    final selectedIds = controller.editorState.selectedIds;
    final icons = <LinkIconInfo>[];
    for (final element in controller.editorState.scene.activeElements) {
      if (element.link == null || element.link!.isEmpty) continue;
      // Skip selected elements — they show the overlay instead
      if (selectedIds.contains(element.id)) continue;
      icons.add(
        LinkIconInfo(
          x: element.x,
          y: element.y,
          width: element.width,
          height: element.height,
        ),
      );
    }
    return icons.isEmpty ? null : icons;
  }

  @override
  Widget build(BuildContext context) {
    final toolOverlay = controller.activeTool.overlay;

    // Convert Bounds marqueeRect to Flutter Rect
    Rect? marqueeRect;
    if (toolOverlay?.marqueeRect != null) {
      final b = toolOverlay!.marqueeRect!;
      marqueeRect = Rect.fromLTWH(b.left, b.top, b.size.width, b.size.height);
    }

    return Stack(fit: StackFit.expand, children: [
      exFiltered(ColoredBox(
      color: parseColor(controller.canvasBackgroundColor),
      child: MouseRegion(
        cursor: controller.cursorForTool,
        child: Stack(
          children: [
            GestureDetector(
              onScaleStart: (details) => controller.onScaleStart(details),
              onScaleUpdate: (details) => controller.onScaleUpdate(details),
              onScaleEnd: (_) {},
              child: Listener(
                onPointerHover: (event) {
                  controller.onPointerHover(event.localPosition);
                },
                onPointerDown: (event) {
                  controller.onPointerDown(event.localPosition);
                },
                onPointerMove: (event) {
                  controller.onPointerMove(event.localPosition, event.delta);
                },
                onPointerUp: (event) {
                  controller.onPointerUp(event.localPosition);
                },
                onPointerSignal: (event) {
                  controller.onPointerSignal(event);
                },
                child: CustomPaint(
                  painter: StaticCanvasPainter(
                    scene: controller.editorState.scene,
                    adapter: controller.adapter,
                    viewport: controller.editorState.viewport,
                    previewElement: controller.buildPreviewElement(toolOverlay),
                    editingElementId: controller.editingTextElementId,
                    resolvedImages: controller.resolveImages(),
                    pendingElements: controller.flowchartCreator.isCreating
                        ? controller.flowchartCreator.pendingElements
                        : null,
                    gridSize: controller.gridSize,
                    isDarkBackground: _isDark(controller.canvasBackgroundColor),
                  ),
                  foregroundPainter: InteractiveCanvasPainter(
                    viewport: controller.editorState.viewport,
                    interactionMode: controller.interactionMode,
                    selection: controller.isDraggingPointHandle()
                        ? null
                        : controller.buildSelectionOverlay(),
                    marqueeRect: marqueeRect,
                    snapLines: toolOverlay?.snapLines ?? const [],
                    bindTargetBounds: toolOverlay?.bindTargetBounds,
                    bindTargetAngle: toolOverlay?.bindTargetAngle ?? 0.0,
                    closeIndicatorCenter: toolOverlay?.closeIndicatorCenter,
                    pointHandles: controller.buildPointHandles(),
                    midpointHandles: controller.buildMidpointHandles(),
                    segmentMidpoints: controller.isDraggingPointHandle()
                        ? null
                        : controller.buildSegmentMidpoints(),
                    creationPoints: toolOverlay?.creationPoints,
                    creationBounds: toolOverlay?.creationBounds,
                    laserTrail: controller.activeTool is LaserTool
                        ? (controller.activeTool as LaserTool).activeTrail
                        : null,
                    linkIcons: _buildLinkIcons(),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            if (controller.editorState.activeToolType == ToolType.eraser &&
                controller.mousePosition != null)
              Positioned(
                left: controller.mousePosition!.dx - 10,
                top: controller.mousePosition!.dy - 10,
                child: IgnorePointer(
                  child: CustomPaint(
                    size: const Size(20, 20),
                    painter: EraserCursorPainter(),
                  ),
                ),
              ),
            if (controller.editingTextElementId != null)
              TextEditingOverlay(controller: controller),
            if (controller.editingFrameLabelId != null)
              _FrameLabelEditingOverlay(controller: controller),
          ],
        ),
      ),
    )),
      if (controller.isCompact && controller.selectedElements.isNotEmpty)
        Positioned(
          bottom: 72,
          right: 12,
          child: _CompactPropertyButton(controller: controller),
        ),
    ]);
  }
}

/// Checks if a hex background color is dark (luminance < 0.5).
bool _isDark(String hexColor) {
  final c = parseColor(hexColor);
  return c.computeLuminance() < 0.5;
}

/// Inline text field overlay for editing a frame's label on the canvas.
class _FrameLabelEditingOverlay extends StatefulWidget {
  final MarkdrawController controller;
  const _FrameLabelEditingOverlay({required this.controller});

  @override
  State<_FrameLabelEditingOverlay> createState() =>
      _FrameLabelEditingOverlayState();
}

class _FrameLabelEditingOverlayState extends State<_FrameLabelEditingOverlay> {
  late TextEditingController _textController;
  final _focusNode = FocusNode();
  bool _committed = false;

  FrameElement? get _frame {
    final id = widget.controller.editingFrameLabelId;
    if (id == null) return null;
    final e = widget.controller.editorState.scene.getElementById(id);
    return e is FrameElement ? e : null;
  }

  @override
  void initState() {
    super.initState();
    final frame = _frame;
    _textController = TextEditingController(text: frame?.label ?? '');
    _textController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _textController.text.length,
    );
    _focusNode.addListener(_onFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    if (!_committed) {
      widget.controller.commitFrameLabel(_textController.text);
    }
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      _submit(_textController.text);
    }
  }

  void _submit(String value) {
    if (_committed) return;
    _committed = true;
    widget.controller.commitFrameLabel(value);
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame == null) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final viewport = widget.controller.editorState.viewport;
    final zoom = viewport.zoom;

    // Position the text field at the frame label location (above top-left)
    final screenPos = viewport.sceneToScreen(Offset(frame.x, frame.y - 4));

    // Match the rendered label style
    const fontSize = 14.0;
    final scaledFontSize = fontSize * zoom;
    final fieldWidth = (frame.width * zoom).clamp(80.0, 400.0);

    return Positioned(
      left: screenPos.dx,
      top: screenPos.dy - scaledFontSize - 4,
      child: SizedBox(
        width: fieldWidth,
        height: scaledFontSize + 8,
        child: TextField(
          controller: _textController,
          focusNode: _focusNode,
          style: TextStyle(
            fontSize: scaledFontSize,
            fontFamily: 'Helvetica',
            color: isDark ? cs.onSurface : cs.onSurface,
          ),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 2,
              vertical: 2,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(2),
              borderSide: BorderSide(color: cs.primary),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(2),
              borderSide: BorderSide(color: cs.primary, width: 2),
            ),
            filled: true,
            fillColor: cs.surface,
          ),
          onSubmitted: _submit,
        ),
      ),
    );
  }
}

/// Floating button that opens the compact property panel bottom sheet.
class _CompactPropertyButton extends StatelessWidget {
  final MarkdrawController controller;
  const _CompactPropertyButton({required this.controller});

  @override
  Widget build(BuildContext context) {
    final els = controller.selectedElements;
    final hex = els.isEmpty ? '#ffffff' : els.first.strokeColor;
    final dot = parseColor(hex);
    return GestureDetector(
      onTap: () => showCompactPropertyPanel(context, controller),
      child: Container(
        height: 46,
        padding: const EdgeInsets.only(left: 12, right: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF232325),
          borderRadius: BorderRadius.circular(999),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0x33FFFFFF), width: 1.5)),
            child: ClipOval(child: exFiltered(ColoredBox(color: dot, child: const SizedBox.expand()))),
          ),
          const SizedBox(width: 10),
          Text('Estilo', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: const Color(0xFFF5F5F7), fontFamily: Theme.of(Navigator.of(context, rootNavigator: true).context).textTheme.bodyMedium?.fontFamily)),
        ]),
      ),
    );
  }
}
