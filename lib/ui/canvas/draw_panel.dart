import 'package:flutter/material.dart';
import 'package:markdraw/markdraw.dart' as md;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../mobile/m_kit.dart' show M;
import '../../mobile/m_sheet.dart';
import '../color_picker.dart';
import '../common.dart';
import '../kit.dart';
import 'draw_chrome.dart' show dropper;
import 'draw_kit.dart';

class DrawStyle {
  DrawStyle(this.s, this.els, this.type, {required this.text, required this.textOnly});
  final md.ElementStyle s;
  final List<md.Element> els;
  final md.ToolType type;
  final bool text, textOnly;

  static DrawStyle? of(md.MarkdrawController c) {
    if (c.viewMode || c.zenMode) return null;
    final els = c.selectedElements, type = c.tool;
    if (els.isNotEmpty) {
      final bound = [for (final e in els) ?c.editorState.scene.findBoundText(e.id)];
      var s = md.PropertyPanelState.fromElements(els, boundTextElements: bound);
      if (c.editingTextElementId != null && bound.length == 1) s = s.copyWith(strokeColor: bound.first.strokeColor);
      return DrawStyle(s, els, type,
          text: s.hasText && (!s.hasArrowBoundText || s.hasShapeBoundText || els.any((e) => e is md.TextElement)), textOnly: els.every((e) => e is md.TextElement));
    }
    if (!c.isCreationTool) return null;
    final d = c.defaultStyle, text = type == md.ToolType.text;
    return DrawStyle(
      md.ElementStyle(
        strokeColor: d.strokeColor,
        backgroundColor: d.backgroundColor,
        strokeWidth: d.strokeWidth,
        strokeStyle: d.strokeStyle,
        fillStyle: d.fillStyle,
        roughness: d.roughness,
        opacity: d.opacity,
        fontSize: d.fontSize,
        fontFamily: d.fontFamily,
        textAlign: d.textAlign,
        verticalAlign: d.verticalAlign,
        startArrowhead: d.startArrowhead,
        startArrowheadNone: d.startArrowhead == null,
        endArrowhead: d.endArrowhead ?? (d.endArrowheadNone ? null : md.Arrowhead.arrow),
        endArrowheadNone: d.endArrowheadNone,
        arrowType: d.arrowType,
        roundness: d.roundness,
        hasText: text,
        hasLines: type == md.ToolType.line || type == md.ToolType.arrow,
        hasArrows: type == md.ToolType.arrow,
        hasRoundness: type == md.ToolType.rectangle || type == md.ToolType.diamond || type == md.ToolType.line,
      ),
      const [],
      type,
      text: text,
      textOnly: text,
    );
  }

  static Object? key(md.MarkdrawController c) {
    final d = of(c);
    if (d == null) return null;
    final s = d.s;
    return (
      (d.els.length, d.els.isEmpty ? d.type : d.els.first.id, d.els.map((e) => e.runtimeType).toSet().length, d.els.any((e) => e.groupIds.isNotEmpty), d.els.length == 1 ? d.els.first.link : null, s.locked, c.isEditingLinear, c.editingTextElementId),
      (s.strokeColor, s.backgroundColor, s.strokeWidth, s.strokeStyle, s.fillStyle, s.roughness, s.opacity, s.roundness),
      (s.fontSize, s.fontFamily, s.textAlign, s.verticalAlign, s.arrowType, s.startArrowhead, s.startArrowheadNone, s.endArrowhead, s.endArrowheadNone, s.canBreakPolygon),
      c.copiedStyle != null,
    );
  }

  bool get _all => els.isEmpty;
  bool _any(bool Function(md.Element) f) => els.any(f);
  bool get pen => _all ? type == md.ToolType.freedraw : els.every((e) => e is md.FreedrawElement);
  bool get picture => els.isNotEmpty && els.every((e) => e is md.ImageElement);
  bool get frame => _all ? type == md.ToolType.frame : els.every((e) => e is md.FrameElement);
  bool get arrowOnly => _all ? type == md.ToolType.arrow : els.every((e) => e is md.ArrowElement);

  bool get inks => !picture && !frame;
  bool get fills => inks && !textOnly && !arrowOnly;
  bool get filled => fills && s.backgroundColor != null && s.backgroundColor != 'transparent';
  bool get lines => inks && !textOnly;
  bool get rough => lines && !pen;

  String get title => els.isEmpty
      ? drawTools().firstWhere((t) => t.type == type, orElse: () => drawTools()[1]).label
      : els.length == 1
          ? kindName(els.first)
          : _any((e) => e.runtimeType != els.first.runtimeType)
              ? tr('${els.length} elements', '${els.length} elementos')
              : '${kindName(els.first)} × ${els.length}';
}

Future<void> pickInk(BuildContext context, md.MarkdrawController c, {required bool fill}) async {
  final s = DrawStyle.of(c)?.s;
  final now = (fill ? s?.backgroundColor : s?.strokeColor) ?? '#1e1e1e';
  final r = await pickColorSq(context, seenOnPaper(now == 'transparent' ? '#a5d8ff' : now).toARGB32());
  if (r == null) return;
  final hex = savedFromPaper(Color(r));
  c.act(() => c.applyStyleChange(fill ? md.ElementStyle(backgroundColor: hex) : md.ElementStyle(strokeColor: hex)));
}

Future<String?> pickPaper(BuildContext context, md.MarkdrawController c) async {
  final r = await pickColorSq(context, seenOnPaper(c.canvasBackgroundColor == 'transparent' ? '#ffffff' : c.canvasBackgroundColor).toARGB32());
  return r == null ? null : savedFromPaper(Color(r));
}

const _families = {
  'Excalifont': 0, 'Virgil': 0, 'Caveat': 0, 'Dancing Script': 0, 'Pacifico': 0, //
  'Nunito': 1, 'Assistant': 1, 'Roboto': 1, 'Open Sans': 1, 'Lato': 1, 'Montserrat': 1, 'Helvetica': 1,
  'Lilita One': 2, 'Playfair Display': 2, //
  'Source Code Pro': 3, 'Fira Code': 3, 'Cascadia': 3,
};

Future<void> pickFont(BuildContext context, md.MarkdrawController c) async {
  final now = DrawStyle.of(c)?.s.fontFamily;
  final groups = [tr('By hand', 'A mano'), tr('Plain', 'De palo'), tr('For titles', 'Para títulos'), tr('Code', 'Código')];
  final r = await showSqDialog<String>(
    context,
    width: 340,
    scroll: true,
    builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Head(tr('Font', 'Letra')),
      Padding(
        padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (g, name) in groups.indexed) ...[
            Padding(padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.xs), child: Text(name, style: _label)),
            for (final f in _families.entries)
              if (f.value == g)
                Hover(
                  onTap: () => Navigator.pop(ctx, f.key),
                  on: f.key == now,
                  r: R.sm,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                  builder: (h) => SizedBox(
                    height: touchUI(ctx) ? 46 : 36,
                    child: Row(children: [
                      Expanded(child: Text(f.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: md.FontResolver.resolve(f.key, baseStyle: TextStyle(fontSize: Fs.lg, color: C.text)))),
                      if (f.key == now) Icon(Ic.check, size: 16, color: C.text2),
                    ]),
                  ),
                ),
          ],
        ]),
      ),
    ]),
  );
  if (r != null) c.act(() => c.applyStyleChange(md.ElementStyle(fontFamily: r)));
}

class _Head extends StatelessWidget {
  const _Head(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => mSheets(context)
      ? MSheetHead(title)
      : Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.md, Sp.xs),
          child: Row(children: [
            Expanded(child: Text(title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3))),
            IconBtn(Ic.x, iconSize: 16, tip: tr('Close  Esc', 'Cerrar  Esc'), onTap: () => Navigator.pop(context)),
          ]),
        );
}

Widget drawDialogHead(String title) => _Head(title);

TextStyle get _label => TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.faint);

class DrawPanel extends StatelessWidget {
  const DrawPanel(this.c, {super.key});
  final md.MarkdrawController c;
  static const width = 236.0;

  @override
  Widget build(BuildContext context) => Slice(
        c,
        of: () => DrawStyle.key(c),
        builder: (context) {
          final d = DrawStyle.of(c);
          return Rise(
            show: d != null,
            from: const Offset(-8, 0),
            align: Alignment.topLeft,
            child: d == null
                ? const SizedBox.shrink()
                : Float(
                    width: DrawPanel.width,
                    r: R.lg,
                    padding: EdgeInsets.zero,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(R.lg),
                      child: EdgeFade(
                        top: 16,
                        bottom: 32,
                        child: SingleChildScrollView(padding: const EdgeInsets.all(Sp.md), child: StyleFields(c, d)),
                      ),
                    ),
                  ),
          );
        },
      );
}

Future<void> showStyleSheet(BuildContext context, md.MarkdrawController c) => showMSheet(
      context,
      builder: (ctx) => Slice(
        c,
        of: () => DrawStyle.key(c),
        builder: (_) {
          final d = DrawStyle.of(c);
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            MSheetHead(d?.title ?? tr('Style', 'Estilo')),
            if (d != null) Padding(padding: const EdgeInsets.fromLTRB(20, Sp.sm, 20, Sp.lg), child: StyleFields(c, d, sheet: true)),
          ]);
        },
      ),
    );

class StyleFields extends StatelessWidget {
  const StyleFields(this.c, this.d, {super.key, this.sheet = false});
  final md.MarkdrawController c;
  final DrawStyle d;

  final bool sheet;

  double get _side => sheet ? M.tap : 30;

  void _set(md.ElementStyle s) => c.act(() => c.applyStyleChange(s));

  Widget _row(String label, List<Widget> kids, {Widget? trailing}) => Padding(
        padding: EdgeInsets.only(top: sheet ? Sp.lg : Sp.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (label.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.xs + 2),
              child: Row(children: [Expanded(child: Text(label, style: _label)), ?trailing]),
            ),
          Wrap(spacing: 2, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: kids),
        ]),
      );

  Widget _mark(Mark m, String tip, bool on, md.ElementStyle s) => Knob(mark: m, tip: tip, on: on, side: _side, onTap: () => _set(s));
  Widget _icon(IconData i, String tip, VoidCallback? f, {bool on = false, bool danger = false}) => Knob(icon: i, tip: tip, on: on, side: _side, danger: danger, onTap: f);
  Widget _gap() => SizedBox(height: _side, width: Sp.md + 1, child: Center(child: Container(width: 1, height: 18, color: C.line)));

  Widget _inks(String label, bool fill) {
    final v = fill ? d.s.backgroundColor : d.s.strokeColor;
    return _row(label, [
      Transform.translate(
        offset: const Offset(-Sp.xs, 0),
        child: Builder(
          builder: (context) => InkRow(
            value: v,
            inks: fill ? fillInks : strokeInks,
            size: sheet ? 32 : 22,
            gap: sheet ? Sp.sm : Sp.xs,
            onPick: (h) => _set(fill ? md.ElementStyle(backgroundColor: h) : md.ElementStyle(strokeColor: h)),
            onMore: () => pickInk(context, c, fill: fill),
          ),
        ),
      ),
    ], trailing: Builder(
      builder: (context) => Tooltip(
        message: tr('Take a color from the drawing', 'Coger un color del dibujo'),
        child: Hover(
          r: R.xs,
          onTap: () => closeThen(context, () => dropper.value = fill),
          builder: (h) => SizedBox.square(dimension: sheet ? 32 : 20, child: Icon(PhosphorIconsRegular.eyedropper, size: sheet ? 17 : 14, color: h ? C.text : C.faint)),
        ),
      ),
    ));
  }

  void _corners(bool round) => c.act(() {
        final els = c.selectedElements;
        if (!round || els.isEmpty) {
          c.applyStyleChange(round ? const md.ElementStyle(roundness: md.Roundness.adaptive(value: 0), hasRoundness: true) : const md.ElementStyle(hasRoundness: true));
          return;
        }
        c.pushHistory();
        c.applyResult(md.CompoundResult([
          for (final e in els)
            md.UpdateElementResult(e.copyWith(roundness: e is md.DiamondElement || e is md.LineElement ? const md.Roundness.proportional(value: 0) : const md.Roundness.adaptive(value: 0))),
        ]));
      });

  @override
  Widget build(BuildContext context) {
    final s = d.s, els = d.els, n = els.length;
    final box = els.isEmpty ? null : els.first;
    final linear = n == 1 && box is md.LineElement && !(box is md.ArrowElement && box.elbowed);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (!sheet) Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.3, fontWeight: FontWeight.w600, color: C.text)),
      if (d.inks) _inks(d.textOnly ? tr('Color', 'Color') : tr('Stroke', 'Trazo'), false),
      if (d.fills) _inks(tr('Fill', 'Relleno'), true),
      if (d.filled)
        _row(tr('Fill texture', 'Trama del relleno'), [
          _mark(Mark.solid, tr('Solid', 'Liso'), s.fillStyle == md.FillStyle.solid, const md.ElementStyle(fillStyle: md.FillStyle.solid)),
          _mark(Mark.hachure, tr('Hatching', 'Rayado'), s.fillStyle == md.FillStyle.hachure, const md.ElementStyle(fillStyle: md.FillStyle.hachure)),
          _mark(Mark.cross, tr('Cross-hatching', 'Rayado cruzado'), s.fillStyle == md.FillStyle.crossHatch, const md.ElementStyle(fillStyle: md.FillStyle.crossHatch)),
          _mark(Mark.zigzag, tr('Zigzag', 'Zigzag'), s.fillStyle == md.FillStyle.zigzag, const md.ElementStyle(fillStyle: md.FillStyle.zigzag)),
        ]),
      if (d.lines)
        _row(d.pen ? tr('Width', 'Grosor') : tr('Width and line', 'Grosor y línea'), [
          _mark(Mark.thin, tr('Thin', 'Fino'), s.strokeWidth == 1, const md.ElementStyle(strokeWidth: 1)),
          _mark(Mark.medium, tr('Medium', 'Medio'), s.strokeWidth == 2, const md.ElementStyle(strokeWidth: 2)),
          _mark(Mark.thick, tr('Thick', 'Grueso'), s.strokeWidth == 4, const md.ElementStyle(strokeWidth: 4)),
          if (!d.pen) ...[
            _gap(),
            _mark(Mark.neat, tr('Solid line', 'Línea continua'), s.strokeStyle == md.StrokeStyle.solid, const md.ElementStyle(strokeStyle: md.StrokeStyle.solid)),
            _mark(Mark.dashed, tr('Dashed', 'A rayas'), s.strokeStyle == md.StrokeStyle.dashed, const md.ElementStyle(strokeStyle: md.StrokeStyle.dashed)),
            _mark(Mark.dotted, tr('Dotted', 'A puntos'), s.strokeStyle == md.StrokeStyle.dotted, const md.ElementStyle(strokeStyle: md.StrokeStyle.dotted)),
          ],
        ]),
      if (d.rough)
        _row(s.hasRoundness ? tr('Hand and corners', 'Pulso y esquinas') : tr('Hand', 'Pulso'), [
          _mark(Mark.neat, tr('Steady', 'Firme'), s.roughness == 0, const md.ElementStyle(roughness: 0)),
          _mark(Mark.hand, tr('Hand-drawn', 'A mano'), s.roughness == 1, const md.ElementStyle(roughness: 1)),
          _mark(Mark.loose, tr('Loose', 'Suelto'), s.roughness == 3, const md.ElementStyle(roughness: 3)),
          if (s.hasRoundness) ...[
            _gap(),
            Knob(mark: Mark.sharp, side: _side, tip: tr('Sharp corners', 'Esquinas rectas'), on: s.roundness == null, onTap: () => _corners(false)),
            Knob(mark: Mark.round, side: _side, tip: tr('Rounded corners', 'Esquinas redondas'), on: s.roundness != null, onTap: () => _corners(true)),
          ],
        ]),
      if (s.hasArrows)
        _row(tr('Arrow', 'Flecha'), [
          for (final (t, m, tip) in [
            (md.ArrowType.sharp, Mark.arrowStraight, tr('Straight', 'Recta')),
            (md.ArrowType.round, Mark.arrowCurve, tr('Curved', 'Curva')),
            (md.ArrowType.sharpElbow, Mark.arrowElbow, tr('Elbow', 'En codo')),
            (md.ArrowType.roundElbow, Mark.arrowElbowRound, tr('Rounded elbow', 'En codo redondo')),
          ])
            _mark(m, tip, s.arrowType == t, md.ElementStyle(arrowType: t)),
        ]),
      if (s.hasArrows)
        Padding(
          padding: const EdgeInsets.only(top: Sp.sm),
          child: Row(spacing: Sp.sm, children: [
            Expanded(child: _HeadBtn(c, s.startArrowhead, start: true, high: sheet)),
            Expanded(child: _HeadBtn(c, s.endArrowhead, start: false, high: sheet)),
          ]),
        ),
      if (d.text) ...[
        _row(tr('Font', 'Letra'), [
          Builder(
            builder: (context) => Hover(
              onTap: () => pickFont(context, c),
              r: R.sm,
              color: C.fill,
              hoverColor: C.fillHot,
              padding: const EdgeInsets.symmetric(horizontal: Sp.md),
              builder: (h) => SizedBox(
                height: _side,
                child: Row(children: [
                  Expanded(
                    child: Text(s.fontFamily ?? tr('Several', 'Varias'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: md.FontResolver.resolve(s.fontFamily ?? 'Nunito', baseStyle: TextStyle(fontSize: Fs.md, color: C.text2))),
                  ),
                  Icon(Ic.chevronDown, size: 14, color: C.faint),
                ]),
              ),
            ),
          ),
        ]),
        Padding(padding: const EdgeInsets.only(top: Sp.sm), child: _SizeRow(c, s.fontSize, side: _side)),
        Padding(
          padding: const EdgeInsets.only(top: Sp.sm),
          child: Wrap(spacing: 2, children: [
            for (final (a, i, tip) in [
              (md.TextAlign.left, PhosphorIconsRegular.textAlignLeft, tr('Left', 'A la izquierda')),
              (md.TextAlign.center, PhosphorIconsRegular.textAlignCenter, tr('Centered', 'Centrado')),
              (md.TextAlign.right, PhosphorIconsRegular.textAlignRight, tr('Right', 'A la derecha')),
            ])
              _icon(i, tip, () => _set(md.ElementStyle(textAlign: a)), on: s.textAlign == a),
            if (s.hasShapeBoundText) ...[
              _gap(),
              for (final (a, i, tip) in [
                (md.VerticalAlign.top, PhosphorIconsRegular.alignTop, tr('Top', 'Arriba')),
                (md.VerticalAlign.middle, PhosphorIconsRegular.alignCenterVertical, tr('Middle', 'En medio')),
                (md.VerticalAlign.bottom, PhosphorIconsRegular.alignBottom, tr('Bottom', 'Abajo')),
              ])
                _icon(i, tip, () => _set(md.ElementStyle(verticalAlign: a)), on: s.verticalAlign == a),
            ],
          ]),
        ),
      ],
      _Opacity(c, s.opacity ?? 1, sheet: sheet),
      if (els.isNotEmpty) ...[
        _row(tr('Order', 'Orden'), [
          _icon(PhosphorIconsRegular.arrowLineDown, tr('Send to back  Ctrl Shift [', 'Al fondo  Ctrl Mayús ['), () => c.layer(md.LayerUtils.sendToBack)),
          _icon(PhosphorIconsRegular.arrowDown, tr('Send backward  Ctrl [', 'Bajar una capa  Ctrl ['), () => c.layer(md.LayerUtils.sendBackward)),
          _icon(PhosphorIconsRegular.arrowUp, tr('Bring forward  Ctrl ]', 'Subir una capa  Ctrl ]'), () => c.layer(md.LayerUtils.bringForward)),
          _icon(PhosphorIconsRegular.arrowLineUp, tr('Bring to front  Ctrl Shift ]', 'Al frente  Ctrl Mayús ]'), () => c.layer(md.LayerUtils.bringToFront)),
        ]),
        if (n > 1)
          _row(tr('Line up', 'Alinear'), [
            _icon(PhosphorIconsRegular.alignLeft, tr('Left edges', 'Por la izquierda'), () => c.align(md.AlignmentUtils.alignLeft)),
            _icon(PhosphorIconsRegular.alignCenterHorizontal, tr('Centers, across', 'Por el centro'), () => c.align(md.AlignmentUtils.alignCenterH)),
            _icon(PhosphorIconsRegular.alignRight, tr('Right edges', 'Por la derecha'), () => c.align(md.AlignmentUtils.alignRight)),
            _icon(PhosphorIconsRegular.alignTop, tr('Top edges', 'Por arriba'), () => c.align(md.AlignmentUtils.alignTop)),
            _icon(PhosphorIconsRegular.alignCenterVertical, tr('Centers, down', 'Por la mitad'), () => c.align(md.AlignmentUtils.alignCenterV)),
            _icon(PhosphorIconsRegular.alignBottom, tr('Bottom edges', 'Por abajo'), () => c.align(md.AlignmentUtils.alignBottom)),
            if (n > 2) ...[
              _icon(PhosphorIconsRegular.columns, tr('Same gap across', 'Mismo hueco a lo ancho'), () => c.align(md.AlignmentUtils.distributeH)),
              _icon(PhosphorIconsRegular.rows, tr('Same gap down', 'Mismo hueco a lo alto'), () => c.align(md.AlignmentUtils.distributeV)),
            ],
          ]),
        _row(tr('Actions', 'Acciones'), [
          _icon(Ic.copy, tr('Duplicate  Ctrl D', 'Duplicar  Ctrl D'), () => c.key('d', ctrl: true)),
          if (n > 1) _icon(PhosphorIconsRegular.selectionAll, tr('Group  Ctrl G', 'Agrupar  Ctrl G'), () => c.key('g', ctrl: true)),
          if (els.any((e) => e.groupIds.isNotEmpty)) _icon(PhosphorIconsRegular.selection, tr('Ungroup  Ctrl Shift G', 'Desagrupar  Ctrl Mayús G'), () => c.key('g', ctrl: true, shift: true)),
          if (n == 1) _icon(Ic.link, tr('Link  Ctrl K', 'Enlace  Ctrl K'), () => closeThen(context, c.openLinkEditor), on: box?.link != null),
          if (linear) _icon(PhosphorIconsRegular.lineSegments, tr('Edit points', 'Mover los puntos'), () => c.act(() => c.isEditingLinear = !c.isEditingLinear), on: c.isEditingLinear),
          if (s.canBreakPolygon)
            _icon(PhosphorIconsRegular.linkBreak, tr('Open the shape', 'Abrir la figura'), () => c.act(() {
                  c.pushHistory();
                  c.applyResult(md.PropertyPanelState.applyStyle(c.selectedElements, const md.ElementStyle(canBreakPolygon: true)));
                })),
          _icon(s.locked == true ? Ic.lock : Ic.lockOpen, s.locked == true ? tr('Unlock  Ctrl Shift L', 'Desbloquear  Ctrl Mayús L') : tr('Lock  Ctrl Shift L', 'Bloquear  Ctrl Mayús L'), () => c.key('l', ctrl: true, shift: true),
              on: s.locked == true),
          _icon(libraryIcon, tr('Save to my shapes', 'Guardar en mis formas'), () => closeThen(context, () => saveShape(c))),
          _icon(Ic.trash2, tr('Delete  Del', 'Borrar  Supr'), () => closeThen(context, () => c.key('Delete')), danger: true),
        ]),
      ],
    ]);
  }

  void closeThen(BuildContext context, VoidCallback f) {
    if (sheet) Navigator.pop(context);
    f();
  }
}

void saveShape(md.MarkdrawController c) {
  final els = c.selectedElements;
  if (els.isEmpty) return;
  final text = els.whereType<md.TextElement>().firstOrNull?.text ?? c.editorState.scene.findBoundText(els.first.id)?.text;
  final name = text == null || text.trim().isEmpty ? (els.length == 1 ? kindName(els.first) : tr('Shape ${c.libraryItems.length + 1}', 'Forma ${c.libraryItems.length + 1}')) : text.trim().split('\n').first;
  c.act(() => c.addToLibrary(name: name));
}

class _Opacity extends StatefulWidget {
  const _Opacity(this.c, this.value, {required this.sheet});
  final md.MarkdrawController c;
  final double value;
  final bool sheet;

  @override
  State<_Opacity> createState() => _OpacityState();
}

class _OpacityState extends State<_Opacity> {
  double? _live;
  bool _marked = false;

  void _set(double v) {
    final o = (v * 20).round() / 20;
    if (o == (_live ?? widget.value)) return;
    setState(() => _live = o);
    widget.c.applyStyleChange(md.ElementStyle(opacity: o), history: !_marked);
    _marked = true;
  }

  @override
  Widget build(BuildContext context) {
    final v = _live ?? widget.value;
    return Padding(
      padding: EdgeInsets.only(top: widget.sheet ? Sp.lg : Sp.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(tr('Opacity', 'Opacidad'), style: _label)),
          Text('${(v * 100).round()} %', style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
        SizedBox(
          height: widget.sheet ? 40 : 26,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(overlayShape: SliderComponentShape.noOverlay),
            child: Slider(
              value: v.clamp(0, 1),
              onChanged: _set,
              onChangeEnd: (_) {
                _marked = false;
                setState(() => _live = null);
                if (widget.c.editingTextElementId == null) widget.c.keyboardFocusNode.requestFocus();
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class _SizeRow extends StatelessWidget {
  const _SizeRow(this.c, this.value, {required this.side});
  final md.MarkdrawController c;
  final double? value;
  final double side;
  static const _sizes = [(16.0, 'S'), (20.0, 'M'), (28.0, 'L'), (36.0, 'XL')];

  @override
  Widget build(BuildContext context) {
    void set(double v) => c.act(() => c.applyStyleChange(md.ElementStyle(fontSize: v)));
    final own = value != null && _sizes.every((s) => s.$1 != value);
    Widget cell(String label, String tip, bool on, VoidCallback f, {double? width}) => Tooltip(
          message: tip,
          child: Hover(
            onTap: f,
            r: R.sm,
            on: on,
            onColor: C.picked,
            scale: .94,
            builder: (h) => SizedBox(
              height: side,
              width: width ?? side,
              child: Center(child: Text(label, style: TextStyle(fontSize: Fs.sm, height: 1.2, fontWeight: FontWeight.w600, color: on || h ? C.text : C.muted, fontFeatures: const [FontFeature.tabularFigures()]))),
            ),
          ),
        );
    return Wrap(spacing: 2, children: [
      for (final (v, l) in _sizes) cell(l, '${v.round()} px', value == v, () => set(v)),
      cell(own ? '${value!.round()}' : '···', tr('Another size', 'Otro tamaño'), own, () async {
        final t = await askText(context, tr('Text size', 'Tamaño del texto'), initial: '${(value ?? 20).round()}', hint: '20');
        final v = double.tryParse((t ?? '').replaceAll(',', '.'));
        if (v != null && v > 0) set(v.clamp(4, 400));
      }, width: side + 8),
    ]);
  }
}

class _HeadBtn extends StatelessWidget {
  const _HeadBtn(this.c, this.head, {required this.start, required this.high});
  final md.MarkdrawController c;
  final md.Arrowhead? head;
  final bool start, high;

  static String _name(md.Arrowhead? h) => switch (h) {
        null => tr('None', 'Sin punta'),
        md.Arrowhead.arrow => tr('Arrow', 'Flecha'),
        md.Arrowhead.bar => tr('Bar', 'Barra'),
        md.Arrowhead.dot || md.Arrowhead.circle => tr('Dot', 'Punto'),
        md.Arrowhead.circleOutline => tr('Hollow dot', 'Punto hueco'),
        md.Arrowhead.triangle => tr('Triangle', 'Triángulo'),
        md.Arrowhead.triangleOutline => tr('Hollow triangle', 'Triángulo hueco'),
        md.Arrowhead.diamond => tr('Diamond', 'Rombo'),
        md.Arrowhead.diamondOutline => tr('Hollow diamond', 'Rombo hueco'),
        md.Arrowhead.crowfootOne => tr('One', 'Uno'),
        md.Arrowhead.crowfootMany => tr('Many', 'Varios'),
        md.Arrowhead.crowfootOneOrMany => tr('One or many', 'Uno o varios'),
      };

  Future<void> _pick(BuildContext context) async {
    final r = await showSqDialog<(md.Arrowhead?,)>(
      context,
      width: 320,
      scroll: true,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Head(start ? tr('Start of the arrow', 'Inicio de la flecha') : tr('End of the arrow', 'Final de la flecha')),
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.lg, Sp.lg),
          child: LayoutBuilder(
            builder: (_, box) => Wrap(children: [
              for (final h in [null, ...md.Arrowhead.values.where((x) => x != md.Arrowhead.dot)])
                Tooltip(
                  message: _name(h),
                  child: Hover(
                    onTap: () => Navigator.pop(ctx, (h,)),
                    on: h == head,
                    r: R.md,
                    builder: (hot) => SizedBox(
                      width: box.maxWidth / 4 - .01,
                      height: 52,
                      child: Center(child: CustomPaint(size: const Size(34, 20), painter: HeadPainter(h, h == head || hot ? C.text : C.muted, start: start))),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
    if (r == null) return;
    final h = r.$1;
    c.act(() => c.applyStyleChange(start
        ? md.ElementStyle(hasLines: true, startArrowhead: h, startArrowheadNone: h == null)
        : md.ElementStyle(hasLines: true, endArrowhead: h, endArrowheadNone: h == null)));
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        message: '${start ? tr('Start', 'Inicio') : tr('End', 'Final')}: ${_name(head)}',
        child: Hover(
          onTap: () => _pick(context),
          r: R.sm,
          color: C.fill,
          hoverColor: C.fillHot,
          builder: (h) => SizedBox(height: high ? 44 : 32, child: Center(child: CustomPaint(size: const Size(34, 20), painter: HeadPainter(head, h ? C.text : C.text2, start: start)))),
        ),
      );
}
