import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/tokens.dart';
import '../library/book_art.dart';
import 'paper.dart';
import 'reader_skin.dart';

class BookScene {
  BookScene({required double t, required this.from, required this.screen, required this.two, required this.read, required this.skin, this.blank = false}) : _t = t {
    final ratio = from.shape.ratio, big = tallIn(screen, ratio);
    near = Mo.move.transform(_span(0, .36));
    grow = Mo.move.transform(_span(.46, 1));
    cover = pi * _drop(_span(.3, .72));
    final n = 4 + (read * 4).round();
    leaves = [for (var i = 0; i < n; i++) pi * _swing(_span(.36 + i * .15 / n, .68 + i * .17 / n))];
    landed = leaves.where((a) => a > pi * .985).length / n;
    settled = _span(.83, .95);
    cool = Mo.move.transform(_span(.7, 1));
    ink = Mo.enter.transform(_span(.5, .84));

    final big0 = from.scale + (big - from.scale) * near;
    double lip(double h) => _lip * h;
    double edge(double h) => (from.shape.depth * .17).clamp(.012, .04) * h;
    final first = Rect.fromLTWH(screen.width / 2 - ratio * big / 2, screen.height / 2 - big / 2 + lip(big), ratio * big - lip(big) - edge(big), big - lip(big) * 2);
    final last = two ? Rect.fromLTWH(screen.width / 2, 0, screen.width / 2, screen.height) : Offset.zero & screen;
    final slide = two ? Mo.move.transform(_span(.34, .84)) : grow;
    final w = first.width + (last.width - first.width) * grow, h = first.height + (last.height - first.height) * grow;
    page = near < 1 ? Size(ratio * big0 - lip(big0) - edge(big0), big0 - lip(big0) * 2) : Size(w, h);
    tall = page.height / (1 - 2 * _lip);
    this.lip = lip(tall);
    this.edge = edge(tall);
    board = page.width + this.lip + this.edge;
    if (near < 1) {
      final arc = Offset(0, -screen.height * .035 * sin(near * pi));
      final at = Offset.lerp(from.origin, screen.center(Offset.zero), near)! + arc;
      eye = Eye(at: at, pivot: board / 2, cy: tall / 2, far: tall * 4.4, turn: from.shape.turn * (1 - near));
    } else {
      final spine = first.left + (last.left - first.left) * slide, mid = first.center.dy + (last.center.dy - first.center.dy) * grow;
      final pivot = board / 2 * (1 - slide);
      eye = Eye(at: Offset(spine + pivot, mid + thud), pivot: pivot, cy: tall / 2, far: tall * 4.4);
    }
  }

  static const _lip = .016, thick = .011;

  static double tallIn(Size screen, double ratio) => min(screen.height * .74, screen.width * .8 / ratio);

  final double _t;
  final BookPose from;
  final Size screen;
  final bool two;

  final double read;
  final ReaderSkin skin;


  final bool blank;
  late final double near, grow, cover, landed, settled, ink, cool, tall, lip, edge, board;
  late final List<double> leaves;
  late final Size page;
  late final Eye eye;

  double _span(double a, double z) => ((_t - a) / (z - a)).clamp(0.0, 1.0);

  static double _swing(double k) => const Cubic(.5, 0, .3, 1).transform(k);

  static double _drop(double k) {
    const hit = .8;
    if (k < hit) return const Cubic(.6, .04, .74, .86).transform(k / hit);
    return 1 - .035 * sin(pi * (k - hit) / (1 - hit));
  }

  double get thud {
    final k = _span(.635, .8);
    return k <= 0 || k >= 1 ? 0 : tall * .009 * sin(pi * k) * (1 - k * .5) * (1 - grow);
  }

  double get lifted => near * (1 - grow);
  bool get leftOn => two && leaves.last >= pi * .999;
  double get gone => 1 - grow;

  Color get paper => Color.lerp(skin.lit, skin.page, cool)!;

  Paint get glow {
    if (skin.dark) return Paint()..color = paper..blendMode = BlendMode.lighten;
    final a = paper, b = skin.page;
    return Paint()..color = Color.from(alpha: 1, red: min(1, a.r / b.r), green: min(1, a.g / b.g), blue: min(1, a.b / b.b))..blendMode = BlendMode.multiply;
  }

  Matrix4 get front => eye.board(cover, off: thick * tall, deep: thick * tall);

  double get _k => two ? min(page.width / (screen.width / 2), page.height / screen.height) : min(page.width / screen.width, page.height / screen.height);

  Matrix4 get sheet {
    final k = _k;
    final x = two ? -screen.width / 2 * k : (page.width - screen.width * k) / 2;
    return eye.board(0)
      ..translateByDouble(x, tall / 2 - screen.height * k / 2, 0, 1)
      ..scaleByDouble(k, k, 1, 1);
  }

  Rect get window => Rect.fromLTRB(two && !leftOn ? screen.width / 2 : 0, 0, screen.width, screen.height);

  Offset see(double x, double y, [double z = 0]) => eye.see(x, y, z);
  Path quad(double x0, double y0, double x1, double y1, [double z = 0]) => Path()..addPolygon([see(x0, y0, z), see(x1, y0, z), see(x1, y1, z), see(x0, y1, z)], true);
}

const _dusk = Color(0xFF1B140E);

class SceneUnder extends CustomPainter {
  SceneUnder(this.s);
  final BookScene s;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = (C.light ? const Color(0xFF2A251F) : Colors.black).withValues(alpha: (C.light ? .34 : .58) * s.near));
    final h = s.tall;
    if (s.lifted > 0) _shadow(canvas);
    if (s.cover < .03) {
      final f = s.from, near = s.near;
      BookBody(BookShape(ratio: f.shape.ratio, depth: f.shape.depth, turn: f.shape.turn * (1 - near)), h, s.see(s.board / 2, h / 2), f.tone, mark: f.mark, earth: 1 - near, drop: 1 - near * .55).paint(canvas, size);
      return;
    }
    final tone = s.from.tone, deep = Color.lerp(tone, Colors.black, .42)!;
    final round = Radius.circular(h * .012);
    canvas.save();
    canvas.transform(s.eye.board(0, deep: h * .004).storage);
    canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(-h * .012, 0, s.board, h), topRight: round, bottomRight: round), Paint()..color = deep);
    canvas.drawRect(Rect.fromLTRB(s.board - 1.2, 0, s.board, h), Paint()..color = Colors.white.withValues(alpha: .12));
    canvas.restore();
    _stack(canvas, s.page.width, 1, 1 - s.read * s.landed * .92);

    if (s.cover > pi / 2) _inside(canvas, deep);
    if (s.landed > 0) _stack(canvas, -s.page.width, -1, .1 + s.read * .9 * s.landed);
    canvas.drawPath(s.quad(0, s.lip, s.page.width, h - s.lip), Paint()..color = s.skin.page);
    if (s.leftOn) canvas.drawPath(s.quad(-s.page.width, s.lip, 0, h - s.lip), Paint()..color = s.skin.page);
  }

  void _shadow(Canvas canvas) {
    final h = s.tall, up = s.lifted;
    final left = s.cover > pi / 2 ? s.board * cos(s.cover) : 0.0;
    final a = s.see(left, 0), z = s.see(s.board, h);
    final r = Rect.fromPoints(a, z).translate(h * .012 * up, h * .055 * up).deflate(h * .012);
    final p = Paint()..color = (C.light ? _dusk : Colors.black).withValues(alpha: (C.light ? .42 : .7) * up);
    canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(h * .02)), p..maskFilter = MaskFilter.blur(BlurStyle.normal, h * (.012 + .034 * up)));
  }

  void _inside(Canvas canvas, Color cloth) {
    final h = s.tall, w = s.board, a = s.cover;
    canvas.save();
    canvas.transform(s.eye.board(a, deep: BookScene.thick * h).storage);
    final r = Radius.circular(h * .012);
    canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(0, 0, w, h), topRight: r, bottomRight: r), Paint()..color = Color.lerp(s.from.tone, Colors.black, .2)!);
    final guard = Rect.fromLTRB(0, s.lip, w - s.lip, h - s.lip);
    final base = Color.lerp(Color.lerp(s.from.tone, const Color(0xFFF1E7D2), .74)!, Colors.black, s.skin.dark ? .3 : 0)!;
    canvas.save();
    canvas.clipRect(guard);
    canvas.scale(h / 900);
    canvas.drawRect(Rect.fromLTRB(guard.left, guard.top, guard.right, guard.bottom).scaled(900 / h), PaperStock.paint(PaperStock.guard)..colorFilter = ColorFilter.mode(base, BlendMode.modulate));
    canvas.restore();
    canvas.drawRect(guard, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(guard.width, 0), const [Color(0x70000000), Color(0x1A000000), Color(0x00000000), Color(0x12000000)], const [0, .09, .3, 1]));
    canvas.drawRect(Offset.zero & Size(w, h), Paint()..color = sheetShade(a, false));
    canvas.restore();
  }

  void _stack(Canvas canvas, double x, int way, double part) {
    final w = s.edge * part.clamp(.06, 1), h = s.tall;
    if (w < .4 || s.gone < .01) return;
    final n = (w / 1.7).ceil().clamp(2, 16);
    final paper = Color.lerp(const Color(0xFFEDE5D4), s.skin.dark ? Colors.black : s.skin.page, s.skin.dark ? .48 : .35)!;
    for (var i = n; i >= 1; i--) {
      final far = i / n, out = x + way * w * far, dip = h * .0035 * far;
      final c = Color.lerp(paper, _dusk, .1 + .34 * far + (i.isOdd ? .1 : 0))!;
      canvas.drawPath(s.quad(way > 0 ? x - 1 : out, s.lip + dip, way > 0 ? out : x + 1, h - s.lip - dip), Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(SceneUnder old) => true;
}

class SceneOver extends CustomPainter {
  SceneOver(this.s);
  final BookScene s;

  @override
  void paint(Canvas canvas, Size size) {
    if (s.cover < .03) return;
    final h = s.tall, w = s.page.width, top = s.lip, end = h - s.lip;
    if (s.cool < 1) {
      canvas.drawPath(s.quad(s.leftOn ? -w : 0, top, w, end), s.glow);
      if (s.ink < 1) canvas.drawPath(s.quad(0, top, w, end), Paint()..color = s.paper.withValues(alpha: 1 - s.ink));
    }
    _gutter(canvas, 0, w, 1);
    if (s.leftOn) _gutter(canvas, 0, -w, .7);
    if (s.cover < pi / 2) {
      _rim(canvas);
      _cast(canvas, s.board * cos(s.cover), s.cover);
    }

    final all = [for (final (i, a) in s.leaves.indexed) if (a > .004) (i, a)];
    final low = [for (final x in all) if (x.$2 < pi * .999 || !s.leftOn || x.$1 == s.leaves.length - 1) x];
    final reach = [for (final (_, a) in low) if (a < pi / 2) a];
    if (reach.isNotEmpty) _cast(canvas, w * cos(reach.reduce(min)), reach.reduce(min));
    for (final (i, a) in low.where((x) => x.$2 >= pi / 2)) {
      _leaf(canvas, i, a);
    }
    for (final (i, a) in low.reversed.where((x) => x.$2 < pi / 2)) {
      _leaf(canvas, i, a);
    }
    if (s.cover < pi / 2) _rim(canvas);
  }

  void _rim(Canvas canvas) {
    final h = s.tall, a = s.cover, t = BookScene.thick * h, w = s.board;
    Offset p(double out, double y) => s.see(w * cos(a) - out * sin(a), y, w * sin(a) + out * cos(a) - t);
    final c = Color.lerp(Color.lerp(s.from.tone, Colors.white, .16)!, Colors.black, .12 + .3 * cos(a).abs())!;
    canvas.drawPath(Path()..addPolygon([p(0, 0), p(t, 0), p(t, h), p(0, h)], true), Paint()..color = c);
  }

  void _cast(Canvas canvas, double tip, double angle) {
    final w = s.page.width, top = s.lip, end = s.tall - s.lip, k = sin(angle);
    if (tip > w) return;
    final reach = min(w, max(0.0, tip) + w * (.06 + .34 * k)), from = max(0.0, tip);
    final a = (s.skin.dark ? .5 : .3) * (1 - .35 * k) * s.gone;
    softStrip(canvas, [s.see(from, top), s.see(from, end)], [s.see(reach, top), s.see(reach, end)], a);
    if (from > 0) canvas.drawPath(s.quad(0, top, from, end), Paint()..color = Colors.black.withValues(alpha: a.clamp(0, 1)));
  }

  void _gutter(Canvas canvas, double x, double w, double k) {
    final top = s.lip, end = s.tall - s.lip, a = (s.skin.dark ? .5 : .3) * k * s.gone;
    if (a < .01) return;
    softStrip(canvas, [s.see(x, top), s.see(x, end)], [s.see(x + w * .16, top), s.see(x + w * .16, end)], a);
  }

  void _leaf(Canvas canvas, int i, double a) {
    final last = i == s.leaves.length - 1;
    final fade = last && s.leftOn ? 1 - s.settled : 1.0;
    if (fade <= 0) return;
    final h = s.tall, sn = sin(a), dark = s.skin.dark;
    final sag = .95 + .22 * sin(i * 2.1), root = .5;
    double bend(double u, double _) => (a + sn * (root * pow(1 - u, 3) - sag * pow(u, 1.5))).clamp(0.0, pi).toDouble();
    final inset = i * h * .0006;
    final sheet = Sheet(wide: s.page.width - inset, tall: h - s.lip * 2, bend: bend, see: (x, y, z) => s.see(x, y + s.lip, z), cols: 16);
    final paper = Color.lerp(s.paper, _dusk, dark ? 0 : .012 * (s.leaves.length - i))!;
    final colors = sheet.tint((x) => sheetTint(paper, x, dark).withValues(alpha: fade));
    final p = PaperStock.paint(PaperStock.leaf), tex = sheet.map(0, s.page.width, 0, h);
    if (sn > .05) {
      final m = 1.0 + h * .02 * sn;
      final edge = [for (var r = 0; r <= 1; r++) sheet.at(16, r)];
      softStrip(canvas, edge, [for (final e in edge) e.translate(a < pi / 2 ? m : -m, m * .2)], .26 * sn);
    }
    for (final front in const [true, false]) {
      final cells = sheet.cells(front: front);
      sheet.draw(canvas, cells, p, tex: tex, colors: colors);
      if (!s.blank) _print(canvas, sheet, i, front, a);
    }
    canvas.drawPath(sheet.tip, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(.7, h * .0014)
      ..color = (dark ? const Color(0xFFD8CDB8) : _dusk).withValues(alpha: (dark ? .34 : .2) * fade * max(.25, sn)));
  }

  void _print(Canvas canvas, Sheet s0, int leaf, bool front, double angle) {
    final here = ((pi - angle) / (pi * .22)).clamp(0.0, 1.0);
    if (here <= 0) return;
    final rnd = Random(leaf * 31 + (front ? 1 : 2)), cols = s0.cols, xy = <double>[];
    Offset spot(double u, double v) {
      final x = u * cols, c = min(cols - 1, x.floor());
      return Offset.lerp(s0.edge(c, v), s0.edge(c + 1, v), x - c)!;
    }

    const lines = 31, tall = .0062;
    var left = 3 + rnd.nextInt(5);
    for (var l = 0; l < lines; l++) {
      final v = .09 + .82 * l / lines, last = --left <= 0;
      if (last) left = 3 + rnd.nextInt(5);
      final to = last ? .25 + rnd.nextDouble() * .4 : .87;
      var u = .13;
      while (u < to) {
        final z = min(to, u + .03 + rnd.nextDouble() * .075), mid = (s0.angle[((u + z) / 2 * cols).round()] < pi / 2) == front;
        if (mid && z - u > .012) {
          final a = spot(u, v), b = spot(z, v), c = spot(z, v + tall), d = spot(u, v + tall);
          xy.addAll([a.dx, a.dy, b.dx, b.dy, d.dx, d.dy, b.dx, b.dy, c.dx, c.dy, d.dx, d.dy]);
        }
        u = z + .013;
      }
    }
    if (xy.isEmpty) return;
    final v = ui.Vertices.raw(ui.VertexMode.triangles, Float32List.fromList(xy));
    canvas.drawVertices(v, BlendMode.srcOver, Paint()..color = s.skin.ink.withValues(alpha: (s.skin.dark ? .3 : .26) * here));
    v.dispose();
  }

  @override
  bool shouldRepaint(SceneOver old) => true;
}

class CoverSheen extends CustomPainter {
  const CoverSheen(this.angle);
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    if (angle < .004) return;
    final r = Offset.zero & size, k = sin(angle), x = size.width * (1.25 - 1.5 * (angle / (pi / 2)));
    canvas.drawRect(r, Paint()..shader = ui.Gradient.linear(Offset(x - size.width * .5, 0), Offset(x + size.width * .5, size.height * .3), [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: .24 * k), Colors.white.withValues(alpha: 0)], const [0, .5, 1]));
    canvas.drawRect(r, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(size.width, 0), [Colors.black.withValues(alpha: .5 * k * k), Colors.black.withValues(alpha: .3 * k * k)]));
  }

  @override
  bool shouldRepaint(CoverSheen old) => old.angle != angle;
}

extension on Rect {
  Rect scaled(double k) => Rect.fromLTRB(left * k, top * k, right * k, bottom * k);
}
