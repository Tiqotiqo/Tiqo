import 'dart:math';

import 'package:flutter/material.dart';
import 'package:markdraw/markdraw.dart' as md;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../common.dart';
import '../dots.dart' show pigment;
import '../kit.dart';

class Slice extends StatefulWidget {
  const Slice(this.c, {super.key, required this.of, required this.builder});
  final md.MarkdrawController c;
  final Object? Function() of;
  final WidgetBuilder builder;

  @override
  State<Slice> createState() => _SliceState();
}

class _SliceState extends State<Slice> {
  Object? _seen;

  @override
  void initState() {
    super.initState();
    _seen = widget.of();
    widget.c.addListener(_look);
  }

  @override
  void didUpdateWidget(Slice old) {
    super.didUpdateWidget(old);
    if (old.c != widget.c) {
      old.c.removeListener(_look);
      widget.c.addListener(_look);
    }
    _seen = widget.of();
  }

  @override
  void dispose() {
    widget.c.removeListener(_look);
    super.dispose();
  }

  void _look() {
    final now = widget.of();
    if (now == _seen) return;
    _seen = now;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

extension DrawActs on md.MarkdrawController {
  md.ToolType get tool => editorState.activeToolType;
  Size get room => lastCanvasSize ?? const Size(800, 600);

  void act(VoidCallback f) {
    f();
    if (editingTextElementId == null && !isFindOpen && !isLinkEditorOpen) keyboardFocusNode.requestFocus();
  }

  void key(String k, {bool ctrl = false, bool shift = false}) => act(() => dispatchKey(k, ctrl: ctrl, shift: shift));

  void layer(List<md.Element> Function(md.Scene, Set<md.ElementId>) f) => act(() => _update(f(editorState.scene, editorState.selectedIds)));

  void align(List<md.Element> Function(List<md.Element>) f) => act(() => _update(f(selectedElements)));

  void _update(List<md.Element> changed) {
    if (changed.isEmpty) return;
    pushHistory();
    applyResult(md.CompoundResult([for (final e in changed) md.UpdateElementResult(e)]));
  }
}

class DrawTool {
  const DrawTool(this.type, this.icon, this.label, this.keys);
  final md.ToolType type;
  final IconData icon;
  final String label, keys;
}

List<DrawTool> drawTools() => [
      DrawTool(md.ToolType.hand, PhosphorIconsRegular.hand, tr('Move around', 'Moverse'), 'H'),
      DrawTool(md.ToolType.select, PhosphorIconsRegular.cursor, tr('Select', 'Seleccionar'), 'V'),
      DrawTool(md.ToolType.freedraw, PhosphorIconsRegular.pencilSimple, tr('Pencil', 'Lápiz'), 'P'),
      DrawTool(md.ToolType.eraser, PhosphorIconsRegular.eraser, tr('Eraser', 'Goma'), 'E'),
      DrawTool(md.ToolType.rectangle, PhosphorIconsRegular.rectangle, tr('Rectangle', 'Rectángulo'), 'R'),
      DrawTool(md.ToolType.ellipse, PhosphorIconsRegular.circle, tr('Ellipse', 'Elipse'), 'O'),
      DrawTool(md.ToolType.diamond, PhosphorIconsRegular.diamond, tr('Diamond', 'Rombo'), 'D'),
      DrawTool(md.ToolType.arrow, PhosphorIconsRegular.arrowUpRight, tr('Arrow', 'Flecha'), 'A'),
      DrawTool(md.ToolType.line, PhosphorIconsRegular.lineSegment, tr('Line', 'Línea'), 'L'),
      DrawTool(md.ToolType.text, PhosphorIconsRegular.textT, tr('Text', 'Texto'), 'T'),
      DrawTool(md.ToolType.frame, PhosphorIconsRegular.frameCorners, tr('Frame', 'Marco'), 'F'),
      DrawTool(md.ToolType.laser, PhosphorIconsRegular.cursorClick, tr('Laser pointer', 'Puntero láser'), 'K'),
    ];

String kindName(md.Element e) => switch (e) {
      md.ArrowElement() => tr('Arrow', 'Flecha'),
      md.LineElement() => tr('Line', 'Línea'),
      md.RectangleElement() => tr('Rectangle', 'Rectángulo'),
      md.EllipseElement() => tr('Ellipse', 'Elipse'),
      md.DiamondElement() => tr('Diamond', 'Rombo'),
      md.TextElement() => tr('Text', 'Texto'),
      md.FreedrawElement() => tr('Pencil stroke', 'Trazo'),
      md.ImageElement() => tr('Image', 'Imagen'),
      md.FrameElement() => tr('Frame', 'Marco'),
      _ => tr('Element', 'Elemento'),
    };

Color get drawAccent => Pig.of(Dk.blue, .52, .13);

String hexOf(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

const _dark = [0.49364, -1.2298, -0.12384, -0.36636, -0.3698, -0.12384, -0.36636, -1.2298, 0.73616];

Color _mix(Color c, double add, double div) {
  final v = [c.r * 255 - add, c.g * 255 - add, c.b * 255 - add];
  int at(int i) => ((_dark[i] * v[0] + _dark[i + 1] * v[1] + _dark[i + 2] * v[2]) / div + (add == 0 ? 237.15 : 0)).round().clamp(0, 255);
  return Color.fromARGB(255, at(0), at(3), at(6));
}

Color seenOnPaper(String hex) => md.ExTheme.dark ? _mix(md.parseColor(hex), 0, 1) : md.parseColor(hex);
String savedFromPaper(Color c) => hexOf(md.ExTheme.dark ? _mix(c, 237.15, .7396) : c);

const strokeInks = ['#1e1e1e', '#e03131', '#2f9e44', '#1971c2', '#f08c00'];
const fillInks = ['transparent', '#ffc9c9', '#b2f2bb', '#a5d8ff', '#ffec99'];
const paperInks = ['#ffffff', '#f8f9fa', '#f5faff', '#fffce8', '#fdf8f6'];

Map<String, String> get _inkNames => {
      '#1e1e1e': tr('Ink', 'Tinta'),
      '#e03131': tr('Red', 'Rojo'),
      '#2f9e44': tr('Green', 'Verde'),
      '#1971c2': tr('Blue', 'Azul'),
      '#f08c00': tr('Orange', 'Naranja'),
      'transparent': tr('No fill', 'Sin relleno'),
      '#ffc9c9': tr('Pink', 'Rosa'),
      '#b2f2bb': tr('Pale green', 'Verde claro'),
      '#a5d8ff': tr('Pale blue', 'Azul claro'),
      '#ffec99': tr('Pale yellow', 'Amarillo claro'),
      '#ffffff': tr('White', 'Blanco'),
      '#f8f9fa': tr('Mist', 'Bruma'),
      '#f5faff': tr('Sky', 'Cielo'),
      '#fffce8': tr('Cream', 'Crema'),
      '#fdf8f6': tr('Linen', 'Lino'),
    };

class InkRow extends StatelessWidget {
  const InkRow({super.key, required this.value, required this.inks, required this.onPick, required this.onMore, this.size = 24, this.gap = Sp.xs});
  final String? value;
  final List<String> inks;
  final ValueChanged<String> onPick;
  final VoidCallback onMore;
  final double size, gap;

  @override
  Widget build(BuildContext context) {
    final own = value != null && !inks.contains(value);
    Widget dot(String? hex, bool on, String tip, VoidCallback onTap) => Tooltip(
          message: tip,
          child: Semantics(
            button: true,
            selected: on,
            label: tip,
            child: Pressable(
              onTap: onTap,
              child: SizedBox.square(
                dimension: size + Sp.sm,
                child: Center(
                  child: AnimatedContainer(
                    duration: Mo.fast,
                    curve: Mo.ease,
                    width: on ? size + 6 : size,
                    height: on ? size + 6 : size,
                    padding: EdgeInsets.all(on ? 3 : 0),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? C.text2 : Colors.transparent, width: on ? 1.5 : 0)),
                    child: hex == null
                        ? CustomPaint(painter: _MorePainter(C.muted), child: const SizedBox.expand())
                        : CustomPaint(painter: _InkPainter(hex == 'transparent' ? null : seenOnPaper(hex), C.lineStrong, C.muted), child: const SizedBox.expand()),
                  ),
                ),
              ),
            ),
          ),
        );
    return Row(mainAxisSize: MainAxisSize.min, spacing: gap, children: [
      for (final h in inks) dot(h, value == h, _inkNames[h] ?? h, () => onPick(h)),
      dot(own ? value : null, own, tr('Another color', 'Otro color'), onMore),
    ]);
  }
}

class _InkPainter extends CustomPainter {
  const _InkPainter(this.color, this.edge, this.slash);
  final Color? color;
  final Color edge, slash;

  @override
  void paint(Canvas canvas, Size s) {
    final r = s.shortestSide / 2, o = s.center(Offset.zero);
    if (color != null) canvas.drawCircle(o, r, Paint()..color = color!);
    canvas.drawCircle(o, r - .5, Paint()..style = PaintingStyle.stroke..color = edge);
    if (color == null) {
      final d = Offset(r, -r) * .62;
      canvas.drawLine(o - d, o + d, Paint()..color = slash..strokeWidth = 1.4..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_InkPainter o) => o.color != color || o.edge != edge || o.slash != slash;
}

class _MorePainter extends CustomPainter {
  const _MorePainter(this.line);
  final Color line;

  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero), r = s.shortestSide * .34;
    for (final (i, v) in const [0xFFF2675A, 0xFFEFA03E, 0xFF4DBD72, 0xFF45BFB4, 0xFF4F90EC, 0xFFEC7096].indexed) {
      final a = i * pi / 3 - pi / 2;
      canvas.drawCircle(o + Offset(cos(a), sin(a)) * r, s.shortestSide * .115, Paint()..color = pigment(Color(v)));
    }
  }

  @override
  bool shouldRepaint(_MorePainter o) => o.line != line;
}

class Knob extends StatelessWidget {
  const Knob({super.key, this.icon, this.mark, required this.tip, required this.onTap, this.on = false, this.side = 32, this.danger = false});
  final IconData? icon;
  final Mark? mark;
  final String tip;
  final VoidCallback? onTap;
  final bool on, danger;
  final double side;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: Semantics(
          button: true,
          selected: on,
          label: tip,
          child: Hover(
            onTap: onTap,
            r: R.sm,
            on: on,
            onColor: C.picked,
            scale: .94,
            builder: (h) {
              final ink = onTap == null ? C.ghost : (danger && h ? C.red : (on || h ? C.text : C.muted));
              return SizedBox.square(
                dimension: side,
                child: Center(child: mark != null ? CustomPaint(size: const Size.square(18), painter: _MarkPainter(mark!, ink)) : Icon(icon, size: 17, color: ink)),
              );
            },
          ),
        ),
      );
}

enum Mark {
  solid, hachure, cross, zigzag, //
  thin, medium, thick, dashed, dotted, //
  neat, hand, loose, sharp, round, //
  arrowStraight, arrowCurve, arrowElbow, arrowElbowRound,
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.mark, this.ink);
  final Mark mark;
  final Color ink;

  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 18;
    canvas.scale(u);
    final p = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const mid = 9.0;
    void line(double w) => canvas.drawLine(const Offset(2, mid), const Offset(16, mid), p..strokeWidth = w);
    void box(void Function() inside) {
      final r = RRect.fromLTRBR(2, 2, 16, 16, const Radius.circular(4));
      canvas
        ..save()
        ..clipRRect(r);
      inside();
      canvas
        ..restore()
        ..drawRRect(r, p..strokeWidth = 1.4);
    }

    void slant([bool back = false]) {
      for (var x = -12.0; x < 18; x += 4.5) {
        back ? canvas.drawLine(Offset(x + 14, 2), Offset(x, 16), p..strokeWidth = 1.1) : canvas.drawLine(Offset(x, 2), Offset(x + 14, 16), p..strokeWidth = 1.1);
      }
    }

    void head(Offset at, double a) {
      for (final d in const [2.55, -2.55]) {
        canvas.drawLine(at, at + Offset(cos(a + d), sin(a + d)) * 4.6, p);
      }
    }

    switch (mark) {
      case Mark.solid:
        canvas.drawRRect(RRect.fromLTRBR(2, 2, 16, 16, const Radius.circular(4)), Paint()..color = ink);
      case Mark.hachure:
        box(slant);
      case Mark.cross:
        box(() {
          slant();
          slant(true);
        });
      case Mark.zigzag:
        box(() => canvas.drawPath(
            Path()
              ..moveTo(2, 6)
              ..lineTo(6, 2)
              ..lineTo(3, 12)
              ..lineTo(11, 3)
              ..lineTo(7, 15)
              ..lineTo(15, 6)
              ..lineTo(12, 16),
            p..strokeWidth = 1.1));
      case Mark.thin:
        line(1.3);
      case Mark.medium:
        line(2.8);
      case Mark.thick:
        line(4.8);
      case Mark.dashed:
        for (final x in const [2.0, 7.6, 13.2]) {
          canvas.drawLine(Offset(x, mid), Offset(x + 2.8, mid), p..strokeWidth = 1.7);
        }
      case Mark.dotted:
        for (var x = 2.4; x < 17; x += 4.4) {
          canvas.drawCircle(Offset(x, mid), 1.15, Paint()..color = ink);
        }
      case Mark.neat:
        canvas.drawPath(Path()..moveTo(2, 12)..cubicTo(6, 3, 10, 15, 16, 6), p);
      case Mark.hand:
        canvas
          ..drawPath(Path()..moveTo(2, 12)..cubicTo(6, 2, 10, 15, 16, 6), p..strokeWidth = 1.2)
          ..drawPath(Path()..moveTo(2.4, 13.2)..cubicTo(7, 4.5, 9, 14, 15.6, 7.6), p);
      case Mark.loose:
        canvas
          ..drawPath(Path()..moveTo(2, 11)..cubicTo(5, 0, 10, 17, 16, 5), p..strokeWidth = 1.1)
          ..drawPath(Path()..moveTo(3, 15)..cubicTo(8, 4, 7, 13, 15, 8.4), p)
          ..drawPath(Path()..moveTo(2, 8)..cubicTo(7, 6, 11, 17, 16.4, 9.6), p);
      case Mark.sharp:
        canvas.drawPath(Path()..moveTo(3, 15)..lineTo(3, 3)..lineTo(15, 3), p);
      case Mark.round:
        canvas.drawPath(Path()..moveTo(3, 15)..lineTo(3, 10)..quadraticBezierTo(3, 3, 10, 3)..lineTo(15, 3), p);
      case Mark.arrowStraight:
        canvas.drawLine(const Offset(3, 15), const Offset(15, 3), p);
        head(const Offset(15, 3), -pi / 4);
      case Mark.arrowCurve:
        canvas.drawPath(Path()..moveTo(3, 15)..quadraticBezierTo(4, 5, 15, 5), p);
        head(const Offset(15.4, 5), 0);
      case Mark.arrowElbow:
        canvas.drawPath(Path()..moveTo(3, 15)..lineTo(3, 5)..lineTo(15, 5), p);
        head(const Offset(15.4, 5), 0);
      case Mark.arrowElbowRound:
        canvas.drawPath(Path()..moveTo(3, 15)..lineTo(3, 10)..quadraticBezierTo(3, 5, 8, 5)..lineTo(15, 5), p);
        head(const Offset(15.4, 5), 0);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter o) => o.mark != mark || o.ink != ink;
}

class HeadPainter extends CustomPainter {
  const HeadPainter(this.head, this.ink, {this.start = false});
  final md.Arrowhead? head;
  final Color ink;
  final bool start;

  @override
  void paint(Canvas canvas, Size s) => md.ArrowheadIcon(head, isStart: start, color: ink).paint(canvas, s);

  @override
  bool shouldRepaint(HeadPainter o) => o.head != head || o.ink != ink || o.start != start;
}

class Float extends StatelessWidget {
  const Float({super.key, required this.child, this.padding = const EdgeInsets.all(4), this.width, this.r = R.md + 2});
  final Widget child;
  final EdgeInsets padding;
  final double? width;
  final double r;

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
        child: Container(width: width, padding: padding, decoration: sqBox(color: C.s5, r: r, border: C.line, shadow: Sh.float), child: child),
      );
}

Widget vRule() => Container(width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: Sp.xs + 2), color: C.line);

class Rise extends StatelessWidget {
  const Rise({super.key, required this.show, required this.child, this.from = const Offset(0, 8), this.align = Alignment.center});
  final bool show;
  final Widget child;
  final Offset from;
  final Alignment align;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: reduceMotion ? Duration.zero : Mo.slow,
        reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
        switchInCurve: Mo.enter,
        switchOutCurve: Mo.exit,
        layoutBuilder: (now, old) => Stack(alignment: align, children: [for (final o in old) IgnorePointer(child: o), ?now]),
        transitionBuilder: (w, a) => FadeTransition(
          opacity: a,
          child: AnimatedBuilder(animation: a, child: w, builder: (_, k) => Transform.translate(offset: from * (1 - a.value), child: k)),
        ),
        child: show ? KeyedSubtree(key: const ValueKey(1), child: child) : const SizedBox.shrink(key: ValueKey(0)),
      );
}

IconData get libraryIcon => Ic.archive;
