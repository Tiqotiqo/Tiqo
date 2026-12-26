import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdraw/markdraw.dart' as md;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../mobile/m_kit.dart' show M;
import '../common.dart';
import '../kit.dart';
import 'draw_kit.dart';
import 'draw_panel.dart';

final dropper = ValueNotifier<bool?>(null);

class ToolBar extends StatelessWidget {
  const ToolBar(this.c, {super.key, required this.onImage, this.phone = false});
  final md.MarkdrawController c;
  final VoidCallback onImage;
  final bool phone;

  @override
  Widget build(BuildContext context) => Slice(
        c,
        of: () => (c.tool, c.toolLocked),
        builder: (context) {
          Widget tool(IconData i, String tip, bool on, VoidCallback f) => phone
              ? Tooltip(
                  message: tip,
                  child: Semantics(
                    button: true,
                    selected: on,
                    label: tip,
                    child: Pressable(
                      scale: .9,
                      onTap: () {
                        haptic();
                        f();
                      },
                      child: AnimatedContainer(
                        duration: Mo.fast,
                        curve: Mo.ease,
                        width: M.tap,
                        height: M.tap,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? C.picked : C.picked.withValues(alpha: 0)),
                        child: Icon(i, size: 21, color: on ? C.text : C.muted),
                      ),
                    ),
                  ),
                )
              : Knob(icon: i, tip: tip, on: on, side: 34, onTap: f);
          final tools = drawTools();
          if (phone) tools.insert(4, tools.removeAt(tools.indexWhere((t) => t.type == md.ToolType.text)));
          final all = [
            for (final t in tools) ...[
              tool(t.icon, phone ? t.label : '${t.label}  ${t.keys}', c.tool == t.type, () => c.act(() => c.switchTool(t.type))),
              if (!phone && (t.type == md.ToolType.eraser || t.type == md.ToolType.line)) vRule(),
              if (t.type == (phone ? md.ToolType.line : md.ToolType.text)) tool(Ic.imagePlus, phone ? tr('Image', 'Imagen') : tr('Image  9', 'Imagen  9'), false, onImage),
            ],
            vRule(),
            tool(c.toolLocked ? Ic.lock : Ic.lockOpen, phone ? tr('Keep the same tool', 'No soltar la herramienta') : tr('Keep the same tool  Q', 'No soltar la herramienta  Q'), c.toolLocked, () => c.act(c.toggleToolLocked)),
          ];
          final row = Row(mainAxisSize: MainAxisSize.min, children: all);
          if (!phone) return Float(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: row));
          return Container(
            height: 54,
            decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(27), border: Border.all(color: C.line)),
            clipBehavior: Clip.antiAlias,
            child: EdgeFade(horizontal: true, top: 24, bottom: 32, child: SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 4), child: row)),
          );
        },
      );
}

class ZoomBar extends StatelessWidget {
  const ZoomBar(this.c, {super.key, this.bare = false, this.side = 30});
  final md.MarkdrawController c;
  final bool bare;
  final double side;

  static String percent(md.MarkdrawController c) => '${(c.editorState.viewport.zoom * 100).round()} %';

  @override
  Widget build(BuildContext context) => Slice(
        c,
        of: () => percent(c),
        builder: (context) {
          final row = Row(mainAxisSize: MainAxisSize.min, children: [
            IconBtn(Ic.minus, size: side, iconSize: 16, tip: tr('Zoom out  Ctrl −', 'Alejar  Ctrl −'), onTap: () => c.act(() => c.zoomOut(c.room))),
            Builder(
              builder: (ctx) => Tooltip(
                message: tr('Zoom', 'Zoom'),
                child: Hover(
                  r: R.sm,
                  onTap: () async {
                    final b = rectOf(ctx)!;
                    final r = await menuAt(ctx, b.bottomLeft, anchor: b, [
                      MenuOpt(0.0, tr('Whole drawing', 'Todo el dibujo'), icon: Ic.maximize2, keys: tr('Shift 1', 'Mayús 1')),
                      if (c.selectedElements.isNotEmpty) MenuOpt(-1.0, tr('The selection', 'Lo seleccionado'), icon: PhosphorIconsRegular.selection, keys: tr('Shift 2', 'Mayús 2')),
                      for (final (i, z) in const [.5, 1.0, 1.5, 2.0].indexed) MenuOpt(z, '${(z * 100).round()} %', divider: i == 0),
                    ]);
                    if (r == null) return;
                    c.act(() => r == 0 ? c.zoomToFit(c.room) : r < 0 ? c.zoomToSelection(c.room) : c.setZoom(r, c.room));
                  },
                  builder: (h) => SizedBox(
                    width: 52,
                    height: side,
                    child: Center(child: Text(percent(c), style: TextStyle(fontSize: Fs.xs, height: 1.2, fontWeight: FontWeight.w500, color: h ? C.text : C.muted, fontFeatures: const [FontFeature.tabularFigures()]))),
                  ),
                ),
              ),
            ),
            IconBtn(Ic.plus, size: side, iconSize: 16, tip: tr('Zoom in  Ctrl +', 'Acercar  Ctrl +'), onTap: () => c.act(() => c.zoomIn(c.room))),
          ]);
          return bare ? row : Float(padding: const EdgeInsets.all(3), child: row);
        },
      );
}

class UndoPair extends StatelessWidget {
  const UndoPair(this.c, {super.key, required this.button});
  final md.MarkdrawController c;
  final Widget Function(IconData icon, String tip, VoidCallback? onTap) button;

  @override
  Widget build(BuildContext context) => Slice(
        c,
        of: () => (c.historyManager.canUndo, c.historyManager.canRedo, c.viewMode),
        builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
          button(Ic.undo2, tr('Undo  Ctrl Z', 'Deshacer  Ctrl Z'), c.historyManager.canUndo && !c.viewMode ? () => c.act(c.undo) : null),
          button(Ic.redo2, tr('Redo  Ctrl Shift Z', 'Rehacer  Ctrl Mayús Z'), c.historyManager.canRedo && !c.viewMode ? () => c.act(c.redo) : null),
        ]),
      );
}

class QuickStyle extends StatelessWidget {
  const QuickStyle(this.c, {super.key});
  final md.MarkdrawController c;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        child: Slice(
          c,
          of: () => DrawStyle.key(c),
          builder: (context) {
            final d = DrawStyle.of(c);
            return AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.base,
              switchInCurve: Mo.enter,
              switchOutCurve: Mo.exit,
              child: d == null
                  ? Center(key: const ValueKey('zoom'), child: ZoomBar(c, bare: true, side: 44))
                  : Row(key: const ValueKey('style'), children: [
                      Expanded(
                        child: EdgeFade(
                          horizontal: true,
                          top: 16,
                          bottom: 24,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(children: [
                              if (d.els.isNotEmpty) ...[
                                Knob(icon: Ic.trash2, tip: tr('Delete', 'Borrar'), side: M.tap, danger: true, onTap: () => c.key('Delete')),
                                Knob(icon: Ic.copy, tip: tr('Duplicate', 'Duplicar'), side: M.tap, onTap: () => c.key('d', ctrl: true)),
                                vRule(),
                              ],
                              if (d.inks)
                                InkRow(
                                  value: d.s.strokeColor,
                                  inks: strokeInks,
                                  size: 28,
                                  gap: 2,
                                  onPick: (h) => c.act(() => c.applyStyleChange(md.ElementStyle(strokeColor: h))),
                                  onMore: () => pickInk(context, c, fill: false),
                                ),
                              if (d.lines) ...[
                                vRule(),
                                for (final (w, m, tip) in [(1.0, Mark.thin, tr('Thin', 'Fino')), (2.0, Mark.medium, tr('Medium', 'Medio')), (4.0, Mark.thick, tr('Thick', 'Grueso'))])
                                  Knob(mark: m, tip: tip, side: M.tap, on: d.s.strokeWidth == w, onTap: () => c.act(() => c.applyStyleChange(md.ElementStyle(strokeWidth: w)))),
                              ],
                            ]),
                          ),
                        ),
                      ),
                      const SizedBox(width: Sp.xs),
                      Knob(icon: Ic.slidersHorizontal, tip: tr('More style', 'Más estilo'), side: M.tap, onTap: () => showStyleSheet(context, c)),
                    ]),
            );
          },
        ),
      );
}

class TopNotes extends StatelessWidget {
  const TopNotes(this.c, {super.key});
  final md.MarkdrawController c;

  Widget _pill(IconData icon, String text, String out, VoidCallback onOut) => Float(
        r: R.pill,
        padding: const EdgeInsets.fromLTRB(Sp.md + 2, 3, 3, 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: C.muted),
          const SizedBox(width: Sp.sm),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w500, color: C.text2))),
          const SizedBox(width: Sp.sm),
          Btn(out, dense: true, pill: true, onTap: onOut),
        ]),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: dropper,
        builder: (_, drop, _) => Slice(
          c,
          of: () => (c.isFindOpen, c.viewMode, c.zenMode, c.linkToElementMode),
          builder: (_) {
            final (key, child) = drop != null
                ? ('drop', _pill(PhosphorIconsRegular.eyedropper, tr('Tap a color in the drawing', 'Toca un color del dibujo'), tr('Cancel', 'Cancelar'), () => dropper.value = null))
                : c.linkToElementMode
                ? ('to', _pill(Ic.link, tr('Tap where the link should go', 'Toca adónde lleva el enlace'), tr('Cancel', 'Cancelar'), () => c.act(c.closeLinkEditor)))
                : c.isFindOpen
                ? ('find', BackLayer(hideDock: false, onBack: c.closeFind, child: _Find(c)))
                : c.zenMode
                ? ('zen', _pill(Ic.eye, tr('Drawing only', 'Solo el dibujo'), tr('Exit', 'Salir'), () => c.act(c.toggleZenMode)))
                : c.viewMode
                ? ('view', _pill(Ic.eye, tr('Read mode', 'Modo lectura'), tr('Edit', 'Editar'), () => c.act(c.toggleViewMode)))
                : ('', const SizedBox.shrink());
            return AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.slow,
              reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
              switchInCurve: Mo.enter,
              switchOutCurve: Mo.exit,
              transitionBuilder: (w, a) => FadeTransition(
                opacity: a,
                child: AnimatedBuilder(animation: a, child: w, builder: (_, k) => Transform.translate(offset: Offset(0, -8 * (1 - a.value)), child: k)),
              ),
              child: KeyedSubtree(key: ValueKey(key), child: child),
            );
          },
        ),
      );
}

class _Find extends StatefulWidget {
  const _Find(this.c);
  final md.MarkdrawController c;

  @override
  State<_Find> createState() => _FindState();
}

class _FindState extends State<_Find> {
  late final _text = TextEditingController(text: widget.c.findQuery);
  final _node = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _node.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _node.dispose();
    super.dispose();
  }

  void _close() => widget.c.act(widget.c.closeFind);

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _close,
        const SingleActivator(LogicalKeyboardKey.enter): () => c.findNext(c.room),
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): () => c.findPrevious(c.room),
      },
      child: Float(
        width: 340,
        child: Slice(
          c,
          of: () => (c.findQuery, c.findResults.length, c.findCurrentIndex),
          builder: (_) {
            final n = c.findResults.length;
            return Row(children: [
              Expanded(child: Field(controller: _text, focus: _node, dense: true, icon: Ic.search, hint: tr('Find in the drawing', 'Buscar en el dibujo'), onChanged: c.updateFindQuery)),
              const SizedBox(width: Sp.sm),
              if (c.findQuery.isNotEmpty)
                Text(n == 0 ? tr('None', 'Nada') : '${c.findCurrentIndex + 1}/$n', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
              IconBtn(Ic.chevronUp, size: 28, iconSize: 14, tip: tr('Previous', 'Anterior'), onTap: n < 2 ? null : () => c.findPrevious(c.room)),
              IconBtn(Ic.chevronDown, size: 28, iconSize: 14, tip: tr('Next', 'Siguiente'), onTap: n < 2 ? null : () => c.findNext(c.room)),
              IconBtn(Ic.x, size: 28, iconSize: 14, tip: tr('Close  Esc', 'Cerrar  Esc'), onTap: _close),
            ]);
          },
        ),
      ),
    );
  }
}

class LinkNote extends StatelessWidget {
  const LinkNote(this.c, {super.key});
  final md.MarkdrawController c;
  static const _w = 336.0, _h = 44.0;

  Offset? _at() {
    if (!c.isLinkEditorOpen || c.linkToElementMode || c.selectedElements.length != 1) return null;
    final e = c.selectedElements.first, v = c.editorState.viewport, room = c.room;
    Offset seen(double x, double y) => (Offset(x, y) - v.offset) * v.zoom;
    final top = seen(e.x + e.width / 2, e.y), low = seen(e.x + e.width / 2, e.y + e.height);
    final y = low.dy + 18 + _h < room.height - 70 ? low.dy + 18 : top.dy - 40 - _h;
    double fit(double x, double most) => x.clamp(Sp.md, most < Sp.md ? Sp.md : most).roundToDouble();
    return Offset(fit(top.dx - _w / 2, room.width - _w - Sp.md), fit(y, room.height - _h - Sp.md));
  }

  @override
  Widget build(BuildContext context) => Slice(
        c,
        of: () => (_at(), c.isLinkEditorEditing, c.selectedElements.firstOrNull?.link, c.selectedElements.firstOrNull?.id),
        builder: (_) {
          final at = _at();
          if (at == null) return const SizedBox.shrink();
          final e = c.selectedElements.first;
          return Stack(children: [
            Positioned(left: at.dx, top: at.dy, width: (c.room.width - 2 * Sp.md).clamp(0, _w), child: _LinkBar(c, e, key: ValueKey((e.id, c.isLinkEditorEditing)))),
          ]);
        },
      );
}

class _LinkBar extends StatefulWidget {
  const _LinkBar(this.c, this.e, {super.key});
  final md.MarkdrawController c;
  final md.Element e;

  @override
  State<_LinkBar> createState() => _LinkBarState();
}

class _LinkBarState extends State<_LinkBar> {
  late final _text = TextEditingController(text: (widget.e.link ?? '').startsWith('#') ? '' : widget.e.link);
  final _node = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.c.isLinkEditorEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _node.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _node.dispose();
    super.dispose();
  }

  void _done(String t) => widget.c.act(() {
        if (t.trim() != (widget.e.link ?? '')) widget.c.setElementLink(widget.e.id, t.trim());
        widget.c.closeLinkEditor();
      });

  @override
  Widget build(BuildContext context) {
    final c = widget.c, link = widget.e.link;
    if (!c.isLinkEditorEditing) {
      if (link == null || link.isEmpty) return const SizedBox.shrink();
      return Float(
        child: Row(children: [
          Expanded(
            child: Hover(
              r: R.sm,
              onTap: () => c.act(() => c.followLink(link, c.room)),
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              builder: (h) => SizedBox(
                height: 34,
                child: Row(children: [
                  Icon(link.startsWith('#') ? Ic.link : Ic.arrowUpRight, size: 16, color: C.muted),
                  const SizedBox(width: Sp.sm),
                  Expanded(
                    child: Text(link.startsWith('#') ? tr('Another part of the drawing', 'Otra parte del dibujo') : link,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.text2)),
                  ),
                ]),
              ),
            ),
          ),
          IconBtn(Ic.pencil, size: 30, iconSize: 16, tip: tr('Edit link', 'Editar enlace'), onTap: c.openLinkEditor),
          IconBtn(Ic.trash2, size: 30, iconSize: 16, tip: tr('Remove link', 'Quitar enlace'), onTap: () => _done('')),
        ]),
      );
    }
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => c.act(c.closeLinkEditor)},
      child: Float(
        child: Row(children: [
          Expanded(child: Field(controller: _text, focus: _node, dense: true, icon: Ic.link, hint: tr('Paste a web link', 'Pega un enlace'), onSubmit: _done)),
          const SizedBox(width: Sp.xs),
          IconBtn(PhosphorIconsRegular.crosshair, size: 30, iconSize: 16, tip: tr('Link to a part of the drawing', 'Enlazar con otra parte del dibujo'), onTap: () => c.act(c.enterLinkToElementMode)),
          IconBtn(Ic.check, size: 30, iconSize: 16, tip: tr('Done  Enter', 'Listo  Intro'), onTap: () => _done(_text.text)),
        ]),
      ),
    );
  }
}

class BlankHint extends StatelessWidget {
  const BlankHint(this.c, {super.key});
  final md.MarkdrawController c;

  bool get _blank => c.editorState.scene.activeElements.isEmpty && c.activeTool.overlay == null && c.editingTextElementId == null && !c.viewMode;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Slice(
          c,
          of: () => (_blank, c.isCreationTool),
          builder: (_) => AnimatedOpacity(
            opacity: _blank ? 1 : 0,
            duration: Mo.fast,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.xl),
                child: Text(
                  c.isCreationTool ? tr('Draw anywhere', 'Dibuja donde quieras') : tr('Pick the pencil or a shape below and draw', 'Coge el lápiz o una forma de abajo y dibuja'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: md.ExTheme.dark ? Dk.faint : Lt.faint, fontSize: Fs.sm, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ),
        ),
      );
}

class DropperLayer extends StatelessWidget {
  const DropperLayer(this.c, {super.key});
  final md.MarkdrawController c;

  Future<void> _take(Offset at, bool fill) async {
    dropper.value = null;
    final img = await c.renderSceneImage(c.room);
    if (img == null) return;
    final hex = await c.sampleColorFromImage(img, at);
    img.dispose();
    if (hex != null) c.act(() => c.applyStyleChange(fill ? md.ElementStyle(backgroundColor: hex) : md.ElementStyle(strokeColor: hex)));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: dropper,
        builder: (_, fill, _) => fill == null
            ? const SizedBox.shrink()
            : BackLayer(
                hideDock: false,
                onBack: () => dropper.value = null,
                child: MouseRegion(cursor: SystemMouseCursors.precise, child: GestureDetector(behavior: HitTestBehavior.opaque, onTapUp: (d) => _take(d.localPosition, fill))),
              ),
      );
}

Future<void> drawMenu(BuildContext context, md.MarkdrawController c, Offset at, {required VoidCallback onImage}) async {
  final els = c.selectedElements, n = els.length, shift = tr('Shift', 'Mayús');
  final any = c.editorState.scene.activeElements.isNotEmpty;
  if (c.viewMode) return;
  final r = await menuAt(context, at, n == 0
      ? [
          MenuOpt('paste', tr('Paste', 'Pegar'), icon: Ic.clipboard, keys: 'Ctrl V'),
          MenuOpt('image', tr('Insert an image', 'Insertar una imagen'), icon: Ic.imagePlus, keys: '9'),
          if (any) MenuOpt('all', tr('Select all', 'Seleccionar todo'), icon: PhosphorIconsRegular.selectionAll, keys: 'Ctrl A', divider: true),
          if (any) MenuOpt('fit', tr('See the whole drawing', 'Ver todo el dibujo'), icon: Ic.maximize2, keys: '$shift 1'),
          MenuOpt('grid', tr('Grid', 'Cuadrícula'), icon: PhosphorIconsRegular.gridFour, keys: "Ctrl '", selected: c.gridSize != null, divider: !any),
        ]
      : [
          MenuOpt('cut', tr('Cut', 'Cortar'), icon: PhosphorIconsRegular.scissors, keys: 'Ctrl X'),
          MenuOpt('copy', tr('Copy', 'Copiar'), icon: Ic.copy, keys: 'Ctrl C'),
          MenuOpt('paste', tr('Paste', 'Pegar'), icon: Ic.clipboard, keys: 'Ctrl V'),
          MenuOpt('dup', tr('Duplicate', 'Duplicar'), icon: PhosphorIconsRegular.copySimple, keys: 'Ctrl D'),
          MenuOpt('style', tr('Style', 'Estilo'), icon: PhosphorIconsRegular.paintBrush, divider: true, children: [
            MenuOpt('styleCopy', tr('Copy style', 'Copiar el estilo'), keys: 'Ctrl Alt C'),
            if (c.copiedStyle != null) MenuOpt('stylePaste', tr('Paste style', 'Pegar el estilo'), keys: 'Ctrl Alt V'),
          ]),
          MenuOpt('order', tr('Order', 'Orden'), icon: Ic.layers, children: [
            MenuOpt('front', tr('Bring to front', 'Al frente'), icon: PhosphorIconsRegular.arrowLineUp, keys: 'Ctrl $shift ]'),
            MenuOpt('up', tr('Bring forward', 'Subir una capa'), icon: PhosphorIconsRegular.arrowUp, keys: 'Ctrl ]'),
            MenuOpt('down', tr('Send backward', 'Bajar una capa'), icon: PhosphorIconsRegular.arrowDown, keys: 'Ctrl ['),
            MenuOpt('back', tr('Send to back', 'Al fondo'), icon: PhosphorIconsRegular.arrowLineDown, keys: 'Ctrl $shift ['),
          ]),
          MenuOpt('flip', tr('Flip', 'Voltear'), icon: PhosphorIconsRegular.flipHorizontal, children: [
            MenuOpt('flipH', tr('Across', 'A lo ancho'), icon: PhosphorIconsRegular.flipHorizontal, keys: '$shift H'),
            MenuOpt('flipV', tr('Down', 'A lo alto'), icon: PhosphorIconsRegular.flipVertical, keys: '$shift V'),
          ]),
          if (n > 1) MenuOpt('group', tr('Group', 'Agrupar'), icon: PhosphorIconsRegular.selectionAll, keys: 'Ctrl G'),
          if (els.any((e) => e.groupIds.isNotEmpty)) MenuOpt('ungroup', tr('Ungroup', 'Desagrupar'), icon: PhosphorIconsRegular.selection, keys: 'Ctrl $shift G'),
          if (n == 1) MenuOpt('link', els.first.link == null ? tr('Add a link', 'Poner un enlace') : tr('Edit link', 'Editar enlace'), icon: Ic.link, keys: 'Ctrl K', divider: true),
          MenuOpt('lock', els.every((e) => e.locked) ? tr('Unlock', 'Desbloquear') : tr('Lock', 'Bloquear'), icon: els.every((e) => e.locked) ? Ic.lockOpen : Ic.lock, keys: 'Ctrl $shift L', divider: n > 1),
          MenuOpt('shape', tr('Save to my shapes', 'Guardar en mis formas'), icon: libraryIcon),
          MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true, keys: tr('Del', 'Supr')),
        ]);
  if (!context.mounted) return;
  switch (r) {
    case 'cut':
      c.key('x', ctrl: true);
    case 'copy':
      c.key('c', ctrl: true);
    case 'paste':
      c.key('v', ctrl: true);
    case 'dup':
      c.key('d', ctrl: true);
    case 'styleCopy':
      c.act(c.copyStyle);
    case 'stylePaste':
      c.act(c.pasteStyle);
    case 'front':
      c.layer(md.LayerUtils.bringToFront);
    case 'up':
      c.layer(md.LayerUtils.bringForward);
    case 'down':
      c.layer(md.LayerUtils.sendBackward);
    case 'back':
      c.layer(md.LayerUtils.sendToBack);
    case 'flipH':
      c.key('h', shift: true);
    case 'flipV':
      c.key('v', shift: true);
    case 'group':
      c.key('g', ctrl: true);
    case 'ungroup':
      c.key('g', ctrl: true, shift: true);
    case 'link':
      c.openLinkEditor();
    case 'lock':
      c.key('l', ctrl: true, shift: true);
    case 'shape':
      saveShape(c);
    case 'delete':
      c.key('Delete');
    case 'image':
      onImage();
    case 'all':
      c.key('a', ctrl: true);
    case 'fit':
      c.act(() => c.zoomToFit(c.room));
    case 'grid':
      c.act(c.toggleGrid);
  }
}

Future<void> showPaper(BuildContext context, md.MarkdrawController c, ThemeMode Function() mode, ValueChanged<ThemeMode> onMode) => showSqDialog(
      context,
      width: 380,
      scroll: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Widget label(String t) => Padding(padding: const EdgeInsets.only(top: Sp.lg, bottom: Sp.sm), child: Text(t, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)));
        final pattern = c.gridSize != null ? 'grid' : md.CanvasPattern.value.value;
        return Padding(
          padding: const EdgeInsets.only(bottom: Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            drawDialogHead(tr('Paper', 'Papel')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.xl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                label(tr('Light', 'Luz')),
                SegTabs<ThemeMode>(
                  items: [(ThemeMode.system, tr('Like the app', 'Como la app'), null), (ThemeMode.light, tr('Light', 'Claro'), null), (ThemeMode.dark, tr('Dark', 'Oscuro'), null)],
                  value: mode(),
                  onChanged: (m) => set(() => onMode(m)),
                ),
                label(tr('Background', 'Fondo')),
                SegTabs<String>(
                  items: [('none', tr('Plain', 'Liso'), null), ('dots', tr('Dots', 'Puntos'), null), ('lines', tr('Lines', 'Rayas'), null), ('grid', tr('Grid', 'Cuadros'), null)],
                  value: const {'none', 'dots', 'lines', 'grid'}.contains(pattern) ? pattern : 'none',
                  onChanged: (p) => set(() {
                    if ((p == 'grid') != (c.gridSize != null)) c.toggleGrid();
                    if (p != 'grid') md.CanvasPattern.value.value = p;
                  }),
                ),
                label(tr('Color of this sheet', 'Color de esta hoja')),
                Align(
                  alignment: Alignment.centerLeft,
                  child: InkRow(
                    value: c.canvasBackgroundColor,
                    inks: paperInks,
                    size: 28,
                    onPick: (h) => set(() => c.canvasBackgroundColor = h),
                    onMore: () async {
                      final r = await pickPaper(ctx, c);
                      if (r != null && ctx.mounted) set(() => c.canvasBackgroundColor = r);
                    },
                  ),
                ),
              ]),
            ),
          ]),
        );
      }),
    );
