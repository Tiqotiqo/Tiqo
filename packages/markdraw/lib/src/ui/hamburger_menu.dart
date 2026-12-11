library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../markdraw.dart' hide TextAlign;
import 'excalidraw_look.dart';

void showRenameDocumentDialog(
  BuildContext context,
  MarkdrawController controller,
) {
  final textController = TextEditingController(
    text: controller.documentName ?? '',
  );
  showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Cambiar nombre'),
      content: TextField(
        controller: textController,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Nombre del dibujo'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(textController.text),
          child: const Text('Aceptar'),
        ),
      ],
    ),
  ).then((value) {
    if (value != null) {
      controller.renameDocument(value);
    }
  });
}

class ExMenuItem {
  const ExMenuItem(this.value, this.icon, this.label, {this.shortcut, this.checked, this.danger = false, this.exIcon});
  final String value;
  final IconData? icon;
  final String? exIcon;
  final String label;
  final String? shortcut;
  final bool? checked;
  final bool danger;
}

class ExMenuPanel extends StatelessWidget {
  const ExMenuPanel({super.key, required this.sections, required this.onSelected, this.footer = const [], this.width = 260});
  final List<List<ExMenuItem>> sections;
  final ValueChanged<String> onSelected;
  final List<Widget> footer;
  final double width;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < sections.length; i++) {
      if (sections[i].isEmpty) continue;
      if (rows.isNotEmpty) rows.add(_sep());
      for (final it in sections[i]) {
        rows.add(_ExMenuRow(item: it, onTap: () => onSelected(it.value)));
      }
    }
    if (footer.isNotEmpty) {
      rows.add(_sep());
      rows.addAll(footer);
    }
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: width,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: ExColors.island,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ExColors.surfaceHigh),
          boxShadow: ExColors.islandShadow,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
      ),
    );
  }

  Widget _sep() => Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 6), color: ExColors.surfaceHigh);
}

class _ExMenuRow extends StatefulWidget {
  const _ExMenuRow({required this.item, required this.onTap});
  final ExMenuItem item;
  final VoidCallback onTap;

  @override
  State<_ExMenuRow> createState() => _ExMenuRowState();
}

class _ExMenuRowState extends State<_ExMenuRow> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final fg = it.danger ? ExColors.danger : ExColors.onSurface;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: _h ? ExColors.surfaceHigh : Colors.transparent, borderRadius: BorderRadius.circular(6)),
          child: Row(children: [
            if (it.exIcon != null) ExIcon(it.exIcon!, size: 16, color: it.checked == true ? ExColors.primary : fg) else XIcon(it.icon, size: 16, color: it.checked == true ? ExColors.primary : fg),
            const SizedBox(width: 10),
            Expanded(
              child: Text(it.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, color: fg, fontFamily: 'packages/markdraw/Assistant', fontWeight: FontWeight.w500)),
            ),
            if (it.shortcut != null)
              Text(it.shortcut!, style: TextStyle(fontSize: 12, color: ExColors.keybinding, fontFamily: 'packages/markdraw/Assistant')),
            if (it.checked == true) ...[
              const SizedBox(width: 8),
              XIcon(Icons.check, size: 15, color: ExColors.primary),
            ],
          ]),
        ),
      ),
    );
  }
}

Future<void> showExMenu(BuildContext anchor, Widget Function(BuildContext) panel, {Offset offset = const Offset(0, 44)}) {
  final box = anchor.findRenderObject() as RenderBox;
  final at = box.localToGlobal(offset);
  final theme = Theme.of(anchor);
  return showGeneralDialog<void>(
    context: anchor,
    barrierDismissible: true,
    barrierLabel: 'Cerrar menú',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (ctx, _, _) => Theme(
      data: theme,
      child: LayoutBuilder(builder: (ctx, c) {
        return Stack(children: [
          Positioned(
            left: at.dx.clamp(8.0, c.maxWidth - 270),
            top: at.dy,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: c.maxHeight - at.dy - 12),
              child: SingleChildScrollView(child: panel(ctx)),
            ),
          ),
        ]);
      }),
    ),
    transitionBuilder: (ctx, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: ScaleTransition(
        alignment: Alignment.topLeft,
        scale: Tween(begin: .97, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

class HamburgerMenu extends StatelessWidget {
  final MarkdrawController controller;
  final ThemeMode? currentThemeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;
  final VoidCallback? onOpen;
  final VoidCallback? onSave;
  final VoidCallback? onSaveAs;
  final VoidCallback? onExportPng;
  final VoidCallback? onExportSvg;
  final VoidCallback? onImportImage;

  const HamburgerMenu({
    super.key,
    required this.controller,
    this.currentThemeMode,
    this.onThemeModeChanged,
    this.onOpen,
    this.onSave,
    this.onSaveAs,
    this.onExportPng,
    this.onExportSvg,
    this.onImportImage,
  });

  void _run(BuildContext context, String value) {
    Navigator.of(context).pop();
    switch (value) {
      case 'open':
        onOpen?.call();
      case 'save':
        onSave?.call();
      case 'save_as':
        onSaveAs?.call();
      case 'rename':
        showRenameDocumentDialog(context, controller);
      case 'export_png':
        onExportPng?.call();
      case 'export_svg':
        onExportSvg?.call();
      case 'library':
        controller.showLibraryPanel = !controller.showLibraryPanel;
      case 'import_image':
        onImportImage?.call();
      case 'toggle_grid':
        controller.toggleGrid();
      case 'snap_to_objects':
        controller.toggleObjectsSnapMode();
      case 'frame_tool':
        controller.switchTool(ToolType.frame);
      case 'reset_canvas':
        controller.resetCanvas();
      case 'zen_mode':
        controller.toggleZenMode();
      case 'view_mode':
        controller.toggleViewMode();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMac = Theme.of(context).platform == TargetPlatform.macOS || kIsWeb;
    final mod = isMac ? 'Cmd' : 'Ctrl';
    return ExIsland(
      flat: true,
      child: Builder(
        builder: (anchor) => ExIconButton(
          icon: 'HamburgerMenuIcon',
          iconSize: 16,
          tooltip: 'Menú',
          onTap: () => showExMenu(
            anchor,
            (ctx) => ExMenuPanel(
              onSelected: (v) => _run(ctx, v),
              sections: [
                [
                  if (onOpen != null) ExMenuItem('open', Icons.folder_open, 'Abrir', shortcut: '$mod+O'),
                  if (onSave != null) ExMenuItem('save', Icons.save, 'Guardar', shortcut: '$mod+S'),
                  if (onSaveAs != null) ExMenuItem('save_as', Icons.save_as, 'Guardar como…', shortcut: '$mod+Shift+S'),
                  const ExMenuItem('rename', Icons.drive_file_rename_outline, 'Cambiar nombre…'),
                ],
                [
                  if (onExportPng != null) ExMenuItem('export_png', Icons.image, 'Exportar PNG', shortcut: '$mod+Shift+E'),
                  if (onExportSvg != null) const ExMenuItem('export_svg', Icons.code, 'Exportar SVG'),
                  if (onImportImage != null) const ExMenuItem('import_image', Icons.add_photo_alternate, 'Insertar imagen', shortcut: '9'),
                ],
                [
                  ExMenuItem('library', Icons.library_books, 'Biblioteca', checked: controller.showLibraryPanel),
                  ExMenuItem('snap_to_objects', Icons.straighten, 'Ajustar a objetos', shortcut: 'Alt+S', checked: controller.objectsSnapMode),
                  const ExMenuItem('frame_tool', Icons.crop_free, 'Marco', shortcut: 'F'),
                  ExMenuItem('zen_mode', Icons.self_improvement, 'Modo zen', shortcut: 'Alt+Z', checked: controller.zenMode),
                  ExMenuItem('view_mode', Icons.visibility, 'Modo lectura', shortcut: 'Alt+R', checked: controller.viewMode),
                ],
                [
                  ExMenuItem('reset_canvas', Icons.delete_sweep, 'Vaciar el lienzo', shortcut: '$mod+Del', danger: true),
                ],
              ],
              footer: [
                if (onThemeModeChanged != null) ThemeButtons(currentThemeMode: currentThemeMode, onThemeModeChanged: onThemeModeChanged),
                PatternButtons(controller: controller),
                CanvasBackgroundPicker(controller: controller),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
