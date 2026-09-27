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

class _HoverState extends State<Hover> {
  bool _h = false;
  bool _down = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final base = widget.color ?? Colors.transparent;
    final hov = Color.alphaBlend(widget.hoverColor, base);
    final bg = widget.on ? Color.alphaBlend(widget.onColor, base) : (_down ? Color.alphaBlend(widget.hoverColor, hov) : (_h ? hov : base));
    final tap = widget.onTap;
    return FocusableActionDetector(
      enabled: tap != null,
      mouseCursor: tap == null ? MouseCursor.defer : widget.cursor,
      onShowHoverHighlight: (v) => setState(() => _h = v),
      onShowFocusHighlight: (v) => setState(() => _focus = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          tap?.call();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: tap == null ? null : (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: tap,
        onLongPress: widget.onLongPress,
        onSecondaryTap: widget.onSecondaryTap,
        child: FocusRing(
          on: _focus,
          r: widget.r,
          child: AnimatedScale(
            scale: _down ? widget.scale : 1,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: _down ? const Duration(milliseconds: 60) : Mo.fast,
              curve: Mo.ease,
              padding: widget.padding,
              decoration: sqBox(
                color: bg,
                r: widget.r,
                shadow: !widget.depth
                    ? null
                    : (_h && !_down
                        ? const [BoxShadow(color: Color(0x29000000), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x40000000), blurRadius: 26, offset: Offset(0, 12), spreadRadius: -8)]
                        : kDepth),
              ),
              child: widget.builder(_h),
            ),
          ),
        ),
      ),
    );
  }
}

class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, {super.key, this.onTap, this.tip, this.size = 32, this.iconSize = 18, this.color, this.on = false, this.fill});
  final IconData icon;
  final VoidCallback? onTap;
  final String? tip;
  final double size;
  final double iconSize;
  final Color? color;
  final bool on;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final b = Hover(
      onTap: onTap,
      r: R.sm,
      on: on,
      color: fill,
      scale: .92,
      builder: (h) => SizedBox(
        width: size,
        height: size,
        child: Icon(icon, size: iconSize, color: onTap == null ? C.ghost : (color ?? (h || on ? C.text : C.faint))),
      ),
    );
    return tip == null ? b : Tooltip(message: tip!, child: b);
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(Sp.lg), this.r = R.md, this.blur = false, this.color, this.glow});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double r;

  final bool blur;
  final Color? color;

  final Color? glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: sqBox(
        r: r,
        color: color ?? C.s3,
        border: C.line,
        shadow: [
          ...kDepth,
          if (glow != null) BoxShadow(color: glow!.withValues(alpha: .12), blurRadius: 32, offset: const Offset(0, 12), spreadRadius: -12),
        ],
      ),
      child: child,
    );
  }
}

class PageHead extends StatelessWidget {
  const PageHead({super.key, required this.title, this.sub, this.actions = const [], this.onMenu, this.leading, this.maxWidth});
  final String title;

  final double? maxWidth;
  final String? sub;
  final List<Widget> actions;
  final VoidCallback? onMenu;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 720 && actions.isNotEmpty) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          PageHead(title: title, sub: sub, onMenu: onMenu, leading: leading),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.lg, Sp.md),
            child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final a in actions) a is SizedBox && (a.width ?? 0) > 100 ? SizedBox(width: min(a.width!, c.maxWidth - 36), child: a.child) : a,
            ]),
          ),
        ]);
      }
      return _row();
    });
  }

  Widget _row() {
    Widget row = Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl + 2, Sp.xl, Sp.xl + 2, Sp.lg),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        if (onMenu != null) ...[IconBtn(Ic.menu, onTap: onMenu), const SizedBox(width: 6)],
        if (leading != null) ...[leading!, const SizedBox(width: Sp.md + 2)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w600, letterSpacing: -.5, color: C.text, height: 1.15)),
            if (sub != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
              ),
          ]),
        ),
        ...actions,
      ]),
    );
    if (maxWidth != null) {
      row = Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth! + 2 * (Sp.xl + 2)), child: row));
    }
    if (!isWindowsDesktop) return row;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => startWindowDrag(),
      child: row,
    );
  }
}
