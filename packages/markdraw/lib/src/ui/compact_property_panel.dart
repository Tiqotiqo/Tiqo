library;

import 'package:flutter/material.dart' hide Element, SelectionOverlay;

import 'package:markdraw/markdraw.dart' hide TextAlign;

import 'excalidraw_look.dart';

/// Shows compact property panel as a bottom sheet.
void showCompactPropertyPanel(
  BuildContext context,
  MarkdrawController controller,
) {
  final appFont = Theme.of(Navigator.of(context, rootNavigator: true).context).textTheme.bodyMedium?.fontFamily;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .35),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.25,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollController) {
        final elements = controller.selectedElements;
        if (elements.isEmpty) return const SizedBox.shrink();

        final isEditingText = controller.editingTextElementId != null;

        final boundText = <TextElement>[];
        for (final e in elements) {
          final bt = controller.editorState.scene.findBoundText(e.id);
          if (bt != null) boundText.add(bt);
        }
        var style = PropertyPanelState.fromElements(
          elements,
          boundTextElements: boundText,
        );
        // When editing bound text, show the text's strokeColor instead of the
        // parent shape's so the color picker reflects the text color.
        if (isEditingText && boundText.length == 1) {
          style = style.copyWith(strokeColor: boundText.first.strokeColor);
        }
        final isLocked = style.locked == true;
        final showFullTextProps =
            style.hasText &&
            (!style.hasArrowBoundText ||
                style.hasShapeBoundText ||
                elements.whereType<TextElement>().isNotEmpty);
        final textOnly = elements.every((e) => e is TextElement);

        final t = Theme.of(ctx);
        return Theme(
          data: t.copyWith(textTheme: t.textTheme.apply(fontFamily: appFont)),
          child: DefaultTextStyle.merge(
            style: TextStyle(fontFamily: appFont),
            child: TextFieldTapRegion(
          child: Container(
            decoration: const BoxDecoration(
              color: Color(0xFF151516),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: ListView(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + MediaQuery.paddingOf(ctx).bottom),
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(color: const Color(0xFF48484E), borderRadius: BorderRadius.circular(3)),
                  ),
                ),
                Row(children: [
                  Expanded(
                    child: Text(
                      elements.length == 1 ? 'Estilo' : 'Estilo de ${elements.length} elementos',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFFF5F5F7), letterSpacing: -.4),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.maybePop(ctx),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(color: Color(0xFF232325), shape: BoxShape.circle),
                      child: const Icon(Icons.close_rounded, size: 18, color: Color(0xFFD1D1D6)),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                ExCompact(
                  child: PropertyPanelContent(
                  controller: controller,
                  style: style,
                  elements: elements,
                  isLocked: isLocked,
                  showFullTextProps: showFullTextProps,
                  isEditingText: isEditingText,
                  textOnly: textOnly,
                  canvasSize: MediaQuery.of(context).size,
                  ),
                ),
              ],
            ),
          ),
            ),
          ),
        );
      },
    ),
  );
}
