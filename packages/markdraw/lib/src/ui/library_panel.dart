library;

import 'package:flutter/material.dart';

import '../core/library/library_item.dart';
import 'markdraw_controller.dart';
import 'excalidraw_look.dart';

/// Desktop library panel (right side).
class LibraryPanel extends StatefulWidget {
  final MarkdrawController controller;
  final VoidCallback? onImportLibrary;
  final VoidCallback? onExportLibrary;

  const LibraryPanel({
    super.key,
    required this.controller,
    this.onImportLibrary,
    this.onExportLibrary,
  });

  static double width = 280;

  @override
  State<LibraryPanel> createState() => _LibraryPanelState();
}

class _LibraryPanelState extends State<LibraryPanel> {
  bool _grab = false;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        onEnter: (_) => setState(() => _grab = true),
        onExit: (_) => setState(() => _grab = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) => setState(() => LibraryPanel.width = (LibraryPanel.width - d.delta.dx).clamp(220.0, 640.0)),
          onDoubleTap: () => setState(() => LibraryPanel.width = 280),
          child: SizedBox(
            width: 8,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 3,
                height: _grab ? 48 : 0,
                decoration: BoxDecoration(color: ExColors.outlineVariant, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
        ),
      ),
      _body(context),
    ]);
  }

  Widget _icon(IconData i, String tip, VoidCallback? onTap) => Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(width: 30, height: 30, child: XIcon(i, size: 16, color: onTap == null ? ExColors.disabled : ExColors.outline)),
        ),
      );

  Widget _body(BuildContext context) {
    final controller = widget.controller;
    final onImportLibrary = widget.onImportLibrary;
    final onExportLibrary = widget.onExportLibrary;
    final items = controller.libraryItems;
    final hasSelection = controller.selectedElements.isNotEmpty;

    return Container(
      width: LibraryPanel.width,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: ExColors.island, borderRadius: BorderRadius.circular(16), boxShadow: ExColors.islandShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
            child: Row(
              children: [
                Text('Biblioteca', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ExColors.onSurface)),
                const Spacer(),
                if (onImportLibrary != null) _icon(Icons.file_upload_outlined, 'Importar biblioteca', onImportLibrary),
                if (onExportLibrary != null) _icon(Icons.file_download_outlined, 'Exportar biblioteca', items.isEmpty ? null : onExportLibrary),
                _icon(Icons.close, 'Cerrar', () => controller.showLibraryPanel = false),
              ],
            ),
          ),
          if (hasSelection)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: InkWell(
                onTap: controller.addToLibrary,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: ExColors.primary, borderRadius: BorderRadius.circular(10)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    XIcon(Icons.add, size: 15, color: ExColors.island),
                    const SizedBox(width: 6),
                    Text('Añadir la selección', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ExColors.island)),
                  ]),
                ),
              ),
            ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        XIcon(Icons.collections_bookmark_outlined, size: 26, color: ExColors.outline),
                        const SizedBox(height: 10),
                        Text('Aún no hay nada guardado', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ExColors.onSurface)),
                        const SizedBox(height: 4),
                        Text('Selecciona formas y pulsa «Añadir la selección» para reutilizarlas en cualquier dibujo.',
                            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.4, color: ExColors.outline)),
                      ]),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final tile = Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            final box = context.findRenderObject() as RenderBox?;
                            final size = box?.size ?? const Size(800, 600);
                            controller.placeLibraryItem(item, size);
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                            child: Row(children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(color: ExColors.surfaceMid, borderRadius: BorderRadius.circular(8)),
                                child: XIcon(Icons.category_outlined, size: 16, color: ExColors.outline),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: ExColors.onSurface)),
                                  Text('${item.elements.length} elemento${item.elements.length == 1 ? '' : 's'}', style: TextStyle(fontSize: 11.5, color: ExColors.outline)),
                                ]),
                              ),
                              _icon(Icons.delete_outline, 'Quitar', () => controller.removeLibraryItem(item.id)),
                            ]),
                          ),
                        ),
                      );
                      return Draggable<LibraryItem>(
                        data: item,
                        feedback: Material(
                          color: Colors.transparent,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(color: ExColors.surfaceHigh, borderRadius: BorderRadius.circular(10), boxShadow: ExColors.islandShadow),
                            child: Text(item.name, style: TextStyle(color: ExColors.onSurface, fontSize: 13)),
                          ),
                        ),
                        childWhenDragging: Opacity(opacity: 0.4, child: tile),
                        child: tile,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
