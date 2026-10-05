import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../logic/recurrence.dart';
import '../common.dart';
import '../kit.dart';
import '../../app/icons.dart';

class DueResult {
  DueResult(this.due, this.hasTime, this.recurrence, {this.duration});
  final DateTime? due;
  final bool hasTime;
  final Recurrence? recurrence;
  final int? duration;
}

Future<DueResult?> pickDue(BuildContext context, {DateTime? due, bool hasTime = false, Recurrence? recurrence, int? duration}) {
  return showDialog<DueResult>(
    context: context,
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
    final nextMonday = _today.add(Duration(days: (8 - _today.weekday) % 7 == 0 ? 7 : (8 - _today.weekday) % 7));
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _QuickBtn(icon: Ic.sun, label: 'Hoy', on: _day == _today, onTap: () => _quick(_today)),
              _QuickBtn(
                  icon: Ic.sunrise,
                  label: 'Mañana',
                  on: _day == _today.add(const Duration(days: 1)),
                  onTap: () => _quick(_today.add(const Duration(days: 1)))),
              _QuickBtn(icon: Ic.calendarPlus, label: 'Lunes', on: _day == nextMonday, onTap: () => _quick(nextMonday)),
              _QuickBtn(
                  icon: Ic.calendarX,
                  label: 'Sin fecha',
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
              label: 'Hora',
              value: _time == null ? 'Ninguna' : _time!.format(context),
              onTap: () async {
                final r = await showTimePicker(context: context, initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0));
                if (r != null) setState(() => _time = r);
              },
              onClear: _time == null ? null : () => setState(() => _time = null),
            ),
            _Row(
              icon: Ic.timer,
              label: 'Duración',
              value: _duration == null ? 'Ninguna' : '$_duration min',
              onTap: () async {
                final r = await showMenu<int>(
                  context: context,
                  position: const RelativeRect.fromLTRB(200, 400, 200, 0),
                  items: [for (final m in [15, 30, 45, 60, 90, 120, 180]) PopupMenuItem(value: m, child: Text('$m min'))],
                );
                if (r != null) setState(() => _duration = r);
              },
              onClear: _duration == null ? null : () => setState(() => _duration = null),
            ),
            _Row(
              icon: Ic.repeat,
              label: 'Repetir',
              value: _rec == null ? 'No' : describeRecurrence(_rec!),
              onTap: () async {
                final r = await pickRecurrence(context, _rec, _day);
                if (r != null) setState(() => _rec = r.freq == null ? null : r.value);
              },
              onClear: _rec == null ? null : () => setState(() => _rec = null),
            ),
            const SizedBox(height: 10),
            Row(children: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
              const Spacer(),
              FilledButton(onPressed: () => Navigator.pop(context, _result()), child: const Text('Listo')),
            ]),
          ]),
        ),
      ),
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
            color: on ? C.s7 : C.s4,
            borderRadius: BorderRadius.circular(R.md),
            border: Border.all(color: on ? C.lineStrong : C.line),
          ),
          child: Icon(on ? icon : icon, size: 20, color: on ? C.text : C.muted),
        ),
        const SizedBox(height: Sp.xs + 2),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: on ? C.text : C.faint)),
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
          if (onClear != null) ...[const SizedBox(width: Sp.xs), IconBtn(Ic.mClose, size: 26, iconSize: 14, tip: 'Quitar', onTap: onClear)],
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
  return showModalBottomSheet<RecPick>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _RecSheet(current: current, day: day),
  );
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
      RepeatFreq.daily: 'Diaria',
      RepeatFreq.weekdays: 'Laborables',
      RepeatFreq.weekly: 'Semanal',
      RepeatFreq.monthly: 'Mensual',
      RepeatFreq.yearly: 'Anual',
    };
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Repetir', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Pill(label: 'No repetir', onTap: () => Navigator.pop(context, RecPick(null, null))),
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
              const Text('Cada'),
              const SizedBox(width: 12),
              IconButton.filledTonal(
                  onPressed: _r.interval > 1 ? () => setState(() => _r = _r.copyWith(interval: _r.interval - 1)) : null,
                  icon: const Icon(Ic.mRemove, size: 18)),
              SizedBox(width: 36, child: Text('${_r.interval}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
              IconButton.filledTonal(
                  onPressed: () => setState(() => _r = _r.copyWith(interval: _r.interval + 1)), icon: const Icon(Ic.mAdd, size: 18)),
              const SizedBox(width: 12),
              Text(switch (_r.freq) {
                RepeatFreq.daily => _r.interval == 1 ? 'día' : 'días',
                RepeatFreq.weekly => _r.interval == 1 ? 'semana' : 'semanas',
                RepeatFreq.monthly => _r.interval == 1 ? 'mes' : 'meses',
                _ => _r.interval == 1 ? 'año' : 'años',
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
                        style: TextStyle(fontWeight: FontWeight.w500, fontSize: Fs.sm, color: _r.weekdays.contains(d) ? C.onPrimary : C.text2)),
                  ),
                ),
            ]),
          ],
          if (_r.freq == RepeatFreq.monthly) ...[
            const SizedBox(height: 12),
            Builder(builder: (context) {
              final d = widget.day;
              final pos = d.day > DateTime(d.year, d.month + 1, 0).day - 7 ? -1 : (d.day - 1) ~/ 7 + 1;
              const posName = {1: 'primer', 2: 'segundo', 3: 'tercer', 4: 'cuarto', -1: 'último'};
              final mode = _r.setPos != null ? 'pos' : (_r.monthDay == -1 ? 'last' : (_r.monthDay != null ? 'day' : 'same'));
              return Wrap(spacing: 8, runSpacing: 8, children: [
                Pill(label: 'El día ${d.day}', selected: mode == 'same' || mode == 'day', color: t.accent, onTap: () => setState(() => _r = _r.copyWith(clearMonthly: true).copyWith(monthDay: d.day))),
                Pill(label: 'El último día', selected: mode == 'last', color: t.accent, onTap: () => setState(() => _r = _r.copyWith(clearMonthly: true).copyWith(monthDay: -1))),
                Pill(
                  label: 'El ${posName[pos]} ${weekdayLong[d.weekday - 1]}',
                  selected: mode == 'pos',
                  color: t.accent,
                  onTap: () => setState(() => _r = _r.copyWith(clearMonthly: true).copyWith(setPos: pos, posWeekday: d.weekday)),
                ),
              ]);
            }),
          ],
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Contar desde que se completa'),
            subtitle: Text('La siguiente fecha sale del día en que la marcas', style: TextStyle(color: t.muted, fontSize: 12)),
            value: _r.fromCompletion,
            onChanged: (v) => setState(() => _r = _r.copyWith(fromCompletion: v)),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Termina'),
            trailing: Text(
              _r.until != null
                  ? fmtDay(_r.until!, DateTime.now())
                  : _r.count != null
                      ? 'Tras ${_r.count} veces'
                      : 'Nunca',
              style: TextStyle(color: t.muted),
            ),
            onTap: () async {
              final choice = await showMenu<String>(
                context: context,
                position: const RelativeRect.fromLTRB(300, 500, 20, 0),
                items: const [
                  PopupMenuItem(value: 'never', child: Text('Nunca')),
                  PopupMenuItem(value: 'date', child: Text('En una fecha')),
                  PopupMenuItem(value: 'count', child: Text('Tras un número de veces')),
                ],
              );
              if (!context.mounted) return;
              if (choice == 'never') setState(() => _r = _r.copyWith(clearUntil: true, clearCount: true));
              if (choice == 'date') {
                final d = await showDatePicker(
                    context: context, firstDate: DateTime.now(), lastDate: DateTime(2100), initialDate: DateTime.now().add(const Duration(days: 30)));
                if (d != null) setState(() => _r = _r.copyWith(until: d, clearCount: true));
              }
              if (choice == 'count') {
                setState(() => _r = _r.copyWith(count: 10, clearUntil: true));
              }
            },
          ),
          if (_r.count != null)
            Slider(
              value: _r.count!.toDouble().clamp(2, 100),
              min: 2,
              max: 100,
              divisions: 98,
              label: '${_r.count}',
              onChanged: (v) => setState(() => _r = _r.copyWith(count: v.round())),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: () => Navigator.pop(context, RecPick(_r.freq, _r)), child: Text(describeRecurrence(_r))),
          ),
        ]),
      ),
    );
  }
}
