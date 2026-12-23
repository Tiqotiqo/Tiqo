import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/tokens.dart';
import '../kit.dart' show reduceMotion;

class HourDots extends CustomPainter {
  const HourDots(this.hourH, {this.inset = 0});
  final double hourH;

  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    final n = (size.width / 9).floor();
    final gap = size.width / max(1, n);
    final half = hourH / 2;
    for (var h = inset > 0 ? 0 : 1; inset + h * half <= size.height; h++) {
      final full = h.isEven;
      p.color = full ? C.dim.withValues(alpha: .5) : C.dim.withValues(alpha: .22);
      for (var i = 0; i < n; i += full ? 1 : 4) {
        canvas.drawCircle(Offset((i + .5) * gap, inset + h * half), .9, p);
      }
    }
  }

  @override
  bool shouldRepaint(HourDots o) => o.hourH != hourH || o.inset != inset;
}

class Paint2 {
  const Paint2(this.fill, this.ink, this.soft);
  final Color fill, ink, soft;

  static final _seen = <(int, bool, bool, bool), Paint2>{};

  factory Paint2.of(Color c, {bool hot = false, bool wash = false}) => _seen.putIfAbsent((c.toARGB32(), hot, wash, C.light), () {
        final raw = HSLColor.fromColor(c);
        final grey = raw.saturation < .15;
        final h = grey ? raw.withHue(38) : raw;
        final green = h.hue > 85 && h.hue < 172;
        final s = grey ? .06 : (green ? .26 : .46);
        if (wash) {
          final fill = Color.alphaBlend(HSLColor.fromAHSL(1, h.hue, s, C.light ? .55 : .66).toColor().withValues(alpha: (C.light ? .16 : .17) + (hot ? .08 : 0)), C.light ? Lt.s4 : C.s3);
          final ink = HSLColor.fromAHSL(1, h.hue, grey ? .06 : .5, C.light ? .26 : .84).toColor();
          return Paint2(fill, ink, ink.withValues(alpha: .78));
        }
        final fill = HSLColor.fromAHSL(1, h.hue, grey ? .07 : (C.light ? (green ? .36 : .62) : s), (C.light ? .83 : .7) + (hot ? (C.light ? -.04 : .05) : 0)).toColor();
        final ink = HSLColor.fromAHSL(1, h.hue, grey ? .1 : .55, .13).toColor();
        return Paint2(fill, ink, ink.withValues(alpha: .74));
      });
}

const _vow = 'aeiouáéíóúüAEIOUÁÉÍÓÚ';

List<int> wordBreaks(String w) => [
      for (var i = 2; i < w.length - 2; i++)
        if (!_vow.contains(w[i]) && _vow.contains(w[i + 1]) && !(const {'ch', 'll', 'rr', 'qu', 'gu'}.contains('${w[i - 1]}${w[i]}'.toLowerCase())))
          const {'br', 'bl', 'cr', 'cl', 'dr', 'fr', 'fl', 'gr', 'gl', 'pr', 'pl', 'tr'}.contains('${w[i - 1]}${w[i]}'.toLowerCase()) ? i - 1 : i,
    ].where((i) => i >= 2).toList();

List<String> narrowLines(String text, double max, int lines, double Function(String) wide) {
  final out = <String>[];
  for (var w in text.split(' ').where((w) => w.isNotEmpty)) {
    if (out.isNotEmpty && wide('${out.last} $w') <= max) {
      out.last = '${out.last} $w';
      continue;
    }
    while (out.length < lines && wide(w) > max) {
      final cut = out.length == lines - 1 ? null : wordBreaks(w).where((i) => wide('${w.substring(0, i)}-') <= max).lastOrNull;
      if (cut == null) {
        var n = w.length - 1;
        while (n > 1 && wide('${w.substring(0, n)}.') > max) {
          n--;
        }
        w = '${w.substring(0, n)}.';
        break;
      }
      out.add('${w.substring(0, cut)}-');
      w = w.substring(cut);
    }
    if (out.length >= lines) break;
    out.add(w);
  }
  return out;
}

class _Words extends StatelessWidget {
  const _Words(this.text, {required this.lines, required this.style});
  final String text;
  final int lines;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context);
        final base = DefaultTextStyle.of(context).style.merge(style);
        double wide(String t) => (TextPainter(text: TextSpan(text: t, style: base), textScaler: scale, textDirection: Directionality.of(context), maxLines: 1)..layout()).width;
        final longest = text.split(' ').fold<double>(1, (m, w) => max(m, wide(w)));
        final fit = (c.maxWidth - .5) / longest;
        final k = fit >= 1 ? 1.0 : max(.86, fit);
        final room = (c.maxWidth - .5) / k;
        var out = narrowLines(text, room, lines, wide);
        final whole = out.join().replaceAll(RegExp('[- ]'), '') == text.replaceAll(RegExp('[- ]'), '');
        if (!whole) out = narrowLines(text.split(' ').where((w) => w.length > 3 || w != w.toLowerCase() || RegExp(r'\d').hasMatch(w)).join(' '), room, lines, wide);
        if (out.isEmpty) out = narrowLines(text, room, lines, wide);
        final st = k == 1 ? style : style.copyWith(fontSize: style.fontSize! * k);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final w in out) Text(w, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: st),
        ]);
      });
}

class BlockFace extends StatelessWidget {
  const BlockFace({super.key, required this.title, required this.time, required this.color, this.done = false, this.tinted = false, this.hot = false, this.tight = false});
  final String title;
  final String time;
  final Color color;
  final bool done;
  final bool tinted;
  final bool hot;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    final p = Paint2.of(color, hot: hot, wash: tinted);
    return AnimatedContainer(
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(color: done ? C.veil(hot ? .07 : .04) : p.fill, borderRadius: BorderRadius.circular(R.sm)),
        duration: Mo.fast,
        child: LayoutBuilder(builder: (context, c) {
          final slim = c.maxWidth < 60;
          final tall = c.maxHeight >= 44;
          final lines = tall ? max(1, ((c.maxHeight - 28) / 15).floor()).clamp(1, 4) : 1;
          final name = TextStyle(fontSize: slim ? Fs.micro : Fs.xs, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.1, color: done ? C.faint : p.ink, decoration: done ? TextDecoration.lineThrough : null, decorationColor: C.faint);
          final when = TextStyle(fontSize: Fs.xxs, height: 1.3, color: done ? C.dim : p.soft, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]);
          return Padding(
            padding: EdgeInsets.fromLTRB(slim ? 3 : (tight ? 5 : 8), tall ? (slim ? 5 : 7) : 0, slim ? 1 : (tight ? 2 : 6), 0),
            child: Row(crossAxisAlignment: tall ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
              Expanded(
                child: slim
                    ? _Words(title, lines: max(1, ((c.maxHeight - (tall ? 8 : 0)) / (Fs.micro * 1.3 * MediaQuery.textScalerOf(context).scale(1))).floor()), style: name)
                    : tall
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        c.maxWidth < 100 ? _Words(title, lines: lines, style: name) : Text(title, maxLines: lines, overflow: TextOverflow.ellipsis, style: name),
                        Text(c.maxWidth < 116 ? time.split(' – ').first : time, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: when),
                      ])
                    : Text.rich(TextSpan(children: [TextSpan(text: title), TextSpan(text: '  $time', style: when)]), maxLines: 1, overflow: TextOverflow.ellipsis, style: name),
              ),
            ]),
          );
        }),
      );
  }
}

class HeldBlock extends StatelessWidget {
  const HeldBlock({super.key, required this.child, this.width, this.height, this.r = R.sm});
  final Widget child;
  final double? width, height;
  final double r;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
        duration: Mo.slow,
        curve: Mo.pop,
        child: Material(
          color: Colors.transparent,
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(r), boxShadow: Sh.lifted),
            child: SizedBox(width: width, height: height, child: child),
          ),
        ),
        builder: (_, v, child) => Transform.rotate(angle: -.018 * v, child: Transform.scale(scale: 1 + .03 * v, child: child)),
      );
}
