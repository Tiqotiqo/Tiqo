import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/reminders.dart';
import '../common.dart';
import '../kit.dart';

const _timed = [0, 5, 10, 30, 60, 1440];
const _allDay = [0, 1440, 2880, 10080];

String reminderClock(DateTime at, DateTime now) {
  final days = calDays(now, at);
  final day = days == 0
      ? tr('today', 'hoy')
      : days == 1
          ? tr('tomorrow', 'mañana')
          : days == -1
              ? tr('yesterday', 'ayer')
              : DateFormat(Lang.es ? 'EEE d MMM' : 'EEE, MMM d', Lang.code).format(at).replaceAll('.', '');
  return '$day, ${fmtTime(at)}';
}

Future<List<int>?> pickReminders(BuildContext context, {required List<int> current, required bool allDay, DateTime? due}) => showSqDialog<List<int>>(
      context,
      width: 420,
      scroll: true,
      builder: (_) => _Reminders(current: current, allDay: allDay, due: due),
    );

String? reminderSaid(Task t, DateTime now) {
  final all = [for (final m in t.reminders) ?reminderTime(t, m, allDayAt: AppState.instance.setting('allDayReminder', 9 * 60))]..sort();
  if (all.isEmpty) return null;
  final next = all.where((x) => x.isAfter(now)).firstOrNull;
  return next == null ? tr('That time has already passed', 'Esa hora ya ha pasado') : tr('I\'ll remind you ${reminderClock(next, now)}', 'Te aviso ${reminderClock(next, now)}');
}

class _Reminders extends StatefulWidget {
  const _Reminders({required this.current, required this.allDay, this.due});
  final List<int> current;
  final bool allDay;
  final DateTime? due;

  @override
  State<_Reminders> createState() => _RemindersState();
}

class _RemindersState extends State<_Reminders> {
  late final _on = {...widget.current};
  late final _shown = {...widget.allDay ? _allDay : _timed, ...widget.current};
  late final _n = TextEditingController(text: widget.allDay ? '3' : '15');
  late int _unit = widget.allDay ? 1440 : 1;

  @override
  void dispose() {
    _n.dispose();
    super.dispose();
  }

  DateTime? _at(int m) {
    final due = widget.due;
    if (due == null) return null;
    final now = DateTime.now();
    final t = Task(id: '', title: '', due: due, hasTime: !widget.allDay, createdAt: now, updatedAt: now);
    return reminderTime(t, m, allDayAt: AppState.instance.setting('allDayReminder', 9 * 60));
  }

  int? get _own {
    final n = int.tryParse(_n.text.trim());
    if (n == null || n <= 0 || n * _unit > 366 * 1440) return null;
    return n * _unit;
  }

  void _toggle(int m) {
    haptic();
    setState(() => _on.contains(m) ? _on.remove(m) : _on.add(m));
  }

  void _add() {
    final m = _own;
    if (m == null) return;
    haptic();
    setState(() {
      _shown.add(m);
      _on.add(m);
    });
  }

  Widget _option(int m, DateTime now) {
    final on = _on.contains(m);
    final at = _at(m);
    final gone = at != null && at.isBefore(now);
    return Semantics(
      checked: on,
      child: Hover(
        key: ValueKey('bell$m'),
        onTap: () => _toggle(m),
        padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2),
        builder: (h) => SizedBox(
          height: touchUI(context) ? 46 : 38,
          child: Row(children: [
            AnimatedContainer(
              duration: reduceMotion ? Duration.zero : Mo.fast,
              width: 18,
              height: 18,
              decoration: BoxDecoration(color: on ? C.text : Colors.transparent, borderRadius: BorderRadius.circular(R.xs), border: Border.all(color: on ? C.text : C.faint, width: 1.5)),
              child: on ? Icon(Ic.check, size: 12, color: C.s5) : null,
            ),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Text(describeReminder(m, allDay: widget.allDay),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on || h ? C.text : C.text2)),
            ),
            if (at != null) ...[
              const SizedBox(width: Sp.sm),
              Text(gone ? tr('already passed', 'ya ha pasado') : reminderClock(at, now),
                  style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: gone ? C.dim : (on ? C.text2 : C.faint), fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final own = _own;
    final ownAt = own == null ? null : _at(own);
    final list = _shown.toList()..sort();
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.lg),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Remind me', 'Avisarme'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
            const SizedBox(height: 2),
            Text(
              widget.due == null
                  ? tr('You can pick several', 'Puedes elegir varios')
                  : widget.allDay
                      ? tr('No time set, so it counts from ${fmtTime(_at(0)!)}. You can pick several.', 'Sin hora puesta, se cuenta desde las ${fmtTime(_at(0)!)}. Puedes elegir varios.')
                      : tr('It\'s due ${reminderClock(widget.due!, now)}. You can pick several.', 'Es ${reminderClock(widget.due!, now)}. Puedes elegir varios.'),
              style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint),
            ),
          ]),
        ),
        const SizedBox(height: Sp.md),
        AnimatedSize(
          duration: reduceMotion ? Duration.zero : Mo.base,
          curve: Mo.enter,
          alignment: Alignment.topCenter,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final m in list) _option(m, now)]),
        ),
        const SizedBox(height: Sp.md),
        Container(
          padding: const EdgeInsets.all(Sp.md),
          decoration: BoxDecoration(color: C.fill, borderRadius: BorderRadius.circular(R.md)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Another one', 'Otro'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2)),
            const SizedBox(height: Sp.sm),
            Row(children: [
              SizedBox(
                width: 64,
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowUp): () => _bump(1),
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () => _bump(-1),
                  },
                  child: Field(controller: _n, keyboard: TextInputType.number, onChanged: (_) => setState(() {}), onSubmit: (_) => _add()),
                ),
              ),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: SegTabs<int>(
                  items: [(1, tr('minutes', 'minutos'), null), (60, tr('hours', 'horas'), null), (1440, tr('days', 'días'), null)],
                  value: _unit,
                  onChanged: (u) => setState(() => _unit = u),
                ),
              ),
            ]),
            const SizedBox(height: Sp.sm),
            Row(children: [
              Expanded(
                child: Text(
                  own == null
                      ? tr('Type how long before', 'Escribe cuánto antes')
                      : ownAt == null
                          ? describeReminder(own, allDay: widget.allDay)
                          : ownAt.isBefore(now)
                              ? tr('That time has already passed', 'Esa hora ya ha pasado')
                              : tr('It would ring ${reminderClock(ownAt, now)}', 'Sonaría ${reminderClock(ownAt, now)}'),
                  style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              const SizedBox(width: Sp.sm),
              Btn(own != null && _on.contains(own) ? tr('Added', 'Añadido') : tr('Add', 'Añadir'), dense: true, icon: own != null && _on.contains(own) ? Ic.check : Ic.plus, onTap: own == null ? null : _add),
            ]),
          ]),
        ),
        const SizedBox(height: Sp.lg),
        dialogActions(
          context,
          ok: _on.isEmpty
              ? tr('No reminder', 'Sin aviso')
              : _on.length == 1
                  ? tr('Save reminder', 'Guardar aviso')
                  : tr('Save ${_on.length} reminders', 'Guardar ${_on.length} avisos'),
          onOk: () => Navigator.pop(context, _on.toList()..sort()),
        ),
      ]),
    );
  }

  void _bump(int by) {
    final v = ((int.tryParse(_n.text) ?? 0) + by).clamp(1, 999);
    _n.value = TextEditingValue(text: '$v', selection: TextSelection.collapsed(offset: '$v'.length));
    setState(() {});
  }
}
