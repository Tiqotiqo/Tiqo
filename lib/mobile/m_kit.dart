import 'dart:math' show min;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:solar_icons/solar_icons.dart';

import '../app/nav.dart';
import '../app/theme.dart';
import '../app/lang.dart';

bool debugPhone = false;

bool get onPhone => debugPhone || (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS));

abstract final class M {
  static Color get bg => C.light ? const Color(0xFFF2F2F5) : const Color(0xFF0E0E0E);
  static Color get card => C.light ? const Color(0xFFFFFFFF) : const Color(0xFF191919);
  static Color get card2 => C.light ? const Color(0xFFEFEFF3) : const Color(0xFF222222);

  static Color get sheet => C.light ? const Color(0xFFF4F4F7) : card;
  static Color get tile => C.light ? const Color(0xFFFFFFFF) : card2;

  static Color get track => C.light ? const Color(0x17000000) : const Color(0x17FFFFFF);
  static Color get grabber => C.light ? const Color(0x2E000000) : const Color(0x33FFFFFF);
  static Color get sep => C.hover;
  static Color get press => C.active;
  static const radius = 22.0;

  /// de la cabecera; el subtítulo cuelga debajo sin mover el título.
  static const titleNudge = (tap - Fs.x3 * 1.1) / 2;
  static const side = 16.0;

  static const tap = 44.0;

  static Color get amber => C.amber;
  static Color get teal => C.teal;
  static Color get blue => C.blue;
  static Color get red => C.red;
  static Color get lime => C.light ? const Color(0xFF4D7C0F) : const Color(0xFFA3E635);
  static Color get sky => C.light ? const Color(0xFF0369A1) : const Color(0xFF38BDF8);
  static Color get orange => C.sand;
  static Color get green => C.green;
  static Color get rose => C.rose;
  static Color get violet => C.violet;
  static Color get pink => C.light ? const Color(0xFFB4278B) : const Color(0xFFF472D0);
  static Color get slate => C.slate;
}

Color get mIcon => C.light ? C.text2 : const Color(0xFFE4E4E4);
Color destColor(Dest d) => mIcon;

String destShort(Dest d) => switch (d) {
      Dest.notes => tr('Notes', 'Notas'),
      Dest.focus => 'Focus',
      Dest.stats => tr('Overview', 'Resumen'),
      Dest.study => tr('Studies', 'Estudios'),
      Dest.board => tr('Canvas', 'Tablero'),
      Dest.canvas => tr('Sketch', 'Lienzo'),
      Dest.tasks => tr('Lists', 'Listas'),
      _ => _names[d] ?? d.name,
    };

final _names = {
  Dest.home: tr('Home', 'Inicio'),
  Dest.today: tr('Today', 'Hoy'),
  Dest.upcoming: tr('Upcoming', 'Próximos'),
  Dest.calendar: tr('Calendar', 'Calendario'),
  Dest.matrix: tr('Matrix', 'Matriz'),
  Dest.habits: tr('Habits', 'Hábitos'),
  Dest.countdowns: tr('Countdowns', 'Cuentas atrás'),
  Dest.settings: tr('Settings', 'Ajustes'),
  Dest.personalize: tr('Appearance', 'Apariencia'),
  Dest.files: tr('Files', 'Archivos'),
  Dest.ai: 'Tiqo',
  Dest.library: tr('Library', 'Biblioteca'),
  Dest.data: tr('Databases', 'Bases de datos'),
};

class MPress extends StatefulWidget {
  const MPress({super.key, required this.child, this.onTap, this.onLongPress, this.scale = .97, this.radius = 0, this.wash = true, this.haptic = false});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final double radius;
  final bool wash;
  final bool haptic;

  @override
  State<MPress> createState() => _MPressState();
}

class _MPressState extends State<MPress> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 90), reverseDuration: const Duration(milliseconds: 220));

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  void _down() {
    if (widget.onTap == null && widget.onLongPress == null) return;
    _a.forward();
  }

  void _up() async {
    if (_a.value < 1) await _a.forward();
    if (mounted) _a.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      button: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _down(),
        onTapUp: (_) => _up(),
        onTapCancel: () => _a.reverse(),
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                widget.onLongPress!();
              },
        child: AnimatedBuilder(
          animation: _a,
          builder: (_, child) {
            final v = Mo.enter.transform(_a.value);
            return Transform.scale(
              scale: 1 - (1 - widget.scale) * v,
              child: widget.wash && v > 0 ? CustomPaint(foregroundPainter: _Wash(v, widget.radius), child: child) : child,
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}

class _Wash extends CustomPainter {
  const _Wash(this.v, this.radius);
  final double v;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = radius == 0;
    final r = inset ? (Offset.zero & size).deflate(size.height < 56 ? 2 : 4) : Offset.zero & size;
    final rr = inset ? min(14.0, r.shortestSide / 2) : radius;
    canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(rr)), Paint()..color = C.veil(.06 * v));
  }

  @override
  bool shouldRepaint(_Wash o) => o.v != v || o.radius != radius;
}

class MCard extends StatelessWidget {
  const MCard({super.key, required this.child, this.padding = const EdgeInsets.all(Sp.lg), this.onTap, this.onLongPress, this.color, this.radius = M.radius});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(color: color ?? M.card, borderRadius: BorderRadius.circular(radius)),
      child: child,
    );
    if (onTap == null && onLongPress == null) return body;
    return MPress(onTap: onTap, onLongPress: onLongPress, radius: radius, scale: .98, child: body);
  }
}

class MIcon extends StatelessWidget {
  const MIcon(this.icon, {super.key, required this.color, this.size = 34, this.solid = false});
  final IconData icon;
  final Color color;
  final double size;

  final bool solid;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: solid ? color : color.withValues(alpha: .16),
        ),
        child: Icon(icon, size: size * .52, color: solid ? onAccent(color) : C.ink(color)),
      );
}

class MGroup extends StatelessWidget {
  const MGroup({super.key, required this.children, this.inset = 56});
  final List<Widget> children;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Padding(padding: EdgeInsets.only(left: inset), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: M.sep))));
      rows.add(children[i]);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(M.radius),
      child: ColoredBox(color: M.card, child: Column(mainAxisSize: MainAxisSize.min, children: rows)),
    );
  }
}

class MBubble extends StatelessWidget {
  const MBubble({super.key, required this.icon, required this.color, required this.title, required this.onTap, this.value});
  final IconData icon;
  final Color color;
  final String title;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: onTap,
        radius: M.radius,
        scale: .98,
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
          child: Row(children: [
            Icon(icon, size: 22, color: C.ink(color)),
            const SizedBox(width: 14),
            Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2))),
            if (value != null) Text(value!, maxLines: 1, style: TextStyle(fontSize: Fs.md, color: C.faint)),
            const SizedBox(width: 6),
            Icon(SolarIconsOutline.altArrowRight, size: 17, color: C.dim),
          ]),
        ),
      );
}

class MRow extends StatelessWidget {
  MRow({super.key, this.icon, Color? color, required this.title, this.sub, this.trailing, this.onTap, this.onLongPress, this.chevron, this.value, this.titleColor, this.leading}) : color = color ?? M.slate;
  final IconData? icon;
  final Color color;
  final String title;
  final String? sub;
  final Widget? trailing;
  final Widget? leading;
  final String? value;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? titleColor;

  final bool? chevron;

  @override
  Widget build(BuildContext context) {
    final arrow = chevron ?? (onTap != null && trailing == null);
    return MPress(
      onTap: onTap,
      onLongPress: onLongPress,
      scale: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, 10, Sp.md + 2, 10),
          child: Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 14)] else if (icon != null) ...[SizedBox(width: 26, child: Icon(icon, size: 22, color: C.ink(color))), const SizedBox(width: 14)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: titleColor ?? C.text, height: 1.25)),
                if (sub != null && sub!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.3)),
                  ),
              ]),
            ),
            if (value != null) ...[
              const SizedBox(width: Sp.sm),
              Text(value!, maxLines: 1, style: TextStyle(fontSize: Fs.md, color: C.faint, fontWeight: FontWeight.w500)),
            ],
            if (trailing != null) ...[const SizedBox(width: Sp.sm), trailing!],
            if (arrow) ...[const SizedBox(width: 6), Icon(SolarIconsOutline.altArrowRight, size: 17, color: C.dim)],
          ]),
        ),
      ),
    );
  }
}

class MRound extends StatelessWidget {
  const MRound(this.icon, {super.key, this.onTap, this.tip, this.color, this.fill, this.size = M.tap, this.menu = false});
  final IconData icon;
  final bool menu;
  final VoidCallback? onTap;
  final String? tip;
  final Color? color;
  final Color? fill;
  final double size;

  @override
  Widget build(BuildContext context) {
    final w = MPress(
      onTap: onTap,
      haptic: true,
      scale: .9,
      radius: size / 2,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: fill ?? M.card),
        child: icon == SolarIconsOutline.menuDots && !menu
            ? RotatedBox(quarterTurns: 1, child: Icon(icon, size: size * .48, color: color ?? C.text2))
            : Icon(icon, size: size * .48, color: color ?? C.text2),
      ),
    );
    return Semantics(label: tip, child: tip == null ? w : Tooltip(message: tip!, child: w));
  }
}

class MenuDots extends StatelessWidget {
  const MenuDots({super.key, required this.onTap, this.size = M.tap, this.fill});
  final VoidCallback? onTap;
  final double size;
  final Color? fill;

  @override
  Widget build(BuildContext context) => MRound(SolarIconsOutline.menuDots, onTap: onTap, tip: tr('Menu', 'Menú'), size: size, fill: fill, menu: true);
}

class MTitle extends StatelessWidget {
  const MTitle(this.title, {super.key, this.sub, this.color});
  final String title;
  final String? sub;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(title, maxLines: 1, softWrap: false, style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: color ?? C.text)),
        ),
        if (sub != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, color: C.faint, fontWeight: FontWeight.w500, height: 1.3)),
          ),
      ]);
}

class MLabel extends StatelessWidget {
  const MLabel(this.text, {super.key, this.trailing, this.color, this.count});
  final String text;
  final Widget? trailing;
  final Color? color;
  final int? count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: trailing is MLink ? const EdgeInsets.only(top: Sp.lg + 1, bottom: 1) : const EdgeInsets.fromLTRB(0, Sp.xl, 0, Sp.sm),
        child: Row(children: [
          Expanded(
            child: Row(children: [
              Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: color ?? C.muted))),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text('$count', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)),
              ],
            ]),
          ),
          ?trailing,
        ]),
      );
}

class MLink extends StatelessWidget {
  MLink(this.label, {super.key, required this.onTap, Color? color}) : color = color ?? C.text2;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: onTap,
        haptic: true,
        wash: false,
        child: SizedBox(
          height: M.tap,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color.withValues(alpha: C.light ? .08 : .13), borderRadius: BorderRadius.circular(16)),
              child: Text(label, maxLines: 1, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.ink(color))),
            ),
          ),
        ),
      );
}

abstract final class MMo {
  static const ease = Cubic(0.16, 1, 0.3, 1);
  static const press = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 200);
  static const enter = Duration(milliseconds: 250);
  static const exit = Duration(milliseconds: 140);
  static const draw = Duration(milliseconds: 280);

  static Duration stagger(int i) => Duration(milliseconds: (i * 15).clamp(0, 50));
}

class MIconSwap extends StatelessWidget {
  const MIconSwap({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: MMo.base,
        reverseDuration: MMo.exit,
        switchInCurve: MMo.ease,
        switchOutCurve: Mo.enter,
        layoutBuilder: (cur, prev) => Stack(alignment: Alignment.center, children: [...prev, ?cur]),
        transitionBuilder: (child, a) => AnimatedBuilder(
          animation: a,
          child: child,
          builder: (_, child) {
            final v = a.value;
            final blur = (1 - v) * 4;
            return Opacity(
              opacity: v.clamp(0, 1),
              child: Transform.scale(
                scale: .25 + .75 * v,
                child: blur < .05 ? child : ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: child),
              ),
            );
          },
        ),
        child: child,
      );
}

class MCount extends StatelessWidget {
  const MCount(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: AnimatedSwitcher(
          duration: MMo.enter,
          reverseDuration: MMo.exit,
          switchInCurve: MMo.ease,
          switchOutCurve: Mo.enter,
          layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
          transitionBuilder: (child, a) {
            final incoming = child.key == ValueKey(text);
            return FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: Offset(0, incoming ? .6 : -.6), end: Offset.zero).animate(a),
                child: child,
              ),
            );
          },
          child: Text(text, key: ValueKey(text), maxLines: 1, style: style),
        ),
      );
}

class MTick extends StatelessWidget {
  MTick({super.key, this.size = 22, Color? color, this.stroke}) : color = color ?? C.text;
  final double size;
  final Color color;
  final double? stroke;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _TickPainter(color, stroke ?? (size * .15).clamp(2.6, 4.0)));
}

class _TickPainter extends CustomPainter {
  const _TickPainter(this.color, this.w);
  final Color color;
  final double w;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(size.width * .18, size.height * .52)
      ..lineTo(size.width * .42, size.height * .74)
      ..lineTo(size.width * .84, size.height * .28);
    canvas.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color);
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.color != color || o.w != w;
}
