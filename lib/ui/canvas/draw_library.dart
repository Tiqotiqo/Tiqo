import 'package:flutter/material.dart';
import 'package:markdraw/markdraw.dart' as md;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../mobile/m_kit.dart' show M;
import '../../mobile/m_sheet.dart';
import '../common.dart';
import '../kit.dart';
import 'draw_kit.dart';
import 'draw_panel.dart' show saveShape;

abstract final class Shapes {
  static const _key = 'sketchShapes';

  static void load(md.MarkdrawController c) {
    final raw = AppState.instance.setting<String>(_key, '');
    if (raw.isNotEmpty) {
      try {
        c.libraryItems = md.ExcalidrawLibCodec.parse(raw).value.items;
      } catch (_) {}
    }
    c.onLibraryChanged = (items) => AppState.instance.setSetting(_key, items.isEmpty ? '' : c.exportLibraryContent());
  }
}

class ShapeThumb extends StatelessWidget {
  const ShapeThumb(this.item, {super.key});
  final md.LibraryItem item;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        var scene = md.Scene();
        for (final f in item.files.entries) {
          scene = scene.addFile(f.key, f.value);
        }
        for (final e in item.elements) {
          scene = scene.addElement(e);
        }
        final b = md.ExportBounds.compute(scene, padding: 4), size = box.biggest;
        if (b == null || size.isEmpty) return const SizedBox.expand();
        final fit = const md.ViewportState().fitToBounds(b, size, padding: 2), zoom = fit.zoom.clamp(.02, 1.0);
        final mid = Offset(b.left + b.size.width / 2, b.top + b.size.height / 2);
        return md.exFiltered(RepaintBoundary(
          child: CustomPaint(
            size: size,
            painter: md.StaticCanvasPainter(
              scene: scene,
              adapter: _adapter,
              viewport: md.ViewportState(offset: mid - size.center(Offset.zero) / zoom, zoom: zoom),
              backdrop: false,
            ),
          ),
        ));
      });

  static final _adapter = md.RoughCanvasAdapter();
}

class ShapesPanel extends StatelessWidget {
  const ShapesPanel(this.c, {super.key, required this.onImport, required this.onExport, this.sheet = false});
  final md.MarkdrawController c;
  final VoidCallback onImport, onExport;
  final bool sheet;
  static const width = 256.0;

  void _place(BuildContext context, md.LibraryItem i) {
    if (sheet) Navigator.pop(context);
    c.act(() {
      if (c.tool != md.ToolType.select) c.switchTool(md.ToolType.select);
      c.placeLibraryItem(i, c.room);
    });
  }

  Future<void> _menu(BuildContext context, md.LibraryItem i, Offset at) async {
    final r = await menuAt(context, at, [
      MenuOpt('add', tr('Put it in the drawing', 'Poner en el dibujo'), icon: Ic.plus),
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (r == null || !context.mounted) return;
    switch (r) {
      case 'add':
        _place(context, i);
      case 'rename':
        final t = await askText(context, tr('Shape name', 'Nombre de la forma'), initial: i.name);
        if (t != null) c.renameLibraryItem(i.id, t);
      case 'delete':
        _delete(context, i);
    }
  }

  void _delete(BuildContext context, md.LibraryItem i) {
    final before = c.libraryItems;
    c.removeLibraryItem(i.id);
    toast(context, tr('Shape deleted', 'Forma borrada'), onUndo: () {
      c.libraryItems = before;
      c.onLibraryChanged?.call(before);
    });
  }

  @override
  Widget build(BuildContext context) => Slice(
        c,
        of: () => (identityHashCode(c.libraryItems), c.selectedElements.isNotEmpty),
        builder: (context) {
          final items = c.libraryItems, some = c.selectedElements.isNotEmpty;
          final grid = GridView.builder(
            shrinkWrap: sheet,
            physics: sheet ? const NeverScrollableScrollPhysics() : null,
            padding: EdgeInsets.fromLTRB(sheet ? M.side : Sp.md, Sp.xs, sheet ? M.side : Sp.md, Sp.lg),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: sheet ? 3 : 2, mainAxisSpacing: Sp.sm, crossAxisSpacing: Sp.sm, childAspectRatio: .92),
            itemCount: items.length,
            itemBuilder: (context, i) => _ShapeTile(items[i], drag: !sheet && !touchUI(context), onTap: () => _place(context, items[i]), onMenu: (at) => _menu(context, items[i], at), onDelete: () => _delete(context, items[i])),
          );
          return Column(mainAxisSize: sheet ? MainAxisSize.min : MainAxisSize.max, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (sheet)
              MSheetHead(tr('My shapes', 'Mis formas'))
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.sm, Sp.xs),
                child: Row(children: [
                  Expanded(child: Text(tr('My shapes', 'Mis formas'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
                  if (items.isNotEmpty) IconBtn(Ic.upload, size: 30, iconSize: 16, tip: tr('Import a library', 'Importar formas'), onTap: onImport),
                  if (items.isNotEmpty) IconBtn(Ic.download, size: 30, iconSize: 16, tip: tr('Export my shapes', 'Exportar mis formas'), onTap: onExport),
                  IconBtn(Ic.x, size: 30, iconSize: 16, tip: tr('Close', 'Cerrar'), onTap: () => c.act(() => c.showLibraryPanel = false)),
                ]),
              ),
            if (some)
              Padding(
                padding: EdgeInsets.fromLTRB(sheet ? M.side : Sp.md, Sp.xs, sheet ? M.side : Sp.md, Sp.sm),
                child: Btn(tr('Save the selection', 'Guardar la selección'), icon: Ic.plus, primary: true, onTap: () => saveShape(c)),
              ),
            if (items.isNotEmpty)
              sheet ? grid : Expanded(child: EdgeFade(top: 12, bottom: 32, child: grid))
            else
              _maybeFill(_Empty(onImport: onImport)),
            if (sheet && items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(M.side, 0, M.side, Sp.md),
                child: Row(spacing: Sp.sm, children: [
                  Expanded(child: Btn(tr('Import', 'Importar'), icon: Ic.upload, onTap: onImport)),
                  Expanded(child: Btn(tr('Export', 'Exportar'), icon: Ic.download, onTap: onExport)),
                ]),
              ),
          ]);
        },
      );

  Widget _maybeFill(Widget w) => sheet ? Padding(padding: const EdgeInsets.only(bottom: Sp.xl), child: w) : Expanded(child: Center(child: SingleChildScrollView(child: w)));
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onImport});
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 132, height: 66, child: CustomPaint(painter: _DotShapes(C.faint, C.text2))),
          const SizedBox(height: Sp.lg),
          Text(tr('Shapes you use a lot', 'Las formas que más usas'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
          const SizedBox(height: Sp.xs),
          Text(
            tr('Select something in the drawing and save it here. It will be at hand in every sketch.', 'Selecciona algo del dibujo y guárdalo aquí. Lo tendrás a mano en todos los lienzos.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: Fs.sm, height: 1.45, color: C.muted),
          ),
          const SizedBox(height: Sp.lg),
          Btn(tr('Import a library', 'Importar formas'), icon: Ic.upload, onTap: onImport),
        ]),
      );
}

class _DotShapes extends CustomPainter {
  const _DotShapes(this.dot, this.lead);
  final Color dot, lead;

  @override
  void paint(Canvas canvas, Size s) {
    final h = s.height * .3, y = s.height / 2, gap = s.width / 3;
    final paths = [
      Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: Offset(gap / 2, y), radius: h * .88), const Radius.circular(5))),
      Path()..addOval(Rect.fromCircle(center: Offset(gap * 1.5, y), radius: h)),
      Path()
        ..moveTo(gap * 2.5, y - h * 1.15)
        ..lineTo(gap * 2.5 + h * 1.15, y)
        ..lineTo(gap * 2.5, y + h * 1.15)
        ..lineTo(gap * 2.5 - h * 1.15, y)
        ..close(),
    ];
    for (final p in paths) {
      final m = p.computeMetrics().first, n = (m.length / 7).round();
      for (var i = 0; i < n; i++) {
        final at = m.getTangentForOffset(m.length * i / n)!.position;
        canvas.drawCircle(at, i == 0 ? 2.2 : 1.35, Paint()..color = i == 0 ? lead : dot);
      }
    }
  }

  @override
  bool shouldRepaint(_DotShapes o) => o.dot != dot || o.lead != lead;
}

class _ShapeTile extends StatelessWidget {
  const _ShapeTile(this.item, {required this.drag, required this.onTap, required this.onMenu, required this.onDelete});
  final md.LibraryItem item;
  final bool drag;
  final VoidCallback onTap, onDelete;
  final ValueChanged<Offset> onMenu;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context);
    final paper = md.ExTheme.dark ? const Color(0xFF161615) : const Color(0xFFFFFFFF);
    final tile = Hover(
      onTap: onTap,
      onSecondary: onMenu,
      onLongPress: () => onMenu(rectOf(context)!.center),
      r: R.md,
      scale: .97,
      builder: (h) => Padding(
        padding: const EdgeInsets.all(Sp.xs),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(R.sm), border: Border.all(color: C.line)),
                  child: Padding(padding: const EdgeInsets.all(Sp.sm), child: ShapeThumb(item)),
                ),
              ),
              if (h && !touch) Positioned(right: 4, top: 4, child: IconBtn(Ic.trash2, size: 24, iconSize: 14, fill: C.s5, tip: tr('Delete', 'Borrar'), onTap: onDelete)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.xs + 1, Sp.xs, 1),
            child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.text2)),
          ),
        ]),
      ),
    );
    if (!drag) return tile;
    return Draggable<md.LibraryItem>(
      data: item,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FractionalTranslation(translation: const Offset(-.5, -.5), child: Opacity(opacity: .85, child: SizedBox(width: 130, height: 100, child: ShapeThumb(item)))),
      childWhenDragging: Opacity(opacity: .4, child: tile),
      child: tile,
    );
  }
}
