import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/veil_map.dart';
import 'kit.dart';
import 'photo_frame.dart';

const _dark = .34, _light = .68;

class VeiledPhoto extends StatefulWidget {
  const VeiledPhoto({super.key, required this.id, required this.image, required this.text, required this.child, this.radius = R.xl});
  final String id;
  final ImageProvider image;

  final Rect Function(Size box) text;

  final Widget Function(bool darkInk) child;
  final double radius;

  @override
  State<VeiledPhoto> createState() => _VeiledPhotoState();
}

class _VeiledPhotoState extends State<VeiledPhoto> {
  static final _seen = <ImageProvider, (VeilMap, Size)>{};

  ImageStream? _stream;
  (VeilMap, Size)? _map;
  bool _waited = false;
  bool? _ink;
  final _veils = <bool, (Object, HeaderVeil)>{};

  HeaderVeil _veil(VeilMap map, Rect at, Size box, Rect text, bool light) {
    final key = (map, at, box, text);
    final old = _veils[light];
    if (old != null && old.$1 == key) return old.$2;
    final v = HeaderVeil.of(map, at, box, text, light: light);
    _veils[light] = (key, v);
    return v;
  }

  late final _listener = ImageStreamListener((i, _) => _measure(widget.image, i.image), onError: (_, _) {});

  void _load() {
    _stream?.removeListener(_listener);
    _stream = null;
    _ink = null;
    _map = _seen[widget.image];
    _waited = _map == null;
    if (_waited) _stream = widget.image.resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  Future<void> _measure(ImageProvider of, ui.Image img) async {
    final size = Size(img.width.toDouble(), img.height.toDouble());
    final m = await VeilMap.of(img);
    img.dispose();
    if (m == null) return;
    if (_seen.length > 3) _seen.remove(_seen.keys.first);
    _seen[of] = (m, size);
    if (mounted && widget.image == of) setState(() => _map = (m, size));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream == null && _map == null) _load();
  }

  @override
  void didUpdateWidget(VeiledPhoto old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _load();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final box = c.biggest;
        return ValueListenableBuilder(
          valueListenable: livePhotoFrame,
          builder: (_, live, _) {
            final f = live != null && live.$1 == widget.id ? live.$2 : PhotoFrame.of(widget.id);
            final map = _map;
            HeaderVeil? veil;
            if (map != null) {
              final at = f.place(map.$2, box), text = widget.text(box);
              final own = _veil(map.$1, at, box, text, C.light), other = _veil(map.$1, at, box, text, !C.light);
              final flips = own.weight - other.weight > (_ink == !C.light ? .06 : .15);
              veil = flips ? other : own;
              _ink = veil.light;
            }
            return Stack(fit: StackFit.expand, children: [
              AnimatedOpacity(
                opacity: map == null ? 0 : 1,
                duration: _waited && !reduceMotion ? Mo.slow : Duration.zero,
                child: CustomPaint(foregroundPainter: veil == null ? null : _VeilPainter(veil), child: FramedPhoto(id: widget.id, image: widget.image, banner: true, radius: widget.radius)),
              ),
              widget.child(map == null ? C.light : veil!.light),
            ]);
          },
        );
      });
}

class HeaderVeil {
  HeaderVeil._(this.light, this.alpha, this.weight);
  static const cols = 48, rows = 16;

  final bool light;

  final List<double> alpha;

  final double weight;

  double at(int c, int r) => alpha[r * (cols + 1) + c];

  static double _ease(double t) => t * t * t * (t * (t * 6 - 15) + 10);

  static HeaderVeil of(VeilMap map, Rect photo, Size box, Rect text, {required bool light}) {
    final veil = light == C.light ? C.s1 : (light ? Lt.s1 : Dk.s1), limit = light ? _light : _dark;
    final dx = box.width / cols, dy = box.height / rows;
    int col(double x) => (x / dx).floor().clamp(0, cols - 1);
    int row(double y) => (y / dy).floor().clamp(0, rows - 1);
    final c0 = col(text.left), c1 = col(text.right), r0 = row(text.top), r1 = row(text.bottom);
    final w = c1 - c0 + 1, h = r1 - r0 + 1;

    final known = <int, double>{};
    double tile(int x, int y) {
      final i = y * VeilMap.cols + x;
      return known[i] ??= veilOver(light ? map.low[i] : map.high[i], veil, limit, light: light);
    }

    int px(double x) => ((x - photo.left) / photo.width * VeilMap.cols).floor().clamp(0, VeilMap.cols - 1);
    int py(double y) => ((y - photo.top) / photo.height * VeilMap.rows).floor().clamp(0, VeilMap.rows - 1);
    double luma(Color c) => .2126 * c.r + .7152 * c.g + .0722 * c.b;
    final flat = luma(veil), apart = List.filled(w * h, 0.0);
    var need = List.filled(w * h, 0.0);
    for (var r = 0; r < h; r++) {
      for (var c = 0; c < w; c++) {
        var most = 0.0, tone = 0.0, n = 0;
        for (var y = py((r0 + r) * dy); y <= py((r0 + r + 1) * dy); y++) {
          for (var x = px((c0 + c) * dx); x <= px((c0 + c + 1) * dx); x++) {
            most = max(most, tile(x, y));
            tone += (luma(map.high[y * VeilMap.cols + x]) + luma(map.low[y * VeilMap.cols + x])) / 2;
            n++;
          }
        }
        need[r * w + c] = most;
        apart[r * w + c] = (tone / n - flat).abs();
      }
    }

    List<double> pass(List<double> v, int k, bool across, bool widen) => [
          for (var r = 0; r < h; r++)
            for (var c = 0; c < w; c++)
              () {
                var out = 0.0;
                for (var d = -k; d <= k; d++) {
                  final x = v[(across ? r : (r + d).clamp(0, h - 1)) * w + (across ? (c + d).clamp(0, w - 1) : c)];
                  out = widen ? max(out, x) : out + x;
                }
                return widen ? out : out / (2 * k + 1);
              }(),
        ];
    for (final across in const [true, false]) {
      final k = across ? 6 : 3;
      need = pass(pass(pass(need, k * 2, across, true), k, across, false), k, across, false);
    }

    final right = max(box.width - text.right, box.width * .3), left = max(text.left, 1.0) * 6, up = max(text.top, 1.0) * 1.9;
    final out = <double>[];
    var sum = 0.0;
    for (var r = 0; r <= rows; r++) {
      for (var c = 0; c <= cols; c++) {
        final x = c * dx, y = r * dy;
        final ox = x > text.right ? (x - text.right) / right : max(0.0, text.left - x) / left, oy = max(0.0, text.top - y) / up;
        final far = min(1.0, sqrt(ox * ox + oy * oy));
        var most = 0.0;
        for (final (a, b) in [(c - 1, r - 1), (c, r - 1), (c - 1, r), (c, r)]) {
          most = max(most, need[(b - r0).clamp(0, h - 1) * w + (a - c0).clamp(0, w - 1)]);
        }
        out.add(most * (1 - _ease(far)));
      }
    }
    for (final (i, v) in need.indexed) {
      sum += v * apart[i];
    }
    return HeaderVeil._(light, out, sum / need.length);
  }
}

class _VeilPainter extends CustomPainter {
  const _VeilPainter(this.veil);
  final HeaderVeil veil;

  @override
  void paint(Canvas canvas, Size size) => paintVeil(canvas, Offset.zero & size, veil.alpha, HeaderVeil.cols, HeaderVeil.rows, veil.light ? Lt.s1 : Dk.s1);

  @override
  bool shouldRepaint(_VeilPainter o) => o.veil != veil;
}
