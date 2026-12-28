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
import '../ui/common.dart' show isoWeek, studyTime, toast;
import '../ui/countdowns/countdowns_view.dart' show CountCover;
import '../ui/focus/dot_matrix.dart';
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


  static const _kinds = {
    'today': ('TodayWidget', Size(340, 176)),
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
          await HomeWidget.renderFlutterWidget(_Frame(size: e.value.$2, style: WStyle.of(e.key).on(C.light), child: w), key: 'w_${e.key}_${DateFormat('yyyyMMdd').format(d)}', logicalSize: e.value.$2, pixelRatio: 3);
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

  static List<(String, String, String)> get gallery => _gallery;

  static final _gallery = [
    ('today', tr('Today', 'Hoy'), tr('Today\'s tasks and a button to add more.', 'Tus tareas de hoy y un botón para apuntar.')),
    ('week', tr('Week', 'Semana'), tr('Your week and what comes next.', 'Tu semana y lo que viene.')),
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

String _hm(DateTime d) => AppState.instance.use24h ? DateFormat('H:mm').format(d) : DateFormat('h:mm a').format(d);

List<Task> _dayTasks(DateTime day) {
  final s = AppState.instance;
  return s.tasks.values.where((t) => t.deletedAt == null && !t.isNote && !t.template && t.due != null && dateOnly(t.due!) == day).toList()
    ..sort(s.compareFor(SortBy.smart));
}

const _ink = Lt.text;

class _Pal {
  const _Pal(this.name, this.bg, {this.dark = true});
  final String name;
  final Color bg;
  final bool dark;
}

final _pals = <String, _Pal>{
  'auto': _Pal(tr('Light or dark', 'Claro u oscuro'), Lt.s2, dark: false),
  'grafito': _Pal(tr('Black', 'Negro'), Dk.s1),
  'nube': _Pal(tr('White', 'Blanco'), Lt.s2, dark: false),
  'arena': _Pal(tr('Sand', 'Arena'), Color(0xFFEAE3D6), dark: false),
  'salvia': _Pal(tr('Sage', 'Salvia'), Color(0xFFCFDBC9), dark: false),
  'rosa': _Pal(tr('Pink', 'Rosa'), Color(0xFFEBD3D6), dark: false),
  'lavanda': _Pal(tr('Lavender', 'Lavanda'), Color(0xFFD6D3E6), dark: false),
  'pizarra': _Pal(tr('Slate', 'Pizarra'), Color(0xFF2B343E)),
  'oceano': _Pal(tr('Ocean', 'Océano'), Color(0xFF26486B)),
  'medianoche': _Pal(tr('Midnight', 'Medianoche'), Color(0xFF1B2138)),
  'bosque': _Pal(tr('Forest', 'Bosque'), Color(0xFF264A3C)),
  'ciruela': _Pal(tr('Plum', 'Ciruela'), Color(0xFF4A2F4C)),
  'uva': _Pal(tr('Grape', 'Uva'), Color(0xFF4B4272)),
};

class WStyle {
  const WStyle(this.bg, this.op);
  final String bg;
  final int op;

  static const base = WStyle('auto', 100);

  bool get auto => bg == 'auto';

  WStyle on(bool light) => auto ? WStyle(light ? 'papel' : 'grafito', op) : this;

  List<(String, WStyle)> faces(LookMode m) => !auto
      ? [('', this)]
      : switch (m) {
          LookMode.light => [('', on(true))],
          LookMode.dark => [('', on(false))],
          LookMode.system => [('', on(true)), ('_n', on(false))],
        };

  static WStyle of(String kind) => base;

  static WStyle parse(String raw) {
    final p = raw.split(':');
    return WStyle(_pals.containsKey(p.first) ? p.first : 'auto', p.length > 1 ? (int.tryParse(p[1]) ?? 100).clamp(0, 100) : 100);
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
  Color get fg => dark ? Dk.text : _ink;
  Color get soft => fg.withValues(alpha: .62);
  Color get faint => fg.withValues(alpha: .14);
  Color get card => inv ? const Color(0x59101016) : fg.withValues(alpha: .08);
  Color get late => dark ? Dk.late : Lt.late;
  Color prio(Priority p) => switch (p) {
        Priority.high => dark ? Dk.red : Lt.red,
        Priority.medium => dark ? Dk.amber : Lt.amber,
        Priority.low => dark ? Dk.blue : Lt.blue,
        Priority.none => soft,
      };
  List<Shadow>? get shadows => inv ? const [Shadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 1))] : null;

  TextStyle t(double size, {FontWeight w = FontWeight.w500, Color? c, double h = 1.2, double? ls}) =>
      _t(size, w: w, c: c ?? fg, h: h, ls: ls).copyWith(shadows: shadows);
  TextStyle big(double size, {Color? c, double h = 1.05}) => t(size, w: FontWeight.w700, c: c, h: h, ls: -size * .03);
}

_WT _theme(BuildContext context) => _WT(context.dependOnInheritedWidgetOfExactType<_StyleScope>()?.style ?? WStyle.base);

const _r = 26.0;

class _Scene extends StatelessWidget {
  const _Scene({required this.w, required this.child});
  final _WT w;
  final Widget child;

  @override
  Widget build(BuildContext context) => w.inv ? child : ClipRRect(borderRadius: BorderRadius.circular(_r), child: ColoredBox(color: w.bg, child: child));
}

Widget _tiqo(TiqoMood mood, double size) => Mascot(mood: mood, size: size);

class _Dots extends CustomPainter {
  const _Dots(this.v, this.n, this.on, this.off);
  final double v;
  final int n;
  final Color on, off;

  @override
  void paint(Canvas c, Size s) {
    final r = s.height / 2, step = (s.width - s.height) / (n - 1);
    for (var i = 0; i < n; i++) {
      c.drawCircle(Offset(r + i * step, r), r, Paint()..color = i < v * n ? on : off);
    }
  }

  @override
  bool shouldRepaint(_Dots o) => o.v != v || o.n != n || o.on != on || o.off != off;
}

Widget _round(_WT w, IconData icon, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: w.fg, shape: BoxShape.circle),
      child: Icon(icon, size: size * .46, color: w.inv ? _ink : w.pal.bg),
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
    final late = dateOnly(now) == day
        ? (s.tasks.values.where((t) => t.isOpen && !t.isNote && !t.template && t.deletedAt == null && t.parentId == null && t.due != null && dateOnly(t.due!).isBefore(day)).toList()
          ..sort((a, b) => a.due!.compareTo(b.due!)))
        : <Task>[];
    final allDone = all.isNotEmpty && open.isEmpty && late.isEmpty;
    final queue = [...late, ...open];
    final w = _theme(context);
    final grey = w.t(13, c: w.soft);
    final bold = w.t(13, w: FontWeight.w600);
    return _Scene(
      w: w,
      child: Stack(children: [
        Positioned(right: 14, top: 14, child: _round(w, Ic.plus, 36)),
        Positioned(
          left: 18,
          right: 62,
          top: 14,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(
              TextSpan(text: toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(day)), children: [TextSpan(text: '.', style: TextStyle(color: w.dark ? Dk.red : Lt.red))]),
              maxLines: 1,
              style: w.big(25),
            ),
            const SizedBox(height: 1),
            Text.rich(
              TextSpan(style: grey, children: [
                if (allDone)
                  TextSpan(text: tr('All done. Enjoy it.', 'Todo hecho. Disfrútalo.'))
                else if (queue.isEmpty)
                  TextSpan(text: tr('A clear day.', 'Día despejado.'))
                else ...[
                  if (open.isNotEmpty) TextSpan(text: open.length == 1 ? tr('1 task', '1 tarea') : tr('${open.length} tasks', '${open.length} tareas'), style: bold),
                  if (open.isNotEmpty && late.isNotEmpty) TextSpan(text: tr(' and ', ' y ')),
                  if (late.isNotEmpty) TextSpan(text: late.length == 1 ? tr('1 overdue', '1 vencida') : tr('${late.length} overdue', '${late.length} vencidas'), style: bold.copyWith(color: w.late)),
                ],
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ]),
        ),
        if (queue.isEmpty)
          Positioned(right: 10, bottom: -8, child: _tiqo(allDone ? TiqoMood.dance : TiqoMood.sleep, 104))
        else
          Positioned(
            left: 18,
            right: 18,
            top: 70,
            child: Column(children: [
              for (final t in queue.take(3))
                SizedBox(
                  height: 30,
                  child: Row(children: [
                    Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: w.prio(t.priority), width: 1.6))),
                    const SizedBox(width: 10),
                    Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: w.t(14.5))),
                    const SizedBox(width: 8),
                    if (late.contains(t))
                      Text(calDays(dateOnly(t.due!), day) == 1 ? tr('Yesterday', 'Ayer') : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.due!).replaceAll('.', ''), style: w.t(12, c: w.late))
                    else if (t.hasTime)
                      Text(_hm(t.due!), style: w.t(12, c: w.soft)),
                  ]),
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
    return _Scene(
      w: w,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Expanded(child: Text(toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(day)), style: w.big(22))),
              Text(tr('Week ${isoWeek(day)}', 'Semana ${isoWeek(day)}'), style: w.t(12, c: w.soft)),
            ]),
          ),
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Container(
                  height: 58,
                  decoration: BoxDecoration(color: week[i] == day ? w.card : null, borderRadius: BorderRadius.circular(14)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(toBeginningOfSentenceCase(DateFormat('EEE', Lang.code).format(week[i]).replaceAll('.', '')), style: w.t(10.5, c: week[i] == day ? w.fg : w.soft)),
                    Text('${week[i].day}', style: w.t(17, w: week[i] == day ? FontWeight.w700 : FontWeight.w500, c: week[i].isBefore(day) ? w.soft : w.fg)),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 4,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        for (var k = 0; k < math.min(3, load[i]); k++)
                          Container(width: 4, height: 4, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: week[i] == day ? (w.dark ? Dk.red : Lt.red) : w.soft, shape: BoxShape.circle)),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
          const Spacer(),
          if (next.isEmpty)
            Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 8), child: Text(tr('Nothing with a time this week.', 'Nada con hora esta semana.'), style: w.t(13, c: w.soft))),
          for (final (at, title, c) in next.take(2))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                height: 24,
                child: Row(children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: HSVColor.fromColor(c).saturation < .15 ? w.soft : c, shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: w.t(13.5))),
                  const SizedBox(width: 8),
                  Text(dateOnly(at) == day ? _hm(at) : '${toBeginningOfSentenceCase(DateFormat('EEE', Lang.code).format(at).replaceAll('.', ''))} ${_hm(at)}', style: w.t(12, c: w.soft)),
                ]),
              ),
            ),
        ]),
      ),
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
    final w = _theme(context);
    return _Scene(
      w: w,
      child: Stack(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Focus', style: w.t(14, w: FontWeight.w600)),
            const SizedBox(height: 12),
            DotMatrixText(text: '${min ~/ 60}:${(min % 60).toString().padLeft(2, '0')}', on: w.fg, off: w.fg.withValues(alpha: .1)),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, height: 5, child: CustomPaint(painter: _Dots(v, 16, w.dark ? Dk.blue : Lt.blue, w.faint))),
            const Spacer(),
            Row(children: [
              Expanded(child: Text(v >= 1 ? tr('Goal reached', 'Meta cumplida') : tr('of ${studyTime(goal)}', 'de ${studyTime(goal)}'), maxLines: 2, style: w.t(13, c: w.soft))),
              _round(w, IcF.play, 40),
            ]),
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
    final w = _theme(context);
    if (list.isEmpty) {
      return _Scene(
        w: w,
        child: Stack(children: [
          Positioned(right: 8, bottom: -7, child: _tiqo(TiqoMood.sleep, 80)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('No dates', 'Sin fechas'), style: w.big(20)),
              const SizedBox(height: 3),
              Text(tr('Add a trip or a birthday.', 'Apunta un viaje o un cumple.'), style: w.t(13, c: w.soft, h: 1.3)),
            ]),
          ),
        ]),
      );
    }
    final c = list.first, at = c.nextDate(day);
    final n = calDays(day, at);
    final ink = Color(c.color);
    return _Scene(
      w: w,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (w.inv) const SizedBox(height: 16) else SizedBox(height: 44, child: CountCover(c: c)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Glyph(c.emoji, size: 16, color: w.inv ? w.fg : ink),
                const SizedBox(width: 7),
                Expanded(child: Text(c.title.isEmpty ? tr('Untitled', 'Sin título') : c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: w.t(14, w: FontWeight.w600))),
              ]),
              const Spacer(),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Text(n == 0 ? tr('Today', 'Hoy') : '$n', style: w.big(n == 0 ? 34 : 42, h: 1)),
                const SizedBox(width: 8),
                if (n > 0)
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n == 1 ? tr('day', 'día') : tr('days', 'días'), style: w.t(12.5, w: FontWeight.w600)),
                      Text(DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(at).replaceAll('.', ''), maxLines: 1, style: w.t(12, c: w.soft)),
                    ]),
                  ),
              ]),
              const Spacer(),
              SizedBox(width: double.infinity, height: 5, child: CustomPaint(painter: _Dots(math.min(1, n / 14), 14, w.inv ? w.fg : ink, w.faint))),
            ]),
          ),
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
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: TickerMode(enabled: false, child: SizedBox(width: size.width * scale, height: size.height * scale, child: FittedBox(child: HomeWidgets.preview(kind)))),
            ),
          ),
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
                    child: TickerMode(enabled: false, child: FittedBox(child: HomeWidgets.preview(k, style: _style))),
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
