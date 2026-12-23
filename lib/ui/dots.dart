import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../app/lang.dart';
import 'kit.dart' show reduceMotion;

Color get _off => C.light ? const Color(0x1A111118) : C.active;
Color get dotRest => C.light ? const Color(0xFF9696A0) : const Color(0xFF77777E);

final _dotInks = <int, Color>{};

Color dotInk(Color c) => !C.light
    ? c
    : _dotInks.putIfAbsent(c.toARGB32(), () {
        final h = HSLColor.fromColor(c);
        var l = h.lightness;
        var out = c;
        while (l > .2 && out.computeLuminance() > .42) {
          l -= .02;
          out = h.withLightness(l).toColor();
        }
        return out;
      });

final _pigments = <(int, bool), Color>{};

Color pigment(Color c) => _pigments.putIfAbsent((c.toARGB32(), C.light), () {
      final h = HSLColor.fromColor(c);
      final grey = h.saturation < .15, green = h.hue > 85 && h.hue < 172;
      return HSLColor.fromAHSL(1, h.hue, grey ? .06 : (green ? .28 : (C.light ? .56 : .5)), C.light ? .5 : .68).toColor();
    });

double _step(double x) => x.clamp(0.0, 1.0);

class DotTrack extends StatelessWidget {
  DotTrack(this.value, {super.key, Color? color, this.dot = 5, this.total}) : color = color ?? C.text;
  // ignore: prefer_const_constructors_in_immutables
  DotTrack.count(int done, int this.total, {super.key, Color? color, this.dot = 5}) : color = color ?? C.text, value = total == 0 ? 0 : done / total;

  final double value;
  final Color color;
  final double dot;
  final int? total;

  @override
  Widget build(BuildContext context) => Semantics(
        value: '${(value * 100).round()} %',
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: _step(value)),
          duration: reduceMotion ? Duration.zero : Mo.panel * 2,
          curve: Mo.settle,
          builder: (_, v, _) => CustomPaint(size: Size(double.infinity, dot), painter: _TrackPainter(v, dotInk(color), dot, total)),
        ),
      );
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.v, this.color, this.dot, this.total);
  final double v;
  final Color color;
  final double dot;
  final int? total;

  @override
  void paint(Canvas canvas, Size size) {
    final fit = max(1, ((size.width + dot * .8) / (dot * 1.8)).floor());
    final exact = total != null && total! <= fit;
    final n = exact ? max(1, total!) : fit;
    final pitch = exact ? dot * 1.8 : (n == 1 ? 0.0 : (size.width - dot) / (n - 1));
    final lit = v * n;
    final p = Paint();
    for (var i = 0; i < n; i++) {
      p.color = Color.lerp(_off, color, _step(lit - i))!;
      canvas.drawCircle(Offset(dot / 2 + i * pitch, size.height / 2), dot / 2, p);
    }
  }

  @override
  bool shouldRepaint(_TrackPainter o) => o.v != v || o.color != color || o.total != total || o.dot != dot;
}

class DotCount extends StatelessWidget {
  const DotCount(this.days, {super.key, required this.color, this.rows = 4, this.pitch = 10});
  final int days;
  final Color color;
  final int rows;
  final double pitch;

  static (int, String?) fit(int days, int room) {
    if (days <= room) return (days, null);
    if ((days / 7).ceil() <= room) return ((days / 7).ceil(), tr('1 dot = 1 week', '1 punto = 1 semana'));
    if ((days / 30.44).ceil() <= room) return ((days / 30.44).ceil(), tr('1 dot = 1 month', '1 punto = 1 mes'));
    return (min(room, (days / 365.25).ceil()), tr('1 dot = 1 year', '1 punto = 1 año'));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = max(1, (c.maxWidth / pitch).floor());
        final room = cols * rows;
        final (n, unit) = fit(days.abs(), room);
        final body = TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: days == 0 ? room.toDouble() : n.toDouble()),
          duration: reduceMotion ? Duration.zero : Mo.panel * 2,
          curve: Mo.settle,
          builder: (_, v, _) => CustomPaint(size: Size(c.maxWidth, rows * pitch), painter: _CountPainter(v, cols, rows, dotInk(color))),
        );
        return unit == null ? body : Tooltip(message: unit, child: body);
      });
}

class _CountPainter extends CustomPainter {
  _CountPainter(this.lit, this.cols, this.rows, this.color);
  final double lit;
  final int cols, rows;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ph = size.height / rows;
    final r = ph * .32;
    final pw = cols == 1 ? 0.0 : (size.width - r * 2) / (cols - 1);
    final p = Paint();
    for (var i = 0; i < cols * rows; i++) {
      p.color = Color.lerp(_off, color, _step(lit - i))!;
      canvas.drawCircle(Offset(r + (i % cols) * pw, ph / 2 + (i ~/ cols) * ph), r, p);
    }
  }

  @override
  bool shouldRepaint(_CountPainter o) => o.lit != lit || o.cols != cols || o.color != color;
}

class DotChart extends StatelessWidget {
  DotChart({
    super.key,
    required this.series,
    List<Color>? colors,
    this.labels,
    this.tips,
    this.highlight = -1,
    this.height = 140,
    this.average,
    this.peakLabel,
    this.rest,
  }) : colors = colors ?? [C.text];

  final List<List<num>> series;
  final List<Color> colors;
  final List<String>? labels;
  final List<String>? tips;
  final int highlight;
  final double height;
  final double? average;
  final String? peakLabel;

  final Color? rest;

  @override
  Widget build(BuildContext context) {
    final n = series.first.length;
    final solid = MediaQuery.sizeOf(context).width < 600;
    final colors = [for (final c in this.colors) dotInk(c)];
    final rest = this.rest ?? (solid && !C.light ? const Color(0xFF5A5A61) : dotRest);
    final top = max(1.0, series.expand((s) => s).fold<double>(0, (a, b) => max(a, b.toDouble())));
    final labelH = labels == null ? 0.0 : 24.0;
    final every = labels == null || n <= 12 || labels!.any((l) => l.isEmpty) ? 1 : (n / 7).ceil();
    return SizedBox(height: height, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          final g = _Grid(c.maxWidth, height - labelH, n, series.length);
          return Column(children: [
            SizedBox(
              height: height - labelH,
              child: Stack(children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: reduceMotion ? Duration.zero : Mo.panel * 2,
                      curve: Mo.settle,
                      builder: (_, t, _) => CustomPaint(painter: solid ? _BarPainter(series, colors, top, highlight, average, t, rest) : _ChartPainter(g, series, colors, top, highlight, average, t, rest)),
                    ),
                  ),
                ),
                if (tips != null)
                  Positioned.fill(
                    child: Row(children: [
                      for (final m in tips!) Expanded(child: Tooltip(message: m, child: const SizedBox.expand())),
                    ]),
                  ),
              ]),
            ),
            if (labels != null)
              SizedBox(
                height: labelH,
                child: Row(children: [
                  for (var i = 0; i < n; i++)
                    Expanded(
                      child: (i % every != 0 && i != highlight) || labels![i].isEmpty
                          ? const SizedBox.shrink()
                          : Transform.translate(
                              offset: Offset(solid ? 0 : g.nudge, 0),
                              child: OverflowBox(
                                minWidth: 0,
                                maxWidth: max(80, c.maxWidth / n),
                                alignment: Alignment.bottomCenter,
                                child: Text(labels![i],
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(fontSize: Fs.xxs, color: i == highlight ? C.text : C.faint, fontWeight: i == highlight ? FontWeight.w600 : FontWeight.w500)),
                              ),
                            ),
                    ),
                ]),
              ),
          ]);
        }),
      ),
      if (peakLabel != null)
        SizedBox(
          width: 34 + max(0, peakLabel!.length - 4) * 6.0,
          child: Text(peakLabel!,
              textAlign: TextAlign.right, maxLines: 1, softWrap: false, style: TextStyle(fontSize: Fs.xxs, height: 1, color: C.faint, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
        ),
    ]));
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.series, this.colors, this.top, this.hi, this.average, this.t, this.rest);
  final Color? rest;
  final List<List<num>> series;
  final List<Color> colors;
  final double top;
  final int hi;
  final double? average;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final n = series.first.length, s = series.length;
    final slot = size.width / n;
    final total = min(slot * .68, 34.0 * s);
    final gap = s > 1 ? min(3.0, total * .12) : 0.0;
    final w = max(1.5, (total - gap * (s - 1)) / s);
    final p = Paint();
    for (var i = 0; i < n; i++) {
      final x0 = slot * i + (slot - total) / 2;
      final grow = _step(t * 1.6 - i / n * .6);
      for (var k = 0; k < s; k++) {
        final v = series[k][i].toDouble();
        final h = v <= 0 ? 3.0 : max(5.0, v / top * (size.height - 4) * grow);
        p.color = v <= 0 ? _off : (s > 1 || hi < 0 || i == hi ? colors[k] : rest!);
        final r = Radius.circular(min(w / 2, v <= 0 ? 1.5 : 7));
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x0 + k * (w + gap), size.height - h, w, h), r), p);
      }
    }
    final a = average;
    if (a != null && a > 0) {
      final y = size.height - a / top * (size.height - 4);
      final d = Paint()
        ..color = C.lineStrong
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 7) {
        canvas.drawLine(Offset(x, y), Offset(min(size.width, x + 3), y), d);
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter o) => o.t != t || o.series != series || o.hi != hi || o.average != average;
}

class DotSpark extends StatelessWidget {
  const DotSpark(this.values, {super.key, this.rows = 5, this.pitch = 6});
  final List<num> values;
  final int rows;
  final double pitch;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: Size(values.length * pitch, rows * pitch), painter: _SparkPainter(values, rows, pitch)));
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.rows, this.pitch);
  final List<num> values;
  final int rows;
  final double pitch;

  @override
  void paint(Canvas canvas, Size size) {
    final top = values.fold<double>(1, (a, b) => max(a, b.toDouble()));
    final p = Paint();
    for (var i = 0; i < values.length; i++) {
      final lit = values[i] <= 0 ? 0 : max(1, (values[i] / top * rows).round());
      for (var y = 0; y < rows; y++) {
        p.color = y < lit ? (i == values.length - 1 ? C.text : dotRest) : _off;
        canvas.drawCircle(Offset((i + .5) * pitch, size.height - (y + .5) * pitch), pitch * .33, p);
      }
    }
  }

  @override
  bool shouldRepaint(_SparkPainter o) => o.values != values;
}

class _Grid {
  _Grid(double w, double h, this.n, this.s) {
    final slot = w / n;
    cells = max(s + 1, (slot / 9).floor());
    gap = cells <= s + 1 ? 1 : max(1, (cells * .34).round());
    while ((cells - gap) % s != 0) {
      gap++;
    }
    bar = (cells - gap) ~/ s;
    lead = gap ~/ 2;
    pitch = slot / cells;
    rows = max(3, (h / pitch).floor());
    nudge = (lead + (cells - gap) / 2 - cells / 2) * pitch;
  }

  final int n, s;
  late final int cells, bar, lead, rows;
  late int gap;
  late final double pitch, nudge;

  @override
  bool operator ==(Object o) => o is _Grid && o.n == n && o.s == s && o.pitch == pitch && o.rows == rows;
  @override
  int get hashCode => Object.hash(n, s, pitch, rows);
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.g, this.series, this.colors, this.top, this.hi, this.average, this.t, this.rest);
  final Color? rest;
  final _Grid g;
  final List<List<num>> series;
  final List<Color> colors;
  final double top;
  final int hi;
  final double? average;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final by = <Color, List<Offset>>{};
    final avg = average == null || average! <= 0 ? -1 : max(0, (average! / top * g.rows).round() - 1);
    for (var x = 0; x < g.n * g.cells; x++) {
      final col = x ~/ g.cells;
      final at = x % g.cells - g.lead;
      final k = at < 0 ? -1 : at ~/ g.bar;
      final v = k < 0 || k >= g.s ? 0.0 : series[k][col].toDouble();
      final grow = _step(t * 1.6 - col / g.n * .6);
      final lit = v <= 0 ? 0 : max(1, (v / top * g.rows * grow).round());
      for (var y = 0; y < g.rows; y++) {
        final Color c;
        if (y < lit) {
          c = g.s > 1 || hi < 0 || col == hi ? colors[k] : rest ?? dotRest;
        } else {
          c = y == avg && x.isEven ? C.dim : _off;
        }
        (by[c] ??= []).add(Offset((x + .5) * g.pitch, size.height - (y + .5) * g.pitch));
      }
    }
    for (final e in by.entries) {
      canvas.drawPoints(
        PointMode.points,
        e.value,
        Paint()
          ..color = e.key
          ..strokeCap = StrokeCap.round
          ..strokeWidth = g.pitch * .66,
      );
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) => o.t != t || o.g != g || o.series != series || o.hi != hi || o.average != average;
}
