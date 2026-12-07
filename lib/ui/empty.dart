import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app/icons.dart';
import 'kit.dart';

class EmptyArt extends StatefulWidget {
  const EmptyArt({super.key, required this.icon, this.size = 132, this.color});
  final IconData icon;
  final double size;

  final Color? color;

  @override
  State<EmptyArt> createState() => _EmptyArtState();
}

class _Dot {
  _Dot(this.home, this.v, this.r);
  final Offset home;
  final double v;
  final double r;
  Offset off = Offset.zero;
}

class _EmptyArtState extends State<EmptyArt> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }
  final _repaint = ValueNotifier(0);
  List<_Dot> _dots = [];
  double _builtFor = 0;
  Offset? _mouse;

  void _build(double size) {
    if (_builtFor == size) return;
    _builtFor = size;
    final rnd = math.Random(7);
    final c = Offset(size / 2, size / 2);
    final r = size / 2;
    final out = <_Dot>[];
    final n = (size * size / 520).round().clamp(60, 260);
    for (var i = 0; i < n; i++) {
      final a = rnd.nextDouble() * math.pi * 2;
      final d = .27 + math.pow(rnd.nextDouble(), 1.35) * .73;
      final v = 1 - (d - .27) / .73;
      if (rnd.nextDouble() > v * .9 + .1) continue;
      out.add(_Dot(c + Offset(math.cos(a), math.sin(a)) * (d * r), v, (.7 + v * .7 + rnd.nextDouble() * .3) * (size / 220).clamp(.8, 1.3)));
    }
    _dots = out;
  }

  void _tick(Duration _) {
    var moving = false;
    final m = _mouse;
    final reach = _builtFor * .2;
    for (final d in _dots) {
      var target = Offset.zero;
      if (m != null) {
        final delta = d.home - m;
        final dist = delta.distance;
        if (dist < reach && dist > .01) {
          final push = (1 - dist / reach);
          target = delta / dist * (push * push * reach * .55);
        }
      }
      final next = Offset.lerp(d.off, target, .16)!;
      if ((next - d.off).distanceSquared > .0004 || (next - target).distanceSquared > .01) moving = true;
      d.off = next;
    }
    _repaint.value++;
    if (!moving) _ticker.stop();
  }

  void _wake() {
    if (mounted && !_ticker.isActive && !reduceMotion) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _build(widget.size);
    final c = widget.color ?? C.text2;
    return MouseRegion(
      onHover: (e) {
        _mouse = e.localPosition;
        _wake();
      },
      onExit: (_) {
        _mouse = null;
        _wake();
      },
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _DotsPainter(_dots, c, _repaint)))),
          Icon(widget.icon, size: widget.size * .2, color: c),
        ]),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.dots, this.color, Listenable repaint) : super(repaint: repaint);
  final List<_Dot> dots;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    for (final d in dots) {
      p.color = color.withValues(alpha: .06 + d.v * .26);
      canvas.drawCircle(d.home + d.off, d.r, p);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter o) => o.color != color || o.dots != dots;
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
  Widget build(BuildContext context) {
    final big = MediaQuery.sizeOf(context).width >= 900;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Sp.xl),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 420),
          curve: Mo.settle,
          builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 6 * (1 - t)), child: child)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            EmptyArt(icon: icon, size: big ? 340 : 220),
            Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: big ? Fs.x2 : Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.4)),
            const SizedBox(height: Sp.lg),
            Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: Sp.sm, runSpacing: Sp.sm, children: [
              SizedBox(height: 34, child: Btn(action, icon: actionIcon, primary: true, onTap: onAction)),
              if (secondary != null) SizedBox(height: 34, child: Btn(secondary!, icon: Ic.upload, onTap: onSecondary)),
            ]),
          ]),
        ),
      ),
    );
  }
}
