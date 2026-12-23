import 'dart:math';

import 'package:flutter/material.dart';

import '../dots.dart' show pigment;
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/projects.dart';
import '../glyph.dart';
import '../kit.dart';

Color _over(Color c, double a, Color on) => Color.alphaBlend(c.withValues(alpha: a), on);

String countOf(int n, String one, String many, String uno, String varios) => tr('$n ${n == 1 ? one : many}', '$n ${n == 1 ? uno : varios}');

class ProjectFolder extends StatelessWidget {
  const ProjectFolder(this.p, {super.key, required this.onTap, required this.onMenu, this.tight = false});
  final Project p;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;
  final bool tight;

  static const lip = 40.0;

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance, c = pigment(Color(p.color)), touch = touchUI(context);
    final chats = projectChats(v, p).length, files = p.files.length;
    final under = [
      if (p.category.isNotEmpty && !foldEq(p.category, p.name) && !tight) p.category,
      chats == 0 ? tr('No chats yet', 'Sin chats aún') : countOf(chats, 'chat', 'chats', 'chat', 'chats'),
      if (files > 0) countOf(files, 'file', 'files', 'archivo', 'archivos'),
    ].join(' · ');
    return Semantics(
      button: true,
      label: p.name,
      child: Hover(
        onTap: onTap,
        onSecondary: onMenu,
        onLongPress: () {
          final b = context.findRenderObject()! as RenderBox;
          onMenu(b.localToGlobal(const Offset(Sp.lg, lip + Sp.x3)));
        },
        r: R.lg,
        hoverColor: Colors.transparent,
        scale: .98,
        builder: (h) => TweenAnimationBuilder<double>(
          tween: Tween(end: h ? 1 : 0),
          duration: reduceMotion ? Duration.zero : Mo.panel,
          curve: Mo.pop,
          builder: (_, lift, child) => CustomPaint(painter: FolderPainter(c, files, lift, C.light), child: child),
          child: Padding(
            padding: EdgeInsets.fromLTRB(tight ? Sp.md : Sp.lg, lip + (tight ? Sp.md : Sp.lg), tight ? Sp.md : Sp.lg, tight ? Sp.md : Sp.lg - 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                height: 24,
                child: Row(children: [
                  Glyph(p.icon, size: 20, color: C.ink(c)),
                  const Spacer(),
                  if (p.pinned || (h && !touch))
                    Tooltip(
                      message: p.pinned ? tr('Unpin', 'Dejar de fijar') : tr('Pin', 'Fijar'),
                      child: Hover(
                        onTap: () => v.saveProject(p..pinned = !p.pinned, touch: false),
                        r: R.xs,
                        builder: (x) => SizedBox.square(dimension: 24, child: Icon(p.pinned ? IcF.pin : Ic.pin, size: 14, color: x ? C.text : (p.pinned ? C.text2 : C.muted))),
                      ),
                    ),
                  if (h && !touch) Builder(builder: (bc) => IconBtn(Ic.ellipsis, size: 24, iconSize: 15, color: C.muted, tip: tr('More', 'Más'), onTap: () => onMenu(rectOf(bc)!.bottomLeft))),
                ]),
              ),
              const SizedBox(height: Sp.sm),
              Text(p.name, maxLines: tight ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: tight ? Fs.base : Fs.lg, height: 1.25, fontWeight: FontWeight.w600, letterSpacing: -.2, color: C.text)),
              if (!tight && p.about.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(p.about, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.35, color: C.muted, fontWeight: FontWeight.w500))),
              const Spacer(),
              Text(under, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}

bool foldEq(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

class FolderPainter extends CustomPainter {
  const FolderPainter(this.color, this.sheets, this.lift, this.light);
  final Color color;
  final int sheets;
  final double lift;
  final bool light;

  static const _tab = 10.0;

  @override
  void paint(Canvas canvas, Size s) {
    final back = Paint()..color = light ? _over(color, .42, Colors.white) : _over(color, .4, C.s2);
    final front = light ? _over(color, .11, Colors.white) : _over(color, .15, C.s4);
    const lip = ProjectFolder.lip;
    final w = min(s.width * .42, 120.0);
    final path = Path()
      ..moveTo(0, 24)
      ..quadraticBezierTo(0, 12, 12, 12)
      ..lineTo(w - 12, 12)
      ..cubicTo(w - 3, 12, w - 2, 12 + _tab, w + 10, 12 + _tab)
      ..lineTo(s.width - 12, 12 + _tab)
      ..quadraticBezierTo(s.width, 12 + _tab, s.width, 24 + _tab)
      ..lineTo(s.width, s.height - 30)
      ..lineTo(0, s.height - 30)
      ..close();
    canvas.drawPath(path, back);

    final n = min(sheets, 3);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, -20, s.width, lip + 40));
    for (var i = 0; i < n; i++) {
      final k = n - 1 - i;
      final rise = 14.0 + k * 5 + lift * (5 + k * 3);
      final sheet = Rect.fromLTWH(14.0 + k * 7, lip - rise, s.width - 28 - k * 14, 70);
      canvas
        ..save()
        ..translate(sheet.center.dx, sheet.center.dy)
        ..rotate(const [0.0, -.012, .014][k] * (1 + lift))
        ..translate(-sheet.center.dx, -sheet.center.dy);
      final box = RRect.fromRectAndRadius(sheet, const Radius.circular(R.xs));
      canvas.drawRRect(box, Paint()..color = light ? [Colors.white, const Color(0xFFF7F7F9), const Color(0xFFEFEFF2)][k] : [const Color(0xFFD9D9DE), const Color(0xFFB4B4BB), const Color(0xFF8C8C94)][k]);
      if (light) canvas.drawRRect(box.deflate(.5), Paint()..style = PaintingStyle.stroke..color = const Color(0x1A000000));
      if (k == 0) {
        final ink = Paint()..color = const Color(0x40000000);
        for (var x = sheet.left + 12; x < sheet.left + sheet.width * .62; x += 6) {
          canvas.drawCircle(Offset(x, sheet.top + 9), 1.1, ink);
        }
      }
      canvas.restore();
    }
    canvas.restore();

    final face = RRect.fromRectAndRadius(Rect.fromLTRB(0, lip + lift * 2, s.width, s.height), const Radius.circular(R.lg));
    if (light) canvas.drawRRect(face.shift(const Offset(0, 1)), Paint()..color = const Color(0x1F111118)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawRRect(face, Paint()..color = front);
    canvas.drawRRect(face.deflate(.5), Paint()..style = PaintingStyle.stroke..color = light ? _over(color, .24, Colors.white) : const Color(0x12FFFFFF));
  }

  @override
  bool shouldRepaint(FolderPainter o) => o.color != color || o.sheets != sheets || o.lift != lift || o.light != light;
}

class ProjectMark extends StatelessWidget {
  const ProjectMark(this.p, {super.key, this.size = 40});
  final Project p;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: size,
        child: Center(widthFactor: 1, child: Glyph(p.icon, size: size * .58, color: C.ink(pigment(Color(p.color))))),
      );
}

String subjectGlyph(Subject? s) => s == null ? 'sol:folder2' : (const {'', 'dot'}.contains(glyphKey(s.icon)) ? 'student' : s.icon);
