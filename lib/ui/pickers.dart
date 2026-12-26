import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../app/icons.dart';
import 'common.dart';
import '../data/app_state.dart';
import '../data/models.dart' show addDays;
import 'kit.dart';
import '../app/lang.dart';

DateTime _d(DateTime x) => DateTime(x.year, x.month, x.day);

Future<DateTime?> pickDateSq({
  required BuildContext context,
  DateTime? initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? title,
  Locale? locale,
}) =>
    showSqDialog<DateTime>(
      context,
      width: 440,
      scroll: true,
      builder: (ctx) => _DateBody(title: (title ?? tr('Pick a day', 'Elegir día')), initial: _d(initialDate ?? DateTime.now()), first: _d(firstDate), last: _d(lastDate)),
    );

class _DateBody extends StatefulWidget {
  const _DateBody({required this.title, required this.initial, required this.first, required this.last});
  final String title;
  final DateTime initial;
  final DateTime first;
  final DateTime last;

  @override
  State<_DateBody> createState() => _DateBodyState();
}

class _DateBodyState extends State<_DateBody> {
  late DateTime _sel = widget.initial.isBefore(widget.first) ? widget.first : (widget.initial.isAfter(widget.last) ? widget.last : widget.initial);

  bool _ok(DateTime d) => !d.isBefore(widget.first) && !d.isAfter(widget.last);

  @override
  Widget build(BuildContext context) {
    final today = _d(DateTime.now());
    final shortcuts = <(String, DateTime)>[
      (tr('Today', 'Hoy'), today),
      (tr('Tomorrow', 'Mañana'), addDays(today, 1)),
      (tr('Monday', 'Lunes'), addDays(today, (8 - today.weekday) % 7 == 0 ? 7 : (8 - today.weekday) % 7)),
      (tr('In a week', 'En una semana'), addDays(today, 7)),
    ].where((e) => _ok(e.$2)).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.lg + 2, Sp.lg, Sp.lg + 2, Sp.lg + 2),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        if (shortcuts.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          PickRow([
            for (final (label, day) in shortcuts) PickChip(label: label, on: _sel == day, onTap: () => Navigator.pop(context, day)),
          ]),
        ],
        const SizedBox(height: Sp.lg),
        DayGrid(value: _sel, first: widget.first, last: widget.last, autofocus: true, onPick: (d) => setState(() => _sel = d), onAccept: () => Navigator.pop(context, _sel)),
        const SizedBox(height: Sp.lg),
        dialogActions(context, ok: tr('Choose', 'Elegir'), onOk: () => Navigator.pop(context, _sel)),
      ]),
    );
  }
}

///
class DayGrid extends StatefulWidget {
  const DayGrid({super.key, required this.value, required this.onPick, required this.first, required this.last, this.autofocus = false, this.onAccept});
  final bool autofocus;
  final VoidCallback? onAccept;
  final DateTime? value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onPick;

  @override
  State<DayGrid> createState() => _DayGridState();
}

class _DayGridState extends State<DayGrid> {
  late DateTime _month = _of(widget.value ?? DateTime.now());
  int _dir = 1;
  late final _load = _count();

  static DateTime _of(DateTime d) => DateTime(d.year, d.month);

  static Map<DateTime, int> _count() {
    final out = <DateTime, int>{};
    for (final t in AppState.instance.tasks.values) {
      if (!t.isOpen || t.isNote || t.template || t.due == null) continue;
      out.update(_d(t.due!), (n) => n + 1, ifAbsent: () => 1);
    }
    return out;
  }

  @override
  void didUpdateWidget(DayGrid old) {
    super.didUpdateWidget(old);
    if (widget.value != null) _at = _d(widget.value!);
    if (widget.value == null || widget.value == old.value || _of(widget.value!) == _month) return;
    _dir = _of(widget.value!).isAfter(_month) ? 1 : -1;
    _month = _of(widget.value!);
  }

  void _go(int delta) {
    final m = DateTime(_month.year, _month.month + delta);
    if (DateTime(m.year, m.month + 1, 0).isBefore(widget.first) || m.isAfter(widget.last)) return;
    HapticFeedback.selectionClick();
    setState(() {
      _dir = delta;
      _month = m;
    });
  }

  bool _focused = false;

  late DateTime _at = _d(widget.value ?? DateTime.now());

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent || HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isAltPressed) return KeyEventResult.ignored;
    final at = _at;
    DateTime month(int by) => DateTime(at.year, at.month + by, at.day.clamp(1, DateTime(at.year, at.month + by + 1, 0).day));
    final to = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => addDays(at, -1),
      LogicalKeyboardKey.arrowRight => addDays(at, 1),
      LogicalKeyboardKey.arrowUp => addDays(at, -7),
      LogicalKeyboardKey.arrowDown => addDays(at, 7),
      LogicalKeyboardKey.pageUp => month(-1),
      LogicalKeyboardKey.pageDown => month(1),
      LogicalKeyboardKey.home => _d(DateTime.now()),
      _ => null,
    };
    if (to != null) {
      if (!to.isBefore(widget.first) && !to.isAfter(widget.last)) {
        _at = to;
        widget.onPick(to);
      }
      return KeyEventResult.handled;
    }
    if (widget.onAccept != null && e is KeyDownEvent && (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      widget.onAccept!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final title = DateFormat('MMMM y', Lang.code).format(_month);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const SizedBox(width: Sp.sm),
        Expanded(
          child: Text(title[0].toUpperCase() + title.substring(1), maxLines: 1, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
        ),
        IconBtn(Ic.chevronLeft, tip: tr('Previous month', 'Mes anterior'), onTap: () => _go(-1)),
        IconBtn(Ic.chevronRight, tip: tr('Next month', 'Mes siguiente'), onTap: () => _go(1)),
      ]),
      const SizedBox(height: Sp.sm),
      Row(children: [
        for (final w in weekdayShort)
          Expanded(child: Center(child: Text(w, style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w600)))),
      ]),
      const SizedBox(height: Sp.xs),
      Focus(
        autofocus: widget.autofocus && !touchUI(context),
        onKeyEvent: _key,
        onFocusChange: (v) => setState(() => _focused = v),
        child: GestureDetector(
        onHorizontalDragEnd: (e) {
          final v = e.primaryVelocity ?? 0;
          if (v.abs() > 200) _go(v < 0 ? 1 : -1);
        },
        child: AnimatedSize(
          duration: Mo.base,
          curve: Mo.enter,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: Mo.base,
            switchInCurve: Mo.ease,
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topCenter, children: [for (final p in prev) Positioned(left: 0, right: 0, top: 0, child: p), ?cur]),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(position: Tween(begin: Offset(.08 * _dir, 0), end: Offset.zero).animate(a), child: child),
            ),
            child: ExcludeFocus(key: ValueKey(_month), child: _grid()),
          ),
        ),
        ),
      ),
    ]);
  }

  Widget _grid() {
    final today = _d(DateTime.now());
    final lead = DateTime(_month.year, _month.month, 1).weekday - 1;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final rows = ((lead + days) / 7).ceil();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (var r = 0; r < rows; r++)
        Row(children: [
          for (var c = 0; c < 7; c++)
            Expanded(child: _cell(r * 7 + c - lead + 1, days, today)),
        ]),
    ]);
  }

  Widget _cell(int n, int days, DateTime today) {
    if (n < 1 || n > days) return const SizedBox(height: 42);
    final d = DateTime(_month.year, _month.month, n);
    final on = widget.value != null && d == _d(widget.value!);
    final ok = !d.isBefore(widget.first) && !d.isAfter(widget.last);
    final isToday = d == today;
    final load = (_load[d] ?? 0).clamp(0, 3);
    return Hover(
      onTap: ok
          ? () {
              HapticFeedback.selectionClick();
              widget.onPick(d);
            }
          : null,
      r: R.md,
      on: on,
      onColor: C.picked,
      builder: (h) => FocusRing(
        on: on && _focused,
        r: R.md,
        child: SizedBox(
        height: 42,
        width: double.infinity,
        child: Stack(alignment: Alignment.center, children: [
          Text('$n',
              style: TextStyle(
                fontSize: Fs.md,
                fontWeight: on || isToday ? FontWeight.w700 : FontWeight.w500,
                color: !ok ? C.ghost : (on || isToday || h ? C.text : (d.isBefore(today) ? C.faint : C.text2)),
                fontFeatures: const [FontFeature.tabularFigures()],
              )),
          Positioned(
            bottom: 5,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < load; i++) Container(width: 3, height: 3, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(shape: BoxShape.circle, color: isToday || on ? C.text2 : C.dim)),
            ]),
          ),
        ]),
        ),
      ),
    );
  }
}

class PickRow extends StatelessWidget {
  const PickRow(this.chips, {super.key});
  final List<PickChip> chips;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, c) in chips.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(flex: c.label.length + 5, child: c),
        ],
      ]);
}

class PickChip extends StatelessWidget {
  const PickChip({super.key, required this.label, required this.onTap, this.on = false});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.pill,
        builder: (_) => Container(
          height: 36,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: on ? C.picked : C.s6, borderRadius: BorderRadius.circular(R.pill)),
          child: FitText(label, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: on ? C.text : C.text2)),
        ),
      );
}

Future<TimeOfDay?> pickTimeSq({required BuildContext context, required TimeOfDay initialTime, String? title}) =>
    showSqDialog<TimeOfDay>(
      context,
      width: 360,
      scroll: true,
      builder: (ctx) {
        final use24 = AppState.instance.use24h;
        return _PairBody(
          title: title ?? tr('Pick a time', 'Elegir hora'),
          help: tr('Type it, like 930, or use the arrows', 'Escríbela, por ejemplo 930, o usa las flechas'),
          big: initialTime.hour,
          small: initialTime.minute,
          bigs: 24,
          halves: !use24,
          bigLabel: (i) => use24 ? _two(i) : fmtHour(i),
          smallLabel: _two,
          between: ':',
          quick: [for (final h in const [9, 12, 17, 20]) (use24 ? '$h:00' : fmtHour(h), h, 0)],
          onDone: (h, m) => Navigator.pop(ctx, TimeOfDay(hour: h, minute: m)),
        );
      },
    );

Future<int?> pickLengthSq({required BuildContext context, int? initial, String? title}) {
  final m = initial ?? 30;
  return showSqDialog<int>(
    context,
    width: 360,
    scroll: true,
    builder: (ctx) => _PairBody(
      title: title ?? tr('How long?', '¿Cuánto dura?'),
      help: tr('Type hours and minutes, or use the arrows', 'Escribe horas y minutos, o usa las flechas'),
      big: (m ~/ 60).clamp(0, 23),
      small: m % 60,
      bigs: 24,
      startSmall: m < 60,
      bigLabel: (i) => '$i h',
      smallLabel: (i) => '$i min',
      quick: const [('15 min', 0, 15), ('30 min', 0, 30), ('1 h', 1, 0), ('1 h 30', 1, 30), ('2 h', 2, 0)],
      ok: (h, m) => h + m > 0,
      onDone: (h, m) => Navigator.pop(ctx, h * 60 + m),
    ),
  );
}

String _two(int i) => i.toString().padLeft(2, '0');

class _WheelDrag extends ScrollBehavior {
  const _WheelDrag();
  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

class _PairBody extends StatefulWidget {
  const _PairBody({required this.title, required this.help, required this.big, required this.small, required this.bigs, required this.bigLabel, required this.smallLabel, required this.quick, required this.onDone, this.between, this.halves = false, this.startSmall = false, this.ok});
  final String title, help;
  final int big, small, bigs;

  final bool halves;
  final bool startSmall;
  final String Function(int) bigLabel, smallLabel;
  final String? between;
  final List<(String, int, int)> quick;
  final bool Function(int, int)? ok;
  final void Function(int, int) onDone;

  @override
  State<_PairBody> createState() => _PairBodyState();
}

class _PairBodyState extends State<_PairBody> {
  late int _h = widget.big;
  late int _m = widget.small;
  late final _hc = FixedExtentScrollController(initialItem: widget.bigs * 50 + _h);
  late final _mc = FixedExtentScrollController(initialItem: 60 * 50 + _m);
  final _hf = FocusNode(debugLabel: 'horas');
  final _mf = FocusNode(debugLabel: 'minutos');

  int? _first;

  @override
  void initState() {
    super.initState();
    for (final f in [_hf, _mf]) {
      f.addListener(() {
        if (mounted) setState(() => _first = null);
      });
    }
  }

  @override
  void dispose() {
    _hc.dispose();
    _mc.dispose();
    _hf.dispose();
    _mf.dispose();
    super.dispose();
  }

  void _turn(FixedExtentScrollController c, int count, int to) {
    if (!c.hasClients) return;
    final at = c.selectedItem;
    var d = (to - at) % count;
    if (d > count / 2) d -= count;
    if (d == 0) return;
    if (reduceMotion) return c.jumpToItem(at + d);
    final turn = _turns[c] = Object();
    c.animateToItem(at + d, duration: Mo.base, curve: Mo.enter).whenComplete(() {
      if (_turns[c] == turn) _turns.remove(c);
    });
  }

  final _turns = <FixedExtentScrollController, Object>{};

  void _set({int? h, int? m}) {
    setState(() {
      _h = h ?? _h;
      _m = m ?? _m;
    });
    if (h != null) _turn(_hc, widget.bigs, h);
    if (m != null) _turn(_mc, 60, m);
  }

  void _accept() {
    if (widget.ok?.call(_h, _m) ?? true) widget.onDone(_h, _m);
  }

  void _digit(bool hours, int n) {
    if (hours) {
      final top = widget.halves ? 12 : widget.bigs - 1;
      int real(int v) => widget.halves ? v % 12 + (_h >= 12 ? 12 : 0) : v;
      final was = _first;
      if (was != null && was * 10 + n > top) {
        _mf.requestFocus();
        _first = null;
        return _digit(false, n);
      }
      final v = was == null ? n : was * 10 + n;
      if (v > 0 || !widget.halves) _set(h: real(v));
      final whole = was != null || n * 10 > top;
      whole ? _mf.requestFocus() : setState(() => _first = n);
      return;
    }
    final was = _first;
    final v = was == null ? n : was * 10 + n;
    _set(m: v);
    setState(() => _first = was == null && n < 6 ? n : null);
  }

  KeyEventResult _key(bool hours, KeyEvent e) {
    if (e is KeyUpEvent || HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isAltPressed || HardwareKeyboard.instance.isMetaPressed) return KeyEventResult.ignored;
    void step(int by) {
      _first = null;
      if (hours) return _set(h: (_h + by) % widget.bigs);
      if (HardwareKeyboard.instance.isShiftPressed) return _set(m: (_m + by) % 60);
      _set(m: (by > 0 ? (_m ~/ 5 + 1) * 5 : ((_m + 4) ~/ 5 - 1) * 5) % 60);
    }

    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        step(1);
      case LogicalKeyboardKey.arrowUp:
        step(-1);
      case LogicalKeyboardKey.arrowRight:
        _mf.requestFocus();
      case LogicalKeyboardKey.arrowLeft:
        _hf.requestFocus();
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        if (e is KeyDownEvent) _accept();
      case LogicalKeyboardKey.backspace || LogicalKeyboardKey.delete:
        _first = null;
        if (hours) {
          _set(h: 0);
        } else {
          _m == 0 ? _hf.requestFocus() : _set(m: 0);
        }
      default:
        final ch = e.character?.toLowerCase();
        final n = ch == null ? null : int.tryParse(ch);
        if (n != null) {
          _digit(hours, n);
        } else if (ch == ':' || ch == '.' || ch == ',' || ch == 'h' || ch == ' ') {
          if (hours) _mf.requestFocus();
        } else if (widget.halves && (ch == 'a' || ch == 'p')) {
          _set(h: _h % 12 + (ch == 'p' ? 12 : 0));
        } else {
          return KeyEventResult.ignored;
        }
    }
    return KeyEventResult.handled;
  }

  static const _item = 44.0;

  Widget _wheel(bool hours, double width) {
    final c = hours ? _hc : _mc;
    final f = hours ? _hf : _mf;
    final count = hours ? widget.bigs : 60;
    final label = hours ? widget.bigLabel : widget.smallLabel;
    final on = f.hasFocus;
    return Semantics(
      label: hours ? tr('Hours', 'Horas') : tr('Minutes', 'Minutos'),
      value: label(hours ? _h : _m),
      child: Focus(
        focusNode: f,
        autofocus: !touchUI(context) && hours != widget.startSmall,
        onKeyEvent: (_, e) => _key(hours, e),
        child: Listener(
          onPointerDown: (_) => f.requestFocus(),
          child: SizedBox(
            width: width,
            height: _item * 4,
            child: Stack(alignment: Alignment.center, children: [
              AnimatedContainer(
                duration: Mo.fast,
                height: _item,
                decoration: BoxDecoration(color: on ? C.picked : C.s7, borderRadius: BorderRadius.circular(R.md)),
              ),
              ListWheelScrollView.useDelegate(
                controller: c,
                itemExtent: _item,
                diameterRatio: 1.6,
                perspective: .004,
                physics: const FixedExtentScrollPhysics(),
                scrollBehavior: const _WheelDrag(),
                onSelectedItemChanged: (i) {
                  if (_turns.containsKey(c)) return;
                  HapticFeedback.selectionClick();
                  setState(() => hours ? _h = i % count : _m = i % count);
                },
                childDelegate: ListWheelChildBuilderDelegate(
                  builder: (_, i) {
                    final here = i % count == (hours ? _h : _m);
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => hours ? _set(h: i % count) : _set(m: i % count),
                      child: Center(child: Text(label(i % count), maxLines: 1, softWrap: false, style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w600, color: here ? C.text : C.faint, fontFeatures: const [FontFeature.tabularFigures()]))),
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final can = widget.ok?.call(_h, _m) ?? true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.lg + 2, Sp.lg, Sp.lg + 2, Sp.lg + 2),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        if (!touchUI(context)) ...[
          const SizedBox(height: 2),
          Text(widget.help, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ],
        const SizedBox(height: Sp.md),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _wheel(true, 104),
          SizedBox(width: 24, child: Text(widget.between ?? '', textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w600, color: C.faint))),
          _wheel(false, 104),
        ]),
        const SizedBox(height: Sp.md),
        PickRow([
          for (final (label, h, m) in widget.quick) PickChip(label: label, on: _h == h && _m == m, onTap: () => _set(h: h, m: m)),
        ]),
        const SizedBox(height: Sp.lg),
        AnimatedOpacity(
          duration: Mo.fast,
          opacity: can ? 1 : .5,
          child: dialogActions(context, ok: tr('Choose', 'Elegir'), onOk: _accept),
        ),
      ]),
    );
  }
}
