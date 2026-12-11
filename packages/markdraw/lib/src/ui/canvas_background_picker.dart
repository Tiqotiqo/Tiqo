library;

import 'package:flutter/material.dart';

import 'color_picker.dart' as cp;
import 'color_utils.dart' show canvasBackgroundPresets;
import 'markdraw_controller.dart';
import 'theme_buttons.dart' show exMenuLabel;

/// Canvas background color picker row.
class CanvasBackgroundPicker extends StatelessWidget {
  final MarkdrawController controller;
  final List<String>? presets;
  final bool dismissOnTap;

  const CanvasBackgroundPicker({
    super.key,
    required this.controller,
    this.presets,
    this.dismissOnTap = true,
  });

  @override
  Widget build(BuildContext context) {
    final bgPresets = presets ?? canvasBackgroundPresets;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        exMenuLabel('Color del fondo'),
        Row(
          children: [
            for (final c in bgPresets)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: cp.ColorSwatch(
                  color: c,
                  isSelected: controller.canvasBackgroundColor == c,
                  onTap: () {
                    controller.canvasBackgroundColor = c;
                    if (dismissOnTap) Navigator.of(context).pop();
                  },
                ),
              ),
            const Spacer(),
            cp.ColorPickerButton(
              color: controller.canvasBackgroundColor,
              isActive: !bgPresets.contains(controller.canvasBackgroundColor),
              onColorSelected: (c) {
                controller.canvasBackgroundColor = c;
              },
            ),
          ],
        ),
      ]),
    );
  }
}
