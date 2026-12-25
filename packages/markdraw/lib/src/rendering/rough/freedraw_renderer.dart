import 'dart:math' as math;
import 'dart:ui';

import '../../core/elements/elements.dart' as core show StrokeStyle;
import '../../core/math/math.dart';
import 'draw_style.dart';

/// Renders freehand drawing paths with smooth Bezier interpolation.
///
/// This does not use rough_flutter — freehand strokes are inherently
/// hand-drawn and don't need additional wobble.
class FreedrawRenderer {
  /// Builds a smooth [Path] through the given freehand [points].
  ///
  /// - Empty list: returns empty Path
  /// - Single point: returns a small circle (dot)
  /// - Two points: returns a straight line
  /// - Three+ points: returns a smooth cubic Bezier curve
  static Path buildPath(List<Point> points, double strokeWidth) {
    if (points.isEmpty) return Path();

    if (points.length == 1) {
      final p = points[0];
      final r = strokeWidth * 0.5;
      return Path()
        ..addOval(Rect.fromCircle(center: Offset(p.x, p.y), radius: r));
    }

    if (points.length == 2) {
      return Path()
        ..moveTo(points[0].x, points[0].y)
        ..lineTo(points[1].x, points[1].y);
    }

    return _buildBezierPath(points);
  }

  /// Draws a freehand path on [canvas] with the given [style].
  static void draw(Canvas canvas, List<Point> points, DrawStyle style) {
    if (points.isEmpty) return;

    final ink = style.strokeStyle == core.StrokeStyle.solid
        ? _cached(points, style.strokeWidth)
        : null;
    if (ink != null) {
      canvas.drawPath(ink, Paint()..color = style.toStrokePaint().color);
      return;
    }
    final path = buildPath(points, style.strokeWidth);
    final paint = style.toStrokePaint();
    paint.strokeCap = StrokeCap.round;
    paint.strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  static final _ink = Expando<(double, Path?)>();

  static Path? _cached(List<Point> points, double w) {
    final had = _ink[points];
    if (had != null && had.$1 == w) return had.$2;
    final o = outline(points, w);
    final path = o == null
        ? null
        : (Path()..addPolygon([for (final p in o) Offset(p.x, p.y)], true));
    _ink[points] = (w, path);
    return path;
  }

  static List<Point>? outline(List<Point> points, double w) {
    if (points.length < 4) return null;
    final at = <Point>[points.first];
    final wide = <double>[1];
    var mean = 0.0, soft = 1.0, total = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i > 0 ? i - 1 : i], p1 = points[i], p2 = points[i + 1];
      final p3 = points[i + 2 < points.length ? i + 2 : i + 1];
      final d = math.sqrt(math.pow(p2.x - p1.x, 2) + math.pow(p2.y - p1.y, 2));
      if (d < 1e-6) continue;
      total += d;
      mean = mean == 0 ? d : mean + (d - mean) / math.min(i + 1, 24);
      final want = (1.42 - .42 * (d / mean)).clamp(.68, 1.3);
      final from = soft;
      soft += (want - soft) * .22;
      final steps = (d / math.max(1.5, w * .8)).ceil().clamp(1, 12);
      for (var k = 1; k <= steps; k++) {
        final t = k / steps, t2 = t * t, t3 = t2 * t;
        double c(double a, double b, double e, double f) =>
            .5 * (2 * b + (e - a) * t + (2 * a - 5 * b + 4 * e - f) * t2 + (3 * b - a - 3 * e + f) * t3);
        at.add(Point(c(p0.x, p1.x, p2.x, p3.x), c(p0.y, p1.y, p2.y, p3.y)));
        wide.add(from + (soft - from) * t);
      }
    }
    if (total < w * 3 || at.length < 4) return null;
    final run = <double>[0];
    for (var i = 1; i < at.length; i++) {
      run.add(run.last + math.sqrt(math.pow(at[i].x - at[i - 1].x, 2) + math.pow(at[i].y - at[i - 1].y, 2)));
    }
    final tip = math.min(w * 5, run.last * .3);
    final left = <Point>[], right = <Point>[];
    for (var i = 0; i < at.length; i++) {
      final a = at[math.max(0, i - 1)], b = at[math.min(at.length - 1, i + 1)];
      final dx = b.x - a.x, dy = b.y - a.y, l = math.max(1e-6, math.sqrt(dx * dx + dy * dy));
      final inn = math.min(1.0, run[i] / tip), out = math.min(1.0, (run.last - run[i]) / tip);
      final h = w * .5 * wide[i] * (.55 + .45 * math.sin(inn * math.pi / 2)) * (.3 + .7 * math.sin(out * math.pi / 2));
      left.add(Point(at[i].x + dy / l * h, at[i].y - dx / l * h));
      right.add(Point(at[i].x - dy / l * h, at[i].y + dx / l * h));
    }
    List<Point> cap(Point c, Point from) {
      final r = math.sqrt(math.pow(from.x - c.x, 2) + math.pow(from.y - c.y, 2)), a0 = math.atan2(from.y - c.y, from.x - c.x);
      return [for (var k = 1; k < 6; k++) Point(c.x + r * math.cos(a0 + math.pi * k / 6), c.y + r * math.sin(a0 + math.pi * k / 6))];
    }

    return [...left, ...cap(at.last, left.last), ...right.reversed, ...cap(at.first, right.first)];
  }

  /// Builds a smooth cubic Bezier path through 3+ points using
  /// Catmull-Rom to cubic Bezier conversion.
  static Path _buildBezierPath(List<Point> points) {
    final path = Path()..moveTo(points[0].x, points[0].y);

    // For each segment between consecutive points, compute cubic Bezier
    // control points using Catmull-Rom interpolation.
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = i > 0 ? points[i - 1] : points[i];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = i + 2 < points.length ? points[i + 2] : p2;

      // Catmull-Rom to cubic Bezier control points
      final cp1x = p1.x + (p2.x - p0.x) / 6;
      final cp1y = p1.y + (p2.y - p0.y) / 6;
      final cp2x = p2.x - (p3.x - p1.x) / 6;
      final cp2y = p2.y - (p3.y - p1.y) / 6;

      path.cubicTo(cp1x, cp1y, cp2x, cp2y, p2.x, p2.y);
    }

    return path;
  }
}
