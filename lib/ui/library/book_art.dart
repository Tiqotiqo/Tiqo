import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../ascii/ascii_field.dart' show AsciiMotion;
import 'cover_paint.dart';

const bookTurn = .46;
const _camera = 4.4;
const _eye = .5;
const _board = .013;
const _lip = .016;

class BookShape {
  BookShape({required this.ratio, required this.depth, this.turn = bookTurn});

  factory BookShape.of(Book b, double ratio, {double turn = bookTurn}) => BookShape(ratio: ratio, turn: turn, depth: b.pages <= 0 ? .13 : (.055 + b.pages * .00021).clamp(.07, .25));

  final double ratio;
  final double depth;
  final double turn;

  late final _c = cos(turn), _s = sin(turn);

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

  Matrix4 front(double scale, Offset origin) => leaf(scale, origin);

  Matrix4 leaf(double scale, Offset origin, {double swing = 0}) {
    final cs = cos(swing), sn = sin(swing);
    final w0 = 1 + _s * ratio / 2 / _camera, w1 = -(cs * _s + sn * _c) / _camera / scale;
    return Matrix4.identity()
      ..setEntry(0, 0, cs * _c - sn * _s + origin.dx * w1)
      ..setEntry(0, 3, -scale * _c * ratio / 2 + origin.dx * w0)
      ..setEntry(1, 0, origin.dy * w1)
      ..setEntry(1, 3, -scale * _eye + origin.dy * w0)
      ..setEntry(3, 0, w1)
      ..setEntry(3, 3, w0);
  }
}

typedef BookPose = ({Offset origin, double scale, BookShape shape, Color tone, Widget face, bool printed, double? mark, Uint8List? image});

class BookCover extends StatefulWidget {
  const BookCover({super.key, required this.book, this.preview, this.image, this.align = Alignment.bottomCenter, this.loading = false, this.bare = false});

  static final coming = <String>{};

  static final flying = ValueNotifier<String?>(null);

  static BookPose? poseOf(String id, Size screen) {
    BookPose? best;
    for (final s in _BookCoverState._alive) {
      if (s.widget.book.id != id || s.widget.bare || s.widget.preview != null || !s.mounted || !TickerMode.getValuesNotifier(s.context).value.enabled) continue;
      final box = s.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final p = s._pose;
      if (p == null) continue;
      final at = (origin: box.localToGlobal(p.origin), scale: p.scale, shape: p.shape, tone: p.tone, face: p.face, printed: p.printed, mark: p.mark, image: p.image);
      if (!(Offset.zero & screen).contains(at.origin)) continue;
      if (best == null || at.scale > best.scale) best = at;
    }
    return best;
  }

  final Book book;
  final String? preview;
  final Uint8List? image;
  final Alignment align;
  final bool loading;

  final bool bare;

  @override
  State<BookCover> createState() => _BookCoverState();
}

class _BookCoverState extends State<BookCover> {
  static final _alive = <_BookCoverState>{};
  BookPose? _pose;
  bool _live = false;

  @override
  void initState() {
    super.initState();
    _alive.add(this);
  }

  @override
  void dispose() {
    _alive.remove(this);
    super.dispose();
  }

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
    final raw = widget.bare ? null : widget.preview ?? Vault.instance.blob(book.coverKey);
    final img = widget.image ?? _bytes(widget.preview != null ? 'preview' : book.coverKey, raw);
    final waiting = img == null && (widget.loading || BookCover.coming.contains(book.id));
    _live |= waiting;
    final cloth = _Cloth.of(book);
    var ratio = cloth.ratio;
    var tone = waiting ? C.s6 : cloth.base;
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
        label: [book.title.isEmpty ? tr('Untitled', 'Sin título') : book.title, if (waiting) tr('cover on its way', 'la portada está llegando')].join(', '),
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
          Widget face = img != null
              ? Image.memory(
                  img,
                  key: ValueKey(_keyOf(img)),
                  fit: BoxFit.cover,
                  width: w,
                  height: s,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  cacheHeight: max(64, ((s * MediaQuery.devicePixelRatioOf(context) * 1.2) / 64).ceil() * 64),
                  errorBuilder: (_, _, _) => _ClothFace(book: book, cloth: cloth, w: w, h: s),
                )
              : waiting
                  ? _ComingFace(key: const ValueKey('coming'), step: max(4, w / 13))
                  : _ClothFace(key: const ValueKey('cloth'), book: book, cloth: cloth, w: w, h: s);
          if (_live) face = AnimatedSwitcher(duration: Mo.panel, switchInCurve: Mo.enter, layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [...old, ?now]), child: face);
          final mark = book.status == BookStatus.reading && book.page > 0 ? book.progress : null;
          _pose = (origin: origin, scale: s, shape: shape, tone: tone, face: face, printed: img != null, mark: mark, image: img);
          return SizedBox.fromSize(
            size: box,
            child: ValueListenableBuilder(
              valueListenable: BookCover.flying,
              builder: (_, id, child) => Visibility.maintain(visible: id != book.id, child: child!),
              child: CustomPaint(
              painter: BookBody(shape, s, origin, tone, mark: mark),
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
                        foregroundPainter: BookLight(printed: img != null),
                        child: face,
                      ),
                    ),
                  ),
                ),
              ]),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class BookBody extends CustomPainter {
  BookBody(this.shape, this.s, this.o, this.tone, {this.mark, this.earth = 1, this.drop = 1});
  final BookShape shape;
  final double s;
  final Offset o;
  final Color tone;
  final double? mark;
  final double earth;

  final double drop;

  static const _paper = Color(0xFFE7E0D1);
  static const _paperShade = Color(0xFF8F8775);
  static const _shade = Color(0xFF33271C);

  Offset _p(double x, double y, double z) => shape.at(x, y, z) * s + o;

  Path _side(double x, double y0, double y1, double z0, double z1) => Path()..addPolygon([_p(x, y0, z0), _p(x, y0, z1), _p(x, y1, z1), _p(x, y1, z0)], true);

  @override
  void paint(Canvas canvas, Size size) {
    final r = shape.ratio, d = shape.depth;
    final blur = s * .022;
    final ground = Path()..addPolygon([_p(0, .985, 0), _p(r, .985, 0), _p(r + .05, .985, -d), _p(r + .05, 1.0, -d), _p(r, 1.02, 0), _p(0, 1.02, 0)], true);
    final soft = C.light;
    canvas.drawPath(ground, Paint()..color = (soft ? _shade : Colors.black).withValues(alpha: (soft ? .5 : .7) * earth)..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
    final cast = Path()..addPolygon([_p(r, .06, -d), _p(r + .07, .12, -d), _p(r + .09, 1, -d), _p(r, 1, -d)], true);
    canvas.drawPath(cast, Paint()..color = (soft ? _shade : Colors.black).withValues(alpha: (soft ? .2 : .34) * earth)..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * 1.4));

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
    if (mark case final m? when drop > .02) _ribbon(canvas, m);
    canvas.drawPath(_side(r, 0, 1, -_board, 0), Paint()..color = lit);
  }

  Color get _silk {
    final h = HSLColor.fromColor(tone);
    if (h.saturation < .16 || h.lightness > .64) return const Color(0xFFB4394B);
    return h.withSaturation((h.saturation * 1.25).clamp(.42, .78)).withLightness((h.lightness + .2).clamp(.44, .62)).toColor();
  }

  void _ribbon(Canvas canvas, double m) {
    final r = shape.ratio, z = -shape.depth * .42;
    final x = r * (.24 + .58 * m.clamp(0, 1)), w = max(.04, 2.8 / s), top = .97, end = .97 + .155 * drop, cut = w * .62, sway = w * .32;
    Offset p(double x, double y) => _p(x, y, z);
    Path strip(double dx, double dy) {
      final a = p(x + dx, top), b = p(x + w + dx, top), c = p(x + w + sway + dx, end + dy), v = p(x + w / 2 + sway + dx, end - cut + dy), d = p(x + sway + dx, end + dy);
      final m1 = p(x + w - sway * .7 + dx, (top + end) / 2), m2 = p(x - sway * .7 + dx, (top + end) / 2);
      return Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..quadraticBezierTo(m1.dx, m1.dy, c.dx, c.dy)
        ..lineTo(v.dx, v.dy)
        ..lineTo(d.dx, d.dy)
        ..quadraticBezierTo(m2.dx, m2.dy, a.dx, a.dy)
        ..close();
    }

    final silk = _silk;
    canvas.drawPath(strip(w * .28, w * .14), Paint()..color = Colors.black.withValues(alpha: .5)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * .007));
    final shape0 = strip(0, 0);
    canvas.drawPath(shape0, Paint()..shader = ui.Gradient.linear(p(x, 1), p(x + w + sway, 1), [Color.lerp(silk, Colors.black, .22)!, Color.lerp(silk, Colors.white, .2)!, silk, Color.lerp(silk, Colors.black, .26)!], const [0, .34, .62, 1]));
    canvas.drawPath(shape0, Paint()..shader = ui.Gradient.linear(p(x, .995), p(x, end), const [Color(0x99000000), Color(0x00000000), Color(0x00000000), Color(0x26000000)], const [0, .3, .75, 1]));
  }

  @override
  bool shouldRepaint(BookBody old) => old.s != s || old.o != o || old.tone != tone || old.mark != mark || old.earth != earth || old.drop != drop || old.shape.turn != shape.turn || old.shape.ratio != shape.ratio || old.shape.depth != shape.depth;
}

class BookLight extends CustomPainter {
  const BookLight({required this.printed});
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
  bool shouldRepaint(BookLight old) => old.printed != printed;
}

enum _Face { sky, plate, foot, frame }

class _Cloth {
  const _Cloth(this.base, this.foil, this.face, this.ratio, this.seed);
  final Color base;
  final Color foil;
  final _Face face;
  final double ratio;
  final int seed;

  CoverScene get scene => CoverScene.values[(seed ~/ 53) % CoverScene.values.length];
  bool get _paleCloth => base.computeLuminance() > foil.computeLuminance();
  Color get deep => _paleCloth ? const Color(0xFF4B5A5E) : base;
  Color get pale => _paleCloth ? base : foil;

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

Color bookPigment(Book b, {required bool dark}) {
  final c = _Cloth.of(b), h = HSLColor.fromColor(c._paleCloth ? const Color(0xFF4B6A72) : c.base);
  return h.withSaturation(h.saturation.clamp(.18, .34)).withLightness(dark ? .58 : .42).toColor();
}

class BookPlate extends StatelessWidget {
  const BookPlate(this.book, {super.key, this.wide = 1.35});
  final Book book;
  final double wide;

  @override
  Widget build(BuildContext context) {
    final img = _BookCoverState._bytes(book.coverKey, Vault.instance.blob(book.coverKey)), cloth = _Cloth.of(book);
    final paint = AspectRatio(
      aspectRatio: wide,
      child: LayoutBuilder(builder: (_, c) => RepaintBoundary(child: CustomPaint(painter: CoverPainting(scene: cloth.scene, deep: cloth.deep, pale: cloth.pale, seed: cloth.seed, unit: min(c.maxWidth, c.maxHeight) * .9), size: Size.infinite))),
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: img == null || img.isEmpty ? paint : Image.memory(img, fit: BoxFit.contain, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => paint),
      ),
    );
  }
}

class _ComingFace extends StatefulWidget {
  const _ComingFace({super.key, required this.step});
  final double step;

  @override
  State<_ComingFace> createState() => _ComingFaceState();
}

class _ComingFaceState extends State<_ComingFace> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    if (!AppState.instance.reduceMotion && AsciiMotion.enabled) _t.repeat();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Wave(_t, widget.step));
}

class _Wave extends CustomPainter {
  _Wave(this.t, this.step) : super(repaint: t);
  final Animation<double> t;
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = C.s5);
    canvas.clipRect(Offset.zero & size);
    final p = Paint();
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        final v = pow(.5 + .5 * sin((x / size.width + y / size.height * 1.3) * 3.6 - t.value * 2 * pi), 3).toDouble();
        p.color = C.text2.withValues(alpha: .14 + .62 * v);
        canvas.drawCircle(Offset(x, y), step * (.1 + .26 * v), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Wave old) => old.step != step;
}

class _ClothFace extends StatelessWidget {
  const _ClothFace({super.key, required this.book, required this.cloth, required this.w, required this.h});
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

    final painting = CustomPaint(painter: CoverPainting(scene: cloth.scene, deep: cloth.deep, pale: cloth.pale, seed: cloth.seed, unit: w));
    final body = switch (cloth.face) {
      _Face.sky => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(w * .17, w * .12, w * .09, w * .08),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              name(w * .74, .135, ink, lines: 4),
              if (!tiny && book.author.isNotEmpty) SizedBox(height: w * .04),
              author(w * .74, ink.withValues(alpha: .8)),
            ]),
          ),
          Expanded(child: painting),
        ]),
      _Face.foot => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: painting),
          Padding(
            padding: EdgeInsets.fromLTRB(w * .17, w * .08, w * .09, w * .11),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              name(w * .74, .14, ink, lines: 4),
              if (!tiny && book.author.isNotEmpty) SizedBox(height: w * .04),
              author(w * .74, ink.withValues(alpha: .8)),
            ]),
          ),
        ]),
      _Face.plate => Stack(fit: StackFit.expand, children: [
          painting,
          Padding(
          padding: EdgeInsets.fromLTRB(w * .19, h * .13, w * .11, 0),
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
        ]),
      _Face.frame => Padding(
          padding: EdgeInsets.fromLTRB(w * .165, w * .075, w * .075, w * .075),
          child: Container(
            padding: EdgeInsets.all(w * .018),
            decoration: BoxDecoration(border: Border.all(color: ink.withValues(alpha: .8), width: max(.6, w * .01))),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: w * .05, vertical: w * .07),
              decoration: BoxDecoration(border: Border.all(color: ink.withValues(alpha: .45), width: max(.4, w * .005))),
              child: Column(children: [
                Expanded(child: Center(child: name(w * .58, .12, ink, align: TextAlign.center, lines: 4))),
                SizedBox(height: w * .05),
                SizedBox(width: w * .44, height: w * .44, child: ClipOval(child: painting)),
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
