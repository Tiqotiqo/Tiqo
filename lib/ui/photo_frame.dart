import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/icons.dart';
import '../app/lang.dart';
import '../data/vault.dart';
import 'common.dart';
import 'kit.dart';

@immutable
class PhotoFrame {
  const PhotoFrame([this.x = 0, this.y = 0, this.zoom = 1]);
  final double x, y, zoom;

  static const center = PhotoFrame();
  static const closest = 4.0;

  bool get isCenter => x == 0 && y == 0 && zoom == 1;

  static String _mark(String photo) => '${photo.length}:${photo.substring(photo.length ~/ 2, min(photo.length, photo.length ~/ 2 + 24))}';

  static final _read = <String, (String, String, PhotoFrame)>{};

  static PhotoFrame of(String id) {
    final raw = Vault.instance.blob('frame:$id'), photo = Vault.instance.blob(id);
    if (raw == null || photo == null) return center;
    final old = _read[id];
    if (old != null && identical(old.$1, raw) && identical(old.$2, photo)) return old.$3;
    var f = center;
    try {
      final m = jsonDecode(raw) as Map;
      double n(String k, double lo, double hi, double or) => (m[k] as num?)?.toDouble().clamp(lo, hi) ?? or;
      if (m['of'] == _mark(photo)) f = PhotoFrame(n('x', -1, 1, 0), n('y', -1, 1, 0), n('z', 1, closest, 1));
    } catch (_) {}
    _read[id] = (raw, photo, f);
    return f;
  }

  static void save(String id, PhotoFrame f) {
    final photo = Vault.instance.blob(id), kept = 'frame:$id';
    if (photo == null || f.isCenter) {
      if (Vault.instance.blob(kept) != null) Vault.instance.setBlob(kept, null);
      return;
    }
    double r(double v) => (v * 10000).roundToDouble() / 10000;
    Vault.instance.setBlob(kept, jsonEncode({'x': r(f.x), 'y': r(f.y), 'z': r(f.zoom), 'of': _mark(photo)}));
  }

  Rect place(Size photo, Size box) {
    final k = max(box.width / photo.width, box.height / photo.height) * zoom;
    final w = photo.width * k, h = photo.height * k;
    return Rect.fromLTWH((box.width - w) * (1 + x) / 2, (box.height - h) * (1 + y) / 2, w, h);
  }

  static PhotoFrame _at(Offset corner, double zoom, Size photo, Size box) {
    final full = PhotoFrame(0, 0, zoom).place(photo, box).size;
    double side(double at, double from, double to) => to - from < .5 ? 0 : (2 * at / (from - to) - 1).clamp(-1.0, 1.0);
    return PhotoFrame(side(corner.dx, box.width, full.width), side(corner.dy, box.height, full.height), zoom);
  }

  PhotoFrame dragged(Offset by, Size photo, Size box) {
    final moved = _at(place(photo, box).topLeft + by, zoom, photo, box);
    final full = place(photo, box).size;
    return PhotoFrame(full.width - box.width < .5 ? x : moved.x, full.height - box.height < .5 ? y : moved.y, zoom);
  }

  PhotoFrame zoomed(double to, Offset focus, Size photo, Size box) {
    final z = to.clamp(1.0, closest), from = place(photo, box);
    return _at(focus - (focus - from.topLeft) * (z / zoom), z, photo, box);
  }

  static PhotoFrame lerp(PhotoFrame a, PhotoFrame b, double t) => PhotoFrame(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.zoom + (b.zoom - a.zoom) * t);

  @override
  bool operator ==(Object other) => other is PhotoFrame && other.x == x && other.y == y && other.zoom == zoom;
  @override
  int get hashCode => Object.hash(x, y, zoom);
}

final livePhotoFrame = ValueNotifier<(String, PhotoFrame)?>(null);

class FramedPhoto extends StatefulWidget {
  const FramedPhoto({super.key, required this.id, required this.image, this.frame, this.banner = false, this.radius = R.xl, this.meanwhile});
  final String id;
  final ImageProvider image;

  final Color? meanwhile;

  final PhotoFrame? frame;
  final bool banner;

  final double radius;

  static final _banners = <_FramedPhotoState>{};

  static _FramedPhotoState? _bannerOf(String id) {
    _FramedPhotoState? best;
    var area = 0.0;
    for (final s in _banners) {
      if (s.widget.id != id || !s.mounted) continue;
      final box = s.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) continue;
      if (!Visibility.of(s.context) || !TickerMode.valuesOf(s.context).enabled || ModalRoute.of(s.context)?.isCurrent == false) continue;
      if (box.size.width * box.size.height > area) {
        best = s;
        area = box.size.width * box.size.height;
      }
    }
    return best;
  }

  @override
  State<FramedPhoto> createState() => _FramedPhotoState();
}

class _FramedPhotoState extends State<FramedPhoto> {
  Rect? place(BuildContext root) {
    if (!mounted) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(box.getTransformTo(root.findRenderObject()), Offset.zero & box.size);
  }

  @override
  void initState() {
    super.initState();
    if (widget.banner) FramedPhoto._banners.add(this);
  }

  @override
  void didUpdateWidget(FramedPhoto old) {
    super.didUpdateWidget(old);
    widget.banner ? FramedPhoto._banners.add(this) : FramedPhoto._banners.remove(this);
  }

  @override
  void dispose() {
    FramedPhoto._banners.remove(this);
    super.dispose();
  }

  Widget _enter(BuildContext context, Widget child, int? frame, bool now) {
    final seen = now || frame != null, time = reduceMotion ? Duration.zero : Mo.fast;
    return Stack(fit: StackFit.expand, children: [
      AnimatedOpacity(opacity: seen ? 0 : 1, duration: time, curve: const Interval(.85, 1), child: ColoredBox(color: widget.meanwhile!)),
      AnimatedOpacity(opacity: seen ? 1 : 0, duration: time, child: child),
    ]);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: livePhotoFrame,
        builder: (_, live, _) {
          final f = live != null && live.$1 == widget.id ? live.$2 : widget.frame ?? PhotoFrame.of(widget.id);
          final at = Alignment(f.x, f.y);
          return ClipRect(
            child: Transform.scale(
              scale: f.zoom,
              alignment: at,
              child: Image(image: widget.image, fit: BoxFit.cover, alignment: at, width: double.infinity, height: double.infinity, gaplessPlayback: true, filterQuality: FilterQuality.medium, excludeFromSemantics: true, frameBuilder: widget.meanwhile == null ? null : _enter),
            ),
          );
        },
      );
}

Future<void> reframePhoto(BuildContext context, String id, {double height = 160}) async {
  final photo = Vault.instance.blob(id);
  if (photo == null) return;
  await placePhoto(context, id: id, image: MemoryImage(b64Bytes(photo)), from: PhotoFrame.of(id), height: height, onDone: (f) => PhotoFrame.save(id, f));
}

Future<void> placePhoto(BuildContext context, {required String id, required ImageProvider image, PhotoFrame from = PhotoFrame.center, double height = 160, required ValueChanged<PhotoFrame> onDone}) async {
  if (livePhotoFrame.value != null) return;
  final nav = Navigator.of(context, rootNavigator: true);
  await WidgetsBinding.instance.endOfFrame;
  if (!nav.mounted || livePhotoFrame.value != null) return;
  final banner = FramedPhoto._bannerOf(id);
  if (banner != null) {
    await Scrollable.ensureVisible(banner.context, duration: reduceMotion ? Duration.zero : Mo.slow, curve: Mo.move, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    if (!nav.mounted || livePhotoFrame.value != null) return;
  }
  final own = banner?.place(nav.context);
  livePhotoFrame.value = (id, from);
  final route = PageRouteBuilder<void>(
    opaque: false,
    transitionDuration: reduceMotion ? Duration.zero : Mo.slow,
    reverseTransitionDuration: reduceMotion ? Duration.zero : Mo.base,
    pageBuilder: (_, _, _) => _Placer(id: id, image: image, from: from, height: height, banner: banner, own: own, onDone: onDone),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  );
  unawaited(nav.push(route));
  await route.completed;
  livePhotoFrame.value = null;
}

class _Placer extends StatefulWidget {
  const _Placer({required this.id, required this.image, required this.from, required this.height, required this.banner, required this.own, required this.onDone});
  final Rect? own;
  final String id;
  final ImageProvider image;
  final PhotoFrame from;
  final double height;
  final _FramedPhotoState? banner;
  final ValueChanged<PhotoFrame> onDone;

  @override
  State<_Placer> createState() => _PlacerState();
}

class _PlacerState extends State<_Placer> with SingleTickerProviderStateMixin {
  late final _glide = AnimationController(vsync: this, duration: Mo.base)..addListener(_onGlide);
  final _focus = FocusNode(debugLabel: 'photo frame');
  late PhotoFrame _f = widget.from;
  PhotoFrame _a = PhotoFrame.center, _b = PhotoFrame.center;
  Size? _photo;
  Size _box = Size.zero;
  double _pinch = 1;
  bool _held = false, _over = false;
  ImageStream? _stream;
  late final _listener = ImageStreamListener((i, _) {
    if (mounted) setState(() => _photo = Size(i.image.width.toDouble(), i.image.height.toDouble()));
    i.dispose();
  }, onError: (_, _) {});
  Animation<double>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream ??= widget.image.resolve(createLocalImageConfiguration(context))..addListener(_listener);
    _route ??= ModalRoute.of(context)?.animation?..addStatusListener(_onRoute);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _route?.removeStatusListener(_onRoute);
    _glide.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onRoute(AnimationStatus s) {
    if (s == AnimationStatus.reverse && !_over) _glideTo(widget.from);
  }

  void _onGlide() => _set(PhotoFrame.lerp(_a, _b, Mo.settle.transform(_glide.value)));

  void _set(PhotoFrame f) {
    if (f == _f) return;
    setState(() => _f = f);
    livePhotoFrame.value = (widget.id, f);
  }

  void _glideTo(PhotoFrame f) {
    if (reduceMotion) return _set(f);
    _a = _f;
    _b = f;
    _glide.forward(from: 0);
  }

  void _drag(Offset by) {
    final p = _photo;
    if (p == null) return;
    _glide.stop();
    _set(_f.dragged(by, p, _box));
  }

  void _zoom(double to, [Offset? focus]) {
    final p = _photo;
    if (p == null) return;
    _glide.stop();
    _set(_f.zoomed(to, focus ?? _box.center(Offset.zero), p, _box));
  }

  void _accept() {
    if (_over) return;
    _over = true;
    _glide.stop();
    widget.onDone(_f);
    Navigator.pop(context);
  }

  void _cancel() {
    if (!_over && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      _cancel();
      return KeyEventResult.handled;
    }
    if (e.character == '+' || e.character == '=' || k == LogicalKeyboardKey.numpadAdd) {
      _zoom(_f.zoom * 1.1);
      return KeyEventResult.handled;
    }
    if (e.character == '-' || k == LogicalKeyboardKey.numpadSubtract) {
      _zoom(_f.zoom / 1.1);
      return KeyEventResult.handled;
    }
    if (e.character == '0') {
      _glideTo(PhotoFrame.center);
      return KeyEventResult.handled;
    }
    if (!node.hasPrimaryFocus) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      _accept();
      return KeyEventResult.handled;
    }
    final step = HardwareKeyboard.instance.isShiftPressed ? 40.0 : 10.0;
    final by = switch (k) {
      LogicalKeyboardKey.arrowUp => Offset(0, -step),
      LogicalKeyboardKey.arrowDown => Offset(0, step),
      LogicalKeyboardKey.arrowLeft => Offset(-step, 0),
      LogicalKeyboardKey.arrowRight => Offset(step, 0),
      _ => null,
    };
    if (by == null) return KeyEventResult.ignored;
    _drag(by);
    return KeyEventResult.handled;
  }

  late Rect? _own = widget.own;

  bool _asked = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final own = _own;
        if (!_asked) {
          _asked = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _asked = false;
            if (!mounted) return;
            final now = widget.banner?.place(Navigator.of(context).context);
            if (now != _own) setState(() => _own = now);
          });
        }
        final pad = MediaQuery.paddingOf(context);
        final w = min(760.0, c.maxWidth - Sp.lg * 2);
        final hole = own ?? Rect.fromLTWH((c.maxWidth - w) / 2, max(pad.top + Sp.lg, c.maxHeight * .32 - widget.height / 2), w, widget.height);
        _box = hole.size;
        const barH = 104.0, gap = Sp.md;
        final barW = min(460.0, c.maxWidth - Sp.md * 2);
        final below = hole.bottom + gap, floor = c.maxHeight - pad.bottom - gap - barH;
        final top = below <= floor ? below : (hole.top - gap - barH >= pad.top + gap ? hole.top - gap - barH : floor);
        final radius = own == null ? R.xl : widget.banner!.widget.radius;
        return Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _key,
          child: Stack(children: [
            Positioned.fill(child: AbsorbPointer(child: CustomPaint(painter: _DimPainter(hole, radius, Colors.black.withValues(alpha: C.light ? .34 : .58))))),
            Positioned.fromRect(
              rect: hole,
              child: Semantics(
                label: tr('Cover photo. Arrow keys move it, plus and minus zoom.', 'Foto de portada. Las flechas la mueven; más y menos la acercan y la alejan.'),
                child: MouseRegion(
                  cursor: _held ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                  child: Listener(
                    onPointerSignal: (e) {
                      if (e is PointerScrollEvent) _zoom(_f.zoom * exp(-e.scrollDelta.dy / 500), e.localPosition);
                    },
                    child: GestureDetector(
                      key: const ValueKey('photo-place'),
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onScaleStart: (_) {
                        _focus.requestFocus();
                        setState(() => _held = true);
                        _pinch = _f.zoom;
                      },
                      onScaleUpdate: (d) {
                        _drag(d.focalPointDelta);
                        if (d.scale != 1) _zoom(_pinch * d.scale, d.localFocalPoint);
                      },
                      onScaleEnd: (_) => setState(() => _held = false),
                      child: own != null ? const SizedBox.expand() : ClipRRect(borderRadius: BorderRadius.circular(R.xl), child: FramedPhoto(id: widget.id, image: widget.image, frame: _f)),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: (hole.center.dx - barW / 2).clamp(Sp.md, max(Sp.md, c.maxWidth - barW - Sp.md)),
              top: top,
              width: barW,
              child: _bar(),
            ),
          ]),
        );
      });

  Widget _bar() => Material(
        type: MaterialType.transparency,
        child: Container(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.sm, Sp.sm),
          decoration: sqBox(color: C.s5, r: R.xl, border: C.line, shadow: Sh.modal),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 40,
              child: Row(children: [
                Expanded(child: Text(tr('Drag to place it', 'Arrastra para colocarla'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted))),
                const SizedBox(width: Sp.sm),
                Btn(tr('Cancel', 'Cancelar'), ghost: true, onTap: _cancel),
                const SizedBox(width: Sp.xs),
                Btn(tr('Done', 'Listo'), primary: true, onTap: _accept),
              ]),
            ),
            const SizedBox(height: Sp.xs),
            SizedBox(
              height: 40,
              child: Row(children: [
                IconBtn(Ic.minus, tip: tr('Zoom out', 'Alejar'), onTap: _f.zoom <= 1 ? null : () => _zoom(_f.zoom / 1.15)),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(overlayShape: SliderComponentShape.noOverlay, showValueIndicator: ShowValueIndicator.never),
                    child: Slider(
                      value: (log(_f.zoom) / log(PhotoFrame.closest)).clamp(0, 1),
                      semanticFormatterCallback: (_) => '${(_f.zoom * 100).round()} %',
                      onChanged: _photo == null ? null : (v) => _zoom(pow(PhotoFrame.closest, v).toDouble()),
                    ),
                  ),
                ),
                IconBtn(Ic.plus, tip: tr('Zoom in', 'Acercar'), onTap: _f.zoom >= PhotoFrame.closest ? null : () => _zoom(_f.zoom * 1.15)),
                const SizedBox(width: Sp.xs),
                IconBtn(Ic.rotateCcw, iconSize: 16, tip: tr('Reset', 'Restablecer'), onTap: _f.isCenter ? null : () => _glideTo(PhotoFrame.center)),
              ]),
            ),
          ]),
        ),
      );
}

class _DimPainter extends CustomPainter {
  const _DimPainter(this.hole, this.r, this.color);
  final Rect hole;
  final double r;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRRect(RRect.fromRectAndRadius(hole, Radius.circular(r))),
        Paint()..color = color,
      );

  @override
  bool shouldRepaint(_DimPainter o) => o.hole != hole || o.r != r || o.color != color;
}
