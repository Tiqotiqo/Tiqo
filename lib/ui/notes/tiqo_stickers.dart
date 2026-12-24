import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../logic/emojis.dart';
import '../mascot.dart' show tiqoShape;

const _ink = Color(0xFF26232E), _paper = Color(0xFFF7F3EA);
const _ochre = Color(0xFFD9A441), _brick = Color(0xFFC4674E), _sage = Color(0xFF7E9F75), _blue = Color(0xFF6D97BA), _rose = Color(0xFFD48A92), _wood = Color(0xFFB98A5E);

class TiqoSticker extends StatelessWidget {
  const TiqoSticker(this.face, {super.key, this.size = 96});
  final String face;
  final double size;

  @override
  Widget build(BuildContext context) {
    final f = tiqoFaces.where((f) => f.$1 == face).firstOrNull;
    return Semantics(
      label: 'Tiqo, ${f == null ? face : tr(f.$3, f.$2)}',
      image: true,
      child: RepaintBoundary(child: CustomPaint(size: Size.square(size), painter: StickerPainter(face))),
    );
  }
}

class StickerPainter extends CustomPainter {
  const StickerPainter(this.face);
  final String face;

  static const _eyes = [Offset(350, 676), Offset(494, 658)];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1080);
    canvas.translate(34, 66);
    final tilt = switch (face) { 'party' => 7.0, 'sleep' => 6.0, 'think' => -5.0, 'proud' => -5.0, 'love' => 4.0, 'stress' => -4.0, 'wow' => -3.0, _ => 0.0 };
    canvas.translate(420, 890);
    canvas.rotate(tilt * math.pi / 180);
    canvas.translate(-420, -890);

    final props = _props();
    final feet = Path()
      ..addOval(Rect.fromCenter(center: const Offset(322, 884), width: 118, height: 74))
      ..addOval(Rect.fromCenter(center: const Offset(462, 880), width: 118, height: 74));

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 62
      ..color = _paper;
    final all = [feet, tiqoShape, for (final p in props) p.$1];
    canvas.save();
    canvas.translate(0, 14);
    for (final p in all) {
      canvas.drawPath(p, Paint.from(edge)..color = const Color(0x33000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    }
    canvas.restore();
    for (final p in all) {
      canvas
        ..drawPath(p, edge)
        ..drawPath(p, Paint()..color = _paper);
    }

    for (final p in props.where((p) => p.$3)) {
      _clay(canvas, p.$1, p.$2);
    }
    _clay(canvas, feet, _ink, soft: .6);
    _clay(canvas, tiqoShape, _ink, soft: 1.5);
    _face(canvas);
    for (final p in props.where((p) => !p.$3)) {
      _clay(canvas, p.$1, p.$2);
    }
    _details(canvas);
    canvas.restore();
  }

  void _clay(Canvas canvas, Path path, Color c, {double soft = 1}) {
    final b = path.getBounds(), d = math.min(b.shortestSide * .13, 44) * soft.clamp(.8, 1.3);
    final outer = Path()..addRect(b.inflate(200));
    Path rim(Offset by) => Path.combine(PathOperation.difference, outer, path.shift(by));
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(path, Paint()..color = c);
    canvas.drawPath(rim(Offset(-d, -d * 1.1)), Paint()..color = Color.lerp(c, Colors.black, .62)!.withValues(alpha: .62)..maskFilter = MaskFilter.blur(BlurStyle.normal, d * .7));
    canvas.drawPath(rim(Offset(d * .8, d)), Paint()..color = Color.lerp(c, Colors.white, .62)!.withValues(alpha: .58)..maskFilter = MaskFilter.blur(BlurStyle.normal, d * .55));
    canvas.restore();
  }

  Path _round(Rect r, double k, {double deg = 0}) => _turn(Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(k))), r.center, deg);

  Path _turn(Path p, Offset c, double deg) {
    final m = Matrix4.translationValues(c.dx, c.dy, 0)
      ..rotateZ(deg * math.pi / 180)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    return p.transform(m.storage);
  }

  Path _heart(Offset c, double k) => (Path()
        ..moveTo(0, 50)
        ..cubicTo(-90, -6, -54, -76, 0, -30)
        ..cubicTo(54, -76, 90, -6, 0, 50)
        ..close())
      .transform((Matrix4.diagonal3Values(k, k, 1)..setTranslationRaw(c.dx, c.dy, 0)).storage);

  Path _star(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final o = c + Offset.fromDirection(-math.pi / 2 + .2 + i * math.pi / 5, i.isEven ? r : r * .54);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  Path _drop(Offset c, double k) => (Path()
        ..moveTo(0, -56)
        ..cubicTo(16, -20, 36, 0, 36, 24)
        ..arcToPoint(const Offset(-36, 24), radius: const Radius.circular(36))
        ..cubicTo(-36, 0, -16, -20, 0, -56)
        ..close())
      .transform((Matrix4.diagonal3Values(k, k, 1)..setTranslationRaw(c.dx, c.dy, 0)).storage);

  List<(Path, Color, bool)> _props() => switch (face) {
        'think' => [
            (Path()..addOval(Rect.fromCircle(center: const Offset(330, 292), radius: 26)), _blue, false),
            (Path()..addOval(Rect.fromCircle(center: const Offset(282, 208), radius: 38)), _blue, false),
            (Path()..addOval(Rect.fromCenter(center: const Offset(316, 72), width: 250, height: 150)), _blue, false),
          ],
        'sleep' => [
            (_turn(
                Path()
                  ..moveTo(690, 214)
                  ..quadraticBezierTo(716, 40, 850, 10)
                  ..quadraticBezierTo(980, -6, 1000, 116)
                  ..quadraticBezierTo(930, 92, 926, 214)
                  ..close(),
                const Offset(808, 214),
                34), _blue, false),
            (_round(Rect.fromCenter(center: const Offset(808, 218), width: 276, height: 66), 33, deg: 34), _paper, false),
          ],
        'party' => [
            (_turn(
                Path()
                  ..moveTo(700, 190)
                  ..lineTo(806, -58)
                  ..quadraticBezierTo(818, -70, 830, -58)
                  ..lineTo(930, 190)
                  ..quadraticBezierTo(815, 226, 700, 190)
                  ..close(),
                const Offset(815, 190),
                26), _brick, false),
            (Path()..addOval(Rect.fromCircle(center: const Offset(926, -34), radius: 36)), _ochre, false),
            (_round(Rect.fromCenter(center: const Offset(262, 246), width: 64, height: 34), 14, deg: 32), _ochre, false),
            (_round(Rect.fromCenter(center: const Offset(430, 178), width: 64, height: 34), 14, deg: -38), _sage, false),
            (Path()..addOval(Rect.fromCircle(center: const Offset(342, 96), radius: 24)), _rose, false),
            (_round(Rect.fromCenter(center: const Offset(842, 520), width: 64, height: 34), 14, deg: 48), _blue, false),
          ],
        'study' => [
            (_turn(
                Path()
                  ..moveTo(424, 818)
                  ..quadraticBezierTo(300, 752, 138, 796)
                  ..lineTo(138, 962)
                  ..quadraticBezierTo(300, 922, 424, 978)
                  ..quadraticBezierTo(548, 922, 710, 962)
                  ..lineTo(710, 796)
                  ..quadraticBezierTo(548, 752, 424, 818)
                  ..close(),
                const Offset(424, 870),
                -3), _brick, false),
          ],
        'stress' => [
            (_drop(const Offset(196, 306), 1.25), _blue, false),
            (_drop(const Offset(92, 452), .85), _blue, false),
            (_drop(const Offset(404, 262), .8), _blue, false),
          ],
        'love' => [(_heart(const Offset(300, 200), 1.7), _brick, false), (_heart(const Offset(494, 118), .8), _rose, false)],
        'proud' => [(_star(const Offset(306, 210), 138), _ochre, false)],
        'idea' => [
            (_round(const Rect.fromLTWH(262, 236, 96, 78), 22), _wood, true),
            (Path()
              ..moveTo(258, 250)
              ..cubicTo(250, 204, 204, 180, 204, 112)
              ..arcToPoint(const Offset(416, 112), radius: const Radius.circular(106))
              ..cubicTo(416, 180, 370, 204, 362, 250)
              ..close(), _ochre, false),
          ],
        'wow' => [
            for (final (x, y, deg) in [(286.0, 226.0, -30.0), (424.0, 158.0, -4.0), (560.0, 176.0, 22.0)]) (_round(Rect.fromCenter(center: Offset(x, y), width: 44, height: 130), 22, deg: deg), _ochre, false),
          ],
        'write' => [
            (_round(const Rect.fromLTWH(560, 740, 300, 214), 26, deg: -8), _paper, false),
            (_turn(
                Path()
                  ..addRRect(RRect.fromRectAndCorners(const Rect.fromLTWH(-32, -330, 64, 262), topLeft: const Radius.circular(30), topRight: const Radius.circular(30)))
                  ..moveTo(-32, -72)
                  ..lineTo(0, 0)
                  ..lineTo(32, -72)
                  ..close(),
                Offset.zero,
                32).shift(const Offset(690, 862)), _ochre, false),
          ],
        'coffee' => [
            (Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCenter(center: const Offset(858, 836), width: 170, height: 158)), Path()..addOval(Rect.fromCenter(center: const Offset(858, 836), width: 84, height: 74))), _brick, false),
            (Path()
              ..moveTo(620, 734)
              ..lineTo(864, 734)
              ..lineTo(848, 900)
              ..quadraticBezierTo(842, 956, 786, 956)
              ..lineTo(698, 956)
              ..quadraticBezierTo(642, 956, 636, 900)
              ..close(), _brick, false),
          ],
        _ => const [],
      };

  void _details(Canvas canvas) {
    Paint line(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w
      ..color = c;
    switch (face) {
      case 'think':
        for (final x in [250.0, 316.0, 382.0]) {
          canvas.drawCircle(Offset(x, 72), 17, Paint()..color = _paper);
        }
      case 'party':
        canvas.save();
        canvas.translate(815, 190);
        canvas.rotate(26 * math.pi / 180);
        for (final (x, y) in [(-52.0, -44.0), (8.0, -84.0), (44.0, -28.0), (2.0, -170.0)]) {
          canvas.drawCircle(Offset(x, y), 17, Paint()..color = _paper);
        }
        canvas.restore();
      case 'study':
        for (final side in [-1.0, 1.0]) {
          final page = Path()
            ..moveTo(424, 812)
            ..quadraticBezierTo(424 + side * 120, 756, 424 + side * 262, 786)
            ..lineTo(424 + side * 262, 924)
            ..quadraticBezierTo(424 + side * 120, 892, 424, 946)
            ..close();
          _clay(canvas, _turn(page, const Offset(424, 870), -3), _paper, soft: .8);
          for (final y in [832.0, 866.0]) {
            canvas.drawLine(Offset(424 + side * 62, y + 4), Offset(424 + side * 204, y - 6), line(const Color(0xFFCFC6B5), 12));
          }
        }
      case 'idea':
        canvas.drawPath(
            Path()
              ..moveTo(276, 226)
              ..lineTo(276, 150)
              ..lineTo(310, 178)
              ..lineTo(344, 150)
              ..lineTo(344, 226),
            line(const Color(0xFF8A6420), 13));
        canvas.drawLine(const Offset(270, 280), const Offset(350, 280), line(const Color(0xFF7D5C3D), 11));
      case 'write':
        canvas.save();
        canvas.translate(710, 847);
        canvas.rotate(-8 * math.pi / 180);
        for (final (y, w) in [(-46.0, 110.0), (0.0, 80.0), (46.0, 170.0)]) {
          canvas.drawLine(Offset(-108, y), Offset(-108 + w, y), line(const Color(0xFFCFC6B5), 13));
        }
        canvas.restore();
        _clay(canvas, _turn(Path()..moveTo(-32, -72)..lineTo(0, 0)..lineTo(32, -72)..close(), Offset.zero, 32).shift(const Offset(690, 862)), const Color(0xFFEBD3AE));
      case 'coffee':
        canvas.drawOval(Rect.fromCenter(center: const Offset(742, 742), width: 218, height: 46), Paint()..color = const Color(0xFF5A3B2A));
        for (final x in [700.0, 778.0]) {
          canvas.drawPath(
              Path()
                ..moveTo(x, 690)
                ..cubicTo(x - 34, 652, x + 34, 626, x, 584),
              line(const Color(0xFFCFC6B5), 20));
        }
      default:
    }
  }

  void _face(Canvas canvas) {
    canvas.save();
    canvas.clipPath(tiqoShape);
    final cheek = Paint()
      ..color = _rose.withValues(alpha: const {'love', 'proud', 'happy', 'party', 'coffee'}.contains(face) ? .7 : .34)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas
      ..drawOval(Rect.fromCenter(center: const Offset(258, 768), width: 88, height: 54), cheek)
      ..drawOval(Rect.fromCenter(center: const Offset(588, 724), width: 88, height: 54), cheek);
    canvas.restore();

    canvas.save();
    canvas.translate(422, 667);
    canvas.rotate(10 * math.pi / 180);
    canvas.translate(-422, -667);
    final white = Paint()..color = _paper;
    Paint line(double w) => Paint()
      ..color = _paper
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w;
    void ball(Offset c, double rx, double ry, Offset look) {
      canvas.drawOval(Rect.fromCenter(center: c, width: rx * 2, height: ry * 2), white);
      canvas.drawOval(Rect.fromCenter(center: c + look, width: rx * 1.06, height: rx * 1.18), Paint()..color = const Color(0xFF1A1820));
      canvas.drawCircle(c + look + Offset(-rx * .18, -rx * .24), rx * .17, white);
    }

    for (final (i, e) in _eyes.indexed) {
      switch (face) {
        case 'happy' || 'party' || 'proud' || 'coffee':
          canvas.drawPath(
              Path()
                ..moveTo(e.dx - 48, e.dy + 16)
                ..quadraticBezierTo(e.dx, e.dy - 56, e.dx + 48, e.dy + 16),
              line(32));
        case 'sleep':
          canvas.drawPath(
              Path()
                ..moveTo(e.dx - 46, e.dy - 6)
                ..quadraticBezierTo(e.dx, e.dy + 38, e.dx + 46, e.dy - 6),
              line(26));
        case 'love':
          _clay(canvas, _heart(e, 1.05), _brick);
        case 'stress':
          final d = i == 0 ? 1.0 : -1.0;
          canvas.drawPath(
              Path()
                ..moveTo(e.dx - 36 * d, e.dy - 40)
                ..lineTo(e.dx + 34 * d, e.dy)
                ..lineTo(e.dx - 36 * d, e.dy + 40),
              line(27));
        case 'think':
          ball(e, 54, 78, const Offset(-14, -34));
        case 'idea':
          ball(e, 56, 82, const Offset(-10, -30));
        case 'study':
          ball(e, 50, 62, const Offset(2, 24));
        case 'write':
          ball(e, 50, 66, const Offset(18, 26));
        case 'wow':
          ball(e, 64, 88, Offset.zero);
        default:
          ball(e, 54, 82, Offset.zero);
      }
    }
    if (face == 'study') {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 17
        ..color = _ochre;
      for (final e in _eyes) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: e, width: 136, height: 150), const Radius.circular(62)), p);
      }
    }

    const m = Offset(432, 776);
    switch (face) {
      case 'happy' || 'party' || 'idea':
        final lips = Path()
          ..moveTo(m.dx - 50, m.dy - 8)
          ..quadraticBezierTo(m.dx, m.dy + 6, m.dx + 50, m.dy - 8)
          ..quadraticBezierTo(m.dx + 40, m.dy + 58, m.dx, m.dy + 58)
          ..quadraticBezierTo(m.dx - 40, m.dy + 58, m.dx - 50, m.dy - 8)
          ..close();
        canvas.drawPath(lips, Paint()..color = const Color(0xFF7A3440));
        canvas.save();
        canvas.clipPath(lips);
        canvas.drawOval(Rect.fromCenter(center: m + const Offset(0, 54), width: 78, height: 44), Paint()..color = _rose);
        canvas.restore();
      case 'wow':
        canvas.drawOval(Rect.fromCenter(center: m + const Offset(0, 24), width: 50, height: 66), Paint()..color = const Color(0xFF7A3440));
      case 'stress':
        canvas.drawPath(
            Path()
              ..moveTo(m.dx - 46, m.dy + 18)
              ..quadraticBezierTo(m.dx - 28, m.dy - 14, m.dx - 8, m.dy + 12)
              ..quadraticBezierTo(m.dx + 10, m.dy + 36, m.dx + 44, m.dy + 4),
            line(17));
      case 'love' || 'proud' || 'coffee':
        canvas.drawPath(
            Path()
              ..moveTo(m.dx - 32, m.dy)
              ..quadraticBezierTo(m.dx, m.dy + 36, m.dx + 32, m.dy),
            line(17));
      case 'think':
        canvas.drawLine(m + const Offset(-24, 10), m + const Offset(22, 2), line(17));
      default:
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StickerPainter old) => old.face != face;
}
