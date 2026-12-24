import '../mobile/m_kit.dart' show MenuDots, MRound, M;
import '../mobile/m_sheet.dart' show mSheets, showMSheet;
import 'dart:async';
import 'dart:math';
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'motion/motion.dart' show NumberFlow, TouchRoom, springTo;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../app/back_layer.dart';
import '../app/icons.dart';
import '../app/native/win_native.dart' show hasNativeWindow;
import 'common.dart';
import 'glyph.dart';
import 'menu.dart';
import '../app/shell.dart' show DragArea;
import '../app/lang.dart';
import '../app/native/glass.dart' show WindowGlass;
import '../app/wallpaper.dart' show Wallpaper;

export '../app/tokens.dart';
export 'menu.dart' show MenuOpt, menuAt;

Color get kBackdrop => WindowGlass.on ? C.bg.withValues(alpha: WindowGlass.frame) : Wallpaper.instance.picture && Wallpaper.instance.hasImage ? Colors.transparent : C.bg;

Color get kPanel => C.s1;
Color get kContent => C.s2;
Color get kPanelItem => C.active;
Color get kHover => C.hover;
Color get kLine => C.line;
Color get kText => C.text;
Color get kText2 => C.text2;
Color get kMuted => C.muted;
Color get kFaint => C.faint;
Color get kGreen => C.green;

Color tintBg(Color c, [double a = .13]) => C.vivid(c).withValues(alpha: C.clear ? a * .4 : a);
Color tintInk(Color c) => C.over || C.clear ? C.ink(Color.lerp(c, C.text, .55)!) : Color.lerp(c, C.text, .55)!;

const kSide = Sp.xl + 2;

double pageSide(BuildContext context) => MediaQuery.sizeOf(context).width < 600 ? M.side : kSide;

bool touchUI(BuildContext context) {
  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) return true;
  return MediaQuery.sizeOf(context).width < 600;
}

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

List<BoxShadow> get kDepth => C.light
    ? const [BoxShadow(color: Color(0x0D111118), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x14111118), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -10)]
    : const [BoxShadow(color: Color(0x29000000), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -8)];

List<BoxShadow> get kDepthHot => C.light
    ? const [BoxShadow(color: Color(0x14111118), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x2E111118), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -8)]
    : const [BoxShadow(color: Color(0x29000000), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x40000000), blurRadius: 26, offset: Offset(0, 12), spreadRadius: -8)];

class CardFrame extends StatelessWidget {
  CardFrame({super.key, required this.child, this.r = 18, Color? color, this.rim = true}) : color = color ?? kPanel;
  final Widget child;
  final double r;
  final Color color;

  final bool rim;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: rim ? _RimPainter(r, C.light) : null,
        child: SqClip(r: r, child: ColoredBox(color: color, child: child)),
      );
}

class _RimPainter extends CustomPainter {
  _RimPainter(this.r, this.light);
  final double r;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.5);
    final path = SmoothRectangleBorder(borderRadius: sq(r)).getOuterPath(rect);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: light ? const [Color(0x0D16161D), Color(0x1216161D), Color(0x1F16161D)] : const [Color(0x1CFFFFFF), Color(0x0AFFFFFF), Color(0x05FFFFFF)],
        stops: const [0, .18, 1],
      ).createShader(rect);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_RimPainter o) => o.r != r || o.light != light;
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
  Hover({
    super.key,
    required this.builder,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.onSecondary,
    this.r = R.sm,
    this.padding = EdgeInsets.zero,
    this.color,
    Color? hoverColor,
    this.on = false,
    Color? onColor,
    this.scale = 1,
    this.cursor = SystemMouseCursors.click,
    this.depth = false,
  }) : onColor = onColor ?? kPanelItem, hoverColor = hoverColor ?? kHover;

  final Widget Function(bool hover) builder;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;

  final ValueChanged<Offset>? onSecondary;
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
  bool _over = false;
  bool _down = false;
  bool _focus = false;

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  @override
  Widget build(BuildContext context) {
    final h = _over || _MenuHot.of(context);
    final base = widget.color ?? Colors.transparent;
    final hov = Color.alphaBlend(widget.hoverColor, base);
    final touch = touchUI(context);
    final bg = widget.on ? Color.alphaBlend(widget.onColor, base) : (_down ? (touch ? Color.alphaBlend(C.hover, base) : Color.alphaBlend(widget.hoverColor, hov)) : (h && !touch ? hov : base));
    final tap = widget.onTap;
    return FocusableActionDetector(
      enabled: tap != null,
      mouseCursor: tap == null ? MouseCursor.defer : widget.cursor,
      onShowHoverHighlight: (v) => _set(() => _over = v),
      onShowFocusHighlight: (v) => _set(() => _focus = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          tap?.call();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: tap == null ? null : (_) => _set(() => _down = true),
        onTapUp: tap == null ? null : (_) => _set(() => _down = false),
        onTapCancel: tap == null ? null : () => _set(() => _down = false),
        onTap: tap,
        onLongPress: widget.onLongPress,
        onSecondaryTap: widget.onSecondaryTap,
        onSecondaryTapUp: widget.onSecondary == null ? null : (d) => widget.onSecondary!(d.globalPosition),
        child: FocusRing(
          on: _focus,
          r: widget.r,
          child: AnimatedScale(
            scale: _down ? widget.scale : 1,
            duration: const Duration(milliseconds: 110),
            curve: Mo.enter,
            child: AnimatedContainer(
              duration: _down ? const Duration(milliseconds: 60) : (touch ? const Duration(milliseconds: 260) : Mo.fast),
              curve: Mo.ease,
              padding: widget.padding,
              decoration: sqBox(
                color: bg,
                r: widget.r,
                shadow: !widget.depth
                    ? null
                    : (h && !_down
                        ? kDepthHot
                        : kDepth),
              ),
              child: widget.builder(h),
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
    final side = size < 40 && touchUI(context) ? 40.0 : size;
    final b = TouchRoom(
      on: touchUI(context),
      child: Hover(
      onTap: onTap,
      r: R.pill,
      on: on,
      color: fill,
      scale: .92,
      builder: (h) => SizedBox(
        width: side,
        height: side,
        child: Icon(icon, size: iconSize, color: onTap == null ? C.ghost : (color ?? (h || on ? C.text : C.faint))),
      ),
    ));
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
    if (MediaQuery.sizeOf(context).width < 600) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(color: color ?? M.card, borderRadius: BorderRadius.circular(M.radius)),
        child: child,
      );
    }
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
  const PageHead({super.key, required this.title, this.sub, this.phoneSub, this.actions = const [], this.onMenu, this.leading, this.maxWidth});
  final String title;
  final String? phoneSub;

  final double? maxWidth;
  final String? sub;
  final List<Widget> actions;
  final VoidCallback? onMenu;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 600) {
        bool field(Widget a) => a is SizedBox && (a.width ?? 0) > 100 && a.child != null;
        final fields = [for (final a in actions) if (field(a)) (a as SizedBox).child!];
        bool isAdd(Widget a) => (a is IconBtn && a.icon == Ic.plus && a.onTap != null) || (a is Btn && a.icon == Ic.plus && a.onTap != null);
        VoidCallback? addTap;
        for (final a in actions) {
          if (isAdd(a)) addTap ??= a is IconBtn ? a.onTap : (a as Btn).onTap;
        }
        Widget? phoneAct(Widget a) {
          if (a is SizedBox) return a.child == null ? null : a;
          if (a is Btn && a.icon != null) return MRound(a.icon!, tip: a.label, onTap: a.onTap);
          if (a is IconBtn) return MRound(a.icon, tip: a.tip, onTap: a.onTap, color: a.color);
          return a;
        }
        final acts = [for (final a in actions) if (!field(a) && !isAdd(a)) ?phoneAct(a)];
        final s = phoneSub ?? sub;
        final phone = MediaQuery.sizeOf(context).width < 600;
        return Padding(
          padding: phone ? const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, Sp.md) : const EdgeInsets.fromLTRB(kSide, Sp.lg, kSide, Sp.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (onMenu != null) ...[MenuDots(onTap: onMenu), const SizedBox(width: Sp.md)],
                if (leading != null) ...[leading!, const SizedBox(width: Sp.md)],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const SizedBox(height: M.titleNudge), 
                    SizedBox(height: Fs.x3 * 1.1, child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(title, maxLines: 1, softWrap: false, style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                    )),
                    if (s != null && s.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
                    ],
                  ]),
                ),
                for (final a in acts) ...[const SizedBox(width: 6), a],
                ?(addTap == null ? null : FabClaim(onTap: addTap)),
              ]),
            ),
            for (final f in fields) ...[const SizedBox(height: Sp.md), SizedBox(width: double.infinity, child: f)],
          ]),
        );
      }
      final real = actions.where((a) => a is! SizedBox || a.child != null).length;
      if (c.maxWidth < 720 && real > 1) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          PageHead(title: title, sub: sub, onMenu: onMenu, leading: leading),
          Padding(
            padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, Sp.md),
            child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final a in actions) a is SizedBox && (a.width ?? 0) > 100 ? SizedBox(width: min(a.width!, c.maxWidth - kSide * 2), child: a.child) : a,
            ]),
          ),
        ]);
      }
      return _row();
    });
  }

  Widget _row() {
    Widget row = Padding(
      padding: const EdgeInsets.fromLTRB(kSide, Sp.xl, kSide, Sp.lg),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (onMenu != null) ...[MenuDots(onTap: onMenu), const SizedBox(width: 6)],
        if (leading != null) ...[leading!, const SizedBox(width: Sp.md + 2)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, color: C.text, height: 1.15)),
            if (sub != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
              ),
          ]),
        ),
        // Los botones se centran con la línea del título (no con título y subtítulo juntos), midan lo que midan.
        if (actions.isNotEmpty)
          SizedBox(
            height: Fs.x3 * 1.15,
            child: Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
      ]),
    );
    if (maxWidth != null) {
      row = Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth! + 2 * kSide), child: row));
    }
    if (!hasNativeWindow) return row;
    return DragArea(child: row);
  }
}

class SegTabs<T> extends StatelessWidget {
  const SegTabs({super.key, required this.items, required this.value, required this.onChanged, this.dense = false});
  final List<(T, String, IconData?)> items;
  final T value;
  final ValueChanged<T> onChanged;
  final bool dense;

  TextStyle _style(bool on) => TextStyle(fontSize: dense ? Fs.xs : Fs.sm, fontWeight: FontWeight.w500, color: on ? C.text : C.muted, height: 1.25, leadingDistribution: TextLeadingDistribution.even);

  @override
  Widget build(BuildContext context) {
    final idx = max(0, items.indexWhere((e) => e.$1 == value));
    final h = touchUI(context) ? 34.0 : (dense ? 26.0 : 30.0);
    final scaler = MediaQuery.textScalerOf(context);
    final textW = [
      for (final (_, label, _) in items)
        if (label.isEmpty)
          0.0
        else
          (TextPainter(text: TextSpan(text: label, style: DefaultTextStyle.of(context).style.merge(_style(true))), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout()).width.ceilToDouble() + 1,
    ];
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Container(
      height: phone ? 44 : h + 6,
      padding: EdgeInsets.all(phone ? 4 : 3),
      decoration: phone ? BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(22)) : BoxDecoration(color: C.track, borderRadius: BorderRadius.circular(R.pill)),
      child: LayoutBuilder(builder: (context, c) {
        final intrinsic = !c.maxWidth.isFinite;
        List<double> natural(bool icons, double pad) => [
              for (var i = 0; i < items.length; i++)
                pad * 2 + textW[i] + (items[i].$3 != null && (icons || items[i].$2.isEmpty) ? (items[i].$2.isEmpty ? 16 : 20) : 0),
            ];
        var icons = true;
        var pad = Sp.md;
        var ws = natural(icons, pad);
        double sum(List<double> l) => l.fold(0.0, (a, b) => a + b);
        if (!intrinsic && sum(ws) > c.maxWidth) {
          icons = false;
          ws = natural(icons, pad);
        }
        if (!intrinsic && sum(ws) > c.maxWidth) {
          pad = Sp.sm;
          ws = natural(icons, pad);
        }
        final squeeze = !intrinsic && sum(ws) > c.maxWidth;
        final extra = intrinsic ? 0.0 : c.maxWidth - sum(ws);
        final widths = squeeze ? [for (final w in ws) w * c.maxWidth / sum(ws)] : [for (final w in ws) w + extra / items.length];
        var left = 0.0;
        for (var i = 0; i < idx; i++) {
          left += widths[i];
        }
        final row = Stack(children: [
          Positioned.fill(
            child: StretchPill(
              left: left,
              width: widths[idx],
              child: DecoratedBox(decoration: phone ? BoxDecoration(color: C.light ? C.s6 : Colors.white.withValues(alpha: .11), borderRadius: BorderRadius.circular(18)) : BoxDecoration(color: C.thumb, boxShadow: Sh.thumb, borderRadius: BorderRadius.circular(R.pill))),
            ),
          ),
          Row(children: [
            for (var i = 0; i < items.length; i++) SizedBox(width: widths[i], child: _tab(items[i], items[i].$1 == value, h, icons, pad, squeeze)),
          ]),
        ]);
        return intrinsic ? SizedBox(width: sum(widths), child: row) : row;
      }),
    );
  }

  void _go(int step) {
    final i = items.indexWhere((e) => e.$1 == value) + step;
    if (i >= 0 && i < items.length) onChanged(items[i].$1);
  }

  Widget _tab((T, String, IconData?) item, bool on, double h, bool icons, double pad, bool squeeze) {
    final (v, label, icon) = item;
    final showIcon = icon != null && (icons || label.isEmpty);
    return _SegTab(
      on: on,
      label: label,
      onTap: () {
        haptic();
        onChanged(v);
      },
      onStep: _go,
      builder: (context, hot) {
        final ink = DefaultTextStyle.of(context).style.merge(_style(on)).copyWith(color: on ? C.text : (hot ? C.text2 : C.muted));
        final text = AnimatedDefaultTextStyle(duration: Mo.base, style: ink, maxLines: 1, softWrap: false, child: Text(label));
        return Container(
          height: h,
          padding: EdgeInsets.symmetric(horizontal: label.isEmpty ? Sp.xs : (squeeze ? 3 : pad)),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (showIcon) Icon(icon, size: 14, color: on ? C.text : (hot ? C.text2 : C.faint)),
            if (showIcon && label.isNotEmpty) const SizedBox(width: 6),
            if (label.isNotEmpty) Flexible(child: squeeze ? FittedBox(fit: BoxFit.scaleDown, child: text) : text),
          ]),
        );
      },
    );
  }
}

class _SegTab extends StatefulWidget {
  const _SegTab({required this.on, required this.label, required this.onTap, required this.onStep, required this.builder});
  final bool on;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<int> onStep;
  final Widget Function(BuildContext context, bool hot) builder;

  @override
  State<_SegTab> createState() => _SegTabState();
}

class _SegTabState extends State<_SegTab> {
  final _node = FocusNode();
  bool _hover = false, _focus = false, _down = false;

  @override
  void didUpdateWidget(_SegTab old) {
    super.didUpdateWidget(old);
    if (_follow && widget.on && !old.on) _node.requestFocus();
    if (widget.on != old.on) _follow = false;
  }

  static bool _follow = false;

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        focusNode: _node,
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowLeft): _StepIntent(-1),
          SingleActivator(LogicalKeyboardKey.arrowRight): _StepIntent(1),
        },
        actions: {
          _StepIntent: CallbackAction<_StepIntent>(onInvoke: (i) {
            _follow = true;
            widget.onStep(i.step);
            return null;
          }),
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap();
            return null;
          }),
        },
        child: Semantics(
          button: true,
          selected: widget.on,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onTapDown: (_) => setState(() => _down = true),
            onTapUp: (_) => setState(() => _down = false),
            onTapCancel: () => setState(() => _down = false),
            child: FocusRing(
              on: _focus,
              r: R.pill,
              child: AnimatedScale(scale: _down ? .96 : 1, duration: const Duration(milliseconds: 110), curve: Mo.enter, child: widget.builder(context, _hover)),
            ),
          ),
        ),
      );
}

class TabChip extends StatelessWidget {
  const TabChip(this.label, {super.key, required this.on, required this.onTap, this.icon, this.count, this.tint, this.onMenu});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? tint;
  final int? count;
  final ValueChanged<Offset>? onMenu;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Semantics(
      selected: on,
      button: true,
      child: GestureDetector(
        onLongPressStart: onMenu == null ? null : (d) => onMenu!(d.globalPosition),
        child: Hover(
          onTap: () {
            haptic();
            onTap();
          },
          onSecondary: onMenu,
          r: R.pill,
          scale: .97,
          color: phone ? M.card : null,
          on: on,
          onColor: C.s7,
          padding: EdgeInsets.symmetric(horizontal: phone ? 14 : 12),
          builder: (h) => SizedBox(
            height: phone ? 36 : 30,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 14, color: tint ?? (on ? C.text : (h ? C.text2 : C.faint))), const SizedBox(width: 6)],
              Text(label, maxLines: 1, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, height: 1.25, leadingDistribution: TextLeadingDistribution.even, color: on ? C.text : (h ? C.text2 : C.muted))),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text('$count', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, height: 1.25, leadingDistribution: TextLeadingDistribution.even, color: on ? C.muted : C.dim, fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class PillTab<T> {
  const PillTab(this.value, this.label, this.icon);
  final T value;
  final String label;
  final IconData icon;
}

class PillTabs<T> extends StatefulWidget {
  const PillTabs({super.key, required this.items, required this.value, required this.onChanged, this.height});
  final List<PillTab<T>> items;
  final T value;
  final ValueChanged<T> onChanged;
  final double? height;

  @override
  State<PillTabs<T>> createState() => _PillTabsState<T>();
}

class _PillTabsState<T> extends State<PillTabs<T>> {
  final _nodes = <FocusNode>[];

  void _sync() {
    while (_nodes.length < widget.items.length) {
      _nodes.add(FocusNode());
    }
    while (_nodes.length > widget.items.length) {
      _nodes.removeLast().dispose();
    }
  }

  @override
  void dispose() {
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _move(int from, int step) {
    final n = widget.items.length;
    final i = (from + step + n) % n;
    _nodes[i].requestFocus();
    widget.onChanged(widget.items[i].value);
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    final h = widget.height ?? (touchUI(context) ? 40.0 : 30.0);
    return Semantics(
      container: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < widget.items.length; i++) ...[
          if (i > 0) SizedBox(width: h * .14),
          _Pill<T>(
            tab: widget.items[i],
            on: widget.items[i].value == widget.value,
            h: h,
            node: _nodes[i],
            onTap: () {
              haptic();
              widget.onChanged(widget.items[i].value);
            },
            onKey: (step) => _move(i, step),
          ),
        ],
      ]),
      ),
    );
  }
}

class _Pill<T> extends StatefulWidget {
  const _Pill({required this.tab, required this.on, required this.h, required this.node, required this.onTap, required this.onKey});
  final PillTab<T> tab;
  final bool on;
  final double h;
  final FocusNode node;
  final VoidCallback onTap;
  final ValueChanged<int> onKey;

  @override
  State<_Pill<T>> createState() => _PillState<T>();
}

class _PillState<T> extends State<_Pill<T>> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this, value: widget.on ? 1 : 0);
  bool _hover = false, _down = false, _focus = false;
  static const _spring = Spr.snap;
  static const _out = Cubic(.23, 1, .32, 1);

  @override
  void didUpdateWidget(_Pill<T> old) {
    super.didUpdateWidget(old);
    if (old.on == widget.on) return;
    final to = widget.on ? 1.0 : 0.0;
    if (reduceMotion) {
      _c.value = to;
    } else {
      _c.animateWith(SpringSimulation(_spring, _c.value, to, _c.velocity));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _labelW(TextStyle st) => (TextPainter(
        text: TextSpan(text: widget.tab.label, style: DefaultTextStyle.of(context).style.merge(st)),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout())
          .width
          .ceilToDouble();

  @override
  Widget build(BuildContext context) {
    final h = widget.h;
    final closed = (h * 1.2).roundToDouble();
    final icon = (h * .5).roundToDouble();
    final gap = (h * .26).roundToDouble();
    final color = C.picked;
    final ink = C.text;
    final st = TextStyle(fontSize: h >= 36 ? Fs.md : Fs.sm, fontWeight: FontWeight.w600, letterSpacing: -.2, height: 1, color: ink);
    final labelLeft = closed / 2 + icon / 2 + gap;
    final open = labelLeft + _labelW(st) + gap + 2;
    final idle = C.light ? (_down || _hover ? C.s7 : C.s6) : (_down ? const Color(0xFF343437) : (_hover ? const Color(0xFF303033) : const Color(0xFF242426)));
    final idleInk = C.light ? (_hover ? C.text2 : C.muted) : (_hover ? const Color(0xFFB8B8BC) : const Color(0xFF9B9B9F));
    return Semantics(
      selected: widget.on,
      button: true,
      label: widget.tab.label,
      child: Tooltip(
        message: widget.on ? '' : widget.tab.label,
        child: FocusableActionDetector(
          focusNode: widget.node,
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: (v) => setState(() => _hover = v),
          onShowFocusHighlight: (v) => setState(() => _focus = v),
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.arrowLeft): _StepIntent(-1),
            SingleActivator(LogicalKeyboardKey.arrowRight): _StepIntent(1),
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            _StepIntent: CallbackAction<_StepIntent>(onInvoke: (i) => widget.onKey(i.step)),
            ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap()),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => _down = true),
            onTapCancel: () => setState(() => _down = false),
            onTapUp: (_) => setState(() => _down = false),
            onTap: widget.onTap,
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final t = _c.value;
                final tc = t.clamp(0.0, 1.0);
                final w = closed + (open - closed) * t;
                final lt = widget.on ? _out.transform(((tc - .08) / .92).clamp(0.0, 1.0)) : _out.transform(tc);
                return AnimatedScale(
                  scale: _down ? .97 : 1,
                  duration: Mo.fast,
                  curve: Mo.ease,
                  child: Container(
                    width: max(closed, w),
                    height: h,
                    decoration: BoxDecoration(
                      color: Color.lerp(idle, color, tc),
                      borderRadius: BorderRadius.circular(h / 2),
                      border: _focus ? Border.all(color: C.text.withValues(alpha: .9), width: 1.5) : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: closed,
                        child: Center(child: Icon(widget.tab.icon, size: icon, color: Color.lerp(idleInk, ink, tc))),
                      ),
                      if (lt > .01)
                        Positioned(
                          left: labelLeft + (1 - lt) * 12,
                          top: 0,
                          bottom: 0,
                          child: Opacity(
                            opacity: lt,
                            child: ImageFiltered(
                              enabled: lt < .99,
                              imageFilter: ImageFilter.blur(sigmaX: (1 - lt) * 4, sigmaY: (1 - lt) * 4),
                              child: Center(child: Text(widget.tab.label, maxLines: 1, softWrap: false, style: st)),
                            ),
                          ),
                        ),
                    ]),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _StepIntent extends Intent {
  const _StepIntent(this.step);
  final int step;
}

class Rolling extends StatelessWidget {
  const Rolling(this.value, {super.key, this.style, this.suffix = ''});
  final num value;
  final TextStyle? style;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    if (value is int) return NumberFlow(value as int, style: style, suffix: suffix);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Mo.enter,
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
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.muted, fontWeight: FontWeight.w500)),
          ),
        ]),
        const SizedBox(height: Sp.sm),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Rolling(value, suffix: suffix, style: TextStyle(fontSize: Fs.x2 + 4, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.8)),
        ),
        if (detail != null) Text(detail!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

class HoldButton extends StatefulWidget {
  HoldButton({super.key, required this.label, required this.onConfirm, this.icon, Color? color, this.ms = 900}) : color = color ?? C.red;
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
      message: tr('Long-press', 'Mantén pulsado'),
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
  const Chip2(this.label, {super.key, this.icon, this.color, this.onTap, this.on = false, this.raised = false, this.tall = false});
  final String label;

  final bool tall;

  final bool raised;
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
      color: on ? (color == null ? (raised ? C.picked : C.s7) : c.withValues(alpha: raised && !C.light ? .24 : .14)) : (raised ? C.s6 : (C.light && MediaQuery.sizeOf(context).width < 600 ? C.fillHot : C.fill)),
      padding: EdgeInsets.symmetric(horizontal: tall ? 14 : 10, vertical: tall ? 13 : 5),
      builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: C.ink(c)), const SizedBox(width: 6)],
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: on || h ? C.text : C.text2, height: 1.25, leadingDistribution: TextLeadingDistribution.even)),
        ),
      ]),
    );
  }
}

class Btn extends StatefulWidget {
  const Btn(this.label, {super.key, this.icon, this.onTap, this.primary = false, this.dense = false, this.ghost = false, this.pill = false, this.danger = false, this.fill});

  final Color? fill;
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

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final off = w.onTap == null;
    final hot = (_h || _MenuHot.of(context)) && !off;
    final phone = MediaQuery.sizeOf(context).width < 600;
    final fg = off
        ? C.dim
        : w.primary
            ? C.onPrimary
            : w.danger
                ? C.red
                : (hot || !w.ghost ? C.text : C.muted);
    final bg = w.primary
        ? (off ? C.s7 : (hot ? (C.light ? const Color(0xFF34343A) : const Color(0xFFEDEDED)) : C.primary))
        : w.fill != null
        ? (hot ? Color.alphaBlend(C.hover, w.fill!) : w.fill!)
        : w.pill
            ? (hot ? (C.light ? C.fillHot : const Color(0xFF2E2E2E)) : (C.light ? (phone ? C.fillHot : C.fill) : C.s7))
            : (w.ghost ? (hot ? C.hover : Colors.transparent) : (phone ? M.card2 : (hot ? C.fillHot : C.fill)));
    const r = R.pill;
    final h = w.pill || touchUI(context) ? 40.0 : (w.dense ? 28.0 : 32.0);
    return TouchRoom(on: touchUI(context), child: FocusableActionDetector(
      enabled: !off,
      mouseCursor: off ? MouseCursor.defer : SystemMouseCursors.click,
      onShowHoverHighlight: (v) => _set(() => _h = v),
      onShowFocusHighlight: (v) => _set(() => _focus = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          w.onTap?.call();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: w.onTap,
        onTapDown: off ? null : (_) => _set(() => _down = true),
        onTapUp: off ? null : (_) => _set(() => _down = false),
        onTapCancel: off ? null : () => _set(() => _down = false),
        child: FocusRing(
          on: _focus,
          r: r,
          child: AnimatedScale(
            scale: _down ? .97 : 1,
            duration: const Duration(milliseconds: 110),
            curve: Mo.enter,
            child: AnimatedContainer(
              duration: Mo.fast,
              curve: Mo.ease,
              height: h,
              padding: EdgeInsets.symmetric(horizontal: w.pill ? Sp.xl - 4 : (phone ? 14 : (w.dense ? 12 : 14))),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(r),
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
    ));
  }
}

Rect? rectOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
}

class EnterAccepts extends StatelessWidget {
  const EnterAccepts({super.key, required this.onAccept, required this.child});
  final VoidCallback onAccept;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
        autofocus: true,
        onKeyEvent: (node, e) {
          if (!node.hasPrimaryFocus || e is! KeyDownEvent || (e.logicalKey != LogicalKeyboardKey.enter && e.logicalKey != LogicalKeyboardKey.numpadEnter)) return KeyEventResult.ignored;
          onAccept();
          return KeyEventResult.handled;
        },
        child: child,
      );
}

Widget dialogActions(BuildContext ctx, {required String ok, String? cancel, required VoidCallback onOk, VoidCallback? onCancel}) =>
    Row(children: [
      Expanded(child: Btn((cancel ?? tr('Cancel', 'Cancelar')), pill: true, onTap: onCancel ?? () => Navigator.pop(ctx))),
      const SizedBox(width: Sp.sm + 2),
      Expanded(child: Btn(ok, pill: true, primary: true, onTap: onOk)),
    ]);

class SqAlert extends StatelessWidget {
  const SqAlert({super.key, required this.title, required this.child, this.actions, this.extra = const []});
  final String title;
  final Widget child;
  final Widget? actions;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.lg),
          child,
          if (extra.isNotEmpty) ...[
            const SizedBox(height: Sp.lg),
            Wrap(spacing: Sp.xs, runSpacing: Sp.xs, children: extra),
          ],
          if (actions != null) ...[const SizedBox(height: Sp.xl), actions!],
        ]),
      );
}

Widget dialogLabel(String t) => Padding(
      padding: const EdgeInsets.only(top: Sp.lg, bottom: Sp.sm),
      child: Text(t, style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
    );

class PickOpt<T> {
  const PickOpt(this.value, this.label, {this.icon, this.glyph, this.color, this.selected = false, this.sub});
  final T value;
  final String label;
  final String? sub;
  final IconData? icon;
  final String? glyph;
  final Color? color;
  final bool selected;
}

Future<T?> pickOneSq<T>(BuildContext context, String title, List<PickOpt<T>> opts) {
  if (mSheets(context)) {
    return showMSheet<T>(context, builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.3)),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ColoredBox(
            color: M.card2,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < opts.length; i++) ...[
                if (i > 0) Padding(padding: EdgeInsets.only(left: 52), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: M.sep))),
                _PickRow(opts[i], () => Navigator.pop(ctx, opts[i].value), big: true),
              ],
            ]),
          ),
        ),
      ]),
    ));
  }
  return showSqDialog<T>(
    context,
    width: 380,
    scroll: true,
    builder: (ctx) => _PickList<T>(title: title, opts: opts),
  );
}

class _PickRow<T> extends StatelessWidget {
  const _PickRow(this.o, this.onTap, {this.big = false});
  final PickOpt<T> o;
  final VoidCallback onTap;
  final bool big;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: big ? 0 : R.md,
        padding: EdgeInsets.symmetric(horizontal: big ? 16 : Sp.sm + 2, vertical: big ? 14 : Sp.sm + 2),
        builder: (h) => Row(children: [
          if (o.glyph != null || o.icon != null || big) SizedBox(
            width: big ? 22 : 18,
            child: o.glyph != null
                ? Glyph(o.glyph!, size: big ? 18 : 15, color: o.color)
                : (o.icon != null ? Icon(o.icon, size: big ? 20 : 15, color: o.color ?? (h ? C.text : C.faint)) : null),
          ),
          if (o.glyph != null || o.icon != null || big) SizedBox(width: big ? 14 : Sp.sm + 2),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: big ? Fs.base : Fs.sm, fontWeight: big ? FontWeight.w600 : FontWeight.w500, color: h || o.selected ? C.text : C.text2)),
              if (o.sub != null) Text(o.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint)),
            ]),
          ),
          if (o.selected) Icon(Ic.check, size: big ? 18 : 15, color: C.text),
        ]),
      );
}

Future<T?> pickSq<T>(BuildContext context, String title, List<(T, String)> opts, {IconData? icon}) => mSheets(context)
    ? pickOneSq<T>(context, title, [for (final o in opts) PickOpt(o.$1, o.$2, icon: icon)])
    : showSqDialog<T>(
        context,
        width: 380,
        scroll: true,
        builder: (ctx) => _PickList<T>(title: title, opts: [for (final o in opts) PickOpt(o.$1, o.$2, icon: icon)]),
      );

class _PickList<T> extends StatefulWidget {
  const _PickList({required this.title, required this.opts});
  final String title;
  final List<PickOpt<T>> opts;

  @override
  State<_PickList<T>> createState() => _PickListState<T>();
}

class _PickListState<T> extends State<_PickList<T>> {
  late int _i = widget.opts.indexWhere((o) => o.selected);
  late final _rows = [for (final _ in widget.opts) GlobalKey()];

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final n = widget.opts.length;
    if (e is KeyUpEvent || n == 0) return KeyEventResult.ignored;
    final step = switch (e.logicalKey) { LogicalKeyboardKey.arrowDown => 1, LogicalKeyboardKey.arrowUp => -1, _ => 0 };
    if (step != 0) {
      setState(() => _i = _i < 0 ? (step > 0 ? 0 : n - 1) : (_i + step) % n);
      final c = _rows[_i].currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: .5, duration: reduceMotion ? Duration.zero : Mo.fast);
      return KeyEventResult.handled;
    }
    if ((e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) && _i >= 0) {
      Navigator.pop(context, widget.opts[_i].value);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl - 10, Sp.xl, Sp.xl - 10, Sp.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, Sp.md),
              child: Text(widget.title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
            ),
            for (final (i, o) in widget.opts.indexed)
              DecoratedBox(
                key: _rows[i],
                decoration: BoxDecoration(color: i == _i ? C.hover : null, borderRadius: BorderRadius.circular(R.md)),
                child: _PickRow(o, () => Navigator.pop(context, o.value)),
              ),
          ]),
        ),
      );
}

Future<bool> confirmSq(BuildContext context, String title, String body, {String? ok}) async {
  final r = await showSqDialog<bool>(
    context,
    width: 400,
    scroll: true,
    builder: (ctx) => EnterAccepts(onAccept: () => Navigator.pop(ctx, true), child: Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.sm),
        Text(body, style: TextStyle(color: C.muted, fontSize: Fs.md, height: 1.45)),
        const SizedBox(height: Sp.xl),
        dialogActions(ctx, ok: (ok ?? tr('Delete', 'Borrar')), onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
      ]),
    )),
  );
  return r == true;
}

Future<String?> askText(BuildContext context, String title, {String initial = '', String hint = '', String? ok}) async {
  final c = TextEditingController(text: initial);
  final r = await showSqDialog<bool>(
    context,
    width: 400,
    scroll: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.lg),
        Field(controller: c, hint: hint, autofocus: true, onSubmit: (_) => Navigator.pop(ctx, true)),
        const SizedBox(height: Sp.xl),
        dialogActions(ctx, ok: (ok ?? tr('Save', 'Guardar')), onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
      ]),
    ),
  );
  final t = c.text.trim();
  Future.delayed(Mo.slow + const Duration(milliseconds: 200), c.dispose);
  return r == true && t.isNotEmpty ? t : null;
}

class Field extends StatefulWidget {
  const Field({super.key, this.controller, this.hint, this.onSubmit, this.onChanged, this.icon, this.autofocus = false, this.maxLines = 1, this.focus, this.obscure = false, this.mono = false, this.dense = false, this.keyboard, this.fill});
  final Color? fill;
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

  final TextInputType? keyboard;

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
    final phone = MediaQuery.sizeOf(context).width < 600;
    return AnimatedContainer(
      duration: Mo.fast,
      decoration: phone
          ? BoxDecoration(color: _on ? Color.alphaBlend(C.hover, w.fill ?? M.card2) : (w.fill ?? M.card2), borderRadius: BorderRadius.circular(w.maxLines == 1 ? 22 : 16))
          : BoxDecoration(
              color: w.fill ?? (w.dense ? C.fill : C.s4),
              borderRadius: BorderRadius.circular(w.dense ? R.pill : R.md),
              border: Border.all(color: _on ? C.lineStrong : (w.dense ? Colors.transparent : C.line)),
            ),
      height: w.dense ? (touchUI(context) ? (phone ? 44 : 40) : 32) : null,
      padding: EdgeInsets.symmetric(horizontal: 12),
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
            keyboardType: w.keyboard,
            maxLines: w.obscure ? 1 : w.maxLines,
            onSubmitted: w.onSubmit,
            onChanged: w.onChanged,
            style: TextStyle(color: C.text, fontSize: w.dense ? Fs.sm : Fs.md, fontWeight: FontWeight.w500, height: 1.35, leadingDistribution: TextLeadingDistribution.even, fontFamily: w.mono ? 'GeistMono' : null),
            cursorColor: C.text,
            cursorWidth: 1.5,
            decoration: InputDecoration(
              hintText: w.hint,
              hintStyle: TextStyle(color: C.faint, fontWeight: FontWeight.w500),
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
      curve: Mo.enter,
      builder: (_, v, __) => Row(children: [
        for (var i = 0; i < n; i++)
          Expanded(
            child: Container(
              height: height,
              margin: const EdgeInsets.symmetric(horizontal: 1.2),
              decoration: BoxDecoration(
                color: i < (v * n).round() ? c : C.active,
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
      curve: Mo.enter,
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
    canvas.drawArc(r, -pi / 2, pi * 2, false, p..color = C.active);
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
    _t = Timer.periodic(const Duration(milliseconds: 110), (_) {
      if (mounted) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? Tq.of(context).accent;
    return RepaintBoundary(
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var k = 0; k < 4; k++)
          Container(
            width: widget.size,
            height: widget.size,
            margin: const EdgeInsets.only(right: 3),
            color: c.withValues(alpha: (_i % 6) == k ? 1 : ((_i % 6) - 1 == k ? .5 : .15)),
          ),
      ]),
    );
  }
}

Future<T?> showSqDialog<T>(BuildContext context, {required Widget Function(BuildContext) builder, double width = 460, bool scroll = false}) =>
    mSheets(context) ? showMSheet<T>(context, builder: builder, scroll: scroll) : _sqDialog<T>(context, builder: builder, width: width, scroll: scroll);

Future<T?> _sqDialog<T>(BuildContext context, {required Widget Function(BuildContext) builder, double width = 460, bool scroll = false}) => showGrown<T>(
      context,
      page: (ctx) => AnimatedPadding(
        duration: Mo.base,
        curve: Mo.ease,
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SafeArea(
        child: Center(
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
                  shadow: Sh.modal,
                ),
                child: scroll ? EdgeFade(top: 0, bottom: 44, child: SingleChildScrollView(child: builder(ctx))) : builder(ctx),
              ),
            ),
          ),
        ),
      ),
      ),
      ),
    );

Future<T?> showGrown<T>(BuildContext context, {required WidgetBuilder page, Alignment? from}) {
  final size = MediaQuery.sizeOf(context);
  final p = TapOrigin.recent;
  return Navigator.of(context, rootNavigator: true).push(_GrownRoute<T>(
    page: page,
    origin: from ?? (p == null ? Alignment.center : Alignment(p.dx / size.width * 2 - 1, p.dy / size.height * 2 - 1)),
    themes: InheritedTheme.capture(from: context, to: Navigator.of(context, rootNavigator: true).context),
  ));
}

class _GrownRoute<T> extends RawDialogRoute<T> {
  _GrownRoute({required WidgetBuilder page, required this.origin, required CapturedThemes themes})
      : super(
          barrierDismissible: true,
          barrierLabel: tr('Close', 'Cerrar'),
          barrierColor: Colors.transparent,
          transitionDuration: Mo.panel,
          pageBuilder: (ctx, _, _) => themes.wrap(Builder(builder: page)),
        );
  final Alignment origin;

  @override
  Duration get reverseTransitionDuration => Mo.fast;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> a, Animation<double> b, Widget child) {
    final veil = AppState.instance.setting<String>('backdrop', '');
    return AnimatedBuilder(
      animation: a,
      child: child,
      builder: (_, child) {
        final out = a.status == AnimationStatus.reverse;
        final v = out ? a.value : Mo.settle.transform(a.value);
        final dim = ColoredBox(color: Colors.black.withValues(alpha: (C.light ? .17 : (veil.isEmpty || veil == 'solid' ? .46 : .5)) * v));
        return Stack(children: [
          Positioned.fill(
            child: IgnorePointer(
              child: veil.isEmpty || veil == 'solid'
                  ? BackdropFilter(filter: ImageFilter.blur(sigmaX: 3 * v, sigmaY: 3 * v, tileMode: TileMode.mirror), child: dim)
                  : dim,
            ),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: out ? a.value : (a.value * 2).clamp(0.0, 1.0),
              child: Transform.scale(scale: reduceMotion ? 1 : (out ? .98 + .02 * v : .9 + .1 * v), alignment: origin, child: child),
            ),
          ),
        ]);
      },
    );
  }
}

abstract final class TapOrigin {
  static Offset? last;
  static DateTime _at = DateTime(0);
  static bool _on = false;

  static Offset? get recent => last != null && DateTime.now().difference(_at).inMilliseconds < 700 ? last : null;

  static void init() {
    if (_on) return;
    _on = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
      if (e is! PointerDownEvent) return;
      last = e.position;
      _at = DateTime.now();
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
          return Opacity(
            opacity: Mo.enter.transform((_c.value * 1.8).clamp(0, 1)),
            child: Transform.scale(
              scale: .86 + .14 * t,
              alignment: _origin,
              child: ClipRRect(borderRadius: BorderRadius.circular(R.lg * (1 - t)), clipBehavior: t >= 1 ? Clip.none : Clip.antiAlias, child: child),
            ),
          );
        },
      );
}

class Toggle extends StatefulWidget {
  const Toggle(this.value, this.onChanged, {super.key, this.color});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? color;

  @override
  State<Toggle> createState() => _ToggleState();
}

class _ToggleState extends State<Toggle> with TickerProviderStateMixin {
  static const _spring = Spr.snap;
  late final _pos = AnimationController.unbounded(vsync: this, value: widget.value ? 1 : 0);
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 140), reverseDuration: const Duration(milliseconds: 260));
  bool _dragging = false;
  bool _focus = false, _hover = false;

  @override
  void didUpdateWidget(Toggle old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !_dragging) springTo(_pos, widget.value ? 1 : 0, _spring);
  }

  @override
  void dispose() {
    _pos.dispose();
    _press.dispose();
    super.dispose();
  }

  void _set(bool v) {
    springTo(_pos, v ? 1 : 0, _spring);
    if (v != widget.value) {
      HapticFeedback.selectionClick();
      widget.onChanged!(v);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.color ?? C.primary;
    final big = MediaQuery.sizeOf(context).width < 600;
    final w = big ? 46.0 : 34.0;
    final h = big ? 28.0 : 20.0;
    final k = h - 6;
    final travel = w - 6 - k;
    final enabled = widget.onChanged != null;
    return Semantics(
      toggled: widget.value,
      enabled: enabled,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            _set(!widget.value);
            return null;
          }),
        },
        child: FocusRing(on: _focus, r: R.pill, child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _press.forward() : null,
          onTapCancel: enabled ? () => _press.reverse() : null,
          onTapUp: enabled
              ? (_) {
                  _press.reverse();
                  _set(!widget.value);
                }
              : null,
          onHorizontalDragStart: enabled
              ? (_) {
                  _dragging = true;
                  _press.forward();
                }
              : null,
          onHorizontalDragUpdate: enabled ? (d) => _pos.value = (_pos.value + d.delta.dx / travel).clamp(0.0, 1.0) : null,
          onHorizontalDragEnd: enabled
              ? (_) {
                  _dragging = false;
                  _press.reverse();
                  _set(_pos.value > .5);
                }
              : null,
          child: AnimatedBuilder(
            animation: Listenable.merge([_pos, _press]),
            builder: (_, _) {
              final p = _pos.value;
              final pc = p.clamp(0.0, 1.0);
              final stretch = k * .38 * Mo.enter.transform(_press.value);
              final left = 3 + travel * p - stretch * pc;
              return Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  color: Color.lerp(_hover ? C.picked : C.s7, on, pc)!.withValues(alpha: enabled ? 1 : .45),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Stack(children: [
                  Positioned(
                    left: left,
                    top: 3,
                    child: Container(
                      width: k + stretch,
                      height: k,
                      decoration: BoxDecoration(
                        color: Color.lerp(C.light ? Colors.white : C.muted, C.onPrimary, pc),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: Sh.thumb,
                      ),
                    ),
                  ),
                ]),
              );
            },
          ),
        )),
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
          boxShadow: [BoxShadow(color: C.lineStrong, offset: Offset(0, 1.5))],
        ),
        child: Text(label, style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, color: C.muted, height: 1.2, leadingDistribution: TextLeadingDistribution.even)),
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
        final s = sin(pi * Mo.enter.transform(t));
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
  const NewTile({super.key, required this.label, required this.onTap, this.sub, this.compact = false, this.row = false});
  final String label;
  final String? sub;
  final bool row;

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
          hoverColor: C.lineSoft,
          scale: .98,
          builder: (h) => CustomPaint(
            painter: _DashedRect(color: h ? C.lineStrong : C.line, r: widget.compact ? R.md : R.lg),
            child: widget.row
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 14),
                    child: Row(children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: M.card2, shape: BoxShape.circle),
                        child: Icon(Ic.plus, size: 18, color: C.text2),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
                          if (widget.sub != null) Text(widget.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                        ]),
                      ),
                    ]),
                  )
                : widget.compact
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
                  // Redondo, como el botón + de la fila y el de la barra de abajo.
                  decoration: BoxDecoration(color: h ? C.s7 : C.s6, shape: BoxShape.circle),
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
                    child: Text(widget.sub!, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.4)),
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

class FitText extends StatelessWidget {
  const FitText(this.text, {super.key, this.style, this.minScale = .8, this.align = Alignment.centerLeft});
  final String text;
  final TextStyle? style;
  final double minScale;
  final Alignment align;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final st = DefaultTextStyle.of(context).style.merge(style);
        if (!c.maxWidth.isFinite) return Text(text, maxLines: 1, softWrap: false, style: st);
        final tp = TextPainter(text: TextSpan(text: text, style: st), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), maxLines: 1)..layout();
        final w = tp.width;
        tp.dispose();
        if (w <= c.maxWidth) return Text(text, maxLines: 1, softWrap: false, style: st);
        if (w * minScale <= c.maxWidth) {
          return Align(alignment: align, child: FittedBox(fit: BoxFit.scaleDown, alignment: align, child: Text(text, maxLines: 1, softWrap: false, style: st)));
        }
        return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: st);
      });
}

class StretchPill extends StatefulWidget {
  const StretchPill({super.key, required this.left, required this.width, required this.child});
  final double left;
  final double width;
  final Widget child;

  @override
  State<StretchPill> createState() => _StretchPillState();
}

class _StretchPillState extends State<StretchPill> with TickerProviderStateMixin {
  late final _lead = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  late final _tail = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  late double _fromL = widget.left, _fromR = widget.left + widget.width;
  late double _toL = _fromL, _toR = _fromR;
  bool _right = true;
  static const _curve = Cubic(0.16, 1, 0.3, 1);

  @override
  void didUpdateWidget(StretchPill old) {
    super.didUpdateWidget(old);
    if (old.left == widget.left && old.width == widget.width) return;
    final (l, r) = _now();
    _fromL = l;
    _fromR = r;
    _toL = widget.left;
    _toR = widget.left + widget.width;
    _right = _toL > _fromL;
    if ((_toL - _fromL).abs() < 1) {
      _lead.value = 1;
      _tail.value = 1;
      return;
    }
    _lead.forward(from: 0);
    _tail.forward(from: 0);
  }

  (double, double) _now() {
    final a = _curve.transform(_lead.value), b = _curve.transform(_tail.value);
    final l = _fromL + (_toL - _fromL) * (_right ? b : a);
    final r = _fromR + (_toR - _fromR) * (_right ? a : b);
    return (l, r);
  }

  @override
  void dispose() {
    _lead.dispose();
    _tail.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_lead, _tail]),
        child: widget.child,
        builder: (_, child) {
          final (l, r) = _lead.isAnimating || _tail.isAnimating ? _now() : (widget.left, widget.left + widget.width);
          return Stack(children: [Positioned(left: l, width: max(0.0, r - l), top: 0, bottom: 0, child: child!)]);
        },
      );
}

class _MenuHot extends InheritedWidget {
  const _MenuHot({required this.hot, required super.child});
  final bool hot;

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_MenuHot>()?.hot ?? false;

  @override
  bool updateShouldNotify(_MenuHot old) => old.hot != hot;
}

class KMenu<T> extends StatefulWidget {
  const KMenu({super.key, required this.items, required this.onSelected, required this.child, this.tip, this.title});
  final List<MenuOpt<T>> Function() items;
  final ValueChanged<T> onSelected;
  final Widget child;
  final String? tip;
  final String? title;

  @override
  State<KMenu<T>> createState() => _KMenuState<T>();
}

class _KMenuState<T> extends State<KMenu<T>> {
  bool _focus = false, _down = false, _hot = false;

  Future<void> _open() async {
    final r = rectOf(context);
    final v = await menuAt<T>(context, r?.bottomLeft ?? Offset.zero, widget.items(), title: widget.title, anchor: r);
    if (v != null && mounted) widget.onSelected(v);
  }

  @override
  Widget build(BuildContext context) {
    final w = FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (v) => setState(() => _hot = v),
      onShowFocusHighlight: (v) => setState(() => _focus = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          _open();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _open,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: FocusRing(
          on: _focus,
          r: R.md,
          child: AnimatedScale(scale: _down ? .97 : 1, duration: const Duration(milliseconds: 110), curve: Mo.enter, child: _MenuHot(hot: _hot, child: IgnorePointer(child: widget.child))),
        ),
      ),
    );
    return widget.tip == null ? w : Tooltip(message: widget.tip!, child: w);
  }
}
