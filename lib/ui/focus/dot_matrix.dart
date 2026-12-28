import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/tokens.dart';

const _glyphs = {
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '3': ['11111', '00010', '00100', '00010', '00001', '10001', '01110'],
  '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  ':': ['0', '0', '1', '0', '1', '0', '0'],
};

List<List<bool>> _grid(String text) {
  final rows = List.generate(7, (_) => <bool>[]);
  for (var i = 0; i < text.length; i++) {
    final g = _glyphs[text[i]] ?? _glyphs['0']!;
    for (var r = 0; r < 7; r++) {
      for (final ch in g[r].split('')) {
        rows[r].add(ch == '1');
      }
      if (i < text.length - 1) rows[r].add(false);
    }
  }
  return rows;
}

class DotMatrixText extends StatefulWidget {
  const DotMatrixText({super.key, required this.text, required this.on, required this.off, this.shade = false, this.maxPitch = 22});
  final String text;
  final Color on;
  final Color off;

  final bool shade;
  final double maxPitch;

  static double inkWidth(String text, double maxWidth, {double maxPitch = 22}) {
    final cols = _grid(text).first.length, pitch = min(maxPitch, maxWidth / cols);
    return max(0, pitch * cols - pitch * .3);
  }

  @override
  State<DotMatrixText> createState() => _DotMatrixTextState();
}

class _DotMatrixTextState extends State<DotMatrixText> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650))..value = 1;
  late List<List<bool>> _from = _grid(widget.text);
  late List<List<bool>> _to = _from;

  @override
  void didUpdateWidget(DotMatrixText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _from = _to;
      _to = _grid(widget.text);
      if (_from.first.length != _to.first.length) _from = _to;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = _to.first.length;
      final pitch = min(widget.maxPitch, (c.maxWidth.isFinite ? c.maxWidth : 600) / cols);
      return SizedBox(
        width: pitch * cols,
        height: pitch * 7,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(painter: _MatrixPainter(_from, _to, _c.value, pitch, widget.on, widget.off, widget.shade)),
        ),
      );
    });
  }
}

class _MatrixPainter extends CustomPainter {
  _MatrixPainter(this.from, this.to, this.t, this.pitch, this.on, this.off, this.shade);
  final List<List<bool>> from;
  final List<List<bool>> to;
  final double t;
  final double pitch;
  final Color on;
  final Color off;
  final bool shade;

  @override
  void paint(Canvas canvas, Size size) {
    final r = pitch * .36;
    final cols = to.first.length;
    final offPaint = Paint()..color = off;
    if (shade) {
      final lit = Path();
      for (var y = 0; y < 7; y++) {
        for (var x = 0; x < cols; x++) {
          if (to[y][x]) lit.addOval(Rect.fromCircle(center: Offset(x * pitch + pitch / 2, y * pitch + pitch / 2), radius: r * 1.15));
        }
      }
      canvas.drawPath(lit, Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, pitch * .28));
    }
    for (var y = 0; y < 7; y++) {
      for (var x = 0; x < cols; x++) {
        final c = Offset(x * pitch + pitch / 2, y * pitch + pitch / 2);
        final a = from[y][x];
        final b = to[y][x];
        double v;
        double s = 1;
        if (a == b) {
          v = b ? 1 : 0;
        } else {
          final delay = (x / cols) * .45 + (y / 7) * .12;
          final k = ((t - delay) / .4).clamp(0.0, 1.0);
          final e = Mo.enter.transform(k);
          v = b ? e : 1 - e;
          s = 1 + sin(k * pi) * .35;
        }
        canvas.drawCircle(c, r, offPaint);
        if (v > 0) {
          canvas.drawCircle(c, r * s * (.6 + .4 * v), Paint()..color = Color.lerp(off, on, v)!);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_MatrixPainter o) => o.t != t || o.to != to || o.from != from || o.on != on || o.off != off || o.pitch != pitch || o.shade != shade;
}
