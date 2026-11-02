import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/tokens.dart';
import '../app/icons.dart';
import 'kit.dart';

class EmptyArt extends StatelessWidget {
  const EmptyArt({super.key, required this.icon, this.size = 132, this.color});
  final IconData icon;
  final double size;

  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: CustomPaint(painter: _DotHalo(color ?? C.text2))),
          Container(
            width: size * .42,
            height: size * .42,
            decoration: BoxDecoration(
              color: C.s4,
              borderRadius: BorderRadius.circular(size * .13),
              border: Border.all(color: C.line),
              boxShadow: kDepth,
            ),
            child: Icon(icon, size: size * .19, color: color ?? C.text2),
          ),
        ]),
      );
}

class _DotHalo extends CustomPainter {
  _DotHalo(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    const step = 7.0;
    final p = Paint();
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        final d = (Offset(x, y) - c).distance / r;
        if (d > 1 || d < .3) continue;
        final v = 1 - (d - .3) / .7;
        final n = (math.sin(x * 12.9898 + y * 78.233) * 43758.5453) % 1;
        if (n.abs() > v * .95) continue;
        p.color = color.withValues(alpha: .05 + v * .22);
        canvas.drawCircle(Offset(x, y), .8 + v * .5, p);
      }
    }
  }

  @override
  bool shouldRepaint(_DotHalo o) => o.color != color;
}

class EmptyExample {
  const EmptyExample(this.label, this.onTap, {this.icon});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
}

class EmptyHero extends StatelessWidget {
  const EmptyHero({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
    this.actionIcon = Ic.plus,
    this.secondary,
    this.onSecondary,
    this.examples = const [],
    this.examplesLabel = 'O empieza con un ejemplo',
    this.hint,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;
  final IconData actionIcon;
  final VoidCallback onAction;
  final String? secondary;
  final VoidCallback? onSecondary;
  final List<EmptyExample> examples;
  final String examplesLabel;

  final String? hint;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Sp.xl),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 420),
            curve: Mo.settle,
            builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 6 * (1 - t)), child: child)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                EmptyArt(icon: icon),
                const SizedBox(height: Sp.lg),
                Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
                const SizedBox(height: Sp.sm),
                Text(body, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: Fs.md, height: 1.5)),
                const SizedBox(height: Sp.xl),
                Wrap(alignment: WrapAlignment.center, spacing: Sp.sm, runSpacing: Sp.sm, children: [
                  Btn(action, icon: actionIcon, primary: true, onTap: onAction),
                  if (secondary != null) Btn(secondary!, onTap: onSecondary),
                ]),
                if (examples.isNotEmpty) ...[
                  const SizedBox(height: Sp.x2),
                  Text(examplesLabel, style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
                  const SizedBox(height: Sp.md),
                  Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                    for (final e in examples)
                      Hover(
                        onTap: e.onTap,
                        r: 999,
                        color: C.s3,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
                          if (e.icon != null) ...[Icon(e.icon, size: 14, color: h ? C.text : C.faint), const SizedBox(width: 6)],
                          Text(e.label, style: TextStyle(color: h ? C.text : C.text2, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
                        ]),
                      ),
                  ]),
                ],
                if (hint != null) ...[
                  const SizedBox(height: Sp.xl),
                  Text(hint!, textAlign: TextAlign.center, style: const TextStyle(color: C.dim, fontSize: Fs.xs)),
                ],
              ]),
            ),
          ),
        ),
      );
}
