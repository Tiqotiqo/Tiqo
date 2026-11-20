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
import '../app/native/win_native.dart' show isWindowsDesktop;
import 'common.dart';
import '../app/native/drag_zone.dart';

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
    final side = size < 40 && MediaQuery.sizeOf(context).width < 600 ? 40.0 : size;
    final b = Hover(
      onTap: onTap,
      r: R.sm,
      on: on,
      color: fill,
      scale: .92,
      builder: (h) => SizedBox(
        width: side,
        height: side,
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
    return Stack(children: [
      Positioned.fill(
        child: GestureDetector(behavior: HitTestBehavior.opaque, onPanStart: (_) => NativeWindow.drag()),
      ),
      row,
    ]);
  }
}

class SegTabs<T> extends StatelessWidget {
  const SegTabs({super.key, required this.items, required this.value, required this.onChanged, this.dense = false});
  final List<(T, String, IconData?)> items;
  final T value;
  final ValueChanged<T> onChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final idx = max(0, items.indexWhere((e) => e.$1 == value));
    final h = dense ? 26.0 : 30.0;
    return Container(
      height: h + 6,
      padding: const EdgeInsets.all(3),
      decoration: sqBox(color: const Color(0x40000000), r: R.sm + 1, border: C.lineSoft),
      child: LayoutBuilder(builder: (context, c) {
        final intrinsic = !c.maxWidth.isFinite;
        if (intrinsic) {
          return Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (v, label, icon) in items) _tab(v, label, icon, v == value, h),
          ]);
        }
        final w = c.maxWidth / items.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: Mo.base,
            curve: Mo.ease,
            left: idx * w,
            width: w,
            top: 0,
            bottom: 0,
            child: DecoratedBox(decoration: sqBox(color: C.s7, r: R.xs)),
          ),
          Row(children: [for (final (v, label, icon) in items) Expanded(child: _tab(v, label, icon, v == value, h, bg: false))]),
        ]);
      }),
    );
  }

  Widget _tab(T v, String label, IconData? icon, bool on, double h, {bool bg = true}) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            haptic();
            onChanged(v);
          },
          child: LayoutBuilder(builder: (context, c) {
            final narrow = label.isNotEmpty && c.maxWidth.isFinite && c.maxWidth < (icon != null ? 72 : 44);
            return AnimatedContainer(
            duration: Mo.base,
            curve: Mo.ease,
            height: h,
            padding: EdgeInsets.symmetric(horizontal: narrow || label.isEmpty ? Sp.xs : Sp.md),
            decoration: bg && on ? sqBox(color: C.s7, r: R.xs) : null,
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null && !narrow) Icon(icon, size: 14, color: on ? C.text : C.faint),
              if (icon != null && !narrow && label.isNotEmpty) const SizedBox(width: 6),
              if (label.isNotEmpty) Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: dense ? Fs.xs : Fs.sm, fontWeight: FontWeight.w500, color: on ? C.text : C.muted, height: 1.25, leadingDistribution: TextLeadingDistribution.even)),
              ),
            ]),
          );
          }),
        ),
      );
}

class Rolling extends StatelessWidget {
  const Rolling(this.value, {super.key, this.style, this.suffix = ''});
  final num value;
  final TextStyle? style;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutExpo,
      builder: (_, v, __) => Text(
        '${value is int ? v.round() : v.toStringAsFixed(1)}$suffix',
        style: (style ?? const TextStyle()).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.suffix = '', this.detail, this.color, this.icon});
  final String label;
  final num value;
  final String suffix;
  final String? detail;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md + 2, Sp.lg, Sp.md + 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color ?? C.faint), const SizedBox(width: 6)],
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.muted, fontWeight: FontWeight.w500)),
          ),
        ]),
        const SizedBox(height: Sp.sm),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Rolling(value, suffix: suffix, style: const TextStyle(fontSize: Fs.x2 + 4, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.8)),
        ),
        if (detail != null) Text(detail!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

class HoldButton extends StatefulWidget {
  const HoldButton({super.key, required this.label, required this.onConfirm, this.icon, this.color = C.red, this.ms = 900});
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback onConfirm;
  final int ms;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.ms))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        haptic(true);
        widget.onConfirm();
        _c.value = 0;
      }
    });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Mantén pulsado',
      child: GestureDetector(
        onTapDown: (_) => _c.forward(),
        onTapUp: (_) => _c.reverse(),
        onTapCancel: () => _c.reverse(),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Transform.scale(
            scale: 1 - _c.value * .04,
            child: Container(
              height: 40,
              decoration: sqBox(color: widget.color.withValues(alpha: .12), r: 13, border: widget.color.withValues(alpha: .3)),
              child: ClipSmoothRect(
                radius: sq(13),
                child: Stack(children: [
                  FractionallySizedBox(widthFactor: _c.value.toDouble(), child: Container(color: widget.color.withValues(alpha: .35))),
                  Center(
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (widget.icon != null) ...[Icon(widget.icon, size: 16, color: widget.color), const SizedBox(width: 8)],
                      Text(widget.label, style: TextStyle(fontWeight: FontWeight.w500, color: widget.color, fontSize: Fs.sm, height: 1.25, leadingDistribution: TextLeadingDistribution.even)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Chip2 extends StatelessWidget {
  const Chip2(this.label, {super.key, this.icon, this.color, this.onTap, this.on = false});
  final String label;
  final IconData? icon;
  final Color? color;
  final VoidCallback? onTap;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.faint;
    return Hover(
      onTap: onTap,
      r: R.sm,
      color: on ? (color == null ? C.s7 : c.withValues(alpha: .14)) : C.s4,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: c), const SizedBox(width: 6)],
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: on || h ? C.text : C.text2, height: 1.25, leadingDistribution: TextLeadingDistribution.even)),
        ),
      ]),
    );
  }
}

class Btn extends StatefulWidget {
  const Btn(this.label, {super.key, this.icon, this.onTap, this.primary = false, this.dense = false, this.ghost = false, this.pill = false, this.danger = false});
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool dense;

  final bool ghost;
  final bool pill;

  final bool danger;

  @override
  State<Btn> createState() => _BtnState();
}

class _BtnState extends State<Btn> {
  bool _h = false;
  bool _down = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final off = w.onTap == null;
    final hot = _h && !off;
    final fg = off
        ? C.dim
        : w.primary
            ? C.onPrimary
            : w.danger
                ? C.red
                : (hot || !w.ghost ? C.text : C.muted);
    final bg = w.primary
        ? (off ? C.s7 : (hot ? const Color(0xFFEDEDED) : C.primary))
        : w.pill
            ? (hot ? const Color(0xFF2E2E2E) : C.s7)
            : (hot ? C.hover : Colors.transparent);
    final r = w.pill ? 999.0 : R.sm;
    final h = w.pill ? 40.0 : (w.dense ? 28.0 : 32.0);
    return FocusableActionDetector(
      enabled: !off,
      mouseCursor: off ? MouseCursor.defer : SystemMouseCursors.click,
      onShowHoverHighlight: (v) => setState(() => _h = v),
      onShowFocusHighlight: (v) => setState(() => _focus = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          w.onTap?.call();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: w.onTap,
        onTapDown: off ? null : (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: FocusRing(
          on: _focus,
          r: r,
          child: AnimatedScale(
            scale: _down ? .97 : 1,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: Mo.fast,
              curve: Mo.ease,
              height: h,
              padding: EdgeInsets.symmetric(horizontal: w.pill ? Sp.xl - 4 : (w.dense ? 10 : 12)),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(r),
                border: w.primary || w.ghost || w.pill ? null : Border.all(color: hot ? C.lineStrong : C.line),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (w.icon != null) ...[
                  Icon(w.icon, size: w.dense ? 14 : 15, color: w.primary || w.danger || off ? fg : (hot ? C.text : C.faint)),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(w.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: w.dense ? Fs.xs : Fs.sm, color: fg, height: 1.25, leadingDistribution: TextLeadingDistribution.even)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class MenuOpt<T> {
  const MenuOpt(this.value, this.label, {this.icon, this.danger = false, this.divider = false});
  final T value;
  final String label;
  final IconData? icon;
  final bool danger;

  final bool divider;
}

Future<T?> menuAt<T>(BuildContext context, Offset at, List<MenuOpt<T>> opts) {
  final size = MediaQuery.sizeOf(context);
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromLTRB(at.dx, at.dy, size.width - at.dx, size.height - at.dy),
    color: C.s5,
    elevation: 0,
    shadowColor: Colors.transparent,
    menuPadding: const EdgeInsets.all(Sp.xs),
    popUpAnimationStyle: const AnimationStyle(duration: Mo.fast, reverseDuration: Duration(milliseconds: 100)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.md - 2), side: const BorderSide(color: C.line)),
    items: [
      for (final o in opts) ...[
        if (o.divider) const PopupMenuDivider(height: 9),
        PopupMenuItem<T>(
          value: o.value,
          height: size.width < 600 ? 44 : 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(children: [
            if (o.icon != null) ...[Icon(o.icon, size: 15, color: o.danger ? C.red : C.faint), const SizedBox(width: 10)],
            Text(o.label, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: o.danger ? C.red : C.text2, height: 1.25, leadingDistribution: TextLeadingDistribution.even)),
          ]),
        ),
      ],
    ],
  );
}

Widget dialogActions(BuildContext ctx, {required String ok, String cancel = 'Cancelar', required VoidCallback onOk, VoidCallback? onCancel}) =>
    Row(children: [
      Expanded(child: Btn(cancel, pill: true, onTap: onCancel ?? () => Navigator.pop(ctx))),
      const SizedBox(width: Sp.sm + 2),
      Expanded(child: Btn(ok, pill: true, primary: true, onTap: onOk)),
    ]);

Future<bool> confirmSq(BuildContext context, String title, String body, {String ok = 'Borrar'}) async {
  final r = await showSqDialog<bool>(
    context,
    width: 400,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.sm),
        Text(body, style: const TextStyle(color: C.muted, fontSize: Fs.md, height: 1.45)),
        const SizedBox(height: Sp.xl),
        dialogActions(ctx, ok: ok, onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
      ]),
    ),
  );
  return r == true;
}

Future<String?> askText(BuildContext context, String title, {String initial = '', String hint = '', String ok = 'Guardar'}) async {
  final c = TextEditingController(text: initial);
  final r = await showSqDialog<bool>(
    context,
    width: 400,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.lg),
        Field(controller: c, hint: hint, autofocus: true, onSubmit: (_) => Navigator.pop(ctx, true)),
        const SizedBox(height: Sp.xl),
        dialogActions(ctx, ok: ok, onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
      ]),
    ),
  );
  final t = c.text.trim();
  c.dispose();
  return r == true && t.isNotEmpty ? t : null;
}

class Field extends StatefulWidget {
  const Field({super.key, this.controller, this.hint, this.onSubmit, this.onChanged, this.icon, this.autofocus = false, this.maxLines = 1, this.focus, this.obscure = false, this.mono = false, this.dense = false});
  final TextEditingController? controller;

  final bool dense;
  final String? hint;
  final ValueChanged<String>? onSubmit;
  final ValueChanged<String>? onChanged;
  final IconData? icon;
  final bool autofocus;
  final int? maxLines;
  final FocusNode? focus;
  final bool obscure;
  final bool mono;

  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  FocusNode? _own;
  FocusNode get _node => widget.focus ?? (_own ??= FocusNode());
  bool _on = false;

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(Field old) {
    super.didUpdateWidget(old);
    if (old.focus != widget.focus) {
      (old.focus ?? _own)?.removeListener(_onFocus);
      _node.addListener(_onFocus);
    }
  }

  void _onFocus() {
    if (mounted && _node.hasFocus != _on) setState(() => _on = _node.hasFocus);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return AnimatedContainer(
      duration: Mo.fast,
      decoration: BoxDecoration(
        color: w.dense ? Colors.transparent : C.s4,
        borderRadius: BorderRadius.circular(R.sm),
        border: Border.all(color: _on ? C.lineStrong : C.line),
      ),
      height: w.dense ? 32 : null,
      padding: EdgeInsets.symmetric(horizontal: w.dense ? 10 : 12),
      child: Row(crossAxisAlignment: w.maxLines == 1 ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
        if (w.icon != null) ...[
          Padding(padding: EdgeInsets.only(top: w.maxLines == 1 ? 0 : 11), child: Icon(w.icon, size: w.dense ? 14 : 16, color: _on ? C.muted : C.faint)),
          SizedBox(width: w.dense ? 8 : 10),
        ],
        Expanded(
          child: TextField(
            controller: w.controller,
            focusNode: _node,
            autofocus: w.autofocus,
            obscureText: w.obscure,
            maxLines: w.obscure ? 1 : w.maxLines,
            onSubmitted: w.onSubmit,
            onChanged: w.onChanged,
            style: TextStyle(color: C.text, fontSize: w.dense ? Fs.sm : Fs.md, fontWeight: FontWeight.w500, height: 1.35, leadingDistribution: TextLeadingDistribution.even, fontFamily: w.mono ? 'GeistMono' : null),
            cursorColor: C.text,
            cursorWidth: 1.5,
            decoration: InputDecoration(
              hintText: w.hint,
              hintStyle: const TextStyle(color: C.faint, fontWeight: FontWeight.w500),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: w.dense ? 8 : 10),
            ),
          ),
        ),
      ]),
    );
  }
}

class Ticks extends StatelessWidget {
  const Ticks({super.key, required this.value, this.n = 24, this.color, this.height = 14});
  final double value;
  final int n;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Tq.of(context).accent;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Row(children: [
        for (var i = 0; i < n; i++)
          Expanded(
            child: Container(
              height: height,
              margin: const EdgeInsets.symmetric(horizontal: 1.2),
              decoration: BoxDecoration(
                color: i < (v * n).round() ? c : Colors.white.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
      ]),
    );
  }
}

class Ring extends StatelessWidget {
  const Ring({super.key, required this.value, this.size = 64, this.stroke = 7, this.color, this.child});
  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Tq.of(context).accent;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: const Duration(milliseconds: 1000),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _RingPainter(v, c, stroke), child: Center(child: child)),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.c, this.w);
  final double v;
  final Color c;
  final double w;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromLTWH(w / 2, w / 2, s.width - w, s.height - w);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, -pi / 2, pi * 2, false, p..color = Colors.white.withValues(alpha: .08));
    if (v > 0) canvas.drawArc(r, -pi / 2, pi * 2 * v, false, p..color = c);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.c != c;
}

class BlockLoader extends StatefulWidget {
  const BlockLoader({super.key, this.color, this.size = 5});
  final Color? color;
  final double size;
  @override
  State<BlockLoader> createState() => _BlockLoaderState();
}

class _BlockLoaderState extends State<BlockLoader> {
  late final Timer _t;
  int _i = 0;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 110), (_) => setState(() => _i++));
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? Tq.of(context).accent;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var k = 0; k < 4; k++)
        Container(
          width: widget.size,
          height: widget.size,
          margin: const EdgeInsets.only(right: 3),
          color: c.withValues(alpha: (_i % 6) == k ? 1 : ((_i % 6) - 1 == k ? .5 : .15)),
        ),
    ]);
  }
}

Future<T?> showSqDialog<T>(BuildContext context, {required Widget Function(BuildContext) builder, double width = 460}) => showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'cerrar',
      barrierColor: Colors.transparent,
      transitionDuration: Mo.slow,
      pageBuilder: (ctx, _, __) => Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Padding(
            padding: EdgeInsets.all(MediaQuery.sizeOf(ctx).width < 600 ? Sp.md : Sp.xl),
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: sqBox(
                  color: C.s5,
                  r: R.xl + 4,
                  border: C.line,
                  shadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 48, offset: Offset(0, 24), spreadRadius: -8)],
                ),
                child: builder(ctx),
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (ctx, a, _, child) {
        final v = CurvedAnimation(parent: a, curve: Mo.settle, reverseCurve: Curves.easeIn);
        return Stack(children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: a,
                builder: (_, __) => AppState.instance.setting<String>('backdrop', '').isNotEmpty &&
                        AppState.instance.setting<String>('backdrop', '') != 'solid'
                    ? ColoredBox(color: Colors.black.withValues(alpha: .5 * a.value))
                    : BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 3 * a.value, sigmaY: 3 * a.value, tileMode: TileMode.mirror),
                        child: ColoredBox(color: Colors.black.withValues(alpha: .44 * a.value)),
                      ),
              ),
            ),
          ),
          FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(v), child: child)),
        ]);
      },
    );

abstract final class TapOrigin {
  static Offset? last;
  static bool _on = false;
  static void init() {
    if (_on) return;
    _on = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
      if (e is PointerDownEvent) last = e.position;
    });
  }
}

class OpenZoom extends StatefulWidget {
  const OpenZoom({super.key, required this.child});
  final Widget child;

  @override
  State<OpenZoom> createState() => _OpenZoomState();
}

class _OpenZoomState extends State<OpenZoom> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  final Offset? _tap = TapOrigin.last;
  Alignment _origin = Alignment.center;

  @override
  void initState() {
    super.initState();
    if (reduceMotion) {
      _c.value = 1;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && _tap != null) {
        final p = box.globalToLocal(_tap);
        setState(() => _origin = Alignment((p.dx / box.size.width) * 2 - 1, (p.dy / box.size.height) * 2 - 1));
      }
      _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = Mo.settle.transform(_c.value);
          if (t >= 1) return child!;
          return Opacity(
            opacity: Curves.easeOut.transform((_c.value * 1.8).clamp(0, 1)),
            child: Transform.scale(
              scale: .86 + .14 * t,
              alignment: _origin,
              child: ClipRRect(borderRadius: BorderRadius.circular(R.lg * (1 - t)), child: child),
            ),
          );
        },
      );
}

class Toggle extends StatelessWidget {
  const Toggle(this.value, this.onChanged, {super.key, this.color});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final on = color ?? C.green;
    return MouseRegion(
      cursor: onChanged == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: Mo.base,
          curve: Mo.settle,
          width: 34,
          height: 20,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? on : const Color(0x24FFFFFF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: value ? Colors.transparent : C.line),
          ),
          child: AnimatedAlign(
            duration: Mo.base,
            curve: Mo.settle,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Kbd extends StatelessWidget {
  const Kbd(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 22),
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: C.s4,
          borderRadius: BorderRadius.circular(R.xs - 1),
          border: Border.all(color: C.line),
          boxShadow: const [BoxShadow(color: C.lineStrong, offset: Offset(0, 1.5))],
        ),
        child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: C.muted, height: 1.2, leadingDistribution: TextLeadingDistribution.even)),
      );
}

bool get reduceMotion => AppState.instance.reduceMotion;

enum IconMotion { none, tilt, swing, lift, spin, pop, rise }

class MotionIcon extends StatefulWidget {
  const MotionIcon(this.icon, {super.key, required this.hovered, this.motion = IconMotion.pop, this.size = 20, this.color});
  final IconData icon;
  final bool hovered;
  final IconMotion motion;
  final double size;
  final Color? color;

  static bool get enabled => AppState.instance.setting('iconMotion', true) && !AppState.instance.reduceMotion;

  @override
  State<MotionIcon> createState() => _MotionIconState();
}

class _MotionIconState extends State<MotionIcon> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void didUpdateWidget(MotionIcon old) {
    super.didUpdateWidget(old);
    if (widget.hovered && !old.hovered && widget.motion != IconMotion.none && MotionIcon.enabled) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(widget.icon, size: widget.size, color: widget.color);
    return AnimatedBuilder(
      animation: _c,
      child: icon,
      builder: (context, child) {
        final t = _c.value;
        if (t == 0 || t == 1) return child!;
        final s = sin(pi * Curves.easeOut.transform(t));
        return switch (widget.motion) {
          IconMotion.tilt => Transform.rotate(angle: -.2 * s, child: child),
          IconMotion.swing => Transform.rotate(angle: sin(t * pi * 3) * (1 - t) * .28, alignment: Alignment.topCenter, child: child),
          IconMotion.lift => Transform.translate(offset: Offset(0, -2.5 * s), child: child),
          IconMotion.spin => Transform.rotate(angle: .7 * s, child: child),
          IconMotion.pop => Transform.scale(scale: 1 + .14 * s, child: child),
          IconMotion.rise => Transform.scale(scaleY: 1 + .2 * s, alignment: Alignment.bottomCenter, child: child),
          IconMotion.none => child!,
        };
      },
    );
  }
}

class NewTile extends StatefulWidget {
  const NewTile({super.key, required this.label, required this.onTap, this.sub, this.compact = false});
  final String label;
  final String? sub;

  final bool compact;
  final VoidCallback onTap;

  @override
  State<NewTile> createState() => _NewTileState();
}

class _NewTileState extends State<NewTile> {
  bool _h = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: Hover(
          onTap: widget.onTap,
          r: R.lg,
          hoverColor: const Color(0x08FFFFFF),
          scale: .98,
          builder: (h) => CustomPaint(
            painter: _DashedRect(color: h ? C.lineStrong : C.line, r: widget.compact ? R.md : R.lg),
            child: widget.compact
                ? Center(
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      AnimatedRotation(
                        turns: _h ? .25 : 0,
                        duration: Mo.slow,
                        curve: Mo.settle,
                        child: Icon(Ic.plus, size: 15, color: h ? C.text : C.muted),
                      ),
                      const SizedBox(width: Sp.sm),
                      Flexible(
                        child: Text(widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: h ? C.text : C.muted)),
                      ),
                    ]),
                  )
                : Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AnimatedContainer(
                  duration: Mo.fast,
                  width: 40,
                  height: 40,
                  decoration: sqBox(color: h ? C.s6 : C.s4, r: R.md, border: C.line),
                  child: AnimatedRotation(
                    turns: _h ? .25 : 0,
                    duration: Mo.slow,
                    curve: Mo.settle,
                    child: Icon(Ic.plus, size: 18, color: h ? C.text : C.text2),
                  ),
                ),
                const SizedBox(height: Sp.md),
                Text(widget.label, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: h ? C.text : C.text2)),
                if (widget.sub != null) ...[
                  const SizedBox(height: 2),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
                    child: Text(widget.sub!, textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.4)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );
}

class CreateEmpty extends StatelessWidget {
  const CreateEmpty({super.key, required this.label, required this.onTap, this.sub});
  final String label;
  final String? sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: SizedBox(height: 200, child: NewTile(label: label, sub: sub, onTap: onTap)),
          ),
        ),
      );
}

class _DashedRect extends CustomPainter {
  _DashedRect({required this.color, required this.r});
  final Color color;
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), Radius.circular(r)));
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, min(d + 5, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRect o) => o.color != color || o.r != r;
}
