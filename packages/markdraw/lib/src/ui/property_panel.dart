library;

import 'package:flutter/material.dart' hide Element, SelectionOverlay;

import 'package:markdraw/markdraw.dart' hide TextAlign;
import 'excalidraw_look.dart';

/// Desktop floating property panel (left side).
class PropertyPanel extends StatelessWidget {
  final MarkdrawController controller;

  const PropertyPanel({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {

    final elements = controller.selectedElements;
    final isEditingText = controller.editingTextElementId != null;

    ElementStyle style;
    bool isLocked;
    bool showFullTextProps;
    bool textOnly = false;

    if (elements.isNotEmpty) {
      final boundText = <TextElement>[];
      for (final e in elements) {
        final bt = controller.editorState.scene.findBoundText(e.id);
        if (bt != null) boundText.add(bt);
      }
      style = PropertyPanelState.fromElements(
        elements,
        boundTextElements: boundText,
      );
      // When editing bound text, show the text's strokeColor instead of the
      // parent shape's so the color picker reflects the text color.
      if (isEditingText && boundText.length == 1) {
        style = style.copyWith(strokeColor: boundText.first.strokeColor);
      }
      isLocked = style.locked == true;
      showFullTextProps =
          style.hasText &&
          (!style.hasArrowBoundText ||
              style.hasShapeBoundText ||
              elements.whereType<TextElement>().isNotEmpty);
      textOnly = elements.every((e) => e is TextElement);
    } else if (controller.isCreationTool) {
      final ds = controller.defaultStyle;
      style = ElementStyle(
        strokeColor: ds.strokeColor,
        backgroundColor: ds.backgroundColor,
        strokeWidth: ds.strokeWidth,
        strokeStyle: ds.strokeStyle,
        fillStyle: ds.fillStyle,
        roughness: ds.roughness,
        opacity: ds.opacity,
        fontSize: ds.fontSize,
        fontFamily: ds.fontFamily,
        textAlign: ds.textAlign,
        verticalAlign: ds.verticalAlign,
        startArrowhead: ds.startArrowhead,
        endArrowhead: ds.endArrowhead,
        arrowType: ds.arrowType,
        roundness: ds.roundness,
        hasText: _toolHasText(controller.editorState.activeToolType),
        hasLines: _toolHasLines(controller.editorState.activeToolType),
        hasArrows: _toolHasArrows(controller.editorState.activeToolType),
        hasRoundness: _toolHasRoundness(controller.editorState.activeToolType),
      );
      isLocked = false;
      showFullTextProps = style.hasText;
      textOnly = style.hasText;
    } else {
      return const SizedBox.shrink();
    }

    return TextFieldTapRegion(
      child: Align(
        alignment: Alignment.topLeft,
        child: Container(
        width: 212,
        decoration: BoxDecoration(color: ExColors.island, borderRadius: BorderRadius.circular(16), boxShadow: ExColors.islandShadow),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            children: [
              PropertyPanelContent(
                controller: controller,
                style: style,
                elements: elements,
                isLocked: isLocked,
                showFullTextProps: showFullTextProps,
                isEditingText: isEditingText,
                textOnly: textOnly,
                canvasSize: MediaQuery.of(context).size,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  static bool _toolHasText(ToolType type) => type == ToolType.text;

  static bool _toolHasLines(ToolType type) =>
      type == ToolType.line || type == ToolType.arrow;

  static bool _toolHasArrows(ToolType type) => type == ToolType.arrow;

  static bool _toolHasRoundness(ToolType type) =>
      type == ToolType.rectangle || type == ToolType.diamond;
}
