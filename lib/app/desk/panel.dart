import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../../logic/reminders.dart';
import '../../mobile/m_kit.dart' show MTick;
import '../../ui/common.dart' show fmtTime, haptic;
import '../../ui/focus/focus_view.dart';
import '../../ui/glyph.dart';
import '../../ui/common.dart' show EdgeFade;
import '../icons.dart';
import '../lang.dart';
import '../nav.dart';
import '../theme.dart';
import 'live.dart';
import 'parts.dart';

enum IslTab { today, tasks, agenda, focus }

typedef IslOpen = void Function([Task? t, Dest? dest]);

class IslPanel extends StatelessWidget {
  const IslPanel({super.key, required this.tab, required this.add, required this.onTab, required this.onTyping, required this.onEscape, required this.onOpen, required this.onItem});
  final IslTab tab;
  final FocusNode add;
  final ValueChanged<IslTab> onTab;
  final ValueChanged<bool> onTyping;
  final VoidCallback onEscape;
  final IslOpen onOpen;
  final ValueChanged<DayItem> onItem;

  static const size = Size(640, 218);

  static String name(IslTab t) => switch (t) {
        IslTab.today => tr('Today', 'Hoy'),
        IslTab.tasks => tr('Tasks', 'Tareas'),
        IslTab.agenda => 'Agenda',
        IslTab.focus => 'Focus',
      };

  void _step(int by) => onTab(IslTab.values[(tab.index + by) % IslTab.values.length]);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): onEscape,
        const SingleActivator(LogicalKeyboardKey.tab, control: true): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.tab, control: true, shift: true): () => _step(-1),
        for (final (i, k) in [LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4].indexed) SingleActivator(k, control: true): () => onTab(IslTab.values[i]),
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: onTyping,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.lg, Sp.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 30,
              child: Row(children: [
                _Tabs(tab: tab, onTab: onTab),
                const Spacer(),
                Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? 'EEE d MMM' : 'EEE, MMM d', Lang.code).format(now)), style: islText(Fs.xs, color: Isl.muted, w: FontWeight.w500)),
                const SizedBox(width: Sp.sm),
                Text(fmtTime(now), style: islText(Fs.sm, w: FontWeight.w700)),
                const SizedBox(width: Sp.md),
                IslRound(Ic.maximize2, tip: tr('Open Tiqotiqo', 'Abrir Tiqotiqo'), onTap: () => onOpen()),
              ]),
            ),
            const SizedBox(height: Sp.md),
            Expanded(
              child: _Slide(
                at: tab.index,
                child: KeyedSubtree(
                  key: ValueKey(tab),
                  child: switch (tab) {
                    IslTab.today => _TodayTab(onTab: onTab, onOpen: onOpen, onItem: onItem),
                    IslTab.tasks => _TasksTab(focus: add, onOpen: onOpen),
                    IslTab.agenda => _AgendaTab(onOpen: onOpen, onItem: onItem),
                    IslTab.focus => _FocusTab(onOpen: onOpen),
                  },
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Slide extends StatefulWidget {
  const _Slide({required this.at, required this.child});
  final int at;
  final Widget child;

  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> {
  double _way = 0;

  @override
  void didUpdateWidget(_Slide old) {
    super.didUpdateWidget(old);
    if (old.at != widget.at) _way = widget.at > old.at ? 44 : -44;
  }

  @override
  Widget build(BuildContext context) => IslSwap(align: Alignment.topLeft, scale: 1, shift: _way, child: widget.child);
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.onTab});
  final IslTab tab;
  final ValueChanged<IslTab> onTab;

  static const _gap = Sp.lg + 2;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(islText(Fs.base, w: FontWeight.w700));
    final scaler = MediaQuery.textScalerOf(context);
    double wide(IslTab t) => (TextPainter(text: TextSpan(text: IslPanel.name(t), style: base), textDirection: Directionality.of(context), textScaler: scaler)..layout()).width;
    var left = 0.0;
    for (final t in IslTab.values.take(tab.index)) {
      left += wide(t) + _gap;
    }
    return Stack(clipBehavior: Clip.none, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (final t in IslTab.values)
          IslHover(
            onTap: () => onTab(t),
            label: IslPanel.name(t),
            press: .95,
            builder: (over) => Padding(
              padding: const EdgeInsets.only(right: _gap, top: 5, bottom: 5),
              child: AnimatedDefaultTextStyle(
                duration: Isl.still ? Duration.zero : Mo.base,
                curve: Mo.enter,
                style: base.copyWith(color: t == tab ? Isl.text : (over ? Dk.text2 : Isl.faint)),
                child: Text(IslPanel.name(t)),
              ),
            ),
          ),
      ]),
      AnimatedPositioned(
        duration: Isl.still ? Duration.zero : Mo.panel,
        curve: Mo.enter,
        left: left,
        width: wide(tab),
        bottom: 0,
        height: 2,
        child: const DecoratedBox(decoration: BoxDecoration(color: Isl.text, borderRadius: BorderRadius.all(Radius.circular(1)))),
      ),
    ]);
  }
}

class _TodayTab extends StatelessWidget {
  const _TodayTab({required this.onTab, required this.onOpen, required this.onItem});
  final ValueChanged<IslTab> onTab;
  final IslOpen onOpen;
  final ValueChanged<DayItem> onItem;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now(), today = dateOnly(now);
    final habits = habitsToday(s);
    final tasks = todayTasks(s);
    final done = doneToday(s);
    final total = done + tasks.length + habits.where((h) => !h.doneOn(today)).length;
    final all = total > 0 && done == total;
    final items = dayItems(s, now);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListenableBuilder(
          listenable: Reminders.instance,
          builder: (_, _) {
            final a = Reminders.instance.pending.firstOrNull;
            return a != null ? _AlertLine(alert: a) : _NextLine(items: items, tasks: tasks, now: now, onTab: onTab, onOpen: onOpen, onItem: onItem);
          },
        ),
      ),
      SizedBox(height: 42, child: _DayLine(items: items, now: now, onItem: onItem)),
      const SizedBox(height: Sp.sm + 2),
      SizedBox(
        height: 26,
        child: Row(children: [
          Expanded(
            child: Row(children: [
              for (final h in habits.take(3)) Flexible(child: _HabitTick(habit: h)),
              if (habits.length > 3)
                IslHover(
                  onTap: () => onOpen(null, Dest.habits),
                  label: tr('${habits.length - 3} more habits', '${habits.length - 3} hábitos más'),
                  builder: (h) => Text('+${habits.length - 3}', style: islText(Fs.sm, color: h ? Isl.text : Isl.muted)),
                ),
            ]),
          ),
          const SizedBox(width: Sp.md),
          Text(all ? tr('All done', 'Todo hecho') : (total == 0 ? tr('Free day', 'Día libre') : tr('$done of $total done', '$done de $total hechas')), style: islText(Fs.sm, color: all ? Isl.text : Isl.muted)),
        ]),
      ),
    ]);
  }
}

class _NextLine extends StatelessWidget {
  const _NextLine({required this.items, required this.tasks, required this.now, required this.onTab, required this.onOpen, required this.onItem});
  final List<DayItem> items;
  final List<Task> tasks;
  final DateTime now;
  final ValueChanged<IslTab> onTab;
  final IslOpen onOpen;
  final ValueChanged<DayItem> onItem;

  @override
  Widget build(BuildContext context) {
    final on = items.where((x) => x.on(now)).lastOrNull;
    final next = on ?? items.where((x) => x.start.isAfter(now)).firstOrNull;
    final loose = next == null ? tasks.firstOrNull : null;
    final task = next?.task ?? loose;
    final title = next?.title ?? loose?.title ?? tr('Nothing pending', 'Nada pendiente');
    final when = on != null
        ? tr('Now, until ${fmtTime(on.end!)}', 'Ahora, hasta las ${fmtTime(on.end!)}')
        : next != null
            ? tr('In ${shortSpan(next.start.difference(now).inMinutes + 1)}', 'En ${shortSpan(next.start.difference(now).inMinutes + 1)}')
            : (loose != null ? tr('Whenever you want', 'Cuando quieras') : tr('Jot down something new', 'Apunta algo nuevo'));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: IslHover(
          onTap: () => next != null ? onItem(next) : (loose != null ? onOpen(loose) : onTab(IslTab.tasks)),
          label: title,
          builder: (h) => Align(alignment: Alignment.topLeft, child: IslHead(over: when, title: title)),
        ),
      ),
      if (task != null) ...[
        const SizedBox(width: Sp.md),
        IslRound(IcF.play, size: 36, tip: tr('Start Focus', 'Empezar Focus'), onTap: () {
          FocusController.instance.setTask(task.id);
          FocusController.instance.start();
          onTab(IslTab.focus);
        }),
      ],
    ]);
  }
}

class _AlertLine extends StatelessWidget {
  const _AlertLine({required this.alert});
  final Alert alert;

  @override
  Widget build(BuildContext context) {
    final a = alert, r = Reminders.instance;
    final can = a.taskId != null || a.habitId != null || a.noteId != null || a.bookId != null;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: IslHead(over: a.body.isEmpty ? fmtTime(a.at) : a.body, title: a.title, color: Dk.amber)),
      const SizedBox(width: Sp.lg),
      IslWord(can ? tr('Done', 'Hecho') : tr('Got it', 'Vale'), icon: Ic.check, main: true, height: 40, onTap: () => can ? r.done(a) : r.dismiss(a)),
      if (can) ...[
        const SizedBox(width: Sp.lg),
        IslWord('10 min', icon: Ic.clock, height: 40, onTap: () => r.snooze(a, const Duration(minutes: 10))),
      ],
    ]);
  }
}

class _DayLine extends StatelessWidget {
  const _DayLine({required this.items, required this.now, required this.onItem});
  final List<DayItem> items;
  final DateTime now;
  final ValueChanged<DayItem> onItem;

  static double _h(DateTime d) => d.hour + d.minute / 60;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final at = _h(now);
        var from = 8.0, to = 22.0;
        for (final x in items) {
          if (_h(x.start) < from) from = _h(x.start).floorToDouble();
          if (_h(x.start) + 1 > to) to = 24;
        }
        if (at < from) from = at.floorToDouble();
        if (at > to) to = 24;
        final u = c.maxWidth / (to - from);
        double x(double h) => (h - from) * u;
        final step = to - from > 16 ? 4 : 2;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned(left: 0, right: 0, top: 0, height: 22, child: DecoratedBox(decoration: BoxDecoration(color: Isl.tile, borderRadius: BorderRadius.circular(R.xs)))),
          for (final i in items)
            Positioned(
              left: x(_h(i.start)),
              width: (i.end != null ? _h(i.end!) - _h(i.start) : (i.task?.duration ?? 45) / 60).clamp(.4, 8) * u - 2,
              top: 0,
              height: 22,
              child: Tooltip(
                message: '${i.title} · ${fmtTime(i.start)}',
                excludeFromSemantics: true,
                child: IslHover(
                  onTap: () => onItem(i),
                  label: i.title,
                  builder: (h) => AnimatedOpacity(
                    duration: Mo.fast,
                    opacity: i.over(now) && !i.on(now) && !h ? .4 : 1,
                    child: DecoratedBox(decoration: BoxDecoration(color: Isl.paint(i.color), borderRadius: BorderRadius.circular(R.xs))),
                  ),
                ),
              ),
            ),
          Positioned(left: x(at) - 1, top: -4, width: 2, height: 30, child: const DecoratedBox(decoration: BoxDecoration(color: Dk.red, borderRadius: BorderRadius.all(Radius.circular(1))))),
          for (var h = from.ceil(); h <= to; h++)
            if (h % step == 0 && x(h.toDouble()) < c.maxWidth - 14)
              Positioned(left: x(h.toDouble()), top: 27, child: Text('$h', style: islText(Fs.xxs, color: Isl.faint, w: FontWeight.w600))),
        ]);
      });
}

class _HabitTick extends StatelessWidget {
  const _HabitTick({required this.habit});
  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final h = habit, today = dateOnly(DateTime.now());
    final done = h.doneOn(today);
    return IslHover(
      label: h.name,
      onTap: () {
        haptic();
        AppState.instance.habitTap(h, today);
      },
      builder: (over) => Padding(
        padding: const EdgeInsets.only(right: Sp.lg),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedSwitcher(
            duration: Isl.still ? Duration.zero : Mo.base,
            child: done
                ? MTick(key: const ValueKey('d'), size: 16, color: Isl.text)
                : KeyedSubtree(key: const ValueKey('o'), child: h.emoji.isNotEmpty ? Glyph(h.emoji, size: 16, color: over ? Isl.text : Isl.muted) : Icon(IcF.flame, size: 16, color: over ? Isl.text : Isl.muted)),
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(h.goal > 1 && !done ? '${h.name} ${h.countOn(today)}/${h.goal}' : h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.sm, color: over ? Isl.text : (done ? Isl.faint : Isl.muted)))),
        ]),
      ),
    );
  }
}

class _TasksTab extends StatefulWidget {
  const _TasksTab({required this.focus, required this.onOpen});
  final FocusNode focus;
  final IslOpen onOpen;

  @override
  State<_TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<_TasksTab> {
  final _add = TextEditingController();
  String? _just;

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  ParsedTask _parse(String t) => parseQuick(t.trim(), DateTime.now(), listNames: [for (final l in AppState.instance.activeLists) l.name]);

  void _submit(String t) {
    if (t.trim().isEmpty) return;
    final made = AppState.instance.addParsed(_parse(t), context: const Sel.smart(SmartList.today));
    haptic(true);
    _add.clear();
    setState(() => _just = made.title);
    widget.focus.requestFocus();
  }

  String _read(ParsedTask p) => [
        if (p.due != null) '${toBeginningOfSentenceCase(DateFormat(Lang.es ? 'EEE d MMM' : 'EEE, MMM d', Lang.code).format(p.due!))}${p.hasTime ? ', ${fmtTime(p.due!)}' : ''}' else tr('Today', 'Hoy'),
        if (p.duration != null) shortSpan(p.duration!),
        ?p.listName,
        for (final t in p.tags) '#$t',
        if (p.recurrence != null) tr('Repeats', 'Se repite'),
        if (p.priority != null && p.priority != Priority.none) switch (p.priority!) { Priority.high => tr('High', 'Alta'), Priority.medium => tr('Medium', 'Media'), _ => tr('Low', 'Baja') },
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tasks = todayTasks(s);
    final today = dateOnly(DateTime.now());
    final late = tasks.where((t) => dateOnly(t.due!).isBefore(today)).length;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 240,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          IslHead(
            over: late > 0 ? tr('$late overdue', late == 1 ? '1 vencida' : '$late vencidas') : tr('For today', 'Para hoy'),
            color: late > 0 ? Dk.late : Isl.muted,
            title: tasks.isEmpty ? tr('All clear', 'Todo hecho') : tr('${tasks.length} to do', tasks.length == 1 ? 'Queda 1' : 'Quedan ${tasks.length}'),
          ),
          const Spacer(),
          ListenableBuilder(
            listenable: widget.focus,
            builder: (_, child) => AnimatedContainer(
              duration: Mo.fast,
              height: 38,
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: widget.focus.hasFocus ? Isl.text : Dk.s7, width: 1.5))),
              child: child,
            ),
            child: Row(children: [
              const Icon(Ic.plus, size: 16, color: Isl.muted),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: TextField(
                  controller: _add,
                  focusNode: widget.focus,
                  onSubmitted: _submit,
                  onChanged: (_) => _just = null,
                  cursorColor: Isl.text,
                  cursorWidth: 1.5,
                  style: islText(Fs.base),
                  decoration: InputDecoration(
                    hintText: tr('Add for today', 'Apuntar para hoy'),
                    hintStyle: islText(Fs.base, color: Isl.muted),
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: Sp.sm),
          SizedBox(
            height: 18,
            child: ValueListenableBuilder(
              valueListenable: _add,
              builder: (_, v, _) {
                final typed = v.text.trim().isNotEmpty;
                final text = typed ? _read(_parse(v.text)) : (_just != null ? tr('Added: $_just', 'Apuntado: $_just') : tr('Call Ana 5pm #work', 'Llamar a Ana 17:00 #trabajo'));
                return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.xs, color: typed || _just != null ? Dk.text2 : Isl.faint, w: FontWeight.w500));
              },
            ),
          ),
        ]),
      ),
      const IslRule(),
      Expanded(
        child: tasks.isEmpty
            ? Center(child: Text(tr('Nothing pending today', 'Nada pendiente para hoy'), style: islText(Fs.sm, color: Isl.muted, w: FontWeight.w500)))
            : EdgeFade(top: 12, bottom: 28, 
                child: ListView(padding: EdgeInsets.zero, children: [
                  for (final t in tasks.take(8)) _TaskRow(key: ValueKey(t.id), task: t, late: dateOnly(t.due!).isBefore(today), onOpen: widget.onOpen),
                  if (tasks.length > 8)
                    IslHover(
                      onTap: () => widget.onOpen(null, Dest.today),
                      builder: (h) => Container(
                        height: 34,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.only(left: 34),
                        child: Text(tr('See all ${tasks.length}', 'Ver las ${tasks.length}'), style: islText(Fs.xs, color: h ? Isl.text : Isl.muted)),
                      ),
                    ),
                ]),
              ),
      ),
    ]);
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({super.key, required this.task, required this.late, required this.onOpen});
  final Task task;
  final bool late;
  final IslOpen onOpen;

  @override
  Widget build(BuildContext context) {
    final t = task;
    return IslHover(
      onTap: () => onOpen(t),
      label: t.title,
      builder: (h) => Container(
        height: 34,
        padding: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(color: h ? Isl.tile : null, borderRadius: BorderRadius.circular(R.md)),
        child: Row(children: [
          _TaskCheck(task: t),
          Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.sm, w: FontWeight.w500))),
          const SizedBox(width: Sp.sm),
          if (h)
            IslRound(IcF.play, size: 24, tip: tr('Start Focus', 'Empezar Focus'), onTap: () {
              FocusController.instance.setTask(t.id);
              FocusController.instance.start();
            })
          else if (late || t.hasTime)
            Text(late ? tr('Overdue', 'Vencida') : fmtTime(t.due!), style: islText(Fs.xs, color: late ? Dk.late : Isl.muted)),
        ]),
      ),
    );
  }
}

class _TaskCheck extends StatefulWidget {
  const _TaskCheck({required this.task});
  final Task task;

  @override
  State<_TaskCheck> createState() => _TaskCheckState();
}

class _TaskCheckState extends State<_TaskCheck> {
  bool _on = false;

  @override
  Widget build(BuildContext context) {
    final c = Isl.priority(widget.task.priority);
    return IslHover(
      label: tr('Complete', 'Completar'),
      press: .88,
      onTap: () {
        if (_on) return;
        haptic();
        setState(() => _on = true);
        Future.delayed(Mo.panel, () => AppState.instance.complete(widget.task));
      },
      builder: (h) => SizedBox(
        width: 34,
        height: 34,
        child: Center(
          child: AnimatedContainer(
            duration: Mo.base,
            curve: Mo.enter,
            width: 18,
            height: 18,
            decoration: BoxDecoration(shape: BoxShape.circle, color: _on ? c : c.withValues(alpha: h ? .25 : 0), border: Border.all(color: c, width: 1.8)),
            child: _on ? Center(child: MTick(size: 11, color: Colors.black, stroke: 2.2)) : null,
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.now, required this.onTap});
  final DayItem item;
  final DateTime now;
  final VoidCallback onTap;
  static const height = 34.0;

  @override
  Widget build(BuildContext context) {
    final x = item;
    final over = x.over(now), on = x.on(now);
    final mins = on ? (x.end!.difference(now).inSeconds / 60).ceil() : 0;
    return IslHover(
      onTap: onTap,
      label: x.title,
      builder: (h) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: h ? Isl.tile : null, borderRadius: BorderRadius.circular(R.md)),
        child: Row(children: [
          IslStroke(x.color, dim: over),
          const SizedBox(width: Sp.md),
          Expanded(child: Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.sm, color: over ? Isl.muted : Isl.text, w: on ? FontWeight.w700 : FontWeight.w500))),
          const SizedBox(width: Sp.sm),
          Text(on ? tr('${shortSpan(mins)} left', 'quedan ${shortSpan(mins)}') : fmtTime(x.start), style: islText(Fs.xs, color: on ? Isl.text : Isl.muted)),
        ]),
      ),
    );
  }
}

class _AgendaTab extends StatelessWidget {
  const _AgendaTab({required this.onOpen, required this.onItem});
  final IslOpen onOpen;
  final ValueChanged<DayItem> onItem;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now(), today = dateOnly(now);
    final all = dayItems(s, now);
    final items = [...all.where((x) => !x.over(now)), ...all.where((x) => x.over(now))];
    final start = addDays(today, -((today.weekday - s.weekStart) % 7));
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 240,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          IslHead(over: tr('Today, ${today.day}', 'Hoy, día ${today.day}'), title: toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(now))),
          const Spacer(),
          Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(child: Builder(builder: (_) {
                final d = addDays(start, i);
                final on = d == today;
                final busy = s.eventsOn(d).isNotEmpty || s.tasks.values.any((t) => t.isOpen && t.deletedAt == null && t.due != null && dateOnly(t.due!) == d);
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(color: on ? Dk.s6 : null, borderRadius: BorderRadius.circular(R.md)),
                  child: Column(children: [
                    Text(DateFormat('EEEEE', Lang.code).format(d).toUpperCase(), style: islText(Fs.micro, color: on ? Isl.text : Isl.muted)),
                    const SizedBox(height: 3),
                    Text('${d.day}', style: islText(Fs.md, color: on ? Isl.text : Dk.text2, w: on ? FontWeight.w700 : FontWeight.w500)),
                    const SizedBox(height: 4),
                    SizedBox.square(dimension: 4, child: busy ? IslDot(on ? Isl.text : Isl.faint, size: 4) : null),
                  ]),
                );
              })),
          ]),
          const Spacer(),
          IslWord(tr('Open the calendar', 'Abrir el calendario'), icon: Ic.calendar, height: 24, size: Fs.sm, onTap: () => onOpen(null, Dest.calendar)),
        ]),
      ),
      const IslRule(),
      Expanded(
        child: items.isEmpty
            ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(tr('Nothing scheduled today', 'Nada con hora hoy'), style: islText(Fs.md)),
                const SizedBox(height: 3),
                Text(tr('A day to move at your own pace', 'Un día para avanzar a tu ritmo'), style: islText(Fs.xs, color: Isl.muted, w: FontWeight.w500)),
              ])
            : EdgeFade(top: 12, bottom: 28, 
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox.shrink(),
                  itemBuilder: (_, i) => _ItemRow(item: items[i], now: now, onTap: () => onItem(items[i])),
                ),
              ),
      ),
    ]);
  }
}

class _FocusTab extends StatelessWidget {
  const _FocusTab({required this.onOpen});
  final IslOpen onOpen;

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final task = AppState.instance.tasks[f.taskId];
    final work = f.phase == FocusPhase.work;
    final phase = f.stopwatch
        ? tr('Stopwatch', 'Cronómetro')
        : (work ? tr('round ${f.cycle % f.longEvery + 1} of ${f.longEvery}', 'ronda ${f.cycle % f.longEvery + 1} de ${f.longEvery}') : tr('Break', 'Descanso'));
    final locked = f.running && f.strict && work && !f.stopwatch;
    final free = !f.running && f.elapsed == 0;
    final name = task?.title ?? tr('Pick what to work on', 'Elige en qué trabajar');
    void minutes(int m) {
      if (f.running || f.elapsed > 0) return;
      AppState.instance.setSetting('pomoWork', m);
      f.stopwatch ? f.setMode(false) : f.reset();
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IslHover(
                onTap: task == null ? () => onOpen(null, Dest.focus) : () => onOpen(task),
                label: name,
                builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.base, color: h || task != null ? Isl.text : Isl.muted))),
                  const SizedBox(width: Sp.md),
                  Text(phase, style: islText(Fs.sm, color: !work && !f.stopwatch ? Dk.green : Isl.muted)),
                ]),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(clockOf(f.stopwatch ? f.elapsed : f.remaining), style: islText(76, w: FontWeight.w700, h: 1.12).copyWith(letterSpacing: -2.5)),
                ),
              ),
            ]),
          ),
          const SizedBox(width: Sp.lg),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Tooltip(
              message: free ? '' : tr('Finish this session to change its length', 'Termina esta sesión para cambiar la duración'),
              excludeFromSemantics: true,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final m in const [15, 25, 50])
                  IslPick('$m', label: tr('$m minutes', '$m minutos'), on: f.workMin == m && !f.stopwatch, onTap: free ? () => minutes(m) : null),
                const SizedBox(width: Sp.xs),
                Text('min', style: islText(Fs.sm, color: Isl.faint)),
              ]),
            ),
            const SizedBox(height: Sp.sm),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (!free && !locked) IslRound(Icons.stop_rounded, size: 32, bare: true, tip: f.elapsed >= 60 ? tr('Finish and save', 'Terminar y guardar') : tr('Reset', 'Reiniciar'), onTap: f.stop),
              if (!f.stopwatch && !locked) IslRound(IcF.skipForward, size: 32, bare: true, tip: tr('Skip phase', 'Saltar fase'), onTap: f.skip),
              const SizedBox(width: Sp.md),
              IslRound(
                locked ? IcF.lock : (f.running ? IcF.pause : IcF.play),
                size: 52,
                filled: !locked,
                tip: locked ? tr('Strict mode: no pausing', 'Modo estricto: no se pausa') : (f.running ? tr('Pause', 'Pausar') : tr('Start', 'Empezar')),
                onTap: locked ? null : () => f.running ? f.pause() : f.start(),
              ),
            ]),
          ]),
        ]),
      ),
      IslTicks(f.progress, count: f.stopwatch ? 60 : f.total ~/ 60, color: work || f.stopwatch ? Isl.text : Dk.green),
    ]);
  }
}
