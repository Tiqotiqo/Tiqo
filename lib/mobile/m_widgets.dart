import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app/icons.dart';
import '../app/look.dart';
import '../app/nav.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart' show isoWeek, toast;
import '../ui/glyph.dart';
import '../ui/mascot.dart' show Mascot, TiqoMood;
import 'm_kit.dart';
import '../app/lang.dart';

class HomeWidgets {
  HomeWidgets._();

  static bool get supported => _android || onIphone;
  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get onIphone => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static const _group = 'group.app.inlitx.tiqo';

  static bool _has(String kind) => !onIphone || kind != 'habits';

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
    if (onIphone) {
      try {
        await HomeWidget.setAppGroupId(_group);
      } catch (e) {
        debugPrint('HomeWidgets: $e');
        return;
      }
    }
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
      for (final e in _kinds.entries.where((e) => _has(e.key))) {
        for (final d in days) {
          final w = _build(e.key, d, d == today ? now : d);
          if (w == null) continue;
          await HomeWidget.renderFlutterWidget(_Frame(size: e.value.$2, style: WStyle.of(e.key), child: w), key: 'w_${e.key}_${DateFormat('yyyyMMdd').format(d)}', logicalSize: e.value.$2, pixelRatio: 3);
        }
        await HomeWidget.updateWidget(androidName: e.value.$1, iOSName: e.value.$1);
      }
      if (!_android) return;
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
        await HomeWidget.scheduleWidgetUpdates([midnight, DateTime(now.year, now.month, now.day + 2, 0, 1)], androidName: e.$1);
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

  static List<(String, String, String)> get gallery => [for (final g in _gallery) if (_has(g.$1)) g];

  static final _gallery = [
    ('today', tr('Today', 'Hoy'), tr('Today\'s tasks and a button to add more.', 'Tus tareas de hoy y un botón para apuntar.')),
    ('week', tr('Week', 'Semana'), tr('The next 7 days at a glance.', 'Los próximos 7 días de un vistazo.')),
    ('habits', tr('Habits', 'Hábitos'), tr('How your habits are going today.', 'Cómo vas con tus hábitos hoy.')),
    ('focus', 'Focus', tr('Your focus time for the day.', 'Tu tiempo de concentración del día.')),
    ('countdown', tr('Countdown', 'Cuenta atrás'), tr('The days left until your date.', 'Los días que faltan para tu fecha.')),
  ];

  static Size sizeOf(String kind) => _kinds[kind]!.$2;

  static Widget preview(String kind, {WStyle? style}) {
    final now = DateTime.now();
    return _Frame(size: _kinds[kind]!.$2, style: (style ?? WStyle.of(kind)).on(C.light), child: _build(kind, dateOnly(now), now) ?? const SizedBox());
  }

  static Future<int?> configureId() async {
    if (!_android) return null;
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
      final key = 'w_${id}_${DateFormat('yyyyMMdd').format(d)}';
      final faces = style.faces(Look.mode);
      for (final (end, st) in faces) {
        await HomeWidget.renderFlutterWidget(_Frame(size: size, style: st, child: w), key: '$key$end', logicalSize: size, pixelRatio: 3);
      }
      if (faces.length == 1) await HomeWidget.saveWidgetData<String>('${key}_n', null);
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
    if (!_android) return false;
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

TextStyle _t(double size, {FontWeight w = FontWeight.w600, Color? c, double? ls, double h = 1.2}) =>
    TextStyle(fontFamily: appFont, fontSize: size, fontWeight: w, color: (c ?? C.text), letterSpacing: ls, height: h, decoration: TextDecoration.none);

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
  _RingP(this.v, this.color, this.w, [Color? track]) : track = track ?? C.active;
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

final _pals = <String, _Pal>{
  'auto': _Pal(tr('Light or dark', 'Claro u oscuro'), Color(0xFFFFFFFF), Color(0xFFE6E6EA), dark: false),
  'uva': _Pal(tr('Grape', 'Uva'), Color(0xFF7B61FF), Color(0xFF5E45E0)),
  'lavanda': _Pal(tr('Lavender', 'Lavanda'), Color(0xFFDCD5FB), Color(0xFFC3B8F3), dark: false),
  'medianoche': _Pal(tr('Midnight', 'Medianoche'), Color(0xFF221D45), Color(0xFF15112E)),
  'grafito': _Pal(tr('Graphite', 'Grafito'), Color(0xFF1C1C21), Color(0xFF111114)),
  'pizarra': _Pal(tr('Slate', 'Pizarra'), Color(0xFF2E3A48), Color(0xFF1F2833)),
  'oceano': _Pal(tr('Ocean', 'Océano'), Color(0xFF1F5FA8), Color(0xFF174A84)),
  'bosque': _Pal(tr('Forest', 'Bosque'), Color(0xFF22634B), Color(0xFF194B39)),
  'ciruela': _Pal(tr('Plum', 'Ciruela'), Color(0xFF5E2E66), Color(0xFF47224D)),
  'salvia': _Pal(tr('Sage', 'Salvia'), Color(0xFFD4E2CF), Color(0xFFBCCFB5), dark: false),
  'arena': _Pal(tr('Sand', 'Arena'), Color(0xFFEFE8DC), Color(0xFFDDD3C3), dark: false),
  'rosa': _Pal(tr('Pink', 'Rosa'), Color(0xFFF6DCE6), Color(0xFFE8C4D2), dark: false),
  'nube': _Pal(tr('Cloud', 'Nube'), Dk.text, Color(0xFFDEDDE5), dark: false),
};

class WStyle {
  const WStyle(this.bg, this.op);
  final String bg;
  final int op;

  static const base = WStyle('uva', 100);

  bool get auto => bg == 'auto';

  WStyle on(bool light) => auto ? WStyle(light ? 'papel' : 'grafito', op) : this;

  List<(String, WStyle)> faces(LookMode m) => !auto
      ? [('', this)]
      : switch (m) {
          LookMode.light => [('', on(true))],
          LookMode.dark => [('', on(false))],
          LookMode.system => [('', on(true)), ('_n', on(false))],
        };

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
        pal = s.bg == 'papel' ? _pals['auto']! : _pals[s.bg]!,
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
  Color get accent => inv ? _ink : (const {'grafito', 'medianoche', 'pizarra', 'nube', 'papel'}.contains(key) ? _violet : (pal.dark ? pal.bg : _ink));
  Color get glow => dark ? Colors.white : _violet;
  Color prio(Priority p) => switch (p) {
        Priority.high => dark ? Dk.red : Lt.red,
        Priority.medium => dark ? Dk.amber : Lt.amber,
        Priority.low => dark ? Dk.blue : Lt.blue,
        Priority.none => inv ? Colors.white70 : const Color(0xFFC2BFCE),
      };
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
    final isToday = dateOnly(now) == day;
    final late = isToday
        ? (s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && t.deletedAt == null && t.parentId == null && t.due != null && dateOnly(t.due!).isBefore(day)).toList()
          ..sort((a, b) => a.due!.compareTo(b.due!)))
        : <Task>[];
    final done = all.length - open.length;
    final allDone = all.isNotEmpty && open.isEmpty && late.isEmpty;
    final hour = isToday ? now.hour : 9;
    final TiqoMood mood;
    final String head;
    final String sub;
    if (allDone) {
      mood = TiqoMood.dance;
      head = _pick([tr('All done!', '¡Todo hecho!'), tr('Perfect day!', '¡Día redondo!'), tr('You nailed it!', '¡Lo has bordado!')], day);
      sub = tr('Tiqo is dancing for you', 'Tiqo está bailando por ti');
    } else if (late.isNotEmpty) {
      mood = TiqoMood.think;
      head = late.length == 1 ? tr('You missed one', 'Se te pasó una') : tr('You missed ${late.length}', 'Se te pasaron ${late.length}');
      sub = open.isEmpty ? tr('Nothing else today', 'Hoy no tienes más') : tr('And ${open.length == 1 ? '1 left' : '${open.length} left'} today', 'Y hoy ${open.length == 1 ? 'queda 1' : 'quedan ${open.length}'}');
    } else if (all.isEmpty) {
      mood = TiqoMood.sleep;
      head = tr('Clear day', 'Día despejado');
      sub = tr('Tap + to add something', 'Toca + para apuntar algo');
    } else if (hour >= 21) {
      mood = TiqoMood.look;
      head = open.length == 1 ? tr('1 left before bed', 'Queda 1 antes de dormir') : tr('${open.length} left and it\'s late', 'Quedan ${open.length} y es tarde');
      sub = tr('$done of ${all.length} done', '$done de ${all.length} hechas');
    } else if (done == 0) {
      mood = hour < 12 ? TiqoMood.stretch : TiqoMood.wave;
      head = hour < 12 ? tr('Good morning!', '¡Buenos días!') : _pick([tr('Let\'s go!', '¡Vamos a por ello!'), tr('Start with one!', '¡Empieza por una!')], day);
      sub = open.length == 1 ? tr('You have 1 task today', 'Tienes 1 tarea hoy') : tr('You have ${open.length} tasks today', 'Tienes ${open.length} tareas hoy');
    } else {
      mood = TiqoMood.happy;
      head = open.length == 1 ? tr('Only 1 left!', '¡Solo te queda 1!') : tr('${open.length} left!', '¡Te quedan ${open.length}!');
      sub = tr('$done of ${all.length} done', '$done de ${all.length} hechas');
    }
    final w = _theme(context);
    final queue = [...late, ...open];
    final shown = queue.take(2).toList();
    final more = queue.length - shown.length;
    return _Scene(
      w: w,
      confetti: allDone,
      child: Stack(children: [
        _at(w, right: -4, bottom: -22, child: _tiqo(w, mood, 146)),
        Positioned(right: 12, top: 12, child: _round(w, Ic.plus, 36)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 120, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : "EEEE, MMMM d", Lang.code).format(day)), maxLines: 1, overflow: TextOverflow.ellipsis, style: w.t(11.5, c: w.soft)),
            const SizedBox(height: 2),
            if (shown.isEmpty)
              Text(head, maxLines: 2, overflow: TextOverflow.ellipsis, style: w.big(22))
            else
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(head, maxLines: 1, style: w.big(22))),
            const SizedBox(height: 6),
            if (all.isNotEmpty && !allDone && late.isEmpty)
              Row(children: [
                Expanded(child: _bar(w, done / all.length)),
                const SizedBox(width: 8),
                Text('$done/${all.length}', style: w.t(12, w: FontWeight.w900)),
              ])
            else
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: w.t(12, c: w.soft)),
            const Spacer(),
            if (shown.isNotEmpty)
              _chunk(
                w,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final t in shown)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.5),
                      child: Row(children: [
                        Container(
                          width: 15,
                          height: 15,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: late.contains(t)
                                  ? (w.dark ? const Color(0xFFFFB3B0) : const Color(0xFFD93A40))
                                  : w.prio(t.priority),
                              width: 2.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: w.t(12.5, c: w.cardFg))),
                        const SizedBox(width: 6),
                        if (late.contains(t))
                          Text(
                            calDays(dateOnly(t.due!), day) == 1 ? tr('yesterday', 'ayer') : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!).replaceAll('.', ''),
                            style: w.t(11, w: FontWeight.w900, c: w.dark ? const Color(0xFFFFC9C6) : const Color(0xFFD93A40)),
                          )
                        else if (t.hasTime)
                          Text(_hm(t.due!), style: w.t(11, c: w.cardSoft)),
                      ]),
                    ),
                  if (more > 0)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(padding: const EdgeInsets.only(left: 23, top: 1), child: Text(tr('+$more more', '+$more más'), style: w.t(10.5, c: w.cardSoft))),
                    ),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _HabitsW extends StatelessWidget {
  const _HabitsW({required this.day, required this.now});
  final DateTime day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final hs = s.habits.values.where((h) => !h.archived && h.scheduledOn(day)).toList()..sort((a, b) => a.order.compareTo(b.order));
    final doneN = hs.where((h) => h.doneOn(day)).length;
    final streak = hs.isEmpty ? 0 : hs.map((h) => h.currentStreak(day)).reduce(math.max);
    final all = hs.isNotEmpty && doneN == hs.length;
    final late = dateOnly(now) == day && now.hour >= 18 && !all && streak > 0;
    final w = _theme(context);
    final mood = hs.isEmpty ? TiqoMood.sleep : (all ? TiqoMood.love : (late ? TiqoMood.think : (doneN == 0 ? TiqoMood.look : TiqoMood.happy)));
    final head = hs.isEmpty
        ? tr('Free today', 'Hoy libre')
        : all
        ? tr('Streak safe!', '¡Racha a salvo!')
        : late
        ? tr('Keep it alive!', '¡Que no se apague!')
        : streak > 0
        ? tr('$doneN of ${hs.length} today', '$doneN de ${hs.length} hoy')
        : tr('Start your streak!', '¡Empieza tu racha!');
    final shown = hs.take(3).toList();
    final ink = w.dark ? Colors.white : _ink;
    return _Scene(
      w: w,
      confetti: all,
      child: Stack(children: [
        _at(w, left: -8, bottom: -14, child: _tiqo(w, mood, 98)),
        Padding(
          padding: const EdgeInsets.fromLTRB(94, 10, 14, 10),
          child: Row(children: [
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Icon(Ic.flame, size: 24, color: w.dark ? Colors.white : const Color(0xFFFF7A00), shadows: w.shadows),
                  const SizedBox(width: 2),
                  Text('$streak', style: w.big(32, h: 1)),
                  const SizedBox(width: 4),
                  Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(streak == 1 ? tr('day', 'día') : tr('days', 'días'), style: w.t(12.5, w: FontWeight.w900, c: w.soft))),
                ])),
                const SizedBox(height: 3),
                Text(head, maxLines: 1, overflow: TextOverflow.ellipsis, style: w.t(12, w: FontWeight.w900)),
              ]),
            ),
            for (final h in shown)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Builder(builder: (_) {
                  final ok = h.doneOn(day);
                  final v = ok ? 1.0 : (h.countOn(day) / math.max(1, h.goal)).clamp(0.0, 1.0);
                  return SizedBox.square(
                    dimension: 38,
                    child: CustomPaint(
                      painter: _RingP(v, ink, 3.4, w.faint),
                      child: Center(
                        child: Container(
                          width: 27,
                          height: 27,
                          decoration: BoxDecoration(color: ok ? ink : Colors.transparent, shape: BoxShape.circle),
                          child: Center(
                            child: ok
                                ? Icon(Ic.check, size: 16, color: w.inv ? _ink : w.pal.bg)
                                : (h.emoji.isNotEmpty ? Glyph(h.emoji, size: 16, color: ink) : Icon(Ic.flame, size: 16, color: ink)),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
          ]),
        ),
      ]),
    );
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
    final load = [for (final d in week) _dayTasks(d).where((t) => t.isOpen).length + s.eventsOn(d).length];
    final w = _theme(context);
    final ink = w.dark ? Colors.white : _ink;
    return _Scene(
      w: w,
      child: Stack(children: [
        _at(w, right: 4, top: -6, child: _tiqo(w, next.isEmpty ? TiqoMood.sleep : TiqoMood.look, 46)),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(day)), style: w.big(20)),
              const SizedBox(width: 6),
              Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(tr('week ${isoWeek(day)}', 'semana ${isoWeek(day)}'), style: w.t(11, c: w.soft))),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(builder: (_) {
                    final on = week[i] == day;
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: on ? (w.dark ? Colors.white : _ink) : w.card,
                        borderRadius: BorderRadius.circular(13),
                                              ),
                      child: Column(children: [
                        Text(DateFormat('EEEEE', Lang.code).format(week[i]).toUpperCase(), style: on ? _t(9.5, w: FontWeight.w900, c: w.dark ? w.accent : Colors.white70) : w.t(9.5, w: FontWeight.w900, c: w.soft)),
                        Text('${week[i].day}', style: on ? _t(15.5, w: FontWeight.w900, c: w.dark ? _ink : Colors.white, h: 1.15) : w.t(15.5, w: FontWeight.w900, c: ink, h: 1.15)),
                        const SizedBox(height: 3),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          for (var k = 0; k < math.min(3, load[i]); k++)
                            Container(width: 4, height: 4, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: on ? (w.dark ? w.accent : Colors.white) : ink, shape: BoxShape.circle)),
                          if (load[i] == 0) const SizedBox(height: 4),
                        ]),
                      ]),
                    );
                  }),
                ),
            ]),
            const Spacer(),
            _chunk(
              w,
              r: 14,
              child: next.isEmpty
                  ? Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(tr('Nothing scheduled this week', 'Nada con hora esta semana'), style: w.t(12, c: w.cardSoft)))
                  : Column(children: [
                      for (final (at, title, c) in next.take(2))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(children: [
                            Container(width: 4, height: 15, decoration: BoxDecoration(color: HSVColor.fromColor(c).saturation < .15 ? w.cardSoft : c, borderRadius: BorderRadius.circular(2))),
                            const SizedBox(width: 8),
                            Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: w.t(12.5, c: w.cardFg))),
                            const SizedBox(width: 6),
                            Text(dateOnly(at) == day ? _hm(at) : '${DateFormat('EEE', Lang.code).format(at).replaceAll('.', '')} ${_hm(at)}', style: w.t(11, c: w.cardSoft)),
                          ]),
                        ),
                    ]),
            ),
          ]),
        ),
      ]),
    );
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
    final met = v >= 1;
    final w = _theme(context);
    return _Scene(
      w: w,
      confetti: met,
      child: Stack(children: [
        _at(w, left: -4, bottom: -16, child: _tiqo(w, met ? TiqoMood.dance : (min > 0 ? TiqoMood.focus : TiqoMood.stretch), 112)),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Focus', style: w.t(11.5, c: w.soft)),
            Text(min >= 60 ? '${min ~/ 60} h ${min % 60}' : '$min min', style: w.big(27)),
            const SizedBox(height: 6),
            SizedBox(width: 96, child: _bar(w, v, h: 7)),
            const SizedBox(height: 4),
            Text(met ? tr('Goal reached!', '¡Meta cumplida!') : tr('Goal: ${goal >= 60 ? '${goal ~/ 60} h' : '$goal min'}', 'Meta: ${goal >= 60 ? '${goal ~/ 60} h' : '$goal min'}'), style: w.t(10.5, c: w.soft)),
            const Spacer(),
            Align(alignment: Alignment.bottomRight, child: _round(w, Ic.play, 42)),
          ]),
        ),
      ]),
    );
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
      final w = _theme(context);
      return _Scene(
        w: w,
        child: Stack(children: [
          _at(w, right: -10, bottom: -18, child: _tiqo(w, TiqoMood.sleep, 106)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('No dates', 'Sin fechas'), style: w.big(20)),
              const SizedBox(height: 3),
              SizedBox(width: 96, child: Text(tr('Add a trip or a birthday', 'Apunta un viaje o un cumple'), style: w.t(11.5, c: w.soft))),
            ]),
          ),
        ]),
      );
    }
    final c = list.first;
    final n = c.nextDate(day).difference(day).inDays;
    final w = _theme(context);
    return _Scene(
      w: w,
      confetti: n == 0,
      child: Stack(children: [
        _at(w, right: -16, bottom: -16, child: _tiqo(w, n == 0 ? TiqoMood.dance : (n <= 7 ? TiqoMood.happy : TiqoMood.look), 98, flip: true)),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Glyph(c.emoji, size: 17, color: w.fg),
              const Spacer(),
              if (list.length > 1) Text('+${list.length - 1}', style: w.t(11, w: FontWeight.w900, c: w.soft)),
            ]),
            const SizedBox(height: 4),
            Text(n == 0 ? tr('Today!', '¡Hoy!') : '$n', style: w.big(n == 0 ? 34 : (n > 99 ? 40 : 50), h: 1)),
            Text(n == 0 ? tr('It\'s the day', 'Es el día') : (n == 1 ? tr('day', 'día') : tr('days', 'días')), style: w.t(13, w: FontWeight.w900, c: w.soft)),
            const Spacer(),
            SizedBox(width: 84, child: Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: w.t(13, w: FontWeight.w900, h: 1.15))),
          ]),
        ),
      ]),
    );
  }
}

class WidgetGallery extends StatelessWidget {
  const WidgetGallery({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (kind, name, about) in HomeWidgets.gallery) ...[
        _GalleryItem(kind: kind, name: name, about: about),
        const SizedBox(height: 24),
      ],
      Text(HomeWidgets.onIphone ? tr('To add one, long-press your home screen, tap Edit and look for Tiqotiqo.', 'Para añadir uno, mantén pulsada la pantalla de inicio, toca Editar y busca Tiqotiqo.') : tr('When you add it you pick the color and opacity. To change it later, long-press the widget.', 'Al añadirlo eliges el color y la opacidad. Para cambiarlo luego, mantén pulsado el widget.'), style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.35)),
    ]);
  }
}

class _GalleryItem extends StatelessWidget {
  const _GalleryItem({required this.kind, required this.name, required this.about});
  final String kind;
  final String name;
  final String about;

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final size = HomeWidgets.sizeOf(kind);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, c) {
        final scale = math.min(1.0, c.maxWidth / size.width);
        return Align(
          alignment: size.width < 200 ? Alignment.centerLeft : Alignment.center,
          child: IgnorePointer(child: SizedBox(width: size.width * scale, height: size.height * scale, child: FittedBox(child: HomeWidgets.preview(kind)))),
        );
      }),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
            const SizedBox(height: 2),
            Text(about, style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.35)),
          ]),
        ),
        if (!HomeWidgets.onIphone) const SizedBox(width: 12),
        if (!HomeWidgets.onIphone) MPress(
          radius: 999,
          onTap: () async {
            final ok = await HomeWidgets.pin(kind);
            if (context.mounted) toast(context, ok ? tr('Choose where to put it', 'Elige dónde ponerlo') : tr('Long-press your home screen › Widgets › Tiqotiqo', 'Mantén pulsado el inicio › Widgets › Tiqotiqo'));
          },
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(999)),
            child: Text(tr('Add', 'Añadir'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: M.bg)),
          ),
        ),
      ]),
    ]);
  }
}

class WidgetSetupApp extends StatelessWidget {
  const WidgetSetupApp({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    Look.instance.start();
    return MaterialApp(
      title: 'Tiqotiqo',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(C.light ? Brightness.light : Brightness.dark, s.accent, s.style),
      home: _SetupPage(id: id),
    );
  }
}

class _SetupPage extends StatefulWidget {
  const _SetupPage({required this.id});
  final int id;

  @override
  State<_SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<_SetupPage> {
  String? _kind;
  WStyle _style = WStyle.base;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    () async {
      final k = await HomeWidgets.kindOf(widget.id);
      final st = await HomeWidgets.styleOf(widget.id, k ?? 'today');
      if (mounted) {
        setState(() {
          _style = st;
          _kind = k ?? 'today';
        });
      }
    }();
  }

  Future<void> _done() async {
    final k = _kind;
    if (k == null || _saving) return;
    setState(() => _saving = true);
    await HomeWidgets.saveStyle(widget.id, k, _style);
    await HomeWidget.finishHomeWidgetConfigure();
  }

  @override
  Widget build(BuildContext context) {
    final k = _kind;
    final name = HomeWidgets.gallery.where((g) => g.$1 == k).firstOrNull?.$2 ?? '';
    return Scaffold(
      backgroundColor: M.bg,
      body: SafeArea(
        child: k == null
            ? const SizedBox()
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('Your widget', 'Tu widget'), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.6)),
                    const SizedBox(height: 2),
                    Text(name, style: TextStyle(fontSize: Fs.base, color: C.faint)),
                  ]),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    height: 260,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2F3E63), Color(0xFF5B4A7A), Color(0xFFB0857A)]),
                    ),
                    padding: const EdgeInsets.all(18),
                    alignment: Alignment.center,
                    child: FittedBox(child: HomeWidgets.preview(k, style: _style)),
                  ),
                ),
                Expanded(
                  child: ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 16), children: [
                    Row(children: [
                      Text(tr('Background', 'Fondo'), style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
                      const Spacer(),
                      Text(_pals[_style.bg]!.name, style: TextStyle(fontSize: Fs.md, color: C.faint)),
                    ]),
                    const SizedBox(height: 12),
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      for (final e in _pals.entries)
                        Semantics(label: e.value.name, selected: e.key == _style.bg, child: MPress(
                          radius: 999,
                          onTap: () => setState(() => _style = WStyle(e.key, _style.op)),
                          child: Container(
                            width: 46,
                            height: 46,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: e.key == _style.bg ? C.text : Colors.transparent, width: 2)),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: e.key == 'auto' ? null : e.value.bg,
                                gradient: e.key != 'auto' ? null : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [e.value.bg, e.value.bg, _pals['grafito']!.bg, _pals['grafito']!.bg], stops: const [0, .5, .5, 1]),
                                border: Border.all(color: C.line),
                              ),
                            ),
                          ),
                        )),
                    ]),
                    const SizedBox(height: 26),
                    Row(children: [
                      Text(tr('Opacity', 'Opacidad'), style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
                      const Spacer(),
                      Text(_style.op <= 35 ? tr('No background', 'Sin fondo') : '${_style.op} %', style: TextStyle(fontSize: Fs.md, color: C.faint)),
                    ]),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 6,
                        activeTrackColor: C.text,
                        inactiveTrackColor: M.track,
                        thumbColor: C.text,
                        overlayColor: C.active,
                        showValueIndicator: ShowValueIndicator.never,
                      ),
                      child: Slider(value: _style.op.toDouble(), min: 0, max: 100, onChanged: (v) => setState(() => _style = WStyle(_style.bg, (v / 5).round() * 5))),
                    ),
                    Text(tr('Below 35% the background disappears and the text gets a shadow so it\'s readable over your wallpaper.', 'Por debajo del 35 % el fondo desaparece y el texto lleva sombra para leerse sobre tu fondo de pantalla.'), style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.35)),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: MPress(
                    radius: 999,
                    onTap: _done,
                    child: Container(
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(999)),
                      child: Text(_saving ? tr('Saving…', 'Guardando…') : tr('Done', 'Listo'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: M.bg)),
                    ),
                  ),
                ),
              ]),
      ),
    );
  }
}
