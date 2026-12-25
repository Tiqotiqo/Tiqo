import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart' show haptic;
import '../kit.dart';
import '../library/book_art.dart';
import '../library/book_intake.dart';
import 'blank_book.dart';
import 'book_files.dart';
import 'book_scene.dart';
import 'paper.dart';
import 'reader_page.dart';
import 'reader_skin.dart';

Future<void> readBook(BuildContext context, Book b) async {
  var path = BookFiles.locate(b);
  if (path == null) {
    final again = await showSqDialog<bool>(
      context,
      width: 400,
      builder: (ctx) => SqAlert(
        title: tr('I can\'t find its file', 'No encuentro su archivo'),
        actions: dialogActions(ctx, ok: tr('Choose the file', 'Elegir archivo'), onOk: () => Navigator.pop(ctx, true)),
        child: Text(tr('“${b.fileName}” has moved or been deleted. Choose it again and you\'ll go on from where you were.', '«${b.fileName}» se ha movido o borrado. Elígelo otra vez y sigues por donde ibas.'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, height: 1.45)),
      ),
    );
    if (again != true || !context.mounted || !await giveFile(context, b) || !context.mounted) return;
    path = BookFiles.locate(b);
    if (path == null) return;
  }
  haptic();
  PaperStock.load();
  if (!context.mounted) return;
  await Navigator.of(context, rootNavigator: true).push<void>(BookRoute(book: b, page: ReaderPage(book: b, path: path)));
}

Future<void> openBlank(BuildContext context, Book b) {
  haptic();
  PaperStock.load();
  return Navigator.of(context, rootNavigator: true).push<void>(BookRoute(book: b, page: BlankBook(book: b)));
}

class BookRoute extends PageRoute<void> {
  BookRoute({required this.book, required this.page});
  final Book book;
  final Widget page;

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => reduceMotion ? Mo.base : const Duration(milliseconds: 1240);
  @override
  Duration get reverseTransitionDuration => reduceMotion ? Mo.base : const Duration(milliseconds: 860);
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => false;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => page;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => reduceMotion ? FadeTransition(opacity: animation, child: child) : BookFlight(book: book, animation: animation, sheet: page is BlankBook ? page as BlankBook : null, child: child);
}

class BookFlight extends StatefulWidget {
  const BookFlight({super.key, required this.book, required this.animation, required this.child, this.sheet});

  final BlankBook? sheet;
  final Book book;
  final Animation<double> animation;
  final Widget child;

  @override
  State<BookFlight> createState() => _BookFlightState();
}

class _BookFlightState extends State<BookFlight> {
  final _once = SnapshotController(allowSnapshotting: true);
  BookPose? _from;
  late ReaderPrefs _prefs = _its;
  ReaderPrefs get _its => _blank ? ReaderPrefs.load() : ReaderPrefs.of(widget.book);
  late double _read = _part;
  ui.Image? _sharp;
  Size _size = Size.zero;
  bool _asked = false;

  double get _part {
    final b = widget.book;
    return b.status == BookStatus.finished && b.place.isEmpty ? 0 : b.progress.clamp(0, 1).toDouble();
  }

  bool get _blank => widget.sheet != null && !widget.sheet!.reading.value;
  bool get _two => _prefs.opensInTwo(_size) && (_blank || !widget.book.bySheet || (_from?.shape.ratio ?? .7) < 1);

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
    _prefs = _its;
    _read = _part;
    if (_from == null) return;
    _sharpen(_from!);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.animation.isCompleted) BookCover.flying.value = widget.book.id;
    });
  }

  Future<void> _sharpen(BookPose p) async {
    final raw = p.image;
    if (raw == null || _sharp != null) return;
    try {
      final tall = (BookScene.tallIn(_size, p.shape.ratio) * MediaQuery.devicePixelRatioOf(context)).round();
      final buf = await ui.ImmutableBuffer.fromUint8List(raw);
      final d = await ui.ImageDescriptor.encoded(buf);
      final codec = await d.instantiateCodec(targetHeight: min(tall, d.height));
      final im = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) return im.dispose();
      setState(() => _sharp = im);
      _once.clear();
    } catch (_) {}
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
    _once.dispose();
    _sharp?.dispose();
    if (BookCover.flying.value == widget.book.id) WidgetsBinding.instance.addPostFrameCallback((_) => BookCover.flying.value = null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([widget.animation, PaperStock.ready]),
        child: widget.child,
        builder: (context, child) {
          final t = widget.animation.value;
          if (!_asked && t < 1) {
            _asked = true;
            _take();
          }
          final from = _from;
          if (t >= 1 || from == null) {
            final k = Mo.settle.transform(t);
            return _stage([_page(child!, t >= 1 ? Matrix4.identity() : (Matrix4.identity()..scaleByDouble(.94 + .06 * k, .94 + .06 * k, 1, 1)), Offset.zero & _size, fade: k, align: Alignment.center)]);
          }
          final s = BookScene(t: t, from: from, screen: _size, two: _two, read: _read, skin: _prefs.skin, blank: _blank);
          final big = BookScene.tallIn(_size, from.shape.ratio), wide = from.shape.ratio * big;
          return _stage([
            Positioned.fill(key: const ValueKey('under'), child: IgnorePointer(child: CustomPaint(painter: SceneUnder(s)))),
            _page(child!, s.sheet, s.window),
            Positioned.fill(key: const ValueKey('over'), child: IgnorePointer(child: CustomPaint(painter: SceneOver(s)))),
            Positioned(
              key: const ValueKey('cover'),
              left: 0,
              top: 0,
              width: wide,
              height: big,
              child: IgnorePointer(
                child: Offstage(
                  offstage: s.cover >= pi / 2 - .01,
                  child: Transform(
                    transform: s.front..scaleByDouble(s.tall / big, s.tall / big, 1, 1),
                    child: CustomPaint(
                      foregroundPainter: CoverSheen(s.cover),
                      child: SnapshotWidget(
                        controller: _once,
                        mode: SnapshotMode.permissive,
                        child: ClipRRect(
                          borderRadius: BorderRadius.horizontal(left: Radius.circular(wide * .01), right: Radius.circular(wide * .018 + .5)),
                          child: CustomPaint(
                            foregroundPainter: BookLight(printed: from.printed),
                            child: _sharp != null
                                ? RawImage(image: _sharp, fit: BoxFit.cover)
                                : FittedBox(fit: BoxFit.fill, child: SizedBox(width: from.shape.ratio * from.scale, height: from.scale, child: Material(type: MaterialType.transparency, child: from.face))),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        },
      );

  Widget _stage(List<Widget> kids) => Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: kids);

  Widget _page(Widget child, Matrix4 m, Rect window, {double fade = 1, Alignment? align}) => Positioned.fill(
        key: const ValueKey('page'),
        child: Transform(
          transform: m,
          alignment: align,
          child: ClipRect(
            clipper: _Window(window),
            child: Opacity(opacity: fade, child: RepaintBoundary(child: child)),
          ),
        ),
      );
}

class _Window extends CustomClipper<Rect> {
  const _Window(this.r);
  final Rect r;

  @override
  Rect getClip(Size size) => r;

  @override
  bool shouldReclip(_Window old) => old.r != r;
}
