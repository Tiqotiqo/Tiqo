import 'dart:math';

import 'package:flutter/material.dart';

import '../stats/brush.dart' show paintDab, paintStrokes;

class RefArt extends CustomPainter {
  const RefArt(this.kind, this.tone, {this.seed = 1, this.part = 0, this.marks = const [], required this.light});
  final String kind;
  final Color tone;
  final int seed;
  final double part;
  final List<bool> marks;
  final bool light;

  Color get _paper => light ? const Color(0xFFFFFDF8) : const Color(0xFFDAD7CF);
  Color get _under => light ? const Color(0xFFF0ECE3) : const Color(0xFFA9A59C);
  static const _ink = Color(0x4D3B3A36);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide, tiny = s < 40;
    canvas
      ..save()
      ..translate((size.width - s) / 2, (size.height - s) / 2);
    Rect r(double l, double t, double w, double h) => Rect.fromLTWH(l * s, t * s, w * s, h * s);
    void dab(Rect b, {int k = 0, double radius = .05, Color? c, bool across = true}) => paintDab(canvas, b, c ?? tone, seed + k, across: across, radius: radius * s);
    void clipDab(Path p, {int k = 0, Color? c}) {
      canvas
        ..save()
        ..clipPath(p);
      paintDab(canvas, p.getBounds(), c ?? tone, seed + k, across: true, radius: 0);
      canvas.restore();
    }

    void sheet(Rect b, {Color? c, double radius = .07}) {
      final box = RRect.fromRectAndRadius(b, Radius.circular(radius * s));
      canvas.drawRRect(box.shift(Offset(0, max(.5, s * .015))), Paint()..color = const Color(0x24000000));
      canvas.drawRRect(box, Paint()..color = c ?? _paper);
      if (light) {
        canvas.drawRRect(
            box.deflate(.4),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .8
              ..color = const Color(0x26000000));
      }
    }

    void line(double x, double y, double w, {Color c = _ink, double thick = .035}) => canvas.drawLine(
        Offset(x * s, y * s),
        Offset((x + w) * s, y * s),
        Paint()
          ..color = c
          ..strokeWidth = max(1, thick * s)
          ..strokeCap = StrokeCap.round);

    switch (kind) {
      case 'task':
        final box = r(.14, .14, .72, .72);
        sheet(box, radius: .16);
        if (part >= 1) {
          dab(box.deflate(s * .05), radius: .12);
          canvas.drawPath(
              Path()
                ..moveTo(.32 * s, .52 * s)
                ..lineTo(.45 * s, .65 * s)
                ..lineTo(.70 * s, .37 * s),
              Paint()
                ..style = PaintingStyle.stroke
                ..color = _paper
                ..strokeWidth = s * .085
                ..strokeCap = StrokeCap.round
                ..strokeJoin = StrokeJoin.round);
        } else {
          dab(r(.24, .64, .52, .12), radius: .04);
        }
      case 'list':
        sheet(r(.12, .06, .76, .88));
        final n = tiny ? 3 : 5, on = (part * n).round();
        for (var i = 0; i < n; i++) {
          final y = .2 + i * (.62 / (n - 1)), d = tiny ? .13 : .09;
          i < on ? dab(r(.22, y - d / 2, d, d), k: i, radius: .02) : canvas.drawRRect(RRect.fromRectAndRadius(r(.22, y - d / 2, d, d), Radius.circular(s * .02)), Paint()..color = _under);
          line(.42, y, .34 - (i.isOdd ? .1 : 0));
        }
      case 'habit':
        final days = [...List.filled(max(0, 7 - marks.length), false), ...marks];
        for (var i = 0; i < 7; i++) {
          final h = days[i] ? .66 : .16, x = .05 + i * .13;
          days[i] ? dab(r(x, .84 - h, .105, h), k: i, radius: .04, across: false) : canvas.drawRRect(RRect.fromRectAndRadius(r(x, .84 - h, .105, h), Radius.circular(s * .04)), Paint()..color = tone.withValues(alpha: .38));
        }
      case 'subject':
        sheet(r(.2, .08, .68, .86), c: _under);
        dab(r(.14, .06, .7, .86), radius: .07);
        canvas.drawRect(r(.14, .06, .09, .86), Paint()..color = const Color(0x33000000));
        sheet(r(.36, .24, .36, .2), radius: .03);
        if (!tiny) line(.42, .34, .24);
      case 'exam':
        sheet(r(.12, .06, .7, .88));
        dab(r(.2, .15, .3, .12), radius: .03);
        for (var i = 0; i < (tiny ? 2 : 4); i++) {
          line(.21, .42 + i * (tiny ? .2 : .12), .5 - (i == 3 ? .22 : 0));
        }
        canvas
          ..save()
          ..translate(.78 * s, .58 * s)
          ..rotate(.5);
        dab(Rect.fromLTWH(-.055 * s, -.34 * s, .11 * s, .52 * s), k: 3, radius: .02, across: false);
        canvas
          ..drawPath(Path()..moveTo(-.055 * s, .18 * s)..lineTo(.055 * s, .18 * s)..lineTo(0, .3 * s)..close(), Paint()..color = const Color(0xFFD9C3A0))
          ..restore();
      case 'cards':
        for (final (i, a) in const [(0, -.24), (1, -.07), (2, .12)]) {
          canvas
            ..save()
            ..translate(.5 * s, .86 * s)
            ..rotate(a);
          final b = Rect.fromLTWH(-.27 * s, -.72 * s, .54 * s, .68 * s);
          sheet(b, c: i == 2 ? _paper : _under);
          if (i == 2) {
            canvas.save();
            canvas.translate(b.left, b.top);
            dab(Rect.fromLTWH(.07 * s, .08 * s, .4 * s, .27 * s), radius: .03);
            line(.09, .46, .3);
            if (!tiny) line(.09, .56, .2);
            canvas.restore();
          }
          canvas.restore();
        }
      case 'count':
        final glass = Path()
          ..moveTo(.24 * s, .12 * s)
          ..lineTo(.76 * s, .12 * s)
          ..cubicTo(.76 * s, .36 * s, .56 * s, .42 * s, .55 * s, .5 * s)
          ..cubicTo(.56 * s, .58 * s, .76 * s, .64 * s, .76 * s, .88 * s)
          ..lineTo(.24 * s, .88 * s)
          ..cubicTo(.24 * s, .64 * s, .44 * s, .58 * s, .45 * s, .5 * s)
          ..cubicTo(.44 * s, .42 * s, .24 * s, .36 * s, .24 * s, .12 * s)
          ..close();
        canvas.drawPath(glass, Paint()..color = _paper);
        final left = 1 - part.clamp(0.0, 1.0);
        canvas
          ..save()
          ..clipPath(glass);
        dab(Rect.fromLTRB(.2 * s, (.46 - .3 * left) * s, .8 * s, .5 * s), radius: 0);
        dab(Rect.fromLTRB(.2 * s, (.88 - .3 * (1 - left) - .06) * s, .8 * s, .9 * s), k: 2, radius: 0);
        canvas.restore();
        dab(r(.17, .05, .66, .08), k: 4, radius: .03);
        dab(r(.17, .87, .66, .08), k: 5, radius: .03);
      case 'event' || 'class':
        sheet(r(.1, .12, .8, .8));
        clipDab(Path()..addRRect(RRect.fromRectAndCorners(r(.1, .12, .8, .24), topLeft: Radius.circular(.07 * s), topRight: Radius.circular(.07 * s))));
        for (final x in [.3, .7]) {
          canvas.drawLine(Offset(x * s, .05 * s), Offset(x * s, .19 * s), Paint()..color = _under..strokeWidth = max(1, s * .05)..strokeCap = StrokeCap.round);
        }
        final n = tiny ? 3 : 5, rows = tiny ? 2 : 3, hot = (part * (n * rows - 1)).round();
        for (var i = 0; i < n * rows; i++) {
          final c = Offset((.22 + (i % n) * (.56 / (n - 1))) * s, (.5 + (i ~/ n) * (.28 / max(1, rows - 1))) * s);
          i == hot ? dab(Rect.fromCenter(center: c, width: .15 * s, height: .15 * s), k: 6, radius: .03) : canvas.drawCircle(c, max(.8, s * .022), Paint()..color = _ink);
        }
      case 'db':
        sheet(r(.08, .12, .84, .76));
        dab(r(.13, .18, .74, .15), radius: .02);
        for (var y = 0; y < (tiny ? 2 : 3); y++) {
          final top = .44 + y * (tiny ? .2 : .145);
          for (var x = 0; x < 3; x++) {
            line(.17 + x * .25, top, .14 - (x + y).remainder(2) * .04);
          }
          if (!tiny && y < 2) line(.13, top + .072, .74, c: const Color(0x1F3B3A36), thick: .008);
        }
      case 'note':
        sheet(r(.14, .06, .72, .88));
        dab(r(.23, .16, .38, .1), radius: .03);
        for (var i = 0; i < (tiny ? 3 : 5); i++) {
          line(.24, .4 + i * (tiny ? .17 : .105), i == (tiny ? 2 : 4) ? .26 : .5);
        }
      case 'file':
        final p = Path()
          ..moveTo(.2 * s, .06 * s)
          ..lineTo(.6 * s, .06 * s)
          ..lineTo(.82 * s, .28 * s)
          ..lineTo(.82 * s, .94 * s)
          ..lineTo(.2 * s, .94 * s)
          ..close();
        canvas
          ..drawPath(p.shift(Offset(0, max(.5, s * .015))), Paint()..color = const Color(0x24000000))
          ..drawPath(p, Paint()..color = _paper);
        if (light) canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = .8..color = const Color(0x26000000));
        canvas.drawPath(Path()..moveTo(.6 * s, .06 * s)..lineTo(.6 * s, .28 * s)..lineTo(.82 * s, .28 * s)..close(), Paint()..color = _under);
        line(.3, .42, .42);
        dab(r(.2, .6, .62, .2), radius: 0);
      case 'chat':
        final p = Path()
          ..addRRect(RRect.fromRectAndRadius(r(.08, .12, .84, .6), Radius.circular(.18 * s)))
          ..addPath(Path()..moveTo(.24 * s, .66 * s)..lineTo(.24 * s, .92 * s)..lineTo(.5 * s, .7 * s)..close(), Offset.zero);
        clipDab(p);
        line(.26, .35, .48, c: _paper, thick: .06);
        line(.26, .51, .3, c: _paper, thick: .06);
      case 'project':
        clipDab(
            Path()
              ..moveTo(.08 * s, .22 * s)
              ..lineTo(.4 * s, .22 * s)
              ..lineTo(.5 * s, .32 * s)
              ..lineTo(.92 * s, .32 * s)
              ..lineTo(.92 * s, .7 * s)
              ..lineTo(.08 * s, .7 * s)
              ..close(),
            c: Color.lerp(tone, Colors.black, .22));
        sheet(r(.17, .3, .66, .4), radius: .03);
        dab(r(.06, .43, .88, .42), k: 2, radius: .08);
      case 'focus':
        final c = Offset(.5 * s, .5 * s), n = tiny ? 8 : 12, on = (part * n).ceil();
        for (var i = 0; i < n; i++) {
          final at = c + Offset.fromDirection(i / n * 2 * pi - pi / 2, .4 * s);
          canvas.drawCircle(at, s * (tiny ? .07 : .05), Paint()..color = i < on ? tone : tone.withValues(alpha: .3));
        }
        clipDab(Path()..addOval(Rect.fromCircle(center: c, radius: s * .23)));
      case 'sketch':
        sheet(r(.06, .14, .88, .72), radius: .04);
        canvas
          ..save()
          ..clipRect(r(.11, .19, .78, .62))
          ..translate(.11 * s, .19 * s);
        tiny ? paintDab(canvas, Rect.fromLTWH(0, 0, .78 * s, .62 * s), tone, seed, across: true, radius: 0) : paintStrokes(canvas, Size(.78 * s, .62 * s), tone, seed % 3, seed);
        canvas.restore();
      default:
        dab(r(.15, .15, .7, .7), radius: .14);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RefArt o) => o.kind != kind || o.tone != tone || o.seed != seed || o.part != part || o.light != light || o.marks.length != marks.length || o.marks.indexed.any((e) => e.$2 != marks[e.$1]);
}
