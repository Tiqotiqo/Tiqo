library;

import 'package:flutter/material.dart';

import '../../markdraw.dart' hide TextAlign;

/// Nombre del icono de Excalidraw para cada herramienta.
String exIconNameFor(ToolType type) => switch (type) {
      ToolType.select => 'SelectionIcon',
      ToolType.rectangle => 'RectangleIcon',
      ToolType.ellipse => 'EllipseIcon',
      ToolType.diamond => 'DiamondIcon',
      ToolType.line => 'LineIcon',
      ToolType.arrow => 'ArrowIcon',
      ToolType.freedraw => 'FreedrawIcon',
      ToolType.text => 'TextIcon',
      ToolType.hand => 'handIcon',
      ToolType.frame => 'frameToolIcon',
      ToolType.eraser => 'EraserIcon',
      ToolType.laser => 'laserPointerToolIcon',
    };

/// Returns a widget for the given tool type.
Widget iconWidgetFor(
  ToolType type, {
  Color? color,
  double? size,
  bool isActive = false,
}) =>
    ExIcon(exIconNameFor(type), size: size ?? 20, color: color);

/// Returns the [IconData] for a given [ToolType] (solo para usos que piden IconData).
IconData iconFor(ToolType type, {bool isActive = false}) {
  return switch (type) {
    ToolType.select => Icons.near_me,
    ToolType.rectangle => Icons.rectangle_outlined,
    ToolType.ellipse => Icons.circle_outlined,
    ToolType.diamond => Icons.square_outlined,
    ToolType.line => Icons.show_chart,
    ToolType.arrow => Icons.arrow_forward,
    ToolType.freedraw => Icons.draw,
    ToolType.text => Icons.text_fields,
    ToolType.hand => Icons.pan_tool_outlined,
    ToolType.frame => Icons.crop_free,
    ToolType.eraser => Icons.auto_fix_normal,
    ToolType.laser => Icons.flashlight_on,
  };
}
