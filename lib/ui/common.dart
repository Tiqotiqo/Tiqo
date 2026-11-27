import 'dart:convert';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../app/theme.dart';

export '../app/tokens.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../app/icons.dart';
import 'empty.dart';
import '../app/island.dart';
import '../app/nav.dart';
import 'kit.dart';

const weekdayShort = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
const weekdayNames = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

String fmtTime(DateTime d) => AppState.instance.use24h ? DateFormat('HH:mm').format(d) : DateFormat('h:mm a', 'es').format(d);

int isoWeek(DateTime d) {
  final thursday = addDays(d, 4 - d.weekday);
  final first = DateTime(thursday.year, 1, 1);
  return (calDays(first, thursday) ~/ 7) + 1;
}

String fmtDue(Task t, DateTime now) {
  final d = t.due!;
  final today = dateOnly(now);
  final day = dateOnly(d);
  final diff = calDays(today, day);
  String label;
  if (diff == 0) {
    label = 'Hoy';
  } else if (diff == 1) {
    label = 'Mañana';
  } else if (diff == -1) {
    label = 'Ayer';
  } else if (diff > 1 && diff < 7) {
    label = weekdayNames[d.weekday - 1];
  } else if (d.year == now.year) {
    label = DateFormat('d MMM', 'es').format(d);
  } else {
    label = DateFormat('d MMM y', 'es').format(d);
  }
  if (t.hasTime) label += ', ${fmtTime(d)}';
  return label;
}

const _wdAbbr = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

String fmtShortDay(DateTime d, DateTime now) {
  final base = '${_wdAbbr[d.weekday - 1]}, ${DateFormat('d MMM', 'es').format(d).replaceAll('.', '')}';
  return d.year == now.year ? base : '$base ${d.year}';
}

String greeting(DateTime now) => now.hour < 6 ? 'Buenas noches' : now.hour < 13 ? 'Buenos días' : now.hour < 21 ? 'Buenas tardes' : 'Buenas noches';

String fmtDay(DateTime d, DateTime now) {
  final diff = dateOnly(d).difference(dateOnly(now)).inDays;
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Mañana';
  if (diff == -1) return 'Ayer';
  return toBeginningOfSentenceCase(DateFormat('EEEE d MMM', 'es').format(d));
}

final _pendingSaves = <String, (Timer, VoidCallback)>{};

void saveSoon(String key, VoidCallback save) {
  _pendingSaves.remove(key)?.$1.cancel();
  _pendingSaves[key] = (Timer(const Duration(milliseconds: 350), () {
    _pendingSaves.remove(key);
    save();
  }), save);
}

void flushSaves([String? prefix]) {
  for (final k in [..._pendingSaves.keys]) {
    if (prefix != null && !k.startsWith(prefix)) continue;
    final e = _pendingSaves.remove(k)!;
    e.$1.cancel();
    e.$2();
  }
}

final _b64Cache = <String, Uint8List>{};

Uint8List b64Bytes(String b64) {
  final key = '${b64.length}:${b64.hashCode}';
  final hit = _b64Cache.remove(key);
  if (hit != null) return _b64Cache[key] = hit;
  if (_b64Cache.length > 48) _b64Cache.remove(_b64Cache.keys.first);
  return _b64Cache[key] = base64Decode(b64);
}

void haptic([bool strong = false]) {
  if (strong) {
    HapticFeedback.mediumImpact();
  } else {
    HapticFeedback.selectionClick();
  }
}

void toast(BuildContext context, String text, {bool undo = false, VoidCallback? onUndo}) {
  undo = undo || onUndo != null;
  if (IslandBus.instance.attached && onUndo == null) {
    IslandBus.instance.flash(text, undo: undo, icon: undo ? IcF.rotateCcw : null);
    return;
  }
  OverlayState? overlay;
  try {
    if (context.mounted) overlay = Overlay.maybeOf(context, rootOverlay: true);
  } catch (_) {}
  overlay ??= Nav.instance.navigatorKey.currentState?.overlay;
  if (overlay == null) return;
  _Toast.current?.dismiss();
  late OverlayEntry e;
  final key = GlobalKey<_ToastState>();
  e = OverlayEntry(builder: (_) => _Toast(key: key, text: text, undo: undo, onUndo: onUndo, onGone: () => e.remove()));
  overlay.insert(e);
  _Toast.current = key;
}

class _Toast extends StatefulWidget {
  const _Toast({super.key, required this.text, required this.undo, required this.onGone, this.onUndo});
  final String text;
  final bool undo;
  final VoidCallback? onUndo;
  final VoidCallback onGone;

  static GlobalKey<_ToastState>? current;

  @override
  State<_Toast> createState() => _ToastState();
}

extension on GlobalKey<_ToastState> {
  void dismiss() => currentState?.close();
}

class _ToastState extends State<_Toast> with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 280), reverseDuration: const Duration(milliseconds: 170))..forward();
  late final _life = AnimationController(vsync: this, duration: Duration(milliseconds: widget.undo ? 4500 : 2400))
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed) close();
    })
    ..forward();
  bool _closing = false;

  Future<void> close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _life.stop();
    await _in.reverse();
    widget.onGone();
  }

  @override
  void dispose() {
    _in.dispose();
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final v = CurvedAnimation(parent: _in, curve: Mo.settle, reverseCurve: Curves.easeIn);
    final tone = widget.undo ? C.amber : C.green;
    return Positioned(
      left: 0,
      right: 0,
      bottom: (narrow ? 84 : Sp.xl) + MediaQuery.paddingOf(context).bottom,
      child: Center(
        child: AnimatedBuilder(
          animation: v,
          builder: (_, child) => Opacity(
            opacity: v.value.clamp(0, 1),
            child: Transform.translate(offset: Offset(0, 14 * (1 - v.value)), child: Transform.scale(scale: .94 + .06 * v.value, child: child)),
          ),
          child: MouseRegion(
            onEnter: (_) => _life.stop(),
            onExit: (_) => _closing ? null : _life.forward(),
            child: GestureDetector(
              onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) > 0 ? close() : null,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  constraints: BoxConstraints(maxWidth: narrow ? MediaQuery.sizeOf(context).width - 32 : 420, minHeight: 44),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFF262626),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: C.line),
                    boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 28, offset: Offset(0, 12), spreadRadius: -6)],
                  ),
                  child: Stack(children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(Sp.md, 6, widget.undo ? 6 : Sp.lg, 6),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(color: tone.withValues(alpha: .16), shape: BoxShape.circle),
                          child: Icon(widget.undo ? IcF.rotateCcw : IcF.check, size: 12, color: tone),
                        ),
                        const SizedBox(width: Sp.sm + 2),
                        Flexible(
                          child: Text(widget.text,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
                        ),
                        if (widget.undo) ...[
                          const SizedBox(width: Sp.md),
                          Hover(
                            onTap: () {
                              final f = widget.onUndo;
                              if (f != null) {
                                f();
                              } else {
                                AppState.instance.undo();
                              }
                              close();
                            },
                            r: 999,
                            color: C.amber.withValues(alpha: .14),
                            hoverColor: C.amber.withValues(alpha: .24),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            builder: (_) => const Text('Deshacer', style: TextStyle(color: C.amber, fontSize: Fs.sm, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ]),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 0,
                      child: AnimatedBuilder(
                        animation: _life,
                        builder: (_, _) => Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(widthFactor: 1 - _life.value, child: Container(height: 1.5, color: tone.withValues(alpha: .5))),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CheckBurst extends StatefulWidget {
  const CheckBurst({
    super.key,
    required this.checked,
    required this.color,
    required this.onTap,
    this.size = 22,
    this.square = true,
    this.wontDo = false,
    this.fill,
    this.half = false,
  });

  final Color? fill;
  final bool half;

  final bool checked;
  final bool wontDo;
  final Color color;
  final VoidCallback onTap;
  final double size;
  final bool square;

  @override
  State<CheckBurst> createState() => _CheckBurstState();
}

class _CheckBurstState extends State<CheckBurst> with TickerProviderStateMixin {
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final _burst = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  final _rand = Random();
  List<_Particle> _parts = [];

  @override
  void didUpdateWidget(CheckBurst old) {
    super.didUpdateWidget(old);
    if (widget.checked && !old.checked) _fire();
  }

  void _fire() {
    if (AppState.instance.reduceMotion) return;
    _parts = List.generate(14, (i) {
      final a = (i / 14) * pi * 2 + _rand.nextDouble() * .4;
      return _Particle(a, 0.6 + _rand.nextDouble() * .6, 1.5 + _rand.nextDouble() * 2.2, _rand.nextBool());
    });
    _press.forward(from: 0);
    _burst.forward(from: 0);
  }

  @override
  void dispose() {
    _press.dispose();
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tq.of(context);
    final s = widget.size;
    final c = widget.color;
    return Semantics(
      checked: widget.checked,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          haptic(!widget.checked);
          widget.onTap();
        },
        child: SizedBox(
          width: s + 18,
          height: s + 18,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _burst,
                builder: (_, __) => _burst.isAnimating
                    ? CustomPaint(size: Size(s * 3, s * 3), painter: _BurstPainter(_parts, _burst.value, c))
                    : const SizedBox.shrink(),
              ),
              AnimatedBuilder(
                animation: _press,
                builder: (_, child) {
                  final v = _press.value;
                  final scale = _press.isAnimating ? 1 - sin(v * pi) * .25 * (1 - v) + (springBouncy.transform(v) - v) * .2 : 1.0;
                  return Transform.scale(scale: scale, child: child);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    color: widget.checked ? (widget.wontDo ? t.muted : (widget.fill ?? t.ink)) : Colors.transparent,
                    borderRadius: BorderRadius.circular(widget.square ? s * .3 : s),
                    border: Border.all(color: widget.checked ? Colors.transparent : c, width: 1.8),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: springBouncy,
                    transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                    child: widget.checked
                        ? Icon(widget.wontDo ? Ic.mCloseRounded : Ic.mCheckRounded,
                            key: const ValueKey(1), size: s * .72, color: t.dark ? Colors.black : Colors.white)
                        : widget.half
                            ? Align(
                                key: const ValueKey(2),
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.all(2.5),
                                  width: (s - 8.6) / 2,
                                  decoration: BoxDecoration(
                                    color: c,
                                    borderRadius: BorderRadius.horizontal(left: Radius.circular(s * .2)),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(key: ValueKey(0)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Particle {
  _Particle(this.angle, this.speed, this.size, this.ring);
  final double angle;
  final double speed;
  final double size;
  final bool ring;
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.parts, this.t, this.color);
  final List<_Particle> parts;
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final ease = Curves.easeOutCubic.transform(t);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * (1 - t)
      ..color = color.withValues(alpha: (1 - t) * .6);
    canvas.drawCircle(c, size.width * .18 + size.width * .2 * ease, ring);
    for (final p in parts) {
      final d = size.width * .16 + size.width * .26 * ease * p.speed;
      final o = c + Offset(cos(p.angle), sin(p.angle)) * d;
      final paint = Paint()..color = color.withValues(alpha: (1 - t).clamp(0, 1));
      if (p.ring) {
        canvas.drawCircle(o, p.size * (1 - t * .5), paint);
      } else {
        canvas.save();
        canvas.translate(o.dx, o.dy);
        canvas.rotate(p.angle + t * 3);
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size * 2.4, height: p.size), const Radius.circular(1)),
            paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}

class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child, this.delay = Duration.zero, this.offset = 8});

  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Mo.slow);

  @override
  void initState() {
    super.initState();
    if (AppState.instance.reduceMotion) {
      _c.value = 1;
    } else if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final v = spring.transform(_c.value);
        return Opacity(
          opacity: _c.value.clamp(0, 1),
          child: Transform.translate(offset: Offset(0, (1 - v) * widget.offset), child: child),
        );
      },
    );
  }
}

class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = .97});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapUp: widget.onTap == null ? null : (_) => _set(false),
      onTapCancel: widget.onTap == null ? null : () => _set(false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedOpacity(
        opacity: _down ? .85 : 1,
        duration: const Duration(milliseconds: 90),
        child: widget.child,
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle, this.action});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.sizeOf(context).width >= 900;
    return LayoutBuilder(builder: (context, box) {
      final room = box.maxHeight.isFinite ? box.maxHeight - Sp.x2 * 2 - (subtitle != null ? 70 : 40) - (action != null ? 56 : 0) : double.infinity;
      final art = min(big ? 300.0 : 180.0, max(72.0, room));
      final pad = box.maxHeight.isFinite && box.maxHeight < 320 ? Sp.md : Sp.x2;
      return Center(
      child: Entrance(
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: big ? 400 : 320),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              EmptyArt(icon: icon, size: art),
              Text(title, style: TextStyle(fontSize: big ? Fs.xl : Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3), textAlign: TextAlign.center),
              if (subtitle != null) ...[
                const SizedBox(height: Sp.xs + 2),
                Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.faint, fontSize: big ? Fs.md : Fs.sm, height: 1.45), textAlign: TextAlign.center),
              ],
              if (action != null) ...[const SizedBox(height: Sp.lg), action!],
            ]),
          ),
        ),
      ),
    );
    });
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.count, this.color, this.trailing, this.onTap, this.collapsed});

  final String title;
  final int? count;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool? collapsed;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(6, Sp.lg, 6, Sp.sm - 2),
      child: Row(children: [
        if (collapsed != null)
          AnimatedRotation(
            turns: collapsed! ? -.25 : 0,
            duration: Mo.base,
            curve: Mo.ease,
            child: const Icon(Ic.mExpandMoreRounded, size: 16, color: C.faint),
          ),
        const SizedBox(width: 2),
        Expanded(
          child: Row(children: [
            Flexible(
              child: FitText(title,
                  minScale: .85,
                  style: TextStyle(fontWeight: FontWeight.w500, fontSize: Fs.xs, color: color ?? C.faint, letterSpacing: .1)),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Text('$count', style: const TextStyle(color: C.dim, fontSize: Fs.xs, fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ]),
        ),
        if (trailing != null) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: trailing!),
      ]),
    );
    if (onTap == null) return row;
    return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row));
  }
}

class Pill extends StatefulWidget {
  const Pill({super.key, required this.label, this.icon, this.color, this.onTap, this.selected = false});

  final String label;
  final IconData? icon;
  final Color? color;
  final VoidCallback? onTap;
  final bool selected;

  @override
  State<Pill> createState() => _PillState();
}

class _PillState extends State<Pill> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final c = w.color ?? C.muted;
    final neutral = c.computeLuminance() > .7;
    final bg = w.selected ? (neutral ? C.s7 : c.withValues(alpha: .14)) : (_h ? C.s6 : C.s4);
    return MouseRegion(
      cursor: w.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: Pressable(
        onTap: w.onTap,
        child: AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(R.sm),
            border: Border.all(color: w.selected ? (neutral ? C.line : c.withValues(alpha: .3)) : C.lineSoft),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (w.icon != null) ...[Icon(w.icon, size: 14, color: w.selected ? (neutral ? C.text : c) : C.faint), const SizedBox(width: 6)],
            Flexible(
              child: Text(w.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: w.selected ? (neutral ? C.text : tagInk(c, true)) : C.text2, height: 1.25, leadingDistribution: TextLeadingDistribution.even)),
            ),
          ]),
        ),
      ),
    );
  }
}

const listColors = C.palette;

class ColorDots extends StatelessWidget {
  const ColorDots({super.key, required this.value, required this.onChanged, this.colors = listColors, this.size = 26});

  final int value;
  final ValueChanged<int> onChanged;
  final List<int> colors;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
      for (final c in colors)
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Pressable(
            onTap: () => onChanged(c),
            child: AnimatedContainer(
              duration: Mo.fast,
              width: size + 6,
              height: size + 6,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: c == value ? C.text2 : Colors.transparent, width: 1.5),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle),
                child: c == value ? Icon(Ic.mCheckRounded, size: size * .5, color: onAccent(Color(c))) : null,
              ),
            ),
          ),
        ),
    ]);
  }
}

class EdgeFade extends StatelessWidget {
  const EdgeFade({super.key, required this.child, this.top = 18, this.bottom = 64});
  final Widget child;
  final double top;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final h = c.maxHeight.isFinite && c.maxHeight > 0 ? c.maxHeight : 800.0;
      final t = (top / h).clamp(0.0, .3);
      final b = (bottom / h).clamp(0.0, .4);
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
          stops: [0, t, 1 - b, 1],
        ).createShader(r),
        child: child,
      );
    });
  }
}
