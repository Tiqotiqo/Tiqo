import 'package:flutter/material.dart';
import 'package:markdraw/markdraw.dart' as md;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../ai/project_folder.dart' show boardTones, folderBack, foldEq, paintBoard;
import '../common.dart';
import '../dots.dart' show pigment;
import '../kit.dart';

const _pigments = [0xFF4F90EC, 0xFFEFA03E, 0xFF45BFB4, 0xFFEC7096, 0xFFF0C64C, 0xFFA693F2, 0xFF4DBD72, 0xFFF2675A];

Color sketchFolderColor(String name) {
  var h = 7;
  for (final u in name.trim().toLowerCase().codeUnits) {
    h = (h * 31 + u) & 0x3fffffff;
  }
  return pigment(Color(_pigments[h % _pigments.length]));
}

Color sheetColor(Sketch s) => _sheets.putIfAbsent((s.id, s.updated), () {
      if (_sheets.length > 400) _sheets.clear();
      final hex = RegExp(r'"viewBackgroundColor"\s*:\s*"(#[0-9a-fA-F]{6})"').firstMatch(s.scene ?? '')?.group(1);
      return hex == null ? Colors.white : md.parseColor(hex);
    });
final _sheets = <(String, DateTime), Color>{};

void moveSketch(BuildContext context, Sketch s, String folder) {
  final v = Vault.instance, from = s.folder;
  if (from == folder) return;
  void put(String f) {
    final all = {...v.sketchFolders, if (f.isNotEmpty) f};
    s.folder = f;
    if (v.sketches[s.id] != null) v.restoreSketch(s);
    v.setSketchFolders(all.toList());
  }

  put(folder);
  toast(context, folder.isEmpty ? tr('Out of "$from"', 'Fuera de «$from»') : tr('Moved to "$folder"', 'Movido a «$folder»'), onUndo: () => put(from));
}

class SketchDrop extends StatefulWidget {
  const SketchDrop({super.key, required this.folder, required this.builder});

  final String folder;
  final Widget Function(BuildContext context, bool over) builder;

  @override
  State<SketchDrop> createState() => _SketchDropState();
}

class _SketchDropState extends State<SketchDrop> {
  bool _over = false;

  @override
  Widget build(BuildContext context) => DragTarget<Sketch>(
        onWillAcceptWithDetails: (d) {
          final ok = d.data.folder != widget.folder;
          if (ok && !_over) {
            haptic();
            setState(() => _over = true);
          }
          return ok;
        },
        onLeave: (_) => setState(() => _over = false),
        onAcceptWithDetails: (d) {
          setState(() => _over = false);
          moveSketch(context, d.data, widget.folder);
        },
        builder: (context, _, _) => widget.builder(context, _over),
      );
}

class SketchDrag extends StatelessWidget {
  const SketchDrag({super.key, required this.s, required this.child, required this.thumb});
  final Sketch s;
  final Widget child, thumb;

  @override
  Widget build(BuildContext context) {
    if (touchUI(context)) return child;
    return Draggable<Sketch>(
      data: s,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      maxSimultaneousDrags: 1,
      feedback: FractionalTranslation(
        translation: const Offset(-.5, -.35),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: reduceMotion ? Duration.zero : Mo.base,
          curve: Mo.enter,
          builder: (_, k, w) => Transform.rotate(angle: -.035 * k, child: Transform.scale(scale: .9 + .1 * k, child: w)),
          child: Container(
            width: 148,
            height: 104,
            decoration: sqBox(color: C.s5, r: R.md, border: C.line, shadow: Sh.lifted),
            padding: const EdgeInsets.all(Sp.xs + 1),
            child: ClipRRect(borderRadius: BorderRadius.circular(R.sm), child: thumb),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: .4, child: child),
      child: child,
    );
  }
}

String _count(int n) => n == 0 ? tr('Empty', 'Vacía') : tr('$n ${n == 1 ? 'drawing' : 'drawings'}', '$n ${n == 1 ? 'dibujo' : 'dibujos'}');

class SketchFolder extends StatelessWidget {
  const SketchFolder({super.key, required this.name, required this.inside, required this.thumb, required this.onTap, required this.onMenu});
  final String name;
  final List<Sketch> inside;
  final Widget Function(Sketch s) thumb;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context), color = sketchFolderColor(name);
    final seen = inside.take(3).toList();
    return SketchDrop(
      folder: name,
      builder: (context, over) => Semantics(
        button: true,
        label: name,
        child: Hover(
          onTap: onTap,
          onSecondary: onMenu,
          onLongPress: () => onMenu(rectOf(context)!.center),
          r: R.lg,
          color: C.s3,
          hoverColor: Color.alphaBlend(C.hover, C.s3),
          scale: .98,
          builder: (h) => Padding(
            padding: const EdgeInsets.all(Sp.sm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: over ? 1 : 0),
                  duration: reduceMotion ? Duration.zero : Mo.panel,
                  curve: Mo.settle,
                  builder: (_, lift, _) => LayoutBuilder(builder: (_, box) {
                    final w = box.maxWidth, high = box.maxHeight, open = seen.isEmpty ? lift * .5 : .4 + lift * .6;
                    final top = high * (.3 + open * .16);
                    return Stack(clipBehavior: Clip.none, children: [
                      Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Back(color, C.light)))),
                      for (var i = seen.length - 1; i >= 0; i--)
                        Positioned(
                          left: w * (.07 + i * .018),
                          right: w * (.07 + i * .018),
                          top: top - high * (.17 + i * .062 + lift * (.05 + i * .02)),
                          height: high * .62,
                          child: Transform.rotate(
                            angle: const [0.0, -.014, .017][i] * (1 + lift * .6),
                            alignment: Alignment.bottomCenter,
                            child: DecoratedBox(
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, -1))]),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: RepaintBoundary(child: thumb(seen[i])),
                              ),
                            ),
                          ),
                        ),
                      Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Front(color, C.light, top, open)))),
                      if (h || touch)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Builder(
                            builder: (bc) => Tooltip(
                              message: tr('More', 'Más'),
                              child: Hover(
                                onTap: () => onMenu(rectOf(bc)!.bottomLeft),
                                r: R.sm,
                                hoverColor: const Color(0x33000000),
                                builder: (_) => SizedBox.square(dimension: touch ? 40 : 28, child: const Icon(Ic.ellipsis, size: 16, color: Color(0xFFFFFAEF))),
                              ),
                            ),
                          ),
                        ),
                    ]);
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.xs + 2, Sp.md, Sp.xs, Sp.xs),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md)),
                  const SizedBox(height: 3),
                  Text(over ? tr('Drop it here', 'Suéltalo aquí') : _count(inside.length),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: over ? C.text : C.faint, fontWeight: over ? FontWeight.w600 : FontWeight.w400)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Back extends CustomPainter {
  const _Back(this.color, this.light);
  final Color color;
  final bool light;

  @override
  void paint(Canvas canvas, Size s) {
    final (_, back) = boardTones(color, light);
    final p = folderBack(Rect.fromLTRB(s.width * .012, 0, s.width * .988, s.height * .96), tab: s.height * .08, tabWidth: s.width * .38, round: R.md);
    canvas.drawPath(p.shift(Offset(0, s.height * .04)), Paint()..color = Color(light ? 0x24261C10 : 0x59000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    paintBoard(canvas, p, Rect.fromLTWH(0, 0, s.width, s.height * .6), back, color.toARGB32() & 0xffff, cell: (s.height / 11).clamp(9, 15));
  }

  @override
  bool shouldRepaint(_Back o) => o.color != color || o.light != light;
}

class _Front extends CustomPainter {
  const _Front(this.color, this.light, this.top, this.open);
  final Color color;
  final bool light;
  final double top, open;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height, out = w * .012 * open;
    final (front, _) = boardTones(color, light);
    Color lit(double by) {
      final k = HSLColor.fromColor(front);
      return k.withLightness((k.lightness + by).clamp(.04, .97)).toColor();
    }

    const r = R.md;
    final face = Path()
      ..moveTo(-out, top + r)
      ..quadraticBezierTo(-out, top, r - out, top)
      ..lineTo(w + out - r, top)
      ..quadraticBezierTo(w + out, top, w + out, top + r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(w * .012, 0, w * .988, h))
      ..drawPath(face.shift(Offset(0, -1.5 - open)), Paint()..color = const Color(0x4D1A1208)..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.5 + open))
      ..restore();
    paintBoard(canvas, face, Rect.fromLTRB(-out, top, w + out, h), front, (color.toARGB32() & 0xffff) + 5, cell: (h / 11).clamp(9, 15));
    canvas
      ..save()
      ..clipPath(face)
      ..drawPath(face.shift(const Offset(0, .8)), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.8..color = lit(.17).withValues(alpha: .85))
      ..drawRect(Rect.fromLTRB(-out, h - 2, w, h), Paint()..color = lit(-.14).withValues(alpha: .6));
    final fold = h * .94;
    canvas
      ..drawLine(Offset(0, fold), Offset(w, fold), Paint()..color = lit(-.13).withValues(alpha: .55))
      ..drawLine(Offset(0, fold + 1), Offset(w, fold + 1), Paint()..color = lit(.12).withValues(alpha: .45))
      ..restore();
  }

  @override
  bool shouldRepaint(_Front o) => o.color != color || o.light != light || o.top != top || o.open != open;
}

class SketchFolderRow extends StatelessWidget {
  const SketchFolderRow({super.key, required this.name, required this.count, required this.onTap, required this.onMenu});
  final String name;
  final int count;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;

  @override
  Widget build(BuildContext context) => SketchDrop(
        folder: name,
        builder: (context, over) => Hover(
          onTap: onTap,
          onSecondary: onMenu,
          onLongPress: () => onMenu(rectOf(context)!.center),
          r: R.md,
          on: over,
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 6),
          builder: (h) => Row(children: [
            SizedBox(
              width: 64,
              height: 44,
              child: Center(child: SizedBox(width: 50, height: 34, child: CustomPaint(painter: _Mini(sketchFolderColor(name), C.light, over)))),
            ),
            const SizedBox(width: Sp.md + 2),
            Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md))),
            Text(over ? tr('Drop it here', 'Suéltalo aquí') : _count(count), style: TextStyle(fontSize: Fs.xs, color: over ? C.text : C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: 6),
            Opacity(opacity: h || touchUI(context) ? 1 : 0, child: Builder(builder: (bc) => IconBtn(Ic.ellipsis, size: 28, iconSize: 15, tip: tr('More', 'Más'), onTap: () => onMenu(rectOf(bc)!.bottomLeft)))),
          ]),
        ),
      );
}

class _Mini extends CustomPainter {
  const _Mini(this.color, this.light, this.open);
  final Color color;
  final bool light, open;

  @override
  void paint(Canvas canvas, Size s) {
    final (front, back) = boardTones(color, light);
    final seed = color.toARGB32() & 0xffff, top = s.height * (open ? .42 : .3);
    paintBoard(canvas, folderBack(Offset.zero & s, tab: s.height * .13, tabWidth: s.width * .4, round: 4), Offset.zero & s, back, seed, cell: 6);
    canvas.drawRRect(RRect.fromLTRBR(3, top - 5, s.width - 3, s.height * .8, const Radius.circular(1.5)), Paint()..color = light ? const Color(0xFFFFFDF7) : const Color(0xFFEDE7DA));
    final face = Rect.fromLTRB(0, top, s.width, s.height);
    paintBoard(canvas, Path()..addRRect(RRect.fromRectAndRadius(face, const Radius.circular(4))), face, front, seed + 5, cell: 6);
  }

  @override
  bool shouldRepaint(_Mini o) => o.color != color || o.light != light || o.open != open;
}

Future<String?> askFolder(BuildContext context, {String? from}) async {
  final name = await askText(context, from == null ? tr('New folder', 'Nueva carpeta') : tr('Rename folder', 'Renombrar carpeta'),
      hint: tr('Class notes, Projects…', 'Apuntes, Proyectos…'), initial: from ?? '', ok: from == null ? tr('Create', 'Crear') : null);
  if (name == null || name == from || !context.mounted) return null;
  if (name == '★' || Vault.instance.sketchFolders.any((f) => f != from && foldEq(f, name))) {
    toast(context, tr('There is already a folder with that name', 'Ya hay una carpeta con ese nombre'), bad: true);
    return null;
  }
  return name;
}
