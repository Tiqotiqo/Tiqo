import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

double veilLimit({required bool light, required bool panel, required double show}) {
  final t = show.clamp(0.0, 1.0);
  if (t > .5) {
    final k = (t - .5) * 2;
    return light ? .81 - .12 * k : .255 + .08 * k;
  }
  final k = t * 2;
  if (light) return panel ? .95 - .13 * k : .91 - .10 * k;
  return panel ? .12 + .12 * k : .17 + .085 * k;
}

double _lin(double v) => v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();

double _under(Color c, Color veil, double a) =>
    .2126 * _lin(c.r + (veil.r - c.r) * a) + .7152 * _lin(c.g + (veil.g - c.g) * a) + .0722 * _lin(c.b + (veil.b - c.b) * a);

double veilOver(Color c, Color veil, double limit, {required bool light}) {
  final to = _lin(limit);
  bool fits(double a) => light ? _under(c, veil, a) >= to : _under(c, veil, a) <= to;
  if (fits(0)) return 0;
  var lo = 0.0, hi = 1.0;
  for (var i = 0; i < 9; i++) {
    final m = (lo + hi) / 2;
    fits(m) ? hi = m : lo = m;
  }
  return hi;
}

class VeilMap {
  VeilMap._(this.high, this.low);
  static const cols = 32, rows = 20;
  final List<Color> high, low;

  static Future<VeilMap?> of(ui.Image img) async {
    const n = 8, w = cols * n, h = rows * n;
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImageRect(img, Offset.zero & Size(img.width.toDouble(), img.height.toDouble()), Offset.zero & const Size(w * 1.0, h * 1.0), Paint()..filterQuality = FilterQuality.none);
    final pic = rec.endRecording();
    final small = await pic.toImage(w, h);
    pic.dispose();
    final data = await small.toByteData();
    small.dispose();
    if (data == null) return null;
    final px = data.buffer.asUint8List();
    final high = <Color>[], low = <Color>[];
    final cell = List.filled(n * n, 0), lum = Float64List(256 * 8);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        var k = 0;
        for (var y = r * n; y < (r + 1) * n; y++) {
          for (var x = c * n; x < (c + 1) * n; x++) {
            cell[k++] = (y * w + x) * 4;
          }
        }
        double l(int i) => .2126 * px[i] + .7152 * px[i + 1] + .0722 * px[i + 2];
        for (var i = 0; i < cell.length; i++) {
          lum[i] = l(cell[i]);
        }
        cell.sort((a, b) => l(a).compareTo(l(b)));
        Color at(int i) => Color.fromARGB(255, px[cell[i]], px[cell[i] + 1], px[cell[i] + 2]);
        high.add(at(cell.length - 2));
        low.add(at(1));
      }
    }
    return VeilMap._(high, low);
  }

  final _needs = <Object, List<double>>{};

  List<double> need({required Color veil, required double limit, required bool light, double least = 0}) {
    final key = (veil, limit, light, least);
    if (_needs[key] case final old?) return old;
    final tile = [for (var i = 0; i < high.length; i++) max(least, veilOver(light ? low[i] : high[i], veil, limit, light: light))];
    List<double> pass(List<double> v, int k, double Function(Iterable<double>) f) {
      for (final (dx, dy) in const [(1, 0), (0, 1)]) {
        final from = v;
        v = [for (var r = 0; r < rows; r++) for (var c = 0; c < cols; c++) f([for (var d = -k; d <= k; d++) from[(r + d * dy).clamp(0, rows - 1) * cols + (c + d * dx).clamp(0, cols - 1)]])];
      }
      return v;
    }

    double mean(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
    final soft = pass(pass(pass(tile, 2, (v) => v.reduce(max)), 1, mean), 1, mean);
    double on(int c, int r) => soft[r.clamp(0, rows - 1) * cols + c.clamp(0, cols - 1)];
    if (_needs.length > 3) _needs.remove(_needs.keys.first);
    return _needs[key] = [for (var r = 0; r <= rows; r++) for (var c = 0; c <= cols; c++) max(max(on(c - 1, r - 1), on(c, r - 1)), max(on(c - 1, r), on(c, r)))];
  }

  void paint(Canvas canvas, Rect box, List<double> need, Color veil) => paintVeil(canvas, box, need, cols, rows, veil);
}

void paintVeil(Canvas canvas, Rect box, List<double> need, int cols, int rows, Color veil) {
  final at = Float32List((cols + 1) * (rows + 1) * 2), tone = Int32List((cols + 1) * (rows + 1));
  var k = 0;
  for (var r = 0; r <= rows; r++) {
    for (var c = 0; c <= cols; c++) {
      at[k * 2] = box.left + box.width * c / cols;
      at[k * 2 + 1] = box.top + box.height * r / rows;
      tone[k] = veil.withValues(alpha: need[k]).toARGB32();
      k++;
    }
  }
  final tri = Uint16List(cols * rows * 6);
  k = 0;
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      final a = r * (cols + 1) + c, d = a + cols + 1;
      tri.setAll(k, [a, a + 1, d, a + 1, d + 1, d]);
      k += 6;
    }
  }
  final v = ui.Vertices.raw(VertexMode.triangles, at, colors: tone, indices: tri);
  canvas.drawVertices(v, BlendMode.dst, Paint());
  v.dispose();
}

Rect coverBox(Rect screen, double w, double h) {
  final k = max(screen.width / w, screen.height / h);
  return Rect.fromCenter(center: screen.center, width: w * k, height: h * k);
}
