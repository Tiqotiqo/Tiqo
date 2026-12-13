import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app/icons.dart';
import '../app/nav.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart' show isoWeek, toast;
import '../ui/glyph.dart';
import '../ui/mascot.dart' show Mascot, TiqoMood;
import 'm_kit.dart';

class HomeWidgets {
  HomeWidgets._();

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _kinds = {
    'today': ('TodayWidget', Size(340, 176)),
    'habits': ('HabitsWidget', Size(340, 104)),
    'week': ('WeekWidget', Size(340, 176)),
    'focus': ('FocusWidget', Size(168, 168)),
    'countdown': ('CountdownWidget', Size(168, 168)),
  };

  static Timer? _debounce;
  static bool _busy = false;
  static bool _again = false;
  static bool _dirty = true;
  static AppLifecycleListener? _life;

  static Future<void> init() async {
    if (!supported) return;
    AppState.instance.addListener(_mark);
    _life = AppLifecycleListener(onPause: () {
      if (_dirty) refresh();
    }, onHide: () {
      if (_dirty) refresh();
    });
    HomeWidget.widgetClicked.listen(_open);
    final first = await HomeWidget.initiallyLaunchedFromHomeWidget();
    _open(first);
    schedule();
  }

  static void _mark() => _dirty = true;

  static void dispose() => _life?.dispose();

  static void schedule() {
    if (!supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 4), refresh);
  }

  static void _open(Uri? uri) {
    if (uri == null || uri.scheme != 'tiqo') return;
    final nav = Nav.instance;
    switch (uri.host) {
      case 'today':
        nav.go(Dest.today);
      case 'add':
        nav.go(Dest.today);
        nav.requestQuickAdd();
      case 'habits':
        nav.go(Dest.habits);
      case 'calendar':
        nav.go(Dest.calendar);
      case 'focus':
        nav.go(Dest.focus);
      case 'countdowns':
        nav.go(Dest.countdowns);
    }
  }

  static Future<void> refresh() async {
    if (!supported) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    _dirty = false;
    try {
      final now = DateTime.now();
      final today = dateOnly(now);
      final days = [today, addDays(today, 1)];
      for (final e in _kinds.entries) {
        for (final d in days) {
          final w = _build(e.key, d, d == today ? now : d);
          if (w == null) continue;
          await HomeWidget.renderFlutterWidget(_Frame(size: e.value.$2, style: WStyle.of(e.key), child: w), key: 'w_${e.key}_${DateFormat('yyyyMMdd').format(d)}', logicalSize: e.value.$2, pixelRatio: 3);
        }
        await HomeWidget.updateWidget(androidName: e.value.$1);
      }
      try {
        for (final info in await HomeWidget.getInstalledWidgets()) {
          final id = info.androidWidgetId;
          final kind = _kindOfClass(info.androidClassName);
          if (id == null || kind == null) continue;
          await _renderId(id, kind, await styleOf(id, kind));
          await HomeWidget.updateWidget(androidName: _kinds[kind]!.$1);
        }
      } catch (e) {
        debugPrint('HomeWidgets: $e');
      }
      final midnight = DateTime(now.year, now.month, now.day + 1, 0, 1);
      for (final e in _kinds.values) {
        await HomeWidget.scheduleWidgetUpdates([midnight, midnight.add(const Duration(days: 1))], androidName: e.$1);
      }
    } catch (e, st) {
      debugPrint('HomeWidgets: $e $st');
    } finally {
      _busy = false;
      if (_again) {
        _again = false;
        schedule();
      }
    }
  }

  static const gallery = [
    ('today', 'Hoy', 'Tus tareas de hoy y un botón para apuntar.'),
    ('week', 'Semana', 'Los próximos 7 días de un vistazo.'),
    ('habits', 'Hábitos', 'Cómo vas con tus hábitos hoy.'),
    ('focus', 'Focus', 'Tu tiempo de concentración del día.'),
    ('countdown', 'Cuenta atrás', 'Los días que faltan para tu fecha.'),
  ];

  static Size sizeOf(String kind) => _kinds[kind]!.$2;

  static Widget preview(String kind, {WStyle? style}) {
    final now = DateTime.now();
    return _Frame(size: _kinds[kind]!.$2, style: style ?? WStyle.of(kind), child: _build(kind, dateOnly(now), now) ?? const SizedBox());
  }

  static Future<int?> configureId() async {
    if (!supported) return null;
    try {
      final raw = await HomeWidget.initiallyLaunchedFromHomeWidgetConfigure();
      return raw == null ? null : int.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<WStyle> styleOf(int id, String kind) async {
    try {
      final raw = await HomeWidget.getWidgetData<String>('style_$id');
      return raw == null ? WStyle.of(kind) : WStyle.parse(raw);
    } catch (_) {
      return WStyle.of(kind);
    }
  }

  static String? _kindOfClass(String? cls) {
    if (cls == null) return null;
    for (final e in _kinds.entries) {
      if (cls.endsWith('.${e.value.$1}') || cls == e.value.$1) return e.key;
    }
    return null;
  }

  static Future<String?> kindOf(int id) async {
    try {
      final all = await HomeWidget.getInstalledWidgets();
      for (final w in all) {
        if (w.androidWidgetId == id) return _kindOfClass(w.androidClassName);
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _renderId(int id, String kind, WStyle style) async {
    final now = DateTime.now();
    final today = dateOnly(now);
    for (final d in [today, addDays(today, 1)]) {
      final w = _build(kind, d, d == today ? now : d);
      if (w == null) continue;
      final size = _kinds[kind]!.$2;
      await HomeWidget.renderFlutterWidget(_Frame(size: size, style: style, child: w), key: 'w_${id}_${DateFormat('yyyyMMdd').format(d)}', logicalSize: size, pixelRatio: 3);
    }
  }

  static Future<void> saveStyle(int id, String kind, WStyle style) async {
    try {
      await HomeWidget.saveWidgetData<String>('style_$id', style.toString());
      await _renderId(id, kind, style);
      await HomeWidget.updateWidget(androidName: _kinds[kind]!.$1);
    } catch (e, st) {
      debugPrint('HomeWidgets: $e $st');
    }
  }

  static Future<bool> pin(String kind) async {
    if (!supported) return false;
    await refresh();
    final ok = await HomeWidget.isRequestPinWidgetSupported() ?? false;
    if (!ok) return false;
    await HomeWidget.requestPinWidget(androidName: _kinds[kind]!.$1);
    return true;
  }

  static Widget? _build(String kind, DateTime day, DateTime now) => switch (kind) {
        'today' => _TodayW(day: day, now: now),
        'habits' => _HabitsW(day: day, now: now),
        'week' => _WeekW(day: day, now: now),
        'focus' => _FocusW(day: day),
        'countdown' => _CountdownW(day: day),
        _ => null,
      };
}

TextStyle _t(double size, {FontWeight w = FontWeight.w600, Color c = C.text, double? ls, double h = 1.2}) =>
    TextStyle(fontFamily: appFont, fontSize: size, fontWeight: w, color: c, letterSpacing: ls, height: h, decoration: TextDecoration.none);

class _Frame extends StatelessWidget {
  const _Frame({required this.size, required this.child, this.style = WStyle.base});
  final Size size;
  final Widget child;
  final WStyle style;

  @override
  Widget build(BuildContext context) => MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.noScaling),
        child: SizedBox.fromSize(
          size: size,
          child: _StyleScope(style: style, child: DefaultTextStyle(style: _t(13), child: child)),
        ),
      );
}

class _RingP extends CustomPainter {
  const _RingP(this.v, this.color, this.w, [this.track = C.active]);
  final double v;
  final Color color;
  final double w;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(w / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = track);
    if (v <= 0) return;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v.clamp(0, 1), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = color);
  }

  @override
  bool shouldRepaint(_RingP o) => o.v != v || o.color != color;
}

String _hm(DateTime d) => AppState.instance.use24h ? DateFormat('H:mm').format(d) : DateFormat('h:mm a').format(d);

List<Task> _dayTasks(DateTime day) {
  final s = AppState.instance;
  return s.tasks.values.where((t) => t.deletedAt == null && !t.isNote && !t.template && t.due != null && dateOnly(t.due!) == day).toList()
    ..sort(s.compareFor(SortBy.smart));
}

const _ink = Color(0xFF17151F);
const _violet = Color(0xFF7B61FF);

class _Pal {
  const _Pal(this.name, this.bg, this.lip, {this.dark = true});
  final String name;
  final Color bg;
  final Color lip;
  final bool dark;
}

const _pals = <String, _Pal>{
  'uva': _Pal('Uva', Color(0xFF7B61FF), Color(0xFF5E45E0)),
  'lavanda': _Pal('Lavanda', Color(0xFFDCD5FB), Color(0xFFC3B8F3), dark: false),
  'medianoche': _Pal('Medianoche', Color(0xFF221D45), Color(0xFF15112E)),
  'grafito': _Pal('Grafito', Color(0xFF1C1C21), Color(0xFF111114)),
  'pizarra': _Pal('Pizarra', Color(0xFF2E3A48), Color(0xFF1F2833)),
  'oceano': _Pal('Océano', Color(0xFF1F5FA8), Color(0xFF174A84)),
  'bosque': _Pal('Bosque', Color(0xFF22634B), Color(0xFF194B39)),
  'ciruela': _Pal('Ciruela', Color(0xFF5E2E66), Color(0xFF47224D)),
  'salvia': _Pal('Salvia', Color(0xFFD4E2CF), Color(0xFFBCCFB5), dark: false),
  'arena': _Pal('Arena', Color(0xFFEFE8DC), Color(0xFFDDD3C3), dark: false),
  'rosa': _Pal('Rosa', Color(0xFFF6DCE6), Color(0xFFE8C4D2), dark: false),
  'nube': _Pal('Nube', C.text, Color(0xFFDEDDE5), dark: false),
};

class WStyle {
  const WStyle(this.bg, this.op);
  final String bg;
  final int op;

  static const base = WStyle('uva', 100);

  static WStyle of(String kind) => WStyle(const {'today': 'uva', 'week': 'oceano', 'habits': 'bosque', 'focus': 'medianoche', 'countdown': 'lavanda'}[kind] ?? 'uva', 100);

  static WStyle parse(String raw) {
    final p = raw.split(':');
    return WStyle(_pals.containsKey(p.first) ? p.first : 'uva', p.length > 1 ? (int.tryParse(p[1]) ?? 100).clamp(0, 100) : 100);
  }

  @override
  String toString() => '$bg:$op';
}

class _StyleScope extends InheritedWidget {
  const _StyleScope({required this.style, required super.child});
  final WStyle style;

  @override
  bool updateShouldNotify(_StyleScope o) => o.style.toString() != style.toString();
}

class _WT {
  _WT(WStyle s)
      : key = s.bg,
        pal = _pals[s.bg]!,
        op = s.op;
  final String key;
  final _Pal pal;
  final int op;

  bool get inv => op <= 35;
  bool get solid => op >= 100;
  bool get dark => inv || pal.dark;
  Color get bg => pal.bg.withValues(alpha: op / 100);
  Color get lip => pal.lip;
  Color get fg => dark ? Colors.white : _ink;
  Color get soft => dark ? const Color(0xC7FFFFFF) : const Color(0xA617151F);
  Color get faint => dark ? const Color(0x38FFFFFF) : const Color(0x2617151F);
  Color get card => inv ? const Color(0x59101016) : (dark ? const Color(0x1FFFFFFF) : const Color(0x0F17151F));
  Color get cardFg => fg;
  Color get cardSoft => soft;
  Color get cardLip => Colors.transparent;
  Color get accent => inv ? _ink : (const {'grafito', 'medianoche', 'pizarra', 'nube'}.contains(key) ? _violet : (pal.dark ? pal.bg : _ink));
  Color get glow => dark ? Colors.white : _violet;
  List<Shadow>? get shadows => inv ? const [Shadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 1))] : null;

  TextStyle t(double size, {FontWeight w = FontWeight.w800, Color? c, double h = 1.2, double? ls}) =>
      _t(size, w: w, c: c ?? fg, h: h, ls: ls).copyWith(shadows: shadows);
  TextStyle big(double size, {Color? c, double h = 1.05}) => t(size, w: FontWeight.w900, c: c, h: h, ls: -.8);
}

_WT _theme(BuildContext context) => _WT(context.dependOnInheritedWidgetOfExactType<_StyleScope>()?.style ?? WStyle.base);

int _seed(DateTime d) => d.year * 400 + d.month * 32 + d.day;

String _pick(List<String> xs, DateTime d) => xs[_seed(d) % xs.length];

class _Scene extends StatelessWidget {
  const _Scene({required this.w, required this.child, this.confetti = false});
  final _WT w;
  final Widget child;
  final bool confetti;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(28);
    final body = CustomPaint(painter: confetti ? const _Confetti() : null, child: child);
    if (w.inv) return body;
    return Container(
      decoration: BoxDecoration(borderRadius: r),
      child: ClipRRect(borderRadius: r, child: ColoredBox(color: w.bg, child: body)),
    );
  }
}

class _Confetti extends CustomPainter {
  const _Confetti();

  static void star(Canvas c, Offset o, double r, Paint p) {
    final k = r * .18;
    c.drawPath(
      Path()
        ..moveTo(o.dx, o.dy - r)
        ..quadraticBezierTo(o.dx + k, o.dy - k, o.dx + r, o.dy)
        ..quadraticBezierTo(o.dx + k, o.dy + k, o.dx, o.dy + r)
        ..quadraticBezierTo(o.dx - k, o.dy + k, o.dx - r, o.dy)
        ..quadraticBezierTo(o.dx - k, o.dy - k, o.dx, o.dy - r)
        ..close(),
      p,
    );
  }

  @override
  void paint(Canvas c, Size s) {
    const cs = [Color(0xFFFFD43B), Color(0xFFFF6FB5), Color(0xFF4CC9FF), Colors.white, Color(0xFF9B7BFF), Color(0xFF5BE38E)];
    final r = math.Random(11);
    for (var i = 0; i < 30; i++) {
      final o = Offset(r.nextDouble() * s.width, r.nextDouble() * s.height * .75);
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(r.nextDouble() * math.pi);
      final p = Paint()..color = cs[i % cs.length];
      switch (i % 3) {
        case 0:
          c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-3.5, -1.6, 7, 3.2), const Radius.circular(1.2)), p);
        case 1:
          c.drawCircle(Offset.zero, 2, p);
        default:
          star(c, Offset.zero, 3.2, p);
      }
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti o) => false;
}

Widget _at(_WT w, {double? left, double? right, double? top, double? bottom, required Widget child}) {
  double? f(double? v) => v == null ? null : (w.inv ? math.max(0, v) : v);
  return Positioned(left: f(left), right: f(right), top: f(top), bottom: f(bottom), child: child);
}

Widget _tiqo(_WT w, TiqoMood mood, double size, {bool flip = false}) => Mascot(mood: mood, size: size, tint: w.glow, flip: flip);

Widget _bar(_WT w, double v, {double h = 8}) => ClipRRect(
      borderRadius: BorderRadius.circular(h),
      child: SizedBox(
        height: h,
        child: Stack(children: [
          Positioned.fill(child: ColoredBox(color: w.faint)),
          FractionallySizedBox(
            widthFactor: v.clamp(0.0, 1.0),
            child: DecoratedBox(decoration: BoxDecoration(color: w.dark ? Colors.white : _ink, borderRadius: BorderRadius.circular(h))),
          ),
        ]),
      ),
    );

Widget _chunk(_WT w, {required Widget child, EdgeInsets pad = const EdgeInsets.fromLTRB(10, 7, 10, 7), double r = 16}) => Container(
      decoration: BoxDecoration(color: w.cardLip, borderRadius: BorderRadius.circular(r)),
      padding: EdgeInsets.only(bottom: w.inv ? 0 : 3),
      child: Container(
        padding: pad,
        decoration: BoxDecoration(color: w.card, borderRadius: BorderRadius.circular(r)),
        child: child,
      ),
    );

Widget _round(_WT w, IconData icon, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: w.dark ? Colors.white : _ink, shape: BoxShape.circle),
      child: Icon(icon, size: size * .5, color: w.dark ? (w.inv ? _ink : w.accent) : Colors.white),
    );

class _TodayW extends StatelessWidget {
  const _TodayW({required this.day, required this.now});
  final DateTime day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final all = _dayTasks(day);
    final open = all.where((t) => t.isOpen).toList()
      ..sort((a, b) {
        if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
        return a.hasTime ? a.due!.compareTo(b.due!) : 0;
      });
    final overdue = dateOnly(now) == day
        ? s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && t.deletedAt == null && t.due != null && dateOnly(t.due!).isBefore(day)).length
        : 0;
    final done = all.length - open.length;
    final shown = open.take(4).toList();
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Hoy', style: _t(20, w: FontWeight.w700, ls: -.5)),
          Text(toBeginningOfSentenceCase(DateFormat('EEE d MMM', 'es').format(day).replaceAll('.', '')), maxLines: 1, style: _t(11.5, w: FontWeight.w500, c: C.faint)),
          const Spacer(),
          _ring(
            58,
            all.isEmpty ? 0 : done / all.length,
            all.isNotEmpty && open.isEmpty ? M.green : C.text,
            5,
            all.isNotEmpty && open.isEmpty
                ? const MTick(size: 24, color: M.green)
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${open.length}', style: _t(19, w: FontWeight.w700, h: 1)),
                    Text(open.length == 1 ? 'queda' : 'quedan', style: _t(9.5, w: FontWeight.w600, c: C.faint, h: 1.1)),
                  ]),
          ),
        ]),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(overdue > 0 ? '$overdue vencidas' : (all.isEmpty ? '' : '$done de ${all.length} hechas'),
                  maxLines: 1, style: _t(11.5, w: FontWeight.w600, c: overdue > 0 ? M.red : C.faint)),
            ),
            Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(color: C.primary, shape: BoxShape.circle),
              child: const Icon(Ic.plus, size: 17, color: C.onPrimary),
            ),
          ]),
          const SizedBox(height: 6),
          if (shown.isEmpty)
            Expanded(
              child: Center(
                child: Text(all.isEmpty ? 'Día despejado' : 'Nada más por hoy', style: _t(13.5, w: FontWeight.w600, c: C.muted)),
              ),
            )
          else
            for (final t in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Container(
                    width: 15,
                    height: 15,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.priority == Priority.none ? C.dim : priorityColor(t.priority, C.dim), width: 1.8)),
                  ),
                  const SizedBox(width: 9),
                  Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13.5, w: FontWeight.w600, c: C.text2))),
                  if (t.hasTime) ...[const SizedBox(width: 6), Text(_hm(t.due!), style: _t(11.5, w: FontWeight.w600, c: C.faint))],
                ]),
              ),
          if (open.length > shown.length) Text('+${open.length - shown.length} más', style: _t(11.5, w: FontWeight.w600, c: C.dim)),
        ]),
      ),
    ]);
  }
}

class _HabitsW extends StatelessWidget {
  const _HabitsW({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final hs = s.habits.values.where((h) => !h.archived && h.scheduledOn(day)).toList()..sort((a, b) => a.order.compareTo(b.order));
    if (hs.isEmpty) {
      return Center(child: Text('Hoy no toca ningún hábito', style: _t(13.5, w: FontWeight.w600, c: C.muted)));
    }
    final shown = hs.take(5).toList();
    final doneN = hs.where((h) => h.doneOn(day)).length;
    return Row(children: [
      SizedBox(
        width: 62,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Hábitos', maxLines: 1, style: _t(13, w: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('$doneN/${hs.length}', style: _t(20, w: FontWeight.w700, ls: -.5, h: 1.1)),
        ]),
      ),
      for (final h in shown)
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            _ring(
              44,
              h.doneOn(day) ? 1 : (h.countOn(day) / math.max(1, h.goal)).clamp(0.0, 1.0),
              h.colorValue,
              4,
              h.doneOn(day)
                  ? MTick(size: 20, color: h.colorValue)
                  : (h.emoji.isNotEmpty ? Glyph(h.emoji, size: 18, color: h.colorValue) : Icon(Ic.flame, size: 18, color: h.colorValue)),
            ),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Ic.flame, size: 10, color: h.currentStreak(day) > 0 ? M.orange : C.ghost),
              const SizedBox(width: 2),
              Text('${h.currentStreak(day)}', style: _t(10.5, w: FontWeight.w700, c: C.faint)),
            ]),
          ]),
        ),
      if (hs.length > shown.length)
        SizedBox(width: 26, child: Center(child: Text('+${hs.length - shown.length}', style: _t(12, w: FontWeight.w700, c: C.faint)))),
    ]);
  }
}

class _WeekW extends StatelessWidget {
  const _WeekW({required this.day, required this.now});
  final DateTime day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final start = addDays(day, -((day.weekday - s.weekStart) % 7));
    final week = [for (var i = 0; i < 7; i++) addDays(start, i)];
    final next = <(DateTime, String, Color)>[];
    for (var i = 0; i < 7 && next.length < 3; i++) {
      final d = addDays(day, i);
      for (final e in s.eventsOn(d)) {
        if (!e.allDay && (d != dateOnly(now) || e.end.isAfter(now))) next.add((e.start, e.title, Color(e.color)));
      }
      for (final t in _dayTasks(d).where((t) => t.isOpen && t.hasTime)) {
        if (d != dateOnly(now) || t.due!.isAfter(now)) next.add((t.due!, t.title, s.colorOf(t)));
      }
    }
    next.sort((a, b) => a.$1.compareTo(b.$1));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text(toBeginningOfSentenceCase(DateFormat('MMMM', 'es').format(day)), style: _t(15, w: FontWeight.w700, ls: -.3)),
        const Spacer(),
        Text('Semana ${isoWeek(day)}', style: _t(11.5, w: FontWeight.w600, c: C.faint)),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        for (final d in week)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              padding: const EdgeInsets.symmetric(vertical: 5),
              decoration: BoxDecoration(color: d == day ? const Color(0x1AFFFFFF) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
              child: Column(children: [
                Text(DateFormat('EEEEE', 'es').format(d).toUpperCase(), style: _t(9.5, w: FontWeight.w600, c: d == day ? C.text2 : C.dim)),
                const SizedBox(height: 2),
                Text('${d.day}', style: _t(14, w: d == day ? FontWeight.w800 : FontWeight.w600, c: d == day ? C.text : C.muted)),
                const SizedBox(height: 3),
                Builder(builder: (_) {
                  final n = _dayTasks(d).where((t) => t.isOpen).length + s.eventsOn(d).length;
                  return Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < math.min(3, n); i++) Container(width: 3.5, height: 3.5, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: const BoxDecoration(color: C.faint, shape: BoxShape.circle)),
                    if (n == 0) const SizedBox(height: 3.5),
                  ]);
                }),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 8),
      if (next.isEmpty)
        Expanded(child: Center(child: Text('Nada con hora esta semana', style: _t(12.5, w: FontWeight.w600, c: C.faint))))
      else
        for (final (at, title, c) in next.take(2))
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Container(width: 3, height: 16, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 8),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.5, w: FontWeight.w600, c: C.text2))),
              Text(dateOnly(at) == day ? _hm(at) : '${DateFormat('EEE', 'es').format(at).replaceAll('.', '')} ${_hm(at)}', style: _t(11, w: FontWeight.w600, c: C.faint)),
            ]),
          ),
    ]);
  }
}

class _FocusW extends StatelessWidget {
  const _FocusW({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final min = s.focusMinutesOn(day);
    final goal = math.max(1, s.setting('focusGoal', 120));
    final v = min / goal;
    return Column(children: [
      Row(children: [
        Text('Enfoque', style: _t(13, w: FontWeight.w700)),
        const Spacer(),
        Icon(Ic.timer, size: 15, color: C.faint),
      ]),
      const Spacer(),
      _ring(
        84,
        v,
        v >= 1 ? M.green : C.text,
        6,
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(min >= 60 ? '${min ~/ 60}h ${min % 60}' : '$min', style: _t(20, w: FontWeight.w700, h: 1, ls: -.5)),
          Text(min >= 60 ? 'min' : 'min hoy', style: _t(9.5, w: FontWeight.w600, c: C.faint, h: 1.2)),
        ]),
      ),
      const Spacer(),
      Container(
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(13)),
        child: Text('Empezar', style: _t(12, w: FontWeight.w700, c: C.onPrimary)),
      ),
    ]);
  }
}

class _CountdownW extends StatelessWidget {
  const _CountdownW({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final list = s.countdowns.values.where((c) => !c.nextDate(day).isBefore(day)).toList()..sort((a, b) => a.nextDate(day).compareTo(b.nextDate(day)));
    if (list.isEmpty) {
      return Center(child: Text('Sin cuentas atrás', textAlign: TextAlign.center, style: _t(13, w: FontWeight.w600, c: C.muted)));
    }
    final c = list.first;
    final n = c.nextDate(day).difference(day).inDays;
    final col = Color(c.color);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Glyph(c.emoji, size: 18, color: col),
        const Spacer(),
        if (list.length > 1) Text('+${list.length - 1}', style: _t(11, w: FontWeight.w700, c: C.dim)),
      ]),
      const Spacer(),
      Text(n == 0 ? 'Hoy' : '$n', style: _t(n == 0 ? 34 : 44, w: FontWeight.w800, ls: -2, h: 1)),
      Text(n == 0 ? '¡Es el día!' : (n == 1 ? 'día' : 'días'), style: _t(12, w: FontWeight.w600, c: col)),
      const SizedBox(height: 6),
      Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _t(13, w: FontWeight.w600, c: C.text2, h: 1.25)),
    ]);
  }
}
