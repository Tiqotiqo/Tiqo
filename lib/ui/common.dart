import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../app/theme.dart';

export '../app/tokens.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../app/icons.dart';
import '../app/island.dart';

const weekdayShort = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
const weekdayNames = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

String fmtTime(DateTime d) => AppState.instance.use24h ? DateFormat('HH:mm').format(d) : DateFormat('h:mm a', 'es').format(d);

int isoWeek(DateTime d) {
  final thursday = d.add(Duration(days: 4 - d.weekday));
  final first = DateTime(thursday.year, 1, 1);
  return (thursday.difference(first).inDays ~/ 7) + 1;
}

String fmtDue(Task t, DateTime now) {
  final d = t.due!;
  final today = dateOnly(now);
  final day = dateOnly(d);
  final diff = day.difference(today).inDays;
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

void haptic([bool strong = false]) {
  if (strong) {
    HapticFeedback.mediumImpact();
  } else {
    HapticFeedback.selectionClick();
  }
}

void toast(BuildContext context, String text, {bool undo = false}) {
  if (IslandBus.instance.attached) {
    IslandBus.instance.flash(text, undo: undo, icon: undo ? IcF.rotateCcw : null);
    return;
  }
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    width: 380,
    padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.sm, Sp.sm),
    content: SizedBox(
      height: 30,
      child: Row(children: [
        Icon(undo ? Ic.rotateCcw : Ic.circleCheck, size: 15, color: C.muted),
        const SizedBox(width: Sp.sm + 2),
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
    ),
    duration: const Duration(seconds: 4),
    action: undo ? SnackBarAction(label: 'Deshacer', onPressed: () => AppState.instance.undo()) : null,
  ));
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
