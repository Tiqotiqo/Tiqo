library;

import 'package:flutter/material.dart';

import '../../markdraw.dart' hide TextAlign;
import 'hamburger_menu.dart' show showExMenu, ExMenuPanel, ExMenuItem;

/// Barra de herramientas de escritorio, medida sobre la de Excalidraw: isla de 44 px de alto
/// (relleno 4), botones de 36 px separados 4, icono de 16, atajo de 10 px abajo a la derecha,
/// candado y separador al principio, y «más herramientas» (⋮) al final.
class DesktopToolbar extends StatelessWidget {
  final MarkdrawController controller;
  final VoidCallback? onImportImage;
  final bool showMarkdownButton;

  const DesktopToolbar({
    super.key,
    required this.controller,
    this.onImportImage,
    this.showMarkdownButton = true,
  });

  static const _main = [
    ToolType.hand,
    ToolType.select,
    ToolType.rectangle,
    ToolType.diamond,
    ToolType.ellipse,
    ToolType.arrow,
    ToolType.line,
    ToolType.freedraw,
    ToolType.text,
  ];

  static const names = {
    ToolType.hand: 'Mano (herramienta de desplazamiento)',
    ToolType.select: 'Selección',
    ToolType.rectangle: 'Rectángulo',
    ToolType.diamond: 'Rombo',
    ToolType.ellipse: 'Elipse',
    ToolType.arrow: 'Flecha',
    ToolType.line: 'Línea',
    ToolType.freedraw: 'Dibujar',
    ToolType.text: 'Texto',
    ToolType.eraser: 'Borrar',
    ToolType.laser: 'Puntero láser',
    ToolType.frame: 'Herramienta de marco',
  };

  @override
  Widget build(BuildContext context) {
    final active = controller.editorState.activeToolType;
    Widget tool(ToolType t) {
      final k = shortcutForToolType(t);
      return _ExToolButton(
        icon: exIconNameFor(t),
        fillable: const {ToolType.select, ToolType.rectangle, ToolType.diamond, ToolType.ellipse, ToolType.arrow, ToolType.line}.contains(t),
        tooltip: k == null ? names[t]! : '${names[t]} — $k',
        shortcut: k,
        active: active == t,
        onTap: () => controller.switchTool(t),
      );
    }

    final extraActive = active == ToolType.frame || active == ToolType.laser;
    return FocusTraversalGroup(
      child: Container(
        height: 44,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: ExColors.island,
          borderRadius: BorderRadius.circular(14),
          boxShadow: ExColors.islandShadow,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _ExToolButton(
            icon: controller.toolLocked ? 'LockedIcon' : 'UnlockedIcon',
            tooltip: 'Mantener activa la herramienta seleccionada tras dibujar — Q',
            active: controller.toolLocked,
            onTap: controller.toggleToolLocked,
          ),
          const _ExDivider(4, 8),
          for (final t in _main) ...[tool(t), const SizedBox(width: 4)],
          if (onImportImage != null) ...[
            _ExToolButton(icon: 'ImageIcon', tooltip: 'Insertar imagen — 9', shortcut: '9', onTap: onImportImage!),
            const SizedBox(width: 4),
          ],
          tool(ToolType.eraser),
          const _ExDivider(8, 4),
          Builder(
            builder: (anchor) => _ExToolButton(
              icon: 'moreTools',
              tooltip: 'Más herramientas',
              active: extraActive,
              onTap: () => showExMenu(
                anchor,
                (ctx) => ExMenuPanel(
                  width: 220,
                  onSelected: (v) {
                    Navigator.of(ctx).pop();
                    controller.switchTool(ToolType.values.firstWhere((t) => t.name == v));
                  },
                  sections: [
                    [
                      for (final t in const [ToolType.frame, ToolType.laser])
                        ExMenuItem(t.name, null, names[t]!, exIcon: exIconNameFor(t), shortcut: shortcutForToolType(t), checked: active == t),
                    ],
                  ],
                ),
                offset: const Offset(-180, 44),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ExDivider extends StatelessWidget {
  const _ExDivider(this.left, this.right);
  final double left;
  final double right;

  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        height: 24,
        margin: EdgeInsets.only(left: left, right: right),
        color: ExColors.surfaceHigh,
      );
}

class _ExToolButton extends StatefulWidget {
  const _ExToolButton({required this.icon, required this.tooltip, required this.onTap, this.shortcut, this.active = false, this.fillable = false});
  final bool fillable;
  final String icon;
  final String tooltip;
  final String? shortcut;
  final bool active;
  final VoidCallback? onTap;

  @override
  State<_ExToolButton> createState() => _ExToolButtonState();
}

class _ExToolButtonState extends State<_ExToolButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.active;
    final iconColor = on ? ExColors.onPrimaryContainer : ExColors.onSurface;
    final body = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: on ? ExColors.primaryContainer : (_hover ? ExColors.surfaceHigh : Colors.transparent),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: widget.icon == 'moreTools'
              ? Icon(Icons.more_horiz, size: 18, color: iconColor)
              : ExIcon(widget.icon, size: 17, color: iconColor, filled: on && widget.fillable),
        ),
      ),
    );
    return Semantics(
      label: widget.tooltip,
      button: true,
      child: widget.onTap == null
          ? body
          : Tooltip(message: widget.tooltip, child: GestureDetector(onTap: widget.onTap, child: body)),
    );
  }
}
