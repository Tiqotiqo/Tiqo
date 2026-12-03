library;

import 'package:flutter/material.dart';

import 'excalidraw_look.dart';

/// A small text chip used in toggle rows (e.g. font size S/M/L/XL).
class ToggleChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const ToggleChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _ExChip(
      selected: isSelected,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, color: isSelected ? ExColors.onPrimaryContainer : ExColors.onSurface),
      ),
    );
  }
}

/// A small icon chip used in property panel rows.
class IconToggleChip extends StatelessWidget {
  final Widget child;
  final bool isSelected;
  final VoidCallback onTap;
  final String? tooltip;

  const IconToggleChip({
    super.key,
    required this.child,
    required this.isSelected,
    required this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip = _ExChip(
      selected: isSelected,
      onTap: onTap,
      width: 32,
      child: IconTheme(
        data: IconThemeData(color: isSelected ? ExColors.onPrimaryContainer : ExColors.onSurface, size: 16),
        child: child,
      ),
    );
    if (tooltip != null) {
      chip = Tooltip(message: tooltip!, child: chip);
    }
    return chip;
  }
}

class _ExChip extends StatefulWidget {
  const _ExChip({required this.selected, required this.onTap, required this.child, this.width, this.padding});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final double? width;
  final EdgeInsetsGeometry? padding;

  @override
  State<_ExChip> createState() => _ExChipState();
}

class _ExChipState extends State<_ExChip> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    if (ExCompact.of(context)) {
      return GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: widget.width == null ? null : 52,
          height: 44,
          padding: widget.padding,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.selected ? const Color(0xFF3A3A3F) : const Color(0xFF232325),
            borderRadius: BorderRadius.circular(14),
          ),
          child: IconTheme.merge(
            data: IconThemeData(size: 20, color: widget.selected ? const Color(0xFFFFFFFF) : const Color(0xFFA1A1A8)),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: widget.selected ? const Color(0xFFFFFFFF) : const Color(0xFFA1A1A8)),
              child: widget.child,
            ),
          ),
        ),
      );
    }
    return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: widget.width,
            height: 32,
            padding: widget.padding,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.selected ? ExColors.primaryContainer : (_h ? ExColors.surfaceHigh : ExColors.surfaceLow),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: widget.selected ? ExColors.outline.withValues(alpha: .35) : Colors.transparent),
            ),
            child: widget.child,
          ),
        ),
      );
  }
}
