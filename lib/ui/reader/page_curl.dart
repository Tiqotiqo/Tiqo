import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'paper.dart';
import 'reader_skin.dart';

class CurlShots {
  CurlShots(this.lo, this.hi, this.low, this.high, this.dpr);
  final Object lo, hi;
  final ui.Image low, high;
  final double dpr;

  void dispose() {
    low.dispose();
    high.dispose();
  }
}

class CurlPainter extends CustomPainter {
  const CurlPainter({required this.shots, required this.turned, required this.two, required this.skin, required this.tilt});
  final CurlShots shots;
  final double turned;
  final bool two;
  final ReaderSkin skin;

  final double tilt;

  static const _arc = .46;

  double get _fold {
    const k = _arc / (2 * (1 + _arc));
    final p = turned.clamp(0.0, 1.0), d = two ? 2 * p : p + p * p;
    final ends = min(1.0, p / .1) * min(1.0, (1 - p) / .1);
    return 1 - (d / 2 + k * (1 - d) * ends) * (1 + _arc);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, spine = two ? w / 2 : 0.0, wide = w - spine, dpr = shots.dpr, dark = skin.dark;
    final whole = Paint()..filterQuality = FilterQuality.low;
    void part(ui.Image im, double x0, double x1) => canvas.drawImageRect(im, Rect.fromLTRB(x0 * dpr, 0, x1 * dpr, h * dpr), Rect.fromLTRB(x0, 0, x1, h), whole);
    if (two) part(shots.low, 0, spine);
    part(shots.high, spine, w);

    final fold = _fold, slant = .17 * tilt * sin(pi * turned.clamp(0.0, 1.0));
    double bend(double u, double v) {
      final k = ((u - fold + slant * (v - .5)) / _arc).clamp(0.0, 1.0);
      return pi * k * k * (3 - 2 * k);
    }

    final eye = Eye(at: Offset(spine + (two ? 0 : w * .5), h / 2), pivot: two ? 0 : w * .5, cy: h / 2, far: max(w, h) * 3.2);
    final cols = two ? 30 : 36;
    final sheet = Sheet(wide: wide, tall: h, bend: bend, see: eye.see, cols: cols, rows: 14, split: (v) => fold - slant * (v - .5) + _arc / 2);

    final crest = <Offset>[], ahead = <Offset>[], tip = <Offset>[], back = <Offset>[];
    var up = 0.0;
    for (var r = 0; r <= sheet.rows; r++) {
      var far = sheet.at(0, r), rise = 0.0;
      for (var c = 1; c <= cols; c++) {
        final p = sheet.at(c, r);
        if (p.dx > far.dx) far = p;
        rise = max(rise, sheet.height[r * (cols + 1) + c]);
      }
      up = max(up, rise);
      crest.add(far.translate(-1, 0));
      ahead.add(far.translate(rise * .9 + wide * .02, 0));
      final t = sheet.at(cols, r);
      tip.add(t);
      back.add(t.translate(-(wide * .05 + sheet.height[r * (cols + 1) + cols] * .8) * min(1, rise / (wide * .06)), 0));
    }
    final lift = min(1.0, up / (wide * .1));
    softStrip(canvas, crest, ahead, (dark ? .62 : .26) * lift);

    final over = sheet.tint((a) => sheetShade(a, dark));
    final white = Paint()..color = const Color(0xFFFFFFFF);
    Paint print(ui.Image im) => Paint()..shader = ui.ImageShader(im, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium);
    final front = sheet.cells(front: true), rear = sheet.cells(front: false);
    sheet.draw(canvas, front, print(shots.low), tex: sheet.map(spine * dpr, w * dpr, 0, h * dpr));
    sheet.draw(canvas, front, white, colors: over);

    softStrip(canvas, tip, back, (dark ? .6 : .2) * lift);
    if (two) {
      sheet.draw(canvas, rear, print(shots.high), tex: sheet.map(spine * dpr, 0, 0, h * dpr));
    } else {
      sheet.draw(canvas, rear, print(shots.low), tex: sheet.map(0, w * dpr, 0, h * dpr));
      sheet.draw(canvas, rear, white, colors: sheet.tint((_) => skin.page.withValues(alpha: dark ? .87 : .9)));
    }
    if (dark) sheet.draw(canvas, rear, white, colors: sheet.haze(wide * .12, .075));
    sheet.draw(canvas, rear, white, colors: over);
    canvas.drawPath(sheet.tip, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: (dark ? .22 : .13) * lift));
  }

  @override
  bool shouldRepaint(CurlPainter old) => old.turned != turned || old.shots != shots || old.two != two || old.tilt != tilt || old.skin.page != skin.page;
}
