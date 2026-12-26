import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../dots.dart' show pigment;
import '../kit.dart';
import '../stats/brush.dart' show paintDab;

enum SendState { empty, ready, busy }

class SendButton extends StatelessWidget {
  const SendButton({super.key, required this.state, required this.tip, this.onTap, this.size = 32});
  final SendState state;
  final String tip;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final on = state != SendState.empty;
    final ink = C.light ? C.onPrimary : C.bg;
    final glyph = size >= 40 ? 20.0 : 17.0;
    final Widget face = switch (state) {
      SendState.empty => Icon(Ic.send, size: glyph, color: C.dim),
      SendState.ready => Icon(IcF.send, size: glyph, color: ink),
      SendState.busy => Container(width: 11, height: 11, decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(3))),
    };
    final d = reduceMotion ? Duration.zero : Mo.slow;
    return Tooltip(
      message: tip,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: tip,
        excludeSemantics: true,
        child: Hover(
          onTap: onTap,
          r: R.md,
          scale: .92,
          builder: (h) => SizedBox.square(
            dimension: size,
            child: Stack(fit: StackFit.expand, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: on ? 1 : 0),
                duration: d,
                curve: on ? Mo.enter : Mo.exit,
                builder: (_, v, _) => AnimatedOpacity(
                  duration: d,
                  opacity: state == SendState.busy ? .3 : (h ? .86 : 1),
                  child: CustomPaint(painter: _Dab(v, pigment(C.violet))),
                ),
              ),
              AnimatedSwitcher(
                duration: d,
                switchInCurve: Mo.enter,
                switchOutCurve: Mo.exit,
                transitionBuilder: _turn,
                child: Center(key: ValueKey(state), child: face),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _turn(Widget c, Animation<double> a) {
    final flies = c.key == const ValueKey(SendState.ready) && state == SendState.busy;
    return FadeTransition(
      opacity: a,
      child: flies ? SlideTransition(position: Tween(begin: const Offset(.5, -.6), end: Offset.zero).animate(a), child: c) : ScaleTransition(scale: Tween(begin: .7, end: 1.0).animate(a), child: c),
    );
  }
}

class _Dab extends CustomPainter {
  _Dab(this.v, this.tone);
  final double v;
  final Color tone;

  @override
  void paint(Canvas canvas, Size size) {
    if (v <= 0) return;
    final box = Offset.zero & size;
    canvas
      ..save()
      ..clipPath(Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width * v.clamp(0, 1), size.height), const Radius.circular(R.md))));
    paintDab(canvas, box, tone, 7, across: true, radius: R.md);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Dab o) => o.v != v || o.tone != tone;
}
