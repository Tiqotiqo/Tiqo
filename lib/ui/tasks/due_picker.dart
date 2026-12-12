import '../pickers.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../logic/recurrence.dart';
import '../common.dart';
import '../kit.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';

class DueResult {
  DueResult(this.due, this.hasTime, this.recurrence, {this.duration});
  final DateTime? due;
  final bool hasTime;
  final Recurrence? recurrence;
  final int? duration;
}

Future<DueResult?> pickDue(BuildContext context, {DateTime? due, bool hasTime = false, Recurrence? recurrence, int? duration}) {
  return showSqDialog<DueResult>(
    context,
    width: 400,
    scroll: true,
    builder: (_) => _DueDialog(due: due, hasTime: hasTime, recurrence: recurrence, duration: duration),
  );
}

class _DueDialog extends StatefulWidget {
  const _DueDialog({this.due, required this.hasTime, this.recurrence, this.duration});
  final DateTime? due;
  final bool hasTime;
  final Recurrence? recurrence;
  final int? duration;

  @override
  State<_DueDialog> createState() => _DueDialogState();
}

class _DueDialogState extends State<_DueDialog> {
  late DateTime _day = dateOnly(widget.due ?? DateTime.now());
  late TimeOfDay? _time = widget.hasTime && widget.due != null ? TimeOfDay.fromDateTime(widget.due!) : null;
  late Recurrence? _rec = widget.recurrence;
  late int? _duration = widget.duration;

  DateTime get _today => dateOnly(DateTime.now());

  void _quick(DateTime d) => setState(() => _day = d);

  DueResult _result() {
    final due = _time == null ? _day : DateTime(_day.year, _day.month, _day.day, _time!.hour, _time!.minute);
    return DueResult(due, _time != null, _rec, duration: _duration);
  }

  @override
  Widget build(BuildContext context) {
    final t = Tq.of(context);
    final nextMonday = addDays(_today, (8 - _today.weekday) % 7 == 0 ? 7 : (8 - _today.weekday) % 7);
    return Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _QuickBtn(icon: Ic.sun, label: tr('Today', 'Hoy'), on: _day == _today, onTap: () => _quick(_today)),
              _QuickBtn(
                  icon: Ic.sunrise,
                  label: tr('Tomorrow', 'Mañana'),
                  on: _day == addDays(_today, 1),
                  onTap: () => _quick(addDays(_today, 1))),
              _QuickBtn(icon: Ic.calendarPlus, label: tr('Monday', 'Lunes'), on: _day == nextMonday, onTap: () => _quick(nextMonday)),
              _QuickBtn(
                  icon: Ic.calendarX,
                  label: tr('No date', 'Sin fecha'),
                  on: false,
                  onTap: () => Navigator.pop(context, DueResult(null, false, null))),
            ]),
            const SizedBox(height: 4),
            Theme(
              data: Theme.of(context).copyWith(
                datePickerTheme: DatePickerThemeData(
                  backgroundColor: Colors.transparent,
                  dayShape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radius))),
                ),
              ),
              child: CalendarDatePicker(
                key: ValueKey(_day),
                initialDate: _day,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
                onDateChanged: (d) => setState(() => _day = d),
              ),
            ),
            _Row(
              icon: Ic.clock,
              label: tr('Time', 'Hora'),
              value: _time == null ? tr('None', 'Ninguna') : _time!.format(context),
              onTap: () async {
                final r = await pickTimeSq(context: context, initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0));
                if (r != null) setState(() => _time = r);
              },
              onClear: _time == null ? null : () => setState(() => _time = null),
            ),
            _Row(
              icon: Ic.timer,
              label: tr('Duration', 'Duración'),
              value: _duration == null ? tr('None', 'Ninguna') : '$_duration min',
              onTap: () async {
                final r = await menuAt<int>(context, TapOrigin.last ?? const Offset(200, 400), [
                  for (final m in [15, 30, 45, 60, 90, 120, 180]) MenuOpt(m, m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min')),
                ]);
                if (r != null) setState(() => _duration = r);
              },
              onClear: _duration == null ? null : () => setState(() => _duration = null),
            ),
            _Row(
              icon: Ic.repeat,
              label: tr('Repeat', 'Repetir'),
              value: _rec == null ? 'No' : describeRecurrence(_rec!),
              onTap: () async {
                final r = await pickRecurrence(context, _rec, _day);
                if (r != null) setState(() => _rec = r.freq == null ? null : r.value);
              },
              onClear: _rec == null ? null : () => setState(() => _rec = null),
            ),
            const SizedBox(height: Sp.lg),
            dialogActions(context, ok: tr('Done', 'Listo'), onOk: () => Navigator.pop(context, _result())),
          ]),
    );
  }
}

class _QuickBtn extends StatelessWidget {
  const _QuickBtn({required this.icon, required this.label, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Column(children: [
        AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: C.s4,
            borderRadius: BorderRadius.circular(R.md),
            border: Border.all(color: on ? C.text : C.line, width: on ? 2 : 1),
          ),
          child: Icon(icon, size: 20, color: on ? C.text : C.muted),
        ),
        const SizedBox(height: Sp.xs + 2),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: on ? C.text : C.faint, fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value, required this.onTap, this.onClear});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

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
          Text(label, style: const TextStyle(fontSize: Fs.md, color: C.text)),
          const SizedBox(width: Sp.md),
          Expanded(
              child: Text(value,
                  maxLines: 1, textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: Fs.sm, fontFeatures: [FontFeature.tabularFigures()]))),
          if (onClear != null) ...[const SizedBox(width: Sp.xs), IconBtn(Ic.mClose, size: 26, iconSize: 14, tip: tr('Remove', 'Quitar'), onTap: onClear)],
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
    final t = Tq.of(context);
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
                color: t.accent,
                onTap: () => setState(() => _r = _r.copyWith(freq: f)),
              ),
          ]),
          if (_r.freq != RepeatFreq.weekdays) ...[
            const SizedBox(height: 16),
            Row(children: [
              Text(tr('Every', 'Cada'), style: TextStyle(fontSize: Fs.md, color: C.text2, fontWeight: FontWeight.w400)),
              const SizedBox(width: 12),
              _Stepper(value: _r.interval, min: 1, onChanged: (v) => setState(() => _r = _r.copyWith(interval: v))),
              const SizedBox(width: 12),
              Text(style: const TextStyle(fontSize: Fs.md, color: C.text2, fontWeight: FontWeight.w400), switch (_r.freq) {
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
                      color: _r.weekdays.contains(d) ? C.primary : C.s4,
                      shape: BoxShape.circle,
                      border: Border.all(color: _r.weekdays.contains(d) ? C.primary : C.line),
                    ),
                    child: Text(weekdayShort[d - 1],
                        style: TextStyle(fontWeight: FontWeight.w400, fontSize: Fs.sm, color: _r.weekdays.contains(d) ? C.onPrimary : C.text2)),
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
                Pill(label: tr('On day ${d.day}', 'El día ${d.day}'), selected: mode == 'same' || mode == 'day', color: t.accent, onTap: () => setState(() => _r = _r.copyWith(clearMonthly: true).copyWith(monthDay: d.day))),
                Pill(label: tr('On the last day', 'El último día'), selected: mode == 'last', color: t.accent, onTap: () => setState(() => _r = _r.copyWith(clearMonthly: true).copyWith(monthDay: -1))),
                Pill(
                  label: tr('On the ${posName[pos]} ${weekdayLong[d.weekday - 1]}', 'El ${posName[pos]} ${weekdayLong[d.weekday - 1]}'),
                  selected: mode == 'pos',
                  color: t.accent,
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
                  Text(tr('Count from completion', 'Contar desde que se completa'), style: TextStyle(fontSize: Fs.md, color: C.text, fontWeight: FontWeight.w400)),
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
              Expanded(child: Text(tr('Ends', 'Termina'), style: TextStyle(fontSize: Fs.md, color: C.text, fontWeight: FontWeight.w400))),
              Text(
                _r.until != null
                    ? fmtDay(_r.until!, DateTime.now())
                    : _r.count != null
                        ? tr('After ${_r.count} times', 'Tras ${_r.count} veces')
                        : tr('Never', 'Nunca'),
                style: TextStyle(fontSize: Fs.sm, color: h ? C.text : C.muted, fontWeight: FontWeight.w400),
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
                Expanded(child: Text(tr('Times', 'Veces'), style: TextStyle(fontSize: Fs.md, color: C.text2, fontWeight: FontWeight.w400))),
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
