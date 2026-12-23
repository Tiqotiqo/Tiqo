import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

abstract final class PaperStock {
  static const side = 256;
  static final ready = ValueNotifier<bool>(false);
  static ui.Image? leaf;
  static ui.Image? guard;
  static bool _asked = false;

  static void load() {
    if (_asked) return;
    _asked = true;
    ui.decodeImageFromPixels(_weave(false), side, side, ui.PixelFormat.rgba8888, (i) {
      leaf = i;
      ui.decodeImageFromPixels(_weave(true), side, side, ui.PixelFormat.rgba8888, (g) {
        guard = g;
        ready.value = true;
      });
    });
  }

  static Uint8List _weave(bool dots) {
    final rnd = Random(dots ? 7 : 19);
    final lat = Float64List.fromList([for (var i = 0; i < 4096; i++) rnd.nextDouble()]);
    double noise(double x, double y, int wrap) {
      final xi = x.floor(), yi = y.floor(), fx = x - xi, fy = y - yi;
      final ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy);
      double at(int a, int b) => lat[((a % wrap) * 61 + (b % wrap) * 977) & 4095];
      final a = at(xi, yi), b = at(xi + 1, yi), c = at(xi, yi + 1), d = at(xi + 1, yi + 1);
      return (a + (b - a) * ux) * (1 - uy) + (c + (d - c) * ux) * uy;
    }

    final out = Uint8List(side * side * 4);
    var o = 0;
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        final u = x / side, v = y / side;
        final cloud = noise(u * 5, v * 5, 5), pulp = noise(u * 64, v * 32, 64), grit = rnd.nextDouble();
        var t = 1 - (cloud * .008 + pulp * .022 + grit * .016) * (dots ? 1.5 : 1);
        if (dots) {
          final row = y ~/ 16, dx = (x + (row.isOdd ? 8 : 0)) % 16 - 7.5, dy = y % 16 - 7.5;
          t *= 1 - .2 * (2.9 - sqrt(dx * dx + dy * dy)).clamp(0.0, 1.0);
        }
        final k = (t * 255).round().clamp(0, 255);
        out[o++] = k;
        out[o++] = (k * .998).round();
        out[o++] = (k * .988).round();
        out[o++] = 255;
      }
    }
    return out;
  }

  static final _flat = Matrix4.identity().storage;

  static Paint paint(ui.Image? tile) => tile == null ? (Paint()..color = const Color(0xFFFFFFFF)) : (Paint()..shader = ui.ImageShader(tile, TileMode.repeated, TileMode.repeated, _flat, filterQuality: FilterQuality.low));
}

class Eye {
  Eye({required this.at, required this.pivot, required this.cy, required this.far, double turn = 0})
      : _c = cos(turn),
        _s = sin(turn);
  final Offset at;
  final double pivot;
  final double cy;
  final double far;
  final double _c, _s;

  Offset see(double x, double y, double z) {
    final dx = x - pivot, w = 1 - (dx * _s + z * _c) / far;
    return Offset(at.dx + (dx * _c - z * _s) / w, at.dy + (y - cy) / w);
  }

  Matrix4 board(double swing, {double off = 0, double deep = 0}) {
    final cs = cos(swing), sn = sin(swing), bx = -off * sn - pivot, bz = off * cs - deep;
    final w1 = -(cs * _s + sn * _c) / far, w0 = 1 - (bx * _s + bz * _c) / far;
    return Matrix4.identity()
      ..setEntry(0, 0, cs * _c - sn * _s + at.dx * w1)
      ..setEntry(0, 3, bx * _c - bz * _s + at.dx * w0)
      ..setEntry(1, 0, at.dy * w1)
      ..setEntry(1, 3, -cy + at.dy * w0)
      ..setEntry(3, 0, w1)
      ..setEntry(3, 3, w0);
  }
}

double sheetLight(double angle) {
  const lx = .45, lz = .893;
  final s = sin(angle), c = cos(angle);
  return (c >= 0 ? -s * -lx + c * lz : s * -lx - c * lz) - lz;
}

Color sheetShade(double angle, bool dark) {
  final d = sheetLight(angle);
  if (d >= 0) return Colors.white.withValues(alpha: (d * (dark ? 1.1 : 1.5)).clamp(0, .2));
  return Colors.black.withValues(alpha: (-d * (dark ? .42 : .27)).clamp(0, .55));
}

Color sheetTint(Color paper, double angle, bool dark) {
  final d = sheetLight(angle);
  final c = Color.alphaBlend(sheetShade(angle, dark), paper);
  return dark ? Color.lerp(c, const Color(0xFFB9AE9B), (.16 * pow(sin(angle).abs(), 2) * (d < -.7 ? .45 : 1)).toDouble())! : c;
}

class Sheet {
  Sheet({required this.wide, required this.tall, required double Function(double u, double v) bend, required Offset Function(double x, double y, double z) see, this.cols = 18, this.rows = 1, double Function(double v)? split}) {
    final n = (cols + 1) * (rows + 1);
    xy = Float32List(n * 2);
    angle = Float32List(n);
    height = Float32List(n);
    along = Float32List(n);
    for (var r = 0; r <= rows; r++) {
      final v = r / rows;
      final half = split?.call(v).clamp(0.0, 1.0).toDouble();
      double spot(int c) => half == null ? c / cols : (c * 2 <= cols ? half * c * 2 / cols : half + (1 - half) * (c * 2 - cols) / cols);
      var x = 0.0, z = 0.0;
      for (var c = 0; c <= cols; c++) {
        if (c > 0) {
          final from = spot(c - 1), to = spot(c), a = bend((from + to) / 2, v), step = (to - from) * wide;
          x += cos(a) * step;
          z += sin(a) * step;
        }
        final i = r * (cols + 1) + c, p = see(x, v * tall, z);
        xy[i * 2] = p.dx;
        xy[i * 2 + 1] = p.dy;
        height[i] = z;
        along[i] = spot(c);
        angle[i] = bend(along[i], v);
      }
    }
  }

  final double wide, tall;
  final int cols, rows;
  late final Float32List xy, angle, height, along;

  int _i(int c, int r) => r * (cols + 1) + c;
  Offset at(int c, int r) => Offset(xy[_i(c, r) * 2], xy[_i(c, r) * 2 + 1]);
  Offset edge(int c, double v) => Offset.lerp(at(c, 0), at(c, rows), v)!;

  Uint16List cells({required bool front}) {
    final out = <int>[];
    for (var c = 0; c < cols; c++) {
      for (var r = 0; r < rows; r++) {
        final a = _i(c, r), b = a + 1, d = a + cols + 1, e = d + 1;
        final up = (angle[a] + angle[b] + angle[d] + angle[e]) / 4 < pi / 2;
        if (up == front) out.addAll([a, b, d, b, e, d]);
      }
    }
    return Uint16List.fromList(out);
  }

  Int32List haze(double full, double alpha) => Int32List.fromList([for (final z in height) Colors.white.withValues(alpha: alpha * (z / full).clamp(0, 1)).toARGB32()]);

  Int32List tint(Color Function(double angle) of) => Int32List.fromList([for (final a in angle) of(a).toARGB32()]);

  Float32List map(double x0, double x1, double y0, double y1) => Float32List.fromList([
        for (var r = 0; r <= rows; r++)
          for (var c = 0; c <= cols; c++) ...[x0 + (x1 - x0) * along[_i(c, r)], y0 + (y1 - y0) * r / rows],
      ]);

  void draw(Canvas canvas, Uint16List cells, Paint paint, {Float32List? tex, Int32List? colors}) {
    if (cells.isEmpty) return;
    final v = ui.Vertices.raw(ui.VertexMode.triangles, xy, textureCoordinates: tex, colors: colors, indices: cells);
    canvas.drawVertices(v, colors == null ? BlendMode.srcOver : BlendMode.modulate, paint);
    v.dispose();
  }

  Path get tip {
    final p = Path()..moveTo(at(cols, 0).dx, at(cols, 0).dy);
    for (var r = 1; r <= rows; r++) {
      p.lineTo(at(cols, r).dx, at(cols, r).dy);
    }
    return p;
  }
}

void softStrip(Canvas canvas, List<Offset> from, List<Offset> to, double alpha) {
  if (alpha <= .004 || from.length < 2) return;
  final n = from.length, xy = Float32List(n * 6), k = Int32List(n * 3), idx = <int>[];
  final dark = Colors.black.withValues(alpha: alpha.clamp(0, 1)).toARGB32(), mid = Colors.black.withValues(alpha: (alpha * .34).clamp(0, 1)).toARGB32();
  for (var i = 0; i < n; i++) {
    final m = Offset.lerp(from[i], to[i], .42)!;
    for (final (j, p) in [from[i], m, to[i]].indexed) {
      xy[(i * 3 + j) * 2] = p.dx;
      xy[(i * 3 + j) * 2 + 1] = p.dy;
    }
    k[i * 3] = dark;
    k[i * 3 + 1] = mid;
    if (i == 0) continue;
    for (final j in const [0, 1]) {
      final a = (i - 1) * 3 + j, d = i * 3 + j;
      idx.addAll([a, a + 1, d, a + 1, d + 1, d]);
    }
  }
  final v = ui.Vertices.raw(ui.VertexMode.triangles, xy, colors: k, indices: Uint16List.fromList(idx));
  canvas.drawVertices(v, BlendMode.modulate, Paint()..color = const Color(0xFFFFFFFF));
  v.dispose();
}
