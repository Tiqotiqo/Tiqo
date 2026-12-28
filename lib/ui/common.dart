import 'dart:convert';
import 'dart:async';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../app/float_room.dart';
import '../app/theme.dart';

export '../app/tokens.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/vault.dart';
import '../app/icons.dart';
import 'empty.dart';
import '../app/nav.dart';
import 'kit.dart';
import 'motion/motion.dart' show TouchRoom, brushStroke;
import 'color_picker.dart';
import 'glyph.dart' show Glyph;
import '../app/lang.dart';

final weekdayShort = Lang.es ? const ['L', 'M', 'X', 'J', 'V', 'S', 'D'] : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
final weekdayNames = [tr('Monday', 'Lunes'), tr('Tuesday', 'Martes'), tr('Wednesday', 'Miércoles'), tr('Thursday', 'Jueves'), tr('Friday', 'Viernes'), tr('Saturday', 'Sábado'), tr('Sunday', 'Domingo')];

/// Parte de la hora de un DateFormat, según el ajuste de 12/24 horas.
String get hourFmt => AppState.instance.use24h ? 'HH:mm' : 'h:mm a';

String fmtHour(int h) => AppState.instance.use24h ? '${h.toString().padLeft(2, '0')}:00' : DateFormat('h a', 'en').format(DateTime(2000, 1, 1, h % 24));

String fmtMinutes(int m) => fmtTime(DateTime(2000, 1, 1, m ~/ 60 % 24, m % 60));

String fmtTime(DateTime d) => AppState.instance.use24h ? DateFormat('HH:mm').format(d) : DateFormat('h:mm a', Lang.code).format(d);

int isoWeek(DateTime d) {
  final thursday = addDays(d, 4 - d.weekday);
  final first = DateTime(thursday.year, 1, 1);
  return (calDays(first, thursday) ~/ 7) + 1;
}

bool sameSeason(DateTime d, DateTime now) => d.year == now.year || calDays(now, d).abs() < 120;

String fmtDue(Task t, DateTime now) {
  final d = t.due!;
  final today = dateOnly(now);
  final day = dateOnly(d);
  final diff = calDays(today, day);
  String label;
  if (diff == 0) {
    label = tr('Today', 'Hoy');
  } else if (diff == 1) {
    label = tr('Tomorrow', 'Mañana');
  } else if (diff == -1) {
    label = tr('Yesterday', 'Ayer');
  } else if (diff > 1 && diff < 7) {
    label = weekdayNames[d.weekday - 1];
  } else if (sameSeason(d, now)) {
    label = DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d);
  } else {
    label = DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(d);
  }
  if (t.hasTime) label += ', ${fmtTime(d)}';
  return label;
}

final _wdAbbr = Lang.es ? ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'] : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String fmtShortDay(DateTime d, DateTime now) {
  final base = '${_wdAbbr[d.weekday - 1]}, ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d).replaceAll('.', '')}';
  return sameSeason(d, now) ? base : '$base ${d.year}';
}

String greeting(DateTime now) => now.hour < 6
    ? tr('Good night', 'Buenas noches')
    : now.hour < 13
    ? tr('Good morning', 'Buenos días')
    : now.hour < 21
    ? tr('Good afternoon', 'Buenas tardes')
    : tr('Good evening', 'Buenas noches');

String fmtDay(DateTime d, DateTime now) {
  final diff = dateOnly(d).difference(dateOnly(now)).inDays;
  if (diff == 0) return tr('Today', 'Hoy');
  if (diff == 1) return tr('Tomorrow', 'Mañana');
  if (diff == -1) return tr('Yesterday', 'Ayer');
  return toBeginningOfSentenceCase(DateFormat(Lang.es ? 'EEEE d MMM' : 'EEEE, MMM d', Lang.code).format(d));
}

final _pendingSaves = <String, (Timer, VoidCallback)>{};

void saveSoon(String key, VoidCallback save) {
  _pendingSaves.remove(key)?.$1.cancel();
  _pendingSaves[key] = (
    Timer(const Duration(milliseconds: 350), () {
      _pendingSaves.remove(key);
      save();
    }),
    save,
  );
}

void flushSaves([String? prefix]) {
  for (final k in [..._pendingSaves.keys]) {
    if (prefix != null && !k.startsWith(prefix)) continue;
    final e = _pendingSaves.remove(k)!;
    e.$1.cancel();
    e.$2();
  }
}

void closeSaves(String prefix) => AppState.instance.whileClosing(() => Vault.instance.whileClosing(() => flushSaves(prefix)));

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

void toast(BuildContext context, String text, {bool undo = false, bool bad = false, VoidCallback? onUndo, int n = 1, String Function(int n)? many}) {
  if (undo && onUndo == null) {
    final s = AppState.instance, mark = s.undoMark;
    if (mark != null) onUndo = () => s.undoOnly(mark);
  }
  undo = undo || onUndo != null;
  OverlayState? overlay;
  try {
    if (context.mounted) overlay = Overlay.maybeOf(context, rootOverlay: true);
  } catch (_) {}
  overlay ??= Nav.instance.navigatorKey.currentState?.overlay;
  if (overlay == null) return;
  final live = _Toast.current?.currentState;
  final pile = many == null || onUndo == null ? null : _Pile(many, n, onUndo);
  if (live != null && live.morph(text, undo, onUndo, pile, bad)) return;
  _Toast.current?.dismiss();
  late OverlayEntry e;
  final key = GlobalKey<_ToastState>();
  e = OverlayEntry(
    builder: (_) => _Toast(key: key, text: text, undo: undo, bad: bad, onUndo: onUndo, pile: pile, onGone: () => e.remove()),
  );
  overlay.insert(e);
  _Toast.current = key;
}

void endPile() => _Toast.current?.currentState?._pile = null;

class _Pile {
  _Pile(this.text, this.n, VoidCallback back) : undos = [back];
  final String Function(int n) text;
  int n;
  final List<VoidCallback> undos;

  bool takes(_Pile o) => text(2) == o.text(2);

  void run() {
    for (final f in undos.reversed) {
      f();
    }
  }
}

class _Countdown extends CustomPainter {
  _Countdown(this.v, this.color);
  final double v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(1.2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, pi * 2, false, p..color = color.withValues(alpha: .18));
    canvas.drawArc(r, -pi / 2, pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_Countdown o) => o.v != v;
}

class _Toast extends StatefulWidget {
  const _Toast({super.key, required this.text, required this.undo, required this.bad, required this.onGone, this.onUndo, this.pile});
  final _Pile? pile;
  final String text;
  final bool undo, bad;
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
  static const _squish = Spr.squish;
  static const _morph = Spr.morph;

  late final _drop = AnimationController.unbounded(vsync: this);
  late final _open = AnimationController.unbounded(vsync: this);
  late final _life = AnimationController(vsync: this, duration: _lifeFor(widget.undo, widget.text), animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed) close();
    });

  late String _text = widget.text;
  late bool _undo = widget.undo;
  late bool _bad = widget.bad;
  late VoidCallback? _onUndo = widget.onUndo;
  late _Pile? _pile = widget.pile;
  int _gen = 0;
  bool _closing = false;

  static Duration _lifeFor(bool undo, String text) => Duration(milliseconds: undo ? 4500 : (1000 + text.length * 60).clamp(2400, 7000));

  void _go(AnimationController c, SpringDescription s, double to) {
    if (reduceMotion) {
      c.value = to;
    } else {
      c.animateWith(SpringSimulation(s, c.value, to, c.velocity));
    }
  }

  @override
  void initState() {
    super.initState();
    _go(_drop, _squish, 1);
    Future.delayed(Duration(milliseconds: reduceMotion ? 0 : 110), () {
      if (mounted && !_closing) _go(_open, _morph, 1);
    });
    _life.forward();
  }

  bool morph(String text, bool undo, VoidCallback? onUndo, [_Pile? pile, bool bad = false]) {
    if (_closing || !mounted) return false;
    final live = _pile;
    if (pile != null && live != null && live.takes(pile)) {
      live
        ..n += pile.n
        ..undos.addAll(pile.undos);
      text = live.text(live.n);
      onUndo = live.run;
    } else {
      _pile = pile;
    }
    setState(() {
      _text = text;
      _undo = undo;
      _bad = bad;
      _onUndo = onUndo;
      _gen++;
    });
    if (!reduceMotion) {
      _drop.value = .97;
      _go(_drop, _squish, 1);
    }
    _life
      ..duration = _lifeFor(undo, text)
      ..forward(from: 0);
    return true;
  }

  Future<void> close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _life.stop();
    if (!reduceMotion) {
      await _open.animateTo(0, duration: const Duration(milliseconds: 160), curve: Mo.exit);
      if (!mounted) return;
      await _drop.animateTo(0, duration: const Duration(milliseconds: 140), curve: Mo.exit);
    }
    widget.onGone();
  }

  @override
  void dispose() {
    _drop.dispose();
    _open.dispose();
    _life.dispose();
    super.dispose();
  }

  Widget _undoBtn() => Hover(
        onTap: () {
          final f = _onUndo;
          if (f != null) {
            f();
          } else {
            AppState.instance.undo();
          }
          close();
        },
        r: 999,
        color: C.active,
        hoverColor: C.lineStrong,
        padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
        builder: (_) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _life,
              builder: (_, _) => SizedBox(
                width: 18,
                height: 18,
                child: CustomPaint(
                  painter: _Countdown(1 - _life.value, C.text),
                  child: Center(
                    child: Text(
                      '${((1 - _life.value) * _life.duration!.inSeconds).ceil()}',
                      style: TextStyle(fontSize: 9, height: 1, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(tr('Undo', 'Deshacer'), style: TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 600;
    final tone = _undo ? C.text : (_bad ? C.red : C.green);
    final icon = _undo ? Ic.rotateCcw : (_bad ? Ic.info : IcF.check);

    final body = AnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: Mo.settle,
      alignment: Alignment.centerLeft,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Mo.settle,
        switchOutCurve: Mo.exit,
        layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
        transitionBuilder: (child, a) => AnimatedBuilder(
          animation: a,
          child: child,
          builder: (_, c) => Opacity(
            opacity: a.value.clamp(0, 1),
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: (1 - a.value) * 4, sigmaY: (1 - a.value) * 4),
              child: Transform.translate(offset: Offset(0, (1 - a.value) * 6), child: c),
            ),
          ),
        ),
        child: Row(
          key: ValueKey(_gen),
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: Sp.sm),
            Flexible(
              child: Text(_text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.text, fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w500)),
            ),
            if (_undo) ...[const SizedBox(width: Sp.md), _undoBtn(), const SizedBox(width: 6)] else const SizedBox(width: Sp.lg - Sp.md),
          ],
        ),
      ),
    );

    return Positioned(
      left: 0,
      right: 0,
      top: narrow ? MediaQuery.viewPaddingOf(context).top + 8 : null,
      bottom: narrow ? null : Sp.xl + floatRoom.value + MediaQuery.viewPaddingOf(context).bottom,
      child: SnapAlign(
        child: MouseRegion(
          onEnter: (_) => _life.stop(),
          onExit: (_) => _closing ? null : _life.forward(),
          child: GestureDetector(
            onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) * (narrow ? -1 : 1) > 0 ? close() : null,
            child: AnimatedBuilder(
              animation: Listenable.merge([_drop, _open]),
              builder: (_, _) {
                final d = _drop.value, o = _open.value.clamp(0.0, 1.0);
                final squash = 1 + (1 - d).clamp(-.2, 1) * .18;
                return Opacity(
                  opacity: d.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, (narrow ? -22 : 16) * (1 - d)),
                    child: Transform.scale(
                      scaleX: (.55 + .45 * d) * (2 - squash),
                      scaleY: (.55 + .45 * d) * squash,
                      child: Material(
                        color: Colors.transparent,
                        child: Container(
                          height: 44,
                          constraints: BoxConstraints(maxWidth: narrow ? size.width - 32 : 420),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: C.light ? C.s5 : const Color(0xFF262626),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Color.lerp(tone.withValues(alpha: .35), C.line, o)!),
                            boxShadow: [BoxShadow(color: C.light ? const Color(0x2E111118) : const Color(0x66000000), blurRadius: 12 + 16 * o, offset: Offset(0, 4 + 8 * o), spreadRadius: -6)],
                          ),
                          child: Stack(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(left: Sp.md, right: Sp.md),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: AnimatedSwitcher(
                                        duration: const Duration(milliseconds: 240),
                                        transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Mo.pop), child: FadeTransition(opacity: a, child: c)),
                                        child: Transform.rotate(
                                          key: ValueKey(icon),
                                          angle: (1 - d) * (_undo ? .9 : -.5),
                                          child: Icon(icon, size: 16, color: tone),
                                        ),
                                      ),
                                    ),
                                    Flexible(
                                      child: ClipRect(
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: o,
                                          child: Opacity(opacity: Mo.exit.transform(o), child: body),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 20,
                                right: 20,
                                bottom: 0,
                                height: 2,
                                child: Opacity(
                                  opacity: o,
                                  child: AnimatedBuilder(
                                    animation: _life,
                                    builder: (_, _) => Align(
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: (1 - _life.value).clamp(0.0, 1.0),
                                        heightFactor: 1,
                                        child: DecoratedBox(decoration: BoxDecoration(color: tone.withValues(alpha: .7), borderRadius: BorderRadius.circular(1))),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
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

class CheckBurst extends StatefulWidget {
  const CheckBurst({super.key, required this.checked, required this.color, required this.onTap, this.size = 22, this.square = true, this.wontDo = false, this.fill, this.half = false});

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

class _CheckBurstState extends State<CheckBurst> with SingleTickerProviderStateMixin {
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  late bool _drawn = widget.checked;

  @override
  void didUpdateWidget(CheckBurst old) {
    super.didUpdateWidget(old);
    if (widget.checked != old.checked) _drawn = false;
    if (widget.checked && !old.checked) _fire();
  }

  void _fire() {
    if (AppState.instance.reduceMotion) return;
    _press.forward(from: 0);
  }

  @override
  void dispose() {
    _press.dispose();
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
                animation: _press,
                builder: (_, child) {
                  final v = _press.value;
                  final scale = _press.isAnimating ? 1 - sin(v * pi) * .25 * (1 - v) + (springBouncy.transform(v) - v) * .2 : 1.0;
                  return Transform.scale(scale: scale, child: child);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Mo.enter,
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    color: widget.checked ? (widget.wontDo ? t.muted : (widget.fill ?? t.ink)) : Colors.transparent,
                    borderRadius: BorderRadius.circular(widget.square ? s * .3 : s),
                    border: Border.all(color: widget.checked ? Colors.transparent : c, width: 1.8),
                  ),
                  child: AnimatedSwitcher(
                    duration: Mo.fast,
                    child: widget.checked
                        ? TweenAnimationBuilder<double>(
                            key: const ValueKey(1),
                            tween: Tween(begin: _drawn || AppState.instance.reduceMotion ? 1 : 0, end: 1),
                            duration: const Duration(milliseconds: 340),
                            curve: Mo.enter,
                            builder: (_, v, _) => CustomPaint(
                              size: Size.square(s),
                              painter: _TickPainter(v, t.dark ? Colors.black : Colors.white, cross: widget.wontDo),
                            ),
                          )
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

class _TickPainter extends CustomPainter {
  _TickPainter(this.t, this.color, {this.cross = false});
  final double t;
  final Color color;
  final bool cross;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final p = Paint()..color = color;
    final wide = max(2.2, w * .19);
    if (cross) {
      for (final (i, (a, b)) in [(Offset(w * .31, w * .31), Offset(w * .69, w * .69)), (Offset(w * .69, w * .31), Offset(w * .31, w * .69))].indexed) {
        final line = Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
        canvas.drawPath(brushStroke(line, (t - i * .35) / .65, wide, seed: i), p);
      }
      return;
    }
    final line = Path()
      ..moveTo(w * .25, w * .5)
      ..quadraticBezierTo(w * .37, w * .57, w * .43, w * .69)
      ..quadraticBezierTo(w * .54, w * .45, w * .77, w * .3);
    canvas.drawPath(brushStroke(line, t, wide, seed: 3), p);
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.t != t || o.color != color || o.cross != cross;
}

class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child, this.delay = Duration.zero, this.offset = 14});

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
      child: AnimatedOpacity(opacity: _down ? .85 : 1, duration: const Duration(milliseconds: 90), child: widget.child),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle, this.action, this.scene, this.art});

  final Widget Function(double width)? art;

  final EmptyScene? scene;

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.sizeOf(context).width >= 900;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxHeight.isFinite ? box.maxHeight - Sp.x2 * 2 - (subtitle != null ? 94 : 64) - (action != null ? 56 : 0) : double.infinity;
        final size = min(big ? 256.0 : 208.0, room / EmptyArt.ratio);
        final painted = size >= 112 && (art != null || (scene ?? EmptyArt.sceneOf(icon)) != null);
        final pad = box.maxHeight.isFinite && box.maxHeight < 320 ? Sp.md : Sp.x2;
        return Center(
          child: Entrance(
            child: Padding(
              padding: EdgeInsets.all(pad),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: big ? 400 : 320),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (painted) ...[art == null ? EmptyArt(icon: icon, scene: scene, size: size) : ExcludeSemantics(child: PaintedBoard(child: art!(size))), const SizedBox(height: Sp.xl)],
                    Text(
                      title,
                      style: TextStyle(fontSize: big ? Fs.xl : Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3),
                      textAlign: TextAlign.center,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: Sp.xs + 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: C.muted, fontSize: big ? Fs.md : Fs.sm, height: 1.45),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (action != null) ...[const SizedBox(height: Sp.lg), action!],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.count, this.color, this.trailing, this.onTap, this.collapsed, this.icon});

  final String title;
  final int? count;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool? collapsed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (icon != null && MediaQuery.sizeOf(context).width < 600) {
      return Padding(
        padding: EdgeInsets.fromLTRB(4, trailing == null ? 14 : 6, 0, trailing == null ? 6 : 0),
        child: Row(children: [
          Icon(icon, size: 16, color: C.faint),
          const SizedBox(width: 8),
          Expanded(
            child: Row(children: [
              Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted))),
              if (count != null) ...[const SizedBox(width: 6), Text('$count', style: TextStyle(fontSize: Fs.sm, color: C.dim))],
            ]),
          ),
          ?trailing,
        ]),
      );
    }
    final row = Padding(
      // El rótulo empieza donde los círculos de las tareas de debajo (14 px dentro del bloque).
      padding: const EdgeInsets.fromLTRB(12, Sp.lg, 6, Sp.sm - 2),
      child: Row(
        children: [
          if (collapsed != null)
            AnimatedRotation(
              turns: collapsed! ? -.25 : 0,
              duration: Mo.base,
              curve: Mo.ease,
              child: Icon(Ic.mExpandMoreRounded, size: 16, color: C.faint),
            ),
          const SizedBox(width: 2),
          if (icon != null) ...[Icon(icon, size: 14, color: color ?? C.faint), const SizedBox(width: 7)],
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: FitText(
                    title,
                    minScale: .85,
                    style: TextStyle(fontWeight: FontWeight.w500, fontSize: Fs.xs, color: color ?? C.faint, letterSpacing: .1),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: TextStyle(color: C.dim, fontSize: Fs.xs, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: trailing!),
        ],
      ),
    );
    if (onTap == null) return row;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row),
    );
  }
}

class Pill extends StatefulWidget {
  const Pill({super.key, required this.label, this.icon, this.color, this.onTap, this.selected = false, this.glyph});

  final String label;
  final IconData? icon;
  final String? glyph;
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
    final plain = w.color == null && w.selected;
    final neutral = c.computeLuminance() > .7;
    final bg = plain ? C.picked : w.selected ? (neutral ? C.s7 : c.withValues(alpha: .14)) : (_h ? C.fillHot : C.fill);
    return TouchRoom(on: MediaQuery.sizeOf(context).width < 600, child: MouseRegion(
      cursor: w.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: Pressable(
        onTap: w.onTap,
        child: AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          padding: MediaQuery.sizeOf(context).width < 600 ? const EdgeInsets.symmetric(horizontal: Sp.md, vertical: 10) : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(R.pill),
            border: Border.all(color: plain ? C.picked : w.selected ? (neutral ? C.line : c.withValues(alpha: .3)) : C.lineSoft),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (w.glyph != null) ...[Glyph(w.glyph!, size: 14, color: plain ? C.text : w.selected ? (neutral ? C.text : C.ink(c)) : C.faint), const SizedBox(width: 6)] else if (w.icon != null) ...[Icon(w.icon, size: 14, color: plain ? C.text : w.selected ? (neutral ? C.text : C.ink(c)) : C.faint), const SizedBox(width: 6)],
              Flexible(
                child: Text(
                  w.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fs.sm,
                    fontWeight: plain ? FontWeight.w600 : FontWeight.w500,
                    color: plain ? C.text : w.selected ? (neutral ? C.text : tagInk(c, !C.light)) : C.text2,
                    height: 1.25,
                    leadingDistribution: TextLeadingDistribution.even,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}

const listColors = C.palette;

class ColorDots extends StatelessWidget {
  const ColorDots({super.key, required this.value, required this.onChanged, this.colors = listColors, this.size = 26, this.custom = true});

  final bool custom;
  final int value;
  final ValueChanged<int> onChanged;
  final List<int> colors;
  final double size;

  Widget _dot(int c, double size) => MouseRegion(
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
      );

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 600) {
      final list = identical(colors, listColors) ? [for (final c in colors) if (c != 0xFF98A2B3 && c != 0xFFA3A3A3) c] : colors;
      return LayoutBuilder(builder: (context, box) {
        final cells = <Widget Function(double)>[
          for (final c in list) (d) => _dot(c, d),
          if (custom) (d) => CustomColorDot(value: value, selected: !list.contains(value), onChanged: onChanged, size: d),
        ];
        final n = cells.length;
        final w = box.maxWidth.isFinite ? box.maxWidth : 320.0;
        const gap = 10.0;
        final fit = max(1, ((w + gap) / (36 + gap)).floor());
        final rows = (n / fit).ceil();
        final cols = (n / rows).ceil();
        final d = min(34.0, (w - (cols - 1) * gap) / cols - 6);
        return Column(mainAxisSize: MainAxisSize.min, children: [
          for (var r = 0; r < rows; r++) ...[
            if (r > 0) const SizedBox(height: gap),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var i = r * cols; i < (r + 1) * cols; i++) i < n ? cells[i](d) : SizedBox(width: d + 6, height: d + 6),
            ]),
          ],
        ]);
      });
    }
    return Wrap(
      spacing: Sp.sm,
      runSpacing: Sp.sm,
      children: [
        for (final c in colors) _dot(c, size),
        if (custom) CustomColorDot(value: value, selected: !colors.contains(value), onChanged: onChanged, size: size),
      ],
    );
  }
}

class EdgeFade extends StatefulWidget {
  const EdgeFade({super.key, required this.child, this.top = 36, this.bottom = 64, this.horizontal = false});
  final Widget child;
  final double top;
  final double bottom;
  final bool horizontal;

  @override
  State<EdgeFade> createState() => _EdgeFadeState();
}

class _EdgeFadeState extends State<EdgeFade> {
  double _a = 0, _z = 1;
  bool _phone = false;

  double get _top => _phone && !widget.horizontal && widget.top > 0 ? 84 : widget.top;

  bool _on(ScrollMetrics m) {
    if ((m.axis == Axis.horizontal) != widget.horizontal) return false;
    final a = _top <= 0 ? 0.0 : (m.extentBefore / _top).clamp(0.0, 1.0);
    final z = widget.bottom <= 0 ? 0.0 : (m.extentAfter / widget.bottom).clamp(0.0, 1.0);
    if ((a - _a).abs() > .01 || (z - _z).abs() > .01 || (a == 0) != (_a == 0) || (z == 0) != (_z == 0)) {
      _a = a;
      _z = z;
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() {});
        });
      } else {
        setState(() {});
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    _phone = MediaQuery.sizeOf(context).width < 600;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => n.depth == 0 && _on(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => n.depth == 0 && _on(n.metrics),
        child: LayoutBuilder(
          builder: (context, c) {
            final m = widget.horizontal ? c.maxWidth : c.maxHeight;
            final h = m.isFinite && m > 0 ? m : 800.0;
            final t = (_top * _a / h).clamp(0.0, .3);
            final b = (widget.bottom * _z / h).clamp(0.0, .4);
            const f = [0.0, .16, .36, .58, .8, 1.0];
            const k = [0.0, .17, .38, .62, .83, 1.0];
            return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => LinearGradient(
                begin: widget.horizontal ? Alignment.centerLeft : Alignment.topCenter,
                end: widget.horizontal ? Alignment.centerRight : Alignment.bottomCenter,
                colors: [
                  if (t > 0) Colors.transparent,
                  for (final a in k) Colors.black.withValues(alpha: t > 0 ? a : 1),
                  for (final a in k.reversed) Colors.black.withValues(alpha: b > 0 ? a : 1),
                  if (b > 0) Colors.transparent,
                ],
                stops: [
                  if (t > 0) 0,
                  for (final x in f) t > 0 ? 3 / h + t * x : t * x,
                  for (final x in f) b > 0 ? 1 - 3 / h - b + b * x : 1 - b + b * x,
                  if (b > 0) 1,
                ],
              ).createShader(r),
              child: widget.horizontal ? widget.child : Padding(padding: const EdgeInsets.only(top: 1), child: widget.child),
            );
          },
        ),
      ),
    );
  }
}

/// Minutos en texto corto: «45 min», «2 h», «1 h 30 min».
String studyTime(int min) {
  if (min <= 0) return '0 min';
  if (min < 60) return '$min min';
  final h = min ~/ 60, m = min % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Número que sube contando hasta su valor la primera vez que se pinta (y cuando cambia, desde el anterior).
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, required this.style, this.suffix = ''});
  final int value;
  final TextStyle style;
  final String suffix;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: AppState.instance.reduceMotion ? Duration.zero : Mo.slow * 3,
        curve: Mo.settle,
        builder: (_, v, _) => Text('${v.round()}$suffix', maxLines: 1, style: style),
      );
}

class StarMark extends StatelessWidget {
  const StarMark({super.key, required this.size, required this.color, this.rest, this.fill = 1});
  final double size;
  final Color color;

  final Color? rest;
  final double fill;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _StarPainter(color, rest ?? color, fill));
}

class _StarPainter extends CustomPainter {
  const _StarPainter(this.color, this.rest, this.fill);
  final Color color;
  final Color rest;
  final double fill;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide, c = Offset(size.width / 2, size.height / 2 + s * .04);
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = s * (i.isEven ? .44 : .215), a = -pi / 2 + i * pi / 5;
      final p = c + Offset(cos(a), sin(a)) * r;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    void star(Color c) {
      canvas.drawPath(
          path,
          Paint()
            ..color = c
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = s * .1);
      canvas.drawPath(path, Paint()..color = c);
    }

    if (fill < 1) star(rest);
    if (fill <= 0) return;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * fill, size.height));
    star(color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.color != color || old.rest != rest || old.fill != fill;
}
