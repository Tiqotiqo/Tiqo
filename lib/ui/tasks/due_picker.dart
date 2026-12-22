import '../pickers.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../../logic/recurrence.dart';
import '../../logic/reminders.dart' show describeReminder;
import '../common.dart';
import '../kit.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import 'task_extras.dart' show pickReminder;

class DueResult {
  DueResult(this.due, this.hasTime, this.recurrence, {this.duration, this.reminders});
  final DateTime? due;
  final bool hasTime;
  final Recurrence? recurrence;
  final int? duration;

  /// Solo si se pidieron al abrir.
  final List<int>? reminders;
}

/// Con [reminders] el selector también deja tocar los avisos.
Future<DueResult?> pickDue(BuildContext context, {DateTime? due, bool hasTime = false, Recurrence? recurrence, int? duration, List<int>? reminders}) {
  return showSqDialog<DueResult>(
    context,
    width: 400,
    scroll: true,
    builder: (_) => _DueDialog(due: due, hasTime: hasTime, recurrence: recurrence, duration: duration, reminders: reminders),
  );
}

String fmtLength(int m) => m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min');

class _DueDialog extends StatefulWidget {
  const _DueDialog({this.due, required this.hasTime, this.recurrence, this.duration, this.reminders});
  final DateTime? due;
  final bool hasTime;
  final Recurrence? recurrence;
  final int? duration;
  final List<int>? reminders;

  @override
  State<_DueDialog> createState() => _DueDialogState();
}

class _DueDialogState extends State<_DueDialog> {
  late DateTime _day = dateOnly(widget.due ?? DateTime.now());
  late TimeOfDay? _time = widget.hasTime && widget.due != null ? TimeOfDay.fromDateTime(widget.due!) : null;
  late Recurrence? _rec = widget.recurrence;
  late int? _duration = widget.duration;
  late List<int>? _bells = widget.reminders == null ? null : [...widget.reminders!];
  final _words = TextEditingController();

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  DateTime get _today => dateOnly(DateTime.now());

  void _quick(DateTime d) => setState(() => _day = d);

  // Lo escrito manda en lo que nombra y deja el resto como estaba.
  void _typed(String v) {
    final p = parseQuick(v, DateTime.now());
    setState(() {
      if (p.due != null) _day = dateOnly(p.due!);
      if (p.due != null && p.hasTime) _time = TimeOfDay.fromDateTime(p.due!);
      if (p.recurrence != null) _rec = p.recurrence;
      if (p.duration != null) _duration = p.duration;
      if (_bells != null && p.reminders.isNotEmpty) _bells = [...p.reminders];
    });
  }

  DateTime get _due => _time == null ? _day : DateTime(_day.year, _day.month, _day.day, _time!.hour, _time!.minute);

  void _done() => Navigator.pop(context, DueResult(_due, _time != null, _rec, duration: _duration, reminders: _bells));

  @override
  Widget build(BuildContext context) {
    final nextMonday = addDays(_today, (8 - _today.weekday) % 7 == 0 ? 7 : (8 - _today.weekday) % 7);
    final now = DateTime.now();
    final said = fmtDue(Task(id: '', title: '', due: _due, hasTime: _time != null, createdAt: now, updatedAt: now), now);
    return Padding(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Field(
          controller: _words,
          autofocus: !touchUI(context),
          icon: Ic.pencilLine,
          hint: tr('friday 5pm, every week', 'viernes 17:00, cada semana'),
          onChanged: _typed,
          onSubmit: (_) => _done(),
        ),
        const SizedBox(height: Sp.sm + 2),
        Row(children: [
          for (final (i, (label, day)) in [(tr('Today', 'Hoy'), _today), (tr('Tomorrow', 'Mañana'), addDays(_today, 1)), (tr('Monday', 'Lunes'), nextMonday)].indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: PickChip(label: label, on: _day == day, onTap: () => _quick(day))),
          ],
          const SizedBox(width: 6),
          Expanded(child: PickChip(label: tr('No date', 'Sin fecha'), onTap: () => Navigator.pop(context, DueResult(null, false, null, reminders: _bells == null ? null : [])))),
        ]),
        const SizedBox(height: Sp.md),
        DayGrid(value: _day, first: DateTime(2000), last: DateTime(2100), onPick: _quick),
        const SizedBox(height: Sp.sm),
        _Row(
          icon: Ic.clock,
          label: tr('Time', 'Hora'),
          value: _time == null ? null : fmtTime(_due),
          onTap: () async {
            final r = await pickTimeSq(context: context, initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0));
            if (r != null) setState(() => _time = r);
          },
          onClear: () => setState(() => _time = null),
        ),
        _Row(
          icon: Ic.timer,
          label: tr('Duration', 'Duración'),
          value: _duration == null ? null : fmtLength(_duration!),
          onTap: () async {
            final r = await menuAt<int>(context, TapOrigin.last ?? const Offset(200, 400), [for (final m in [15, 30, 45, 60, 90, 120, 180]) MenuOpt(m, fmtLength(m), selected: m == _duration)]);
            if (r != null) setState(() => _duration = r);
          },
          onClear: () => setState(() => _duration = null),
        ),
        _Row(
          icon: Ic.repeat,
          label: tr('Repeat', 'Repetir'),
          value: _rec == null ? null : describeRecurrence(_rec!),
          onTap: () async {
            final r = await pickRecurrence(context, _rec, _day);
            if (r != null) setState(() => _rec = r.freq == null ? null : r.value);
          },
          onClear: () => setState(() => _rec = null),
        ),
        if (_bells != null)
          _Row(
            icon: Ic.bell,
            label: tr('Remind me', 'Avisarme'),
            value: _bells!.isEmpty ? null : _bells!.map((m) => describeReminder(m, allDay: _time == null)).join(', '),
            onTap: () async {
              final m = await pickReminder(context, allDay: _time == null);
              if (m != null && m >= 0 && !_bells!.contains(m)) setState(() => _bells = [..._bells!, m]..sort());
            },
            onClear: () => setState(() => _bells = []),
          ),
        const SizedBox(height: Sp.md),
        dialogActions(context, ok: said, onOk: _done),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value, required this.onTap, required this.onClear});
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Hover(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2),
      builder: (h) => SizedBox(
        height: 40,
        child: Row(children: [
          Icon(icon, size: 16, color: h ? C.text2 : C.faint),
          const SizedBox(width: Sp.md),
          Text(label, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
          const SizedBox(width: Sp.md),
          Expanded(
              child: Text(value ?? tr('None', 'Nada'),
                  maxLines: 1, textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: TextStyle(color: value == null ? C.dim : C.text2, fontSize: Fs.sm, fontWeight: FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()]))),
          if (value != null) ...[const SizedBox(width: Sp.xs), IconBtn(Ic.mClose, size: 26, iconSize: 14, tip: tr('Remove', 'Quitar'), onTap: onClear)],
        ]),
      ),
    );
  }
}

class RecPick {
  RecPick(this.freq, this.value);
  final RepeatFreq? freq;
  final Recurrence? value;
}

Future<RecPick?> pickRecurrence(BuildContext context, Recurrence? current, DateTime day) {
  return showSqDialog<RecPick>(context, width: 440, scroll: true, builder: (_) => _RecSheet(current: current, day: day));
}

class _RecSheet extends StatefulWidget {
  const _RecSheet({this.current, required this.day});
  final Recurrence? current;
  final DateTime day;

  @override
  State<_RecSheet> createState() => _RecSheetState();
}

class _RecSheetState extends State<_RecSheet> {
  late Recurrence _r = widget.current ?? Recurrence(freq: RepeatFreq.weekly, weekdays: [widget.day.weekday]);

  @override
  Widget build(BuildContext context) {
    final freqNames = {
      RepeatFreq.daily: tr('Daily', 'Diaria'),
      RepeatFreq.weekdays: tr('Weekdays', 'Laborables'),
      RepeatFreq.weekly: tr('Weekly', 'Semanal'),
      RepeatFreq.monthly: tr('Monthly', 'Mensual'),
      RepeatFreq.yearly: tr('Yearly', 'Anual'),
    };
    return Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Repeat', 'Repetir'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Pill(label: tr('Don\'t repeat', 'No repetir'), onTap: () => Navigator.pop(context, RecPick(null, null))),
            for (final f in RepeatFreq.values)
              Pill(
                label: freqNames[f]!,
                selected: _r.freq == f,
                onTap: () => setState(() => _r = _r.copyWith(freq: f)),
              ),
          ]),
          if (_r.freq != RepeatFreq.weekdays) ...[
            const SizedBox(height: 16),
            Row(children: [
              Text(tr('Every', 'Cada'), style: TextStyle(fontSize: Fs.md, color: C.text2, fontWeight: FontWeight.w500)),
              const SizedBox(width: 12),
              _Stepper(value: _r.interval, min: 1, onChanged: (v) => setState(() => _r = _r.copyWith(interval: v))),
              const SizedBox(width: 12),
              Text(style: const TextStyle(fontSize: Fs.md, color: C.text2, fontWeight: FontWeight.w500), switch (_r.freq) {
                RepeatFreq.daily => _r.interval == 1 ? tr('day', 'día') : tr('days', 'días'),
                RepeatFreq.weekly => _r.interval == 1 ? tr('week', 'semana') : tr('weeks', 'semanas'),
                RepeatFreq.monthly => _r.interval == 1 ? tr('month', 'mes') : tr('months', 'meses'),
                _ => _r.interval == 1 ? tr('year', 'año') : tr('years', 'años'),
              }),
            ]),
          ],
          if (_r.freq == RepeatFreq.weekly) ...[
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var d = 1; d <= 7; d++)
                Pressable(
                  onTap: () {
                    final w = [..._r.weekdays];
                    w.contains(d) ? w.remove(d) : w.add(d);
                    setState(() => _r = _r.copyWith(weekdays: w));
                  },
                  child: AnimatedContainer(
                    duration: springMs,
                    curve: spring,
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _r.weekdays.contains(d) ? C.picked : C.s4,
                      shape: BoxShape.circle,
                    ),
                    child: Text(weekdayShort[d - 1],
                        style: TextStyle(fontWeight: FontWeight.w500, fontSize: Fs.sm, color: _r.weekdays.contains(d) ? C.text : C.faint)),
                  ),
                ),
            ]),
          ],
          if (_r.freq == RepeatFreq.monthly) ...[
            const SizedBox(height: 12),
            Builder(builder: (context) {
              final d = widget.day;
              final pos = d.day > DateTime(d.year, d.month + 1, 0).day - 7 ? -1 : (d.day - 1) ~/ 7 + 1;
              final posName = Lang.es ? {1: 'primer', 2: 'segundo', 3: 'tercer', 4: 'cuarto', -1: 'último'} : {1: 'first', 2: 'second', 3: 'third', 4: 'fourth', -1: 'last'};
              final mode = _r.setPos != null ? 'pos' : (_r.monthDay == -1 ? 'last' : (_r.monthDay != null ? 'day' : 'same'));
              return Wrap(spacing: 8, runSpacing: 8, children: [
                Pill(label: tr('On day ${d.day}', 'El día ${d.day}'), selected: mode == 'same' || mode == 'day', onTap: () => setState(() => _r = _r.copyWith(clearMonthly: true).copyWith(monthDay: d.day))),
                Pill(label: tr('On the last day', 'El último día'), selected: mode == 'last', onTap: () => setState(() => _r = _r.copyWith(clearMonthly: true).copyWith(monthDay: -1))),
                Pill(
                  label: tr('On the ${posName[pos]} ${weekdayLong[d.weekday - 1]}', 'El ${posName[pos]} ${weekdayLong[d.weekday - 1]}'),
                  selected: mode == 'pos',
                    onTap: () => setState(() => _r = _r.copyWith(clearMonthly: true).copyWith(setPos: pos, posWeekday: d.weekday)),
                ),
              ]);
            }),
          ],
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Sp.sm),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Count from completion', 'Contar desde que se completa'), style: TextStyle(fontSize: Fs.md, color: C.text, fontWeight: FontWeight.w500)),
                  SizedBox(height: 2),
                  Text(tr('The next date comes from the day you check it off', 'La siguiente fecha sale del día en que la marcas'), style: TextStyle(color: C.faint, fontSize: Fs.xs)),
                ]),
              ),
              const SizedBox(width: Sp.md),
              Toggle(_r.fromCompletion, (v) => setState(() => _r = _r.copyWith(fromCompletion: v))),
            ]),
          ),
          Builder(builder: (rowCtx) => Hover(
            r: R.sm,
            padding: const EdgeInsets.symmetric(vertical: Sp.sm + 2),
            builder: (h) => Row(children: [
              Expanded(child: Text(tr('Ends', 'Termina'), style: TextStyle(fontSize: Fs.md, color: C.text, fontWeight: FontWeight.w500))),
              Text(
                _r.until != null
                    ? fmtDay(_r.until!, DateTime.now())
                    : _r.count != null
                        ? tr('After ${_r.count} times', 'Tras ${_r.count} veces')
                        : tr('Never', 'Nunca'),
                style: TextStyle(fontSize: Fs.sm, color: h ? C.text : C.muted, fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: 4),
              const Icon(Ic.chevronRight, size: 15, color: C.dim),
            ]),
            onTap: () async {
              final box = rowCtx.findRenderObject() as RenderBox?;
              final at = box == null ? Offset.zero : box.localToGlobal(box.size.bottomRight(Offset.zero));
              final choice = await menuAt<String>(rowCtx, at, [
                MenuOpt('never', tr('Never', 'Nunca')),
                MenuOpt('date', tr('On a date', 'En una fecha'), icon: Ic.calendar),
                MenuOpt('count', tr('After a number of times', 'Tras un número de veces')),
              ]);
              if (!context.mounted) return;
              if (choice == 'never') setState(() => _r = _r.copyWith(clearUntil: true, clearCount: true));
              if (choice == 'date') {
                final d = await pickDateSq(
                    context: context, firstDate: DateTime.now(), lastDate: DateTime(2100), initialDate: addDays(DateTime.now(), 30));
                if (d != null) setState(() => _r = _r.copyWith(until: d, clearCount: true));
              }
              if (choice == 'count') {
                setState(() => _r = _r.copyWith(count: 10, clearUntil: true));
              }
            },
          )),
          if (_r.count != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.sm),
              child: Row(children: [
                Expanded(child: Text(tr('Times', 'Veces'), style: TextStyle(fontSize: Fs.md, color: C.text2, fontWeight: FontWeight.w500))),
                _Stepper(value: _r.count!, min: 2, max: 365, onChanged: (v) => setState(() => _r = _r.copyWith(count: v))),
              ]),
            ),
          const SizedBox(height: Sp.md),
          SizedBox(
            width: double.infinity,
            child: Btn(describeRecurrence(_r), pill: true, primary: true, onTap: () => Navigator.pop(context, RecPick(_r.freq, _r))),
          ),
        ]),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.onChanged, this.min = 1, this.max = 99});
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  Widget _b(IconData i, bool on, int d) => Pressable(
        onTap: on ? () => onChanged(value + d) : null,
        onLongPress: on ? () => onChanged((value + d * 10).clamp(min, max)) : null,
        child: SizedBox(width: 38, height: 36, child: Icon(i, size: 16, color: on ? C.text2 : C.ghost)),
      );

  @override
  Widget build(BuildContext context) => Container(
        height: 36,
        decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(18)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _b(Ic.mRemove, value > min, -1),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 28),
            child: Text('$value',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: Fs.md, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
          ),
          _b(Ic.mAdd, value < max, 1),
        ]),
      );
}
