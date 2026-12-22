import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../app/lang.dart';
import '../../app/theme.dart' show accentStrength, defaultAccent, strengthen;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../kit.dart';

/// El color de «hoy» en toda la app: coral, o el acento si has elegido uno.
Color get todayColor {
  final a = AppState.instance.accent;
  return a.toARGB32() == defaultAccent ? C.red : strengthen(a, accentStrength);
}

/// Lo que se escribe encima de ese color.
Color get todayInk => todayColor.computeLuminance() > .2 ? C.onPrimary : C.text;

/// Lo que lleva un día: un color por cosa pendiente, o cerrado si ya está todo hecho.
class DayLoad {
  final List<Color> open = [];
  int done = 0;

  bool get closed => open.isEmpty && done > 0;

  static Map<DateTime, DayLoad> all(AppState s) {
    final out = <DateTime, DayLoad>{};
    for (final t in s.tasks.values) {
      if (t.deletedAt != null || t.isNote || t.template || t.due == null) continue;
      final l = out.putIfAbsent(dateOnly(t.due!), DayLoad.new);
      if (t.isOpen) {
        l.open.add(s.listOf(t)?.colorValue ?? C.muted);
      } else {
        l.done++;
      }
    }
    // Primero un punto de cada color: tres tareas de la misma lista no tapan las demás.
    for (final l in out.values) {
      final seen = <Color>{};
      final first = [for (final c in l.open) if (seen.add(c)) c];
      final rest = [...l.open];
      for (final c in first) {
        rest.remove(c);
      }
      l.open
        ..clear()
        ..addAll(first)
        ..addAll(rest);
    }
    return out;
  }
}

/// Hasta tres puntos con el color de su lista; cuando el día queda cerrado se unen en un trazo verde.
class DayMarks extends StatelessWidget {
  const DayMarks(this.load, {super.key, this.dim = false, this.size = 4});
  final DayLoad? load;
  final bool dim;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l = load;
    final n = l == null ? 0 : math.min(3, l.open.length);
    final closed = l?.closed ?? false;
    return AnimatedOpacity(
      duration: Mo.fast,
      opacity: dim ? .45 : 1,
      child: SizedBox(
        height: size,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (closed)
            Container(width: size * 3, height: size - 1, decoration: BoxDecoration(color: C.green, borderRadius: BorderRadius.circular(R.pill)))
          else
            for (var i = 0; i < n; i++) Container(width: size, height: size, margin: EdgeInsets.only(left: i == 0 ? 0 : size * .6), decoration: BoxDecoration(color: l!.open[i], shape: BoxShape.circle)),
        ]),
      ),
    );
  }
}

/// La tira de días: semanas que se deslizan y un disco que viaja con muelle hasta el día elegido.
/// Hoy es siempre coral, elegido o no; cualquier otro día elegido va en claro.
class DayStrip extends StatefulWidget {
  const DayStrip({super.key, required this.day, required this.today, required this.load, required this.onPick, this.weeks = 1, this.disc = 28, this.onDrop, this.roomy = false});
  final DateTime day, today;
  final Map<DateTime, DayLoad> load;
  final ValueChanged<DateTime> onPick;
  final int weeks;
  final double disc;

  /// Soltar una tarea encima de un día (escritorio).
  final void Function(String id, DateTime day)? onDrop;

  /// Con sitio: el día de la semana en tres letras y todo un punto más grande.
  final bool roomy;

  /// Alto de la tira con ese disco.
  static double height(double disc) => 13 + 3 + disc + 4 + 4;

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> with TickerProviderStateMixin {
  static const _mid = 500;
  static final _lead = SpringDescription.withDampingRatio(mass: 1, stiffness: 560, ratio: .8);
  static final _trail = SpringDescription.withDampingRatio(mass: 1, stiffness: 260, ratio: .84);

  int get _n => 7 * widget.weeks;
  late final int _ws = AppState.instance.weekStart;
  late final DateTime _base = addDays(widget.today, -((widget.today.weekday - _ws) % 7));
  late PageController _page = PageController(initialPage: _mid + (_idx(widget.day) / _n).floor());
  late final _from = AnimationController.unbounded(vsync: this, value: _idx(widget.day).toDouble());
  late final _to = AnimationController.unbounded(vsync: this, value: _idx(widget.day).toDouble());
  bool _auto = false;
  DateTime? _over;

  int _idx(DateTime d) => calDays(_base, d);

  @override
  void didUpdateWidget(DayStrip old) {
    super.didUpdateWidget(old);
    if (old.weeks != widget.weeks) {
      _page.dispose();
      _page = PageController(initialPage: _mid + (_idx(widget.day) / _n).floor());
    }
    if (old.day == widget.day) return;
    final i = _idx(widget.day).toDouble();
    if (reduceMotion) {
      _from.value = _to.value = i;
    } else {
      final right = i > (_from.value + _to.value) / 2;
      _from.animateWith(SpringSimulation(right ? _trail : _lead, _from.value, i, _from.velocity));
      _to.animateWith(SpringSimulation(right ? _lead : _trail, _to.value, i, _to.velocity));
    }
    final want = _mid + (i / _n).floor();
    if (_page.hasClients && want != (_page.page ?? _mid).round()) {
      if (reduceMotion || (want - (_page.page ?? _mid)).abs() > 3) {
        _auto = true;
        _page.jumpToPage(want);
        _auto = false;
        _from.value = _to.value = i;
      } else {
        _auto = true;
        _page.animateToPage(want, duration: Mo.panel, curve: Mo.enter).whenComplete(() => _auto = false);
      }
    }
  }

  @override
  void dispose() {
    _page.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _turned(int p) {
    if (_auto) return;
    HapticFeedback.selectionClick();
    widget.onPick(addDays(_base, (p - _mid) * _n + _idx(widget.day) % _n));
  }

  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || !_page.hasClients) return;
    final d = e.scrollDelta.dy.abs() > e.scrollDelta.dx.abs() ? e.scrollDelta.dy : e.scrollDelta.dx;
    if (d.abs() < 2) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) {
      if (_page.position.isScrollingNotifier.value) return;
      _page.animateToPage((_page.page ?? _mid).round() + (d > 0 ? 1 : -1), duration: Mo.panel, curve: Mo.enter);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.disc;
    return SizedBox(
      height: DayStrip.height(d),
      child: LayoutBuilder(builder: (context, c) {
        final pitch = c.maxWidth / _n;
        return Listener(
          onPointerSignal: _wheel,
          child: Stack(children: [
            Positioned.fill(
              child: ClipRect(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_page, _from, _to]),
                  builder: (_, _) {
                    final at = _page.hasClients && _page.position.haveDimensions ? _page.page! : _mid + (_idx(widget.day) / _n).floor().toDouble();
                    return CustomPaint(painter: _Disc(_from.value - (at - _mid) * _n, _to.value - (at - _mid) * _n, pitch, d, _idx(widget.today) - (at - _mid) * _n));
                  },
                ),
              ),
            ),
            PageView.builder(
              controller: _page,
              onPageChanged: _turned,
              itemBuilder: (_, p) => AnimatedBuilder(
                animation: Listenable.merge([_from, _to]),
                builder: (_, _) {
                  final l = math.min(_from.value, _to.value), r = math.max(_from.value, _to.value);
                  // Cuánto tapa el disco cada número, también estirado.
                  double lit(int i) => math.min(i - l + 1, r - i + 1).clamp(0.0, 1.0);
                  return Row(children: [
                    for (var i = 0; i < _n; i++) Expanded(child: _cell((p - _mid) * _n + i, lit((p - _mid) * _n + i))),
                  ]);
                },
              ),
            ),
          ]),
        );
      }),
    );
  }

  Widget _cell(int i, double lit) {
    final d = addDays(_base, i);
    final isToday = d == widget.today, on = d == widget.day;
    final past = d.isBefore(widget.today);
    final name = widget.roomy ? toBeginningOfSentenceCase(DateFormat('E', Lang.code).format(d).replaceAll('.', '')) : DateFormat('EEEEE', Lang.code).format(d).toUpperCase();
    final rest = isToday ? todayColor : (past ? C.faint : C.text2);
    final ink = Color.lerp(rest, isToday ? todayInk : C.onPrimary, lit > .99 ? 1 : lit)!;
    final cell = Column(children: [
      SizedBox(
        height: 13,
        child: Text(name, maxLines: 1, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: widget.roomy ? Fs.xxs : Fs.micro, height: 1.2, fontWeight: FontWeight.w600, color: isToday ? todayColor : (on ? C.text : C.dim))),
      ),
      const SizedBox(height: 3),
      Container(
        width: widget.disc,
        height: widget.disc,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: _over == d ? Border.all(color: C.text, width: 1.5) : null),
        child: Text('${d.day}',
            textScaler: TextScaler.noScaling,
            style: TextStyle(fontSize: widget.roomy ? Fs.lg : Fs.base, height: 1, fontWeight: isToday || on ? FontWeight.w700 : FontWeight.w600, letterSpacing: -.2, color: ink, fontFeatures: const [FontFeature.tabularFigures()])),
      ),
      const SizedBox(height: 4),
      DayMarks(widget.load[d], dim: past && !on),
    ]);
    final body = Semantics(
      button: true,
      selected: on,
      label: DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(d),
      excludeSemantics: true,
      child: widget.roomy ? Hover(onTap: () => widget.onPick(d), r: R.md, hoverColor: on ? Colors.transparent : C.hover, builder: (_) => Center(child: cell)) : Pressable(onTap: () => widget.onPick(d), child: ColoredBox(color: Colors.transparent, child: Center(child: cell))),
    );
    final drop = widget.onDrop;
    if (drop == null) return body;
    return DragTarget<String>(
      onWillAcceptWithDetails: (_) {
        setState(() => _over = d);
        return true;
      },
      onLeave: (_) => setState(() => _over = null),
      onAcceptWithDetails: (det) {
        setState(() => _over = null);
        drop(det.data, d);
      },
      builder: (_, _, _) => body,
    );
  }
}

class _Disc extends CustomPainter {
  _Disc(this.a, this.b, this.pitch, this.d, this.today);
  final double a, b, pitch, d, today;

  @override
  void paint(Canvas canvas, Size size) {
    final l = math.min(a, b), r = math.max(a, b);
    final stretch = (r - l) * pitch;
    final near = (1 - ((a + b) / 2 - today).abs()).clamp(0.0, 1.0);
    final color = Color.lerp(C.primary, todayColor, near)!;
    // Al estirarse adelgaza un poco, como una gota.
    final h = d * (1 - (stretch / size.width).clamp(0.0, .16));
    final cx = ((l + r) / 2 + .5) * pitch, cy = 16 + d / 2;
    final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, cy), width: d + stretch, height: h), Radius.circular(h / 2));
    canvas.drawRRect(rr, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Disc o) => o.a != a || o.b != b || o.pitch != pitch || o.today != today || o.d != d;
}
