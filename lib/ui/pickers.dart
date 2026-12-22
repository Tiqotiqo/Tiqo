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
        Text(widget.title, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        if (shortcuts.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          Row(children: [
            for (var i = 0; i < shortcuts.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: PickChip(
                  label: shortcuts[i].$1,
                  on: _sel == shortcuts[i].$2,
                  onTap: () => Navigator.pop(context, shortcuts[i].$2),
                ),
              ),
            ],
          ]),
        ],
        const SizedBox(height: Sp.lg),
        DayGrid(value: _sel, first: widget.first, last: widget.last, onPick: (d) => setState(() => _sel = d)),
        const SizedBox(height: Sp.lg),
        dialogActions(context, ok: tr('Choose', 'Elegir'), onOk: () => Navigator.pop(context, _sel)),
      ]),
    );
  }
}

/// Un mes para elegir día. Bajo cada número, un punto por tarea de ese día (hasta tres): se ve qué días van cargados.
class DayGrid extends StatefulWidget {
  const DayGrid({super.key, required this.value, required this.onPick, required this.first, required this.last});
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

  @override
  Widget build(BuildContext context) {
    final title = DateFormat('MMMM y', Lang.code).format(_month);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const SizedBox(width: Sp.sm),
        Expanded(
          child: Text(title[0].toUpperCase() + title.substring(1), maxLines: 1, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
        ),
        IconBtn(Ic.chevronLeft, tip: tr('Previous month', 'Mes anterior'), onTap: () => _go(-1)),
        IconBtn(Ic.chevronRight, tip: tr('Next month', 'Mes siguiente'), onTap: () => _go(1)),
      ]),
      const SizedBox(height: Sp.sm),
      Row(children: [
        for (final w in weekdayShort)
          Expanded(child: Center(child: Text(w, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w600)))),
      ]),
      const SizedBox(height: Sp.xs),
      GestureDetector(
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
            child: _grid(key: ValueKey(_month)),
          ),
        ),
      ),
    ]);
  }

  Widget _grid({Key? key}) {
    final today = _d(DateTime.now());
    final lead = DateTime(_month.year, _month.month, 1).weekday - 1;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final rows = ((lead + days) / 7).ceil();
    return Column(key: key, mainAxisSize: MainAxisSize.min, children: [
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
      builder: (h) => SizedBox(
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
    );
  }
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
      builder: (ctx) => _TimeBody(title: (title ?? tr('Pick a time', 'Elegir hora')), initial: initialTime),
    );

class _TimeBody extends StatefulWidget {
  const _TimeBody({required this.title, required this.initial});
  final String title;
  final TimeOfDay initial;

  @override
  State<_TimeBody> createState() => _TimeBodyState();
}

class _TimeBodyState extends State<_TimeBody> {
  late int _h = widget.initial.hour;
  late int _m = widget.initial.minute;
  late final _hc = FixedExtentScrollController(initialItem: 24 * 50 + _h);
  late final _mc = FixedExtentScrollController(initialItem: 60 * 50 + _m);

  @override
  void dispose() {
    _hc.dispose();
    _mc.dispose();
    super.dispose();
  }

  void _jump(int h, int m) {
    setState(() {
      _h = h;
      _m = m;
    });
    _hc.animateToItem(_hc.selectedItem - (_hc.selectedItem % 24) + h, duration: Mo.base, curve: Mo.ease);
    _mc.animateToItem(_mc.selectedItem - (_mc.selectedItem % 60) + m, duration: Mo.base, curve: Mo.ease);
  }

  static String _two(int i) => i.toString().padLeft(2, '0');

  Widget _wheel(FixedExtentScrollController c, int count, String Function(int) value, ValueChanged<int> onChange, {double width = 76}) => SizedBox(
        width: width,
        height: 176,
        child: ListWheelScrollView.useDelegate(
          controller: c,
          itemExtent: 44,
          diameterRatio: 1.6,
          perspective: .004,
          physics: const FixedExtentScrollPhysics(),
          onSelectedItemChanged: (i) {
            HapticFeedback.selectionClick();
            onChange(i % count);
          },
          childDelegate: ListWheelChildBuilderDelegate(
            builder: (_, i) => Center(
              child: Text(value(i % count),
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const quick = [(9, 0), (12, 0), (17, 0), (20, 0)];
    final use24 = AppState.instance.use24h;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.lg + 2, Sp.lg, Sp.lg + 2, Sp.lg + 2),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.md),
        Row(children: [
          for (var i = 0; i < quick.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: PickChip(
                label: use24 ? '${quick[i].$1}:00' : fmtHour(quick[i].$1),
                on: _h == quick[i].$1 && _m == quick[i].$2,
                onTap: () => _jump(quick[i].$1, quick[i].$2),
              ),
            ),
          ],
        ]),
        const SizedBox(height: Sp.md),
        Stack(alignment: Alignment.center, children: [
          Container(height: 44, decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(14))),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _wheel(_hc, 24, (i) => use24 ? _two(i) : fmtHour(i), (v) => _h = v, width: use24 ? 76 : 100),
            const Text(':', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: C.faint)),
            _wheel(_mc, 60, _two, (v) => _m = v),
          ]),
        ]),
        const SizedBox(height: Sp.lg),
        dialogActions(context, ok: tr('Choose', 'Elegir'), onOk: () => Navigator.pop(context, TimeOfDay(hour: _h, minute: _m))),
      ]),
    );
  }
}
