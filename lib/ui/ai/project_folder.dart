import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../dots.dart' show pigment;
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/projects.dart';
import '../glyph.dart';
import '../kit.dart';
import 'chat_list.dart' show moveChatTo;

Color _over(Color c, double a, Color on) => Color.alphaBlend(c.withValues(alpha: a), on);

String countOf(int n, String one, String many, String uno, String varios) => tr('$n ${n == 1 ? one : many}', '$n ${n == 1 ? uno : varios}');

class ProjectFolder extends StatefulWidget {
  const ProjectFolder(this.p, {super.key, required this.onTap, required this.onMenu, required this.onNew, this.tight = false});
  final Project p;
  final VoidCallback onTap, onNew;
  final ValueChanged<Offset> onMenu;
  final bool tight;

  static const ivory = Color(0xFFFFFAEF);

  @override
  State<ProjectFolder> createState() => _ProjectFolderState();
}

class _ProjectFolderState extends State<ProjectFolder> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.p, tight = widget.tight;
    final v = Vault.instance, c = pigment(Color(p.color)), touch = touchUI(context);
    final chats = projectChats(v, p).length, files = p.files.length, sheets = sheetsOf(p, chats: chats);
    final under = [
      if (p.category.isNotEmpty && !foldEq(p.category, p.name) && !tight) p.category,
      chats == 0 ? tr('No chats yet', 'Sin chats aún') : countOf(chats, 'chat', 'chats', 'chat', 'chats'),
      if (files > 0) countOf(files, 'file', 'files', 'archivo', 'archivos'),
    ].join(' · ');
    Widget act(IconData icon, String tip, VoidCallback onTap) => Tooltip(
          message: tip,
          child: Hover(
            onTap: onTap,
            r: R.sm,
            hoverColor: const Color(0x33000000),
            builder: (_) => SizedBox.square(dimension: touch ? 40 : 28, child: Icon(icon, size: 16, color: ProjectFolder.ivory)),
          ),
        );
    return DragTarget<ChatThread>(
      onWillAcceptWithDetails: (d) {
        final ok = d.data.project != p.id;
        if (ok) setState(() => _over = true);
        return ok;
      },
      onLeave: (_) => setState(() => _over = false),
      onAcceptWithDetails: (d) {
        setState(() => _over = false);
        moveChatTo(context, d.data, p.id);
      },
      builder: (context, _, _) => Semantics(
        button: true,
        label: p.name,
        child: Hover(
          onTap: widget.onTap,
          onSecondary: widget.onMenu,
          onLongPress: () => widget.onMenu((context.findRenderObject()! as RenderBox).localToGlobal(const Offset(Sp.lg, Sp.x3 * 2))),
          r: R.lg,
          hoverColor: Colors.transparent,
          scale: .98,
          builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            AspectRatio(
              aspectRatio: FolderPainter.ratio,
              child: RepaintBoundary(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _over || h ? 1 : 0),
                  duration: reduceMotion ? Duration.zero : Mo.panel,
                  curve: Mo.settle,
                  builder: (_, lift, child) => CustomPaint(painter: FolderPainter(c, sheets, lift, C.light), child: child),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(tight ? Sp.md : Sp.lg, 0, touch ? Sp.xs : Sp.sm + 2, touch ? Sp.xs : Sp.sm + 2),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Padding(padding: EdgeInsets.only(bottom: touch ? Sp.sm : Sp.xs), child: Glyph(p.icon, size: tight ? 22 : 26, color: ProjectFolder.ivory)),
                      const Spacer(),
                      if (h && !touch) act(Ic.squarePen, tr('New chat here', 'Nuevo chat aquí'), widget.onNew),
                      if (h && !touch)
                        act(p.pinned ? IcF.pin : Ic.pin, p.pinned ? tr('Unpin', 'Dejar de fijar') : tr('Pin', 'Fijar'), () => v.saveProject(p..pinned = !p.pinned, touch: false))
                      else if (p.pinned)
                        SizedBox.square(dimension: 28, child: Icon(IcF.pin, size: 14, color: ProjectFolder.ivory)),
                      if (h || touch) Builder(builder: (bc) => act(Ic.ellipsis, tr('More', 'Más'), () => widget.onMenu(rectOf(bc)!.bottomLeft))),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Sp.md),
            Text(p.name, maxLines: tight ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: tight ? Fs.md : Fs.base, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.2, color: C.text)),
            if (!tight && p.about.isNotEmpty) Text(p.about, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.45, color: C.muted, fontWeight: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(_over ? tr('Drop the chat here', 'Suelta el chat aquí') : under, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, height: 1.4, fontWeight: FontWeight.w500, color: _over ? C.text : C.muted)),
          ]),
        ),
      ),
    );
  }
}

bool foldEq(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

enum Sheet { chat, file, note, picture }

List<Sheet> sheetsOf(Project p, {int chats = 0}) {
  final all = [for (final f in p.files) f.isImage ? Sheet.picture : (f.isNote ? Sheet.note : Sheet.file)];
  int many(Sheet k) => all.where((x) => x == k).length;
  final kinds = all.toSet().toList()..sort((a, b) => many(a).compareTo(many(b)));
  final out = [if (chats > 0) Sheet.chat, ...kinds];
  if (out.length < 3 && all.length > kinds.length) out.add(kinds.last);
  if (out.length < 3 && chats > 1) out.insert(0, Sheet.chat);
  return out.take(4).toList();
}

Color _lit(Color c, double by, [double hue = 0]) {
  final h = HSLColor.fromColor(c);
  return h.withHue((h.hue + hue) % 360).withLightness((h.lightness + by).clamp(.04, .97)).toColor();
}

void paintBoard(Canvas canvas, Path shape, Rect r, Color tone, int seed, {double cell = 13, double depth = .07}) {
  final rnd = Random(seed);
  canvas
    ..save()
    ..clipPath(shape)
    ..drawPath(shape, Paint()..color = tone);
  final rows = max(2, (r.height / cell).ceil()), long = max(r.width * .3, cell * 2), cols = (r.width / long * 1.5).ceil() + 1;
  final brush = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  for (var j = 0; j <= rows; j++) {
    for (var i = 0; i < cols; i++) {
      final x = r.left + (i + rnd.nextDouble() - .7) * long / 1.5, y = r.top + (j + rnd.nextDouble() * .7 - .2) * cell;
      final len = long * (.7 + rnd.nextDouble() * .6), rise = -len * (.05 + rnd.nextDouble() * .09), bend = (rnd.nextDouble() - .5) * cell * .8;
      final light = depth * (1 - ((y - r.top) / r.height) * 1.5 - ((x - r.left) / r.width) * .5);
      final c = _lit(tone, light + (rnd.nextDouble() - .5) * depth, (rnd.nextDouble() - .5) * 18);
      Path at(double dy) => Path()
        ..moveTo(x, y + dy)
        ..quadraticBezierTo(x + len / 2, y + dy + bend + rise / 2, x + len, y + dy + rise);
      canvas.drawPath(at(0), brush..color = c.withValues(alpha: .8)..strokeWidth = cell * (.7 + rnd.nextDouble() * .4));
      for (var k = 0; k < 3; k++) {
        canvas.drawPath(at((rnd.nextDouble() - .5) * cell * .7), brush..color = _lit(c, (rnd.nextDouble() - .45) * depth * 1.5).withValues(alpha: .55)..strokeWidth = cell * (.05 + rnd.nextDouble() * .06));
      }
    }
  }
  canvas.restore();
}

Path folderBack(Rect r, {required double tab, required double tabWidth, required double round}) => Path()
  ..moveTo(r.left, r.top + round)
  ..quadraticBezierTo(r.left, r.top, r.left + round, r.top)
  ..lineTo(r.left + tabWidth - tab, r.top)
  ..cubicTo(r.left + tabWidth, r.top, r.left + tabWidth, r.top + tab, r.left + tabWidth + tab, r.top + tab)
  ..lineTo(r.right - round, r.top + tab)
  ..quadraticBezierTo(r.right, r.top + tab, r.right, r.top + tab + round)
  ..lineTo(r.right, r.bottom)
  ..lineTo(r.left, r.bottom)
  ..close();

(Color front, Color back) boardTones(Color c, bool light) {
  final h = HSLColor.fromColor(Color.lerp(c, const Color(0xFFA08C6E), .16)!);
  Color at(double l, double s) => h.withLightness(l).withSaturation((h.saturation * s).clamp(0, 1)).toColor();
  return light ? (at(.6, .92), at(.45, .8)) : (at(.47, .72), at(.33, .66));
}

class FolderPainter extends CustomPainter {
  const FolderPainter(this.color, this.sheets, this.lift, this.light);
  final Color color;
  final List<Sheet> sheets;
  final double lift;
  final bool light;

  static const ratio = 1.62;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height, small = h < 44, seed = color.toARGB32() & 0xffff;
    final (front, back) = boardTones(color, light);
    final round = small ? h * .12 : R.md, tab = h * .085, cell = small ? h / 5 : (h / 11).clamp(9.0, 15.0);
    final n = sheets.length, open = (n == 0 ? 0.0 : .4) + lift * (n == 0 ? .5 : .6);
    final dorso = folderBack(Rect.fromLTRB(w * .012, 0, w * .988, h * .95), tab: tab, tabWidth: w * .38, round: round);
    if (!small) canvas.drawPath(dorso.shift(Offset(0, h * .05)), Paint()..color = Color(light ? 0x24261C10 : 0x59000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    paintBoard(canvas, dorso, Rect.fromLTWH(0, 0, w, h * .6), back, seed, cell: cell);

    final top = h * (.2 + open * .2), out = w * .012 * open;
    for (var i = n - 1; i >= 0; i--) {
      final up = h * (.075 + i * .062 + lift * (.03 + i * .018));
      final sheet = Rect.fromLTRB(w * (.055 + i * .012), top - up, w * (.945 - i * .012), h * .9);
      canvas
        ..save()
        ..translate(sheet.center.dx, sheet.bottom)
        ..rotate(const [0.0, -.012, .014, -.02][i] * (1 + lift * .6))
        ..translate(-sheet.center.dx, -sheet.bottom);
      final box = RRect.fromRectAndRadius(sheet, Radius.circular(small ? 1 : 3));
      if (!small) canvas.drawRRect(box.shift(const Offset(0, -1)), Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
      canvas.drawRRect(box, Paint()..color = (light ? const [Color(0xFFFFFDF7), Color(0xFFF7F2E7), Color(0xFFEFE8DA), Color(0xFFE6DDCC)] : const [Color(0xFFEDE7DA), Color(0xFFD5CEC0), Color(0xFFBBB4A6), Color(0xFFA19A8D)])[i]);
      if (!small) _face(canvas, sheet, sheets[i], seed + i, h);
      canvas.restore();
    }

    final face = Path()
      ..moveTo(-out, top + round)
      ..quadraticBezierTo(-out, top, round - out, top)
      ..lineTo(w + out - round, top)
      ..quadraticBezierTo(w + out, top, w + out, top + round)
      ..lineTo(w, h - round)
      ..quadraticBezierTo(w, h, w - round, h)
      ..lineTo(round, h)
      ..quadraticBezierTo(0, h, 0, h - round)
      ..close();
    if (!small) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(w * .012, -h * .1, w * .988, h))
        ..drawPath(face.shift(Offset(0, -1.5 - lift * 2)), Paint()..color = const Color(0x4D1A1208)..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.5 + lift * 2))
        ..restore();
    }
    paintBoard(canvas, face, Rect.fromLTRB(-out, top, w + out, h), front, seed + 5, cell: cell);
    canvas
      ..save()
      ..clipPath(face);
    canvas.drawPath(face.shift(Offset(0, small ? .4 : .8)), Paint()..style = PaintingStyle.stroke..strokeWidth = small ? 1 : 1.8..color = _lit(front, .17).withValues(alpha: .85));
    canvas.drawRect(Rect.fromLTRB(-out, h - (small ? 1 : 2), w, h), Paint()..color = _lit(front, -.14).withValues(alpha: .6));
    if (!small) {
      final fold = h * .94;
      canvas
        ..drawLine(Offset(0, fold), Offset(w, fold), Paint()..color = _lit(front, -.13).withValues(alpha: .55))
        ..drawLine(Offset(0, fold + 1), Offset(w, fold + 1), Paint()..color = _lit(front, .12).withValues(alpha: .45));
    }
    canvas.restore();
  }

  void _face(Canvas canvas, Rect r, Sheet kind, int seed, double h) {
    canvas
      ..save()
      ..clipRect(r);
    final u = h / 130;
    switch (kind) {
      case Sheet.chat:
        final mine = Paint()..color = _lit(color, light ? .05 : -.12), his = Paint()..color = const Color(0x4D3A3226);
        RRect line(double x, double y, double w, double t) => RRect.fromRectAndRadius(Rect.fromLTWH(x, r.top + y * u, w, t * u), Radius.circular(t * u));
        canvas
          ..drawRRect(line(r.right - r.width * .34, 5, r.width * .28, 6), mine)
          ..drawRRect(line(r.left + r.width * .06, 6, r.width * .3, 2.4), his)
          ..drawRRect(line(r.left + r.width * .06, 12, r.width * .2, 2.4), his)
          ..drawRRect(line(r.left + r.width * .06, 18, r.width * .36, 2.4), his)
          ..drawRRect(line(r.right - r.width * .26, 17, r.width * .2, 6), mine);
      case Sheet.file:
        final ink = Paint()..color = const Color(0x4D3A3226);
        for (var y = 5.0; y < 40; y += 6) {
          canvas.drawLine(Offset(r.left + r.width * .06, r.top + y * u), Offset(r.left + r.width * (y == 5 ? .4 : .9), r.top + y * u), ink..strokeWidth = (y == 5 ? 2.6 : 1.4) * u);
        }
      case Sheet.note:
        final rule = Paint()..color = const Color(0x4D4A6A96);
        for (var y = 5.0; y < 40; y += 5) {
          canvas.drawLine(Offset(r.left, r.top + y * u), Offset(r.right, r.top + y * u), rule);
        }
        canvas.drawLine(Offset(r.left + r.width * .1, r.top), Offset(r.left + r.width * .1, r.bottom), Paint()..color = const Color(0x80B4503C));
      case Sheet.picture:
        final box = Rect.fromLTRB(r.left + 4, r.top + 4, r.right - 4, r.top + 44 * u);
        paintBoard(canvas, Path()..addRect(box), box, const Color(0xFF6E9CB4), seed, cell: 6, depth: .13);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FolderPainter o) => o.color != color || !listEquals(o.sheets, sheets) || o.lift != lift || o.light != light;
}

class ProjectMark extends StatelessWidget {
  const ProjectMark(this.p, {super.key, this.size = 40});
  final Project p;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: size,
        child: Center(widthFactor: 1, child: CustomPaint(size: Size(size, size / 1.35), painter: FolderPainter(pigment(Color(p.color)), p.files.isEmpty ? const [Sheet.chat] : const [Sheet.chat, Sheet.file], 0, C.light))),
      );
}

class InsideFolder extends StatelessWidget {
  const InsideFolder(this.p, {super.key, required this.out, required this.child});
  final Project p;

  final double out;
  final Widget child;

  static const top = 34.0;

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
          left: out,
          right: out,
          child: RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: reduceMotion ? Duration.zero : Mo.panel,
              curve: Mo.settle,
              builder: (_, k, _) => CustomPaint(painter: _InsidePainter(pigment(Color(p.color)), k, C.light)),
            ),
          ),
        ),
        Positioned.fill(top: top, child: child),
      ]);
}

class _InsidePainter extends CustomPainter {
  const _InsidePainter(this.color, this.k, this.light);
  final Color color;
  final double k;
  final bool light;

  @override
  void paint(Canvas canvas, Size s) {
    final (front, _) = boardTones(color, light);
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-2, -2, s.width + 2, s.height));
    final back = folderBack(Rect.fromLTRB(0, 0, s.width, s.height + 20), tab: 11, tabWidth: min(s.width * .36, 240), round: R.md);
    paintBoard(canvas, back, Rect.fromLTWH(0, 0, s.width, 40), front, color.toARGB32() & 0xffff, cell: 9);
    canvas.drawPath(back.shift(const Offset(0, .8)), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = _lit(front, .15).withValues(alpha: .6));
    final low = (1 - k) * 22;
    for (final (i, c) in (light ? const [Color(0xFFE9E1D1), Color(0xFFF6F1E6)] : const [Color(0xFF8F887B), Color(0xFFC2BAAB)]).indexed) {
      canvas.drawRRect(RRect.fromLTRBR(12.0 - i * 3, 18 + i * 4 + low, s.width - 12 + i * 3, 80, const Radius.circular(3)), Paint()..color = c);
    }
    final page = RRect.fromLTRBR(4, 26 + low, s.width - 4, s.height + 20, const Radius.circular(R.md));
    canvas
      ..drawRRect(page.shift(const Offset(0, -1)), Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2))
      ..drawRRect(page, Paint()..color = _over(color, light ? .02 : .015, light ? const Color(0xFFFFFEFB) : C.s1))
      ..restore();
  }

  @override
  bool shouldRepaint(_InsidePainter o) => o.color != color || o.k != k || o.light != light;
}

String subjectGlyph(Subject? s) => s == null ? 'sol:folder2' : (const {'', 'dot'}.contains(glyphKey(s.icon)) ? 'student' : s.icon);
