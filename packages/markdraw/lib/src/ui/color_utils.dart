library;

import 'package:flutter/material.dart';

/// Parses a hex color string (e.g. '#ff0000') or 'transparent' to a [Color].
Color parseColor(String hex) {
  if (hex == 'transparent') return Colors.transparent;
  final h = hex.replaceFirst('#', '');
  return Color(int.parse('ff$h', radix: 16));
}

/// Excalidraw canvas background presets (from packages/common/src/colors.ts).
const canvasBackgroundPresets = [
  '#ffffff',
  '#f8f9fa',
  '#f5faff',
  '#fffce8',
  '#fdf8f6',
];

/// Excalidraw Open Color palette — stroke uses saturated colors.
const strokeQuickPicks = [
  '#1e1e1e',
  '#e03131',
  '#2f9e44',
  '#1971c2',
  '#f08c00',
];

/// Excalidraw Open Color palette — background uses pastel colors.
const backgroundQuickPicks = [
  'transparent',
  '#ffc9c9',
  '#b2f2bb',
  '#a5d8ff',
  '#ffec99',
];
