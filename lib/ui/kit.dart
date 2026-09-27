import 'dart:async';
import 'dart:math';
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../app/icons.dart';
import '../app/native/win_native.dart' show isWindowsDesktop, startWindowDrag;
import 'common.dart';

export '../app/tokens.dart';

const kBackdrop = C.bg;

const kPanel = C.s1;
const kContent = C.s2;
const kPanelItem = C.active;
const kHover = C.hover;
const kLine = C.line;
const kText = C.text;
const kText2 = C.text2;
const kMuted = C.muted;
const kFaint = C.faint;
const kGreen = C.green;

SmoothBorderRadius sq(double r) => SmoothBorderRadius(cornerRadius: r, cornerSmoothing: .7);

ShapeDecoration sqBox({Color? color, double r = 16, Color? border, double bw = 1, Gradient? gradient, List<BoxShadow>? shadow}) =>
    ShapeDecoration(
      color: gradient == null ? color : null,
      gradient: gradient,
      shadows: shadow,
      shape: SmoothRectangleBorder(
        borderRadius: sq(r),
        side: border == null ? BorderSide.none : BorderSide(color: border, width: bw),
      ),
    );

const kDepth = [
  BoxShadow(color: Color(0x29000000), blurRadius: 2, offset: Offset(0, 1)),
  BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -8),
];

class CardFrame extends StatelessWidget {
  const CardFrame({super.key, required this.child, this.r = 18, this.color = kPanel, this.rim = true});
  final Widget child;
  final double r;
  final Color color;

  final bool rim;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: rim ? _RimPainter(r) : null,
        child: SqClip(r: r, child: ColoredBox(color: color, child: child)),
      );
}

class _RimPainter extends CustomPainter {
  _RimPainter(this.r);
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.5);
    final path = SmoothRectangleBorder(borderRadius: sq(r)).getOuterPath(rect);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x1CFFFFFF), Color(0x0AFFFFFF), Color(0x05FFFFFF)],
        stops: [0, .18, 1],
      ).createShader(rect);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_RimPainter o) => o.r != r;
}

class SqClip extends StatelessWidget {
  const SqClip({super.key, required this.child, this.r = 16});
  final Widget child;
  final double r;
  @override
  Widget build(BuildContext context) => ClipSmoothRect(radius: sq(r), child: child);
}

final keyboardNav = ValueNotifier<bool>(false);
bool _navHooked = false;

void _hookNav() {
  if (_navHooked) return;
  _navHooked = true;
  HardwareKeyboard.instance.addHandler((e) {
    final k = e.logicalKey;
    if (e is KeyDownEvent &&
        (k == LogicalKeyboardKey.tab ||
            k == LogicalKeyboardKey.arrowDown ||
            k == LogicalKeyboardKey.arrowUp ||
            k == LogicalKeyboardKey.arrowLeft ||
            k == LogicalKeyboardKey.arrowRight)) {
      keyboardNav.value = true;
    }
    return false;
  });
  GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
    if (e is PointerDownEvent) keyboardNav.value = false;
  });
}

class FocusRing extends StatelessWidget {
  const FocusRing({super.key, required this.on, required this.child, this.r = R.sm});
  final bool on;
  final Widget child;
  final double r;

  @override
  Widget build(BuildContext context) {
    _hookNav();
    if (!on) return child;
    return ValueListenableBuilder<bool>(
      valueListenable: keyboardNav,
      child: child,
      builder: (_, kb, child) => CustomPaint(foregroundPainter: kb ? _RingFocusPainter(r) : null, child: child),
    );
  }
}

class _RingFocusPainter extends CustomPainter {
  _RingFocusPainter(this.r);
  final double r;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).inflate(2);
    canvas.drawPath(
      SmoothRectangleBorder(borderRadius: sq(r + 2)).getOuterPath(rect),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = C.muted,
    );
  }

  @override
  bool shouldRepaint(_RingFocusPainter o) => o.r != r;
}

class Hover extends StatefulWidget {
  const Hover({
    super.key,
    required this.builder,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.r = R.sm,
    this.padding = EdgeInsets.zero,
    this.color,
    this.hoverColor = kHover,
    this.on = false,
    this.onColor = kPanelItem,
    this.scale = 1,
    this.cursor = SystemMouseCursors.click,
    this.depth = false,
  });

  final Widget Function(bool hover) builder;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final double r;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color hoverColor;
  final bool on;
  final Color onColor;

  final double scale;
  final MouseCursor cursor;

  final bool depth;

  @override
  State<Hover> createState() => _HoverState();
}
