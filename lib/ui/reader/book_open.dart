import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart' show haptic;
import '../kit.dart';
import '../library/book_art.dart';
import '../library/book_intake.dart';
import 'book_files.dart';
import 'reader_page.dart';
import 'reader_skin.dart';

/// Abre el libro por donde ibas. Si su archivo ya no está, deja elegirlo otra vez.
Future<void> readBook(BuildContext context, Book b) async {
  var path = BookFiles.locate(b);
  if (path == null) {
    final again = await showSqDialog<bool>(
      context,
      width: 400,
      builder: (ctx) => SqAlert(
        title: tr('I can\'t find its file', 'No encuentro su archivo'),
        actions: dialogActions(ctx, ok: tr('Choose the file', 'Elegir archivo'), onOk: () => Navigator.pop(ctx, true)),
        child: Text(tr('“${b.fileName}” has moved or been deleted. Choose it again and you\'ll go on from where you were.', '«${b.fileName}» se ha movido o borrado. Elígelo otra vez y sigues por donde ibas.'), style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, height: 1.45)),
      ),
    );
    if (again != true || !context.mounted || !await giveFile(context, b) || !context.mounted) return;
    path = BookFiles.locate(b);
    if (path == null) return;
  }
  haptic();
  if (!context.mounted) return;
  final skin = ReaderPrefs.load().skin;
  await Navigator.of(context, rootNavigator: true).push<void>(BookRoute(book: b, page: ReaderPage(book: b, path: path), paper: skin.page));
}

class BookRoute extends PageRoute<void> {
  BookRoute({required this.book, required this.page, required this.paper});
  final Book book;
  final Widget page;
  final Color paper;

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => reduceMotion ? Mo.base : const Duration(milliseconds: 980);
  @override
  Duration get reverseTransitionDuration => reduceMotion ? Mo.base : const Duration(milliseconds: 660);
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => false;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => page;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => reduceMotion ? FadeTransition(opacity: animation, child: child) : BookFlight(book: book, animation: animation, paper: paper, child: child);
}

/// El libro sale de su sitio, se pone de frente, abre la tapa y su página crece hasta ser la pantalla.
class BookFlight extends StatefulWidget {
  const BookFlight({super.key, required this.book, required this.animation, required this.paper, required this.child});
  final Book book;
  final Animation<double> animation;
  final Color paper;
  final Widget child;

  @override
  State<BookFlight> createState() => _BookFlightState();
}

class _BookFlightState extends State<BookFlight> {
  static const _face = .36;
  BookPose? _from;
  Size _size = Size.zero;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_status);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _size = MediaQuery.sizeOf(context);
  }

  void _take() {
    _from = BookCover.poseOf(widget.book.id, _size);
    if (_from == null) return;
    // Se avisa cuando ya se está montando el árbol: al hueco le toca en el fotograma siguiente.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.animation.isCompleted) BookCover.flying.value = widget.book.id;
    });
  }

  void _status(AnimationStatus s) {
    if (s == AnimationStatus.completed || s == AnimationStatus.dismissed) BookCover.flying.value = null;
    if (s != AnimationStatus.reverse) return;
    _from = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(_take) : null);
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_status);
    if (BookCover.flying.value == widget.book.id) WidgetsBinding.instance.addPostFrameCallback((_) => BookCover.flying.value = null);
    super.dispose();
  }

  static double _span(double t, double a, double z) => ((t - a) / (z - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: widget.animation,
        child: widget.child,
        builder: (context, child) {
          final t = widget.animation.value;
          // El primer fotograma de una ruta va fuera de escena y ya acabado: se espera al de verdad.
          if (!_asked && t < 1) {
            _asked = true;
            _take();
          }
          final from = _from;
          final full = Offset.zero & _size;
          if (t >= 1 || from == null) {
            final k = Mo.settle.transform(t);
            return _stage([
              _page(child!, Matrix4.identity()..scaleByDouble(.94 + .06 * k, .94 + .06 * k, 1, 1), _size, 1, k, align: Alignment.center),
            ]);
          }
          final near = Mo.move.transform(_span(t, 0, _face));
          final grow = Mo.move.transform(_span(t, _face - .02, .96));
          final ratio = from.shape.ratio;
          final big = min(_size.height * .74, _size.width * .8 / ratio);
          final scale = from.scale + (big - from.scale) * near;
          final arc = Offset(0, -_size.height * .03 * sin(near * pi));
          final origin = Offset.lerp(from.origin, full.center, near)! + arc;
          final shape = BookShape(ratio: ratio, depth: from.shape.depth, turn: from.shape.turn * (1 - near));
          final flat = near >= 1;
          final front = Rect.fromCenter(center: origin, width: ratio * scale, height: scale);
          final rect = flat ? Rect.lerp(front, full, grow)! : front;
          final hinge = flat ? rect.height : scale;
          final at = flat ? Offset(rect.left + ratio * hinge / 2, rect.center.dy) : origin;
          final open = Mo.move.transform(_span(t, _face * .72, .9));
          Matrix4 leaf(double swing) => shape.leaf(hinge, at, swing: swing);
          Widget sheet(int i) {
            final swing = 2.9 * Mo.move.transform(_span(t, _face * .8 + i * .055, .93));
            return _leaf(ValueKey(i), leaf(swing), Size(ratio * hinge * .985, hinge), ColoredBox(color: Color.lerp(widget.paper, Colors.black, .06 + .2 * sin(swing).abs())!), hide: swing <= .01);
          }

          final swing = 2.95 * open;
          return _stage([
            Positioned.fill(key: const ValueKey('dim'), child: IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: .55 * _span(t, 0, .4))))),
            if (grow < .5) Positioned.fill(key: const ValueKey('body'), child: CustomPaint(painter: BookBody(shape, scale, origin, from.tone, mark: from.mark, earth: 1 - near, drop: 1 - _span(t, _face * .7, _face * 1.5)))),
            _page(child!, flat ? Matrix4.translationValues(rect.left, rect.top, 0) : leaf(0), rect.size, hinge, _span(t, _face * 1.12, .66)),
            for (final i in const [2, 1, 0]) sheet(i),
            _leaf(
              const ValueKey('cover'),
              leaf(swing),
              Size(ratio * hinge, hinge),
              swing < pi / 2
                  ? FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox(
                        width: ratio * from.scale,
                        height: from.scale,
                        child: Material(type: MaterialType.transparency, child: CustomPaint(foregroundPainter: BookLight(printed: from.printed), child: from.face)),
                      ),
                    )
                  : DecoratedBox(
                      decoration: BoxDecoration(gradient: LinearGradient(colors: [Color.lerp(from.tone, Colors.black, .55)!, Color.lerp(from.tone, Colors.black, .3)!])),
                      child: Padding(padding: EdgeInsets.all(hinge * .018), child: ColoredBox(color: Color.lerp(widget.paper, Colors.black, .22)!)),
                    ),
            ),
          ]);
        },
      );

  Widget _stage(List<Widget> kids) => Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: kids);

  Widget _page(Widget child, Matrix4 m, Size size, double tall, double ink, {Alignment align = Alignment.topLeft}) {
    final k = max(size.width / _size.width, size.height / _size.height);
    return Positioned(
      key: const ValueKey('page'),
      left: 0,
      top: 0,
      width: size.width,
      height: size.height,
      child: Transform(
        transform: m,
        alignment: align,
        child: ClipRect(
          child: ColoredBox(
            color: ink >= 1 ? Colors.transparent : widget.paper.withValues(alpha: _from == null ? 0 : 1),
            child: Opacity(
              opacity: ink,
              child: OverflowBox(
                minWidth: _size.width,
                maxWidth: _size.width,
                minHeight: _size.height,
                maxHeight: _size.height,
                child: Transform.scale(scale: k, child: RepaintBoundary(child: child)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _leaf(Key key, Matrix4 m, Size size, Widget child, {bool hide = false}) => Positioned(
        key: key,
        left: 0,
        top: 0,
        width: size.width,
        height: size.height,
        child: IgnorePointer(child: hide ? null : Transform(transform: m, child: child)),
      );
}
