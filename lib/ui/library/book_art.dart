import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../app/theme.dart';
import '../../data/vault.dart';

const _turn = .46;
const _camera = 4.4;
const _eye = .5;
const _board = .013;
const _lip = .016;

class BookShape {
  BookShape({required this.ratio, required this.depth});

  factory BookShape.of(Book b, double ratio) => BookShape(ratio: ratio, depth: b.pages <= 0 ? .13 : (.055 + b.pages * .00021).clamp(.07, .25));

  final double ratio;
  final double depth;

  static final _c = cos(_turn), _s = sin(_turn);

  Offset at(double x, double y, double z) {
    final dx = x - ratio / 2;
    final w = 1 - (dx * _s + z * _c) / _camera;
    return Offset((dx * _c - z * _s) / w, (y - _eye) / w);
  }

  late final Rect bounds = () {
    var r = Rect.fromPoints(at(0, 0, 0), at(ratio, 1, 0));
    for (final p in [at(0, 0, -depth), at(ratio, 0, -depth), at(ratio, 1, -depth), at(ratio, 0, 0), at(0, 1, 0)]) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return r;
  }();

  Matrix4 front(double scale, Offset origin) {
    final w0 = 1 + _s * ratio / 2 / _camera, w1 = -_s / _camera / scale;
    return Matrix4.identity()
      ..setEntry(0, 0, _c + origin.dx * w1)
      ..setEntry(0, 3, -scale * _c * ratio / 2 + origin.dx * w0)
      ..setEntry(1, 0, origin.dy * w1)
      ..setEntry(1, 3, -scale * _eye + origin.dy * w0)
      ..setEntry(3, 0, w1)
      ..setEntry(3, 3, w0);
  }
}

class BookCover extends StatefulWidget {
  const BookCover({super.key, required this.book, this.preview, this.image, this.align = Alignment.bottomCenter});
  final Book book;
  final String? preview;
  final Uint8List? image;
  final Alignment align;

  @override
  State<BookCover> createState() => _BookCoverState();
}

class _BookCoverState extends State<BookCover> {
  static final _cache = <String, (int, Uint8List)>{};
  static final _looks = <int, (double, Color)>{};

  static Uint8List? _bytes(String key, String? b64) {
    if (b64 == null) return null;
    final hit = _cache[key];
    if (hit != null && hit.$1 == b64.hashCode) return hit.$2;
    try {
      final b = base64Decode(b64);
      _cache[key] = (b64.hashCode, b);
      return b;
    } catch (_) {
      return null;
    }
  }

  static int _keyOf(Uint8List b) => Object.hash(b.length, b[b.length ~/ 2], b[b.length ~/ 3], b[b.length * 2 ~/ 3], b[b.length * 3 ~/ 4], b[b.length ~/ 5]);

  Future<void> _measure(int key, Uint8List bytes) async {
    try {
      final buf = await ui.ImmutableBuffer.fromUint8List(bytes);
      final d = await ui.ImageDescriptor.encoded(buf);
      final codec = await d.instantiateCodec(targetWidth: 8, targetHeight: 8);
      final px = (await (await codec.getNextFrame()).image.toByteData())!;
      var r = 0, g = 0, b = 0;
      for (var y = 0; y < 8; y++) {
        for (final x in const [6, 7]) {
          final i = (y * 8 + x) * 4;
          r += px.getUint8(i);
          g += px.getUint8(i + 1);
          b += px.getUint8(i + 2);
        }
      }
      _looks[key] = ((d.width / d.height).clamp(.56, .86), Color.fromARGB(255, r ~/ 16, g ~/ 16, b ~/ 16));
    } catch (_) {
      _looks[key] = (.66, C.ghost);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final raw = widget.preview ?? Vault.instance.blob(book.coverKey);
    final img = widget.image ?? _bytes(widget.preview != null ? 'preview' : book.coverKey, raw);
    final cloth = _Cloth.of(book);
    var ratio = cloth.ratio;
    var tone = cloth.base;
    if (img != null && img.isNotEmpty) {
      final key = _keyOf(img);
      final look = _looks[key];
      if (look == null) _measure(key, img);
      ratio = look?.$1 ?? .66;
      tone = look?.$2 ?? C.ghost;
    }
    final shape = BookShape.of(book, ratio);
    final b = shape.bounds;
    return RepaintBoundary(
      child: Semantics(
        image: true,
        label: book.title.isEmpty ? tr('Untitled', 'Sin título') : book.title,
        excludeSemantics: true,
        child: LayoutBuilder(builder: (context, c) {
          final box = c.biggest;
          final floor = box.height * .03;
          final s = min(box.width / b.width, (box.height - floor) / b.height);
          final origin = Offset(
            (box.width - b.width * s) * (widget.align.x + 1) / 2 - b.left * s,
            (box.height - floor - b.height * s) * (widget.align.y + 1) / 2 - b.top * s,
          );
          final w = ratio * s;
          return SizedBox.fromSize(
            size: box,
            child: CustomPaint(
              painter: _BodyPainter(shape, s, origin, tone),
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 0,
                  top: 0,
                  width: w,
                  height: s,
                  child: Transform(
                    transform: shape.front(s, origin),
                    child: ClipRRect(
                      borderRadius: BorderRadius.horizontal(left: Radius.circular(w * .01), right: Radius.circular(w * .018 + .5)),
                      child: CustomPaint(
                        foregroundPainter: _LightPainter(printed: img != null),
                        child: img != null
                            ? Image.memory(
                                img,
                                fit: BoxFit.cover,
                                width: w,
                                height: s,
                                gaplessPlayback: true,
                                filterQuality: FilterQuality.medium,
                                cacheHeight: max(64, ((s * MediaQuery.devicePixelRatioOf(context) * 1.2) / 64).ceil() * 64),
                                errorBuilder: (_, _, _) => _ClothFace(book: book, cloth: cloth, w: w, h: s),
                              )
                            : _ClothFace(book: book, cloth: cloth, w: w, h: s),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _BodyPainter extends CustomPainter {
  _BodyPainter(this.shape, this.s, this.o, this.tone);
  final BookShape shape;
  final double s;
  final Offset o;
  final Color tone;

  static const _paper = Color(0xFFE7E0D1);
  static const _paperShade = Color(0xFF8F8775);

  Offset _p(double x, double y, double z) => shape.at(x, y, z) * s + o;

  Path _side(double x, double y0, double y1, double z0, double z1) => Path()..addPolygon([_p(x, y0, z0), _p(x, y0, z1), _p(x, y1, z1), _p(x, y1, z0)], true);

  @override
  void paint(Canvas canvas, Size size) {
    final r = shape.ratio, d = shape.depth;
    final blur = s * .022;
    final ground = Path()..addPolygon([_p(0, .985, 0), _p(r, .985, 0), _p(r + .05, .985, -d), _p(r + .05, 1.0, -d), _p(r, 1.02, 0), _p(0, 1.02, 0)], true);
    canvas.drawPath(ground, Paint()..color = Colors.black.withValues(alpha: .7)..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
    final cast = Path()..addPolygon([_p(r, .06, -d), _p(r + .07, .12, -d), _p(r + .09, 1, -d), _p(r, 1, -d)], true);
    canvas.drawPath(cast, Paint()..color = Colors.black.withValues(alpha: .34)..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * 1.4));

    final dark = Color.lerp(tone, Colors.black, .5)!;
    final lit = Color.lerp(Color.lerp(tone, Colors.white, .14)!, Colors.black, .18)!;

    canvas.drawPath(Path()..addPolygon([_p(0, 0, -d + _board), _p(r, 0, -d + _board), _p(r, 1, -d + _board), _p(0, 1, -d + _board)], true), Paint()..color = dark);
    canvas.drawPath(_side(r, 0, 1, -d, -d + _board), Paint()..color = lit);

    final px = r - _lip;
    final z0 = -_board, z1 = -d + _board;
    final pages = _side(px, _lip, 1 - _lip, z0, z1);
    final from = _p(px, .5, z0), to = _p(px, .5, z1);
    canvas.drawPath(
      pages,
      Paint()
        ..shader = ui.Gradient.linear(
          from,
          to,
          [_paperShade, Color.lerp(_paper, _paperShade, .25)!, _paper, Color.lerp(_paper, _paperShade, .3)!, _paperShade],
          const [0, .16, .5, .86, 1],
        ),
    );
    final n = ((to.dx - from.dx) / 1.5).floor().clamp(0, 60);
    final line = Paint()..strokeWidth = .5;
    for (var i = 1; i < n; i++) {
      final z = z0 + (z1 - z0) * (i / n);
      line.color = Color.fromRGBO(70, 58, 38, .1 + ((i * 7919) % 11) / 11 * .22);
      canvas.drawLine(_p(px, _lip, z), _p(px, 1 - _lip, z), line);
    }
    canvas.drawPath(
      pages,
      Paint()..shader = ui.Gradient.linear(_p(px, 0, z1), _p(px, 1, z1), [const Color(0x00000000), const Color(0x00000000), const Color(0x59000000)], const [0, .55, 1]),
    );
    canvas.drawPath(_side(r, 0, 1, -_board, 0), Paint()..color = lit);
  }

  @override
  bool shouldRepaint(_BodyPainter old) => old.s != s || old.o != o || old.tone != tone || old.shape.ratio != shape.ratio || old.shape.depth != shape.depth;
}

class _LightPainter extends CustomPainter {
  const _LightPainter({required this.printed});
  final bool printed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(w, 0),
          Offset(0, h),
          [Colors.white.withValues(alpha: printed ? .13 : .1), Colors.white.withValues(alpha: .02), Colors.black.withValues(alpha: .05), Colors.black.withValues(alpha: .3)],
          const [0, .38, .6, 1],
        ),
    );
    final hinge = w * .115;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, hinge, h),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(hinge, 0),
          [
            Colors.black.withValues(alpha: .34),
            Colors.white.withValues(alpha: .13),
            Colors.white.withValues(alpha: .03),
            Colors.black.withValues(alpha: .36),
            Colors.white.withValues(alpha: .12),
            Colors.white.withValues(alpha: 0),
          ],
          const [0, .16, .42, .62, .76, 1],
        ),
    );
    final edge = max(.6, w * .006);
    canvas.drawRect(Rect.fromLTWH(w - edge, 0, edge, h), Paint()..color = Colors.white.withValues(alpha: .26));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, edge), Paint()..color = Colors.white.withValues(alpha: .16));
    canvas.drawRect(Rect.fromLTWH(0, h - edge, w, edge), Paint()..color = Colors.black.withValues(alpha: .3));
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.printed != printed;
}

enum _Face { sun, plate, tide, frame }

class _Cloth {
  const _Cloth(this.base, this.foil, this.face, this.ratio, this.seed);
  final Color base;
  final Color foil;
  final _Face face;
  final double ratio;
  final int seed;

  static const _cloths = [
    (Color(0xFF1F3A34), Color(0xFFE3CF9F)),
    (Color(0xFF5A2326), Color(0xFFEBCFA6)),
    (Color(0xFF22304D), Color(0xFFD9DCE6)),
    (Color(0xFF8A5A24), Color(0xFFF6E7C8)),
    (Color(0xFFCDC2AA), Color(0xFF33291E)),
    (Color(0xFF3B3F46), Color(0xFFE6E2D8)),
    (Color(0xFF9A4630), Color(0xFFF8E3CF)),
    (Color(0xFF4A5A3A), Color(0xFFECE6C6)),
    (Color(0xFF2B5566), Color(0xFFE9E3D0)),
  ];

  static _Cloth of(Book b) {
    final seed = (b.title.isEmpty ? b.id : b.title.toLowerCase()).codeUnits.fold(7, (a, c) => (a * 31 + c) & 0x7fffffff);
    final (base, foil) = _cloths[seed % _cloths.length];
    return _Cloth(base, foil, _Face.values[(seed ~/ 11) % _Face.values.length], .64 + (seed ~/ 97) % 5 * .014, seed);
  }
}

class _ClothFace extends StatelessWidget {
  const _ClothFace({required this.book, required this.cloth, required this.w, required this.h});
  final Book book;
  final _Cloth cloth;
  final double w;
  final double h;

  @override
  Widget build(BuildContext context) {
    final title = book.title.trim().isEmpty ? tr('Untitled', 'Sin título') : book.title.trim();
    final long = title.split(RegExp(r'\s+')).fold(1, (a, s) => max(a, s.length));
    final ink = cloth.foil;
    final tiny = w < 62;

    Text name(double wide, double top, Color color, {TextAlign align = TextAlign.left, int lines = 5}) {
      final size = min(w * top * (title.length > 34 ? .8 : 1), wide / (long * .64)).clamp(3.0, 60.0);
      return Text(title,
          textAlign: align,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size, height: 1.08, fontWeight: FontWeight.w700, letterSpacing: -size * .025, color: color));
    }

    Widget author(double wide, Color color, {TextAlign align = TextAlign.left}) => tiny || book.author.isEmpty
        ? const SizedBox.shrink()
        : Text(book.author,
            textAlign: align,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textScaler: TextScaler.noScaling,
            style: TextStyle(fontSize: (wide / (book.author.length * .6)).clamp(w * .05, w * .066), height: 1.2, fontWeight: FontWeight.w500, color: color));

    final pad = EdgeInsets.fromLTRB(w * .17, w * .12, w * .09, w * .11);
    final body = switch (cloth.face) {
      _Face.sun => Padding(
          padding: pad,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            name(w * .74, .135, ink, lines: 4),
            SizedBox(height: w * .06),
            Expanded(child: SizedBox(width: double.infinity, child: CustomPaint(painter: _Dots(ink, sun: true, step: w * .042)))),
            SizedBox(height: w * .06),
            author(w * .74, ink.withValues(alpha: .8)),
          ]),
        ),
      _Face.tide => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: CustomPaint(painter: _Dots(ink, sun: false, step: w * .045))),
          Padding(
            padding: EdgeInsets.fromLTRB(w * .17, w * .07, w * .09, w * .11),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              name(w * .74, .14, ink, lines: 4),
              SizedBox(height: w * .05),
              author(w * .74, ink.withValues(alpha: .8)),
            ]),
          ),
        ]),
      _Face.plate => Padding(
          padding: EdgeInsets.fromLTRB(w * .19, h * .15, w * .11, 0),
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(minHeight: h * .34, maxHeight: h * .62),
              padding: EdgeInsets.all(w * .022),
              color: const Color(0xFFEDE5D3),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: w * .05, vertical: w * .06),
                decoration: BoxDecoration(border: Border.all(color: cloth.base.withValues(alpha: .55), width: max(.5, w * .006))),
                child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Flexible(child: name(w * .53, .105, const Color(0xFF2A241B), align: TextAlign.center, lines: 5)),
                  if (!tiny && book.author.isNotEmpty) ...[SizedBox(height: w * .04), author(w * .53, const Color(0xFF6B604F), align: TextAlign.center)],
                ]),
              ),
            ),
          ),
        ),
      _Face.frame => Padding(
          padding: EdgeInsets.fromLTRB(w * .165, w * .075, w * .075, w * .075),
          child: Container(
            padding: EdgeInsets.all(w * .018),
            decoration: BoxDecoration(border: Border.all(color: ink.withValues(alpha: .8), width: max(.6, w * .01))),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: w * .05, vertical: w * .07),
              decoration: BoxDecoration(border: Border.all(color: ink.withValues(alpha: .45), width: max(.4, w * .005))),
              child: Column(children: [
                Expanded(child: Center(child: name(w * .58, .12, ink, align: TextAlign.center))),
                Transform.rotate(angle: pi / 4, child: Container(width: w * .035, height: w * .035, color: ink.withValues(alpha: .8))),
                SizedBox(height: w * .06),
                SizedBox(width: double.infinity, child: author(w * .58, ink.withValues(alpha: .8), align: TextAlign.center)),
              ]),
            ),
          ),
        ),
    };
    return CustomPaint(painter: _Weave(cloth.base, cloth.seed), child: body);
  }
}

class _Weave extends CustomPainter {
  const _Weave(this.base, this.seed);
  final Color base;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    if (size.width < 70) return;
    final rnd = Random(seed);
    final dark = Paint()..strokeWidth = .6;
    for (var x = 0.0; x < size.width; x += 1.6) {
      dark.color = Colors.black.withValues(alpha: .03 + rnd.nextDouble() * .07);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), dark);
    }
    for (var y = 0.0; y < size.height; y += 1.6) {
      dark.color = Colors.white.withValues(alpha: .01 + rnd.nextDouble() * .04);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), dark);
    }
  }

  @override
  bool shouldRepaint(_Weave old) => old.base != base || old.seed != seed;
}

class _Dots extends CustomPainter {
  const _Dots(this.ink, {required this.sun, required this.step});
  final Color ink;
  final bool sun;
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    if (step < 1 || size.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    final p = Paint()..color = ink.withValues(alpha: .88);
    final rad = min(size.width, size.height) / 2;
    final c = Offset(size.width - rad, size.height - rad);
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        double v;
        if (sun) {
          final d = (Offset(x, y) - c).distance / rad;
          v = d > 1 ? 0 : .35 + .65 * ((y - c.dy) / rad * .5 + .5);
        } else {
          final wave = sin(x / size.width * 5 + .6) * .09;
          v = 1 - y / size.height * 1.12 + wave;
        }
        if (v <= .06) continue;
        canvas.drawCircle(Offset(x, y), step * .46 * sqrt(v.clamp(0, 1)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.ink != ink || old.sun != sun || old.step != step;
}
