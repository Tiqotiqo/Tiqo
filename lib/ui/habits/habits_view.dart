import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../../app/icons.dart';
import '../glyph.dart';
import '../kit.dart';

const habitPresets = [
  ('Beber agua', 'drop', 0xFF70A6F5, 8, 'vasos'),
  ('Leer', 'book', 0xFFA0ACBE, 20, 'páginas'),
  ('Meditar', 'leaf', 0xFF62C37A, 1, ''),
  ('Ejercicio', 'person', 0xFFED756E, 1, ''),
  ('Dormir 8 h', 'moon', 0xFF70A6F5, 1, ''),
  ('Sin redes', 'phoneOff', 0xFFED756E, 1, ''),
  ('Estudiar', 'student', 0xFFEBBD57, 2, 'horas'),
  ('Caminar', 'walk', 0xFF49C7C0, 10000, 'pasos'),
  ('Fruta', 'apple', 0xFFE68AAF, 3, 'piezas'),
  ('Diario', 'pen', 0xFFA0ACBE, 1, ''),
];

const _partNames = {
  HabitPart.any: 'Cualquier momento',
  HabitPart.morning: 'Mañana',
  HabitPart.afternoon: 'Tarde',
  HabitPart.evening: 'Noche',
};

abstract final class HabitNav {
  static final open = ValueNotifier<String?>(null);
}

class HabitsView extends StatelessWidget {
  const HabitsView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: HabitNav.open,
      builder: (context, id, _) => AnimatedSwitcher(
        duration: Mo.page,
        switchInCurve: Mo.ease,
        child: id != null && AppState.instance.habits[id] != null
            ? HabitDetailPage(key: ValueKey(id), id: id)
            : KeyedSubtree(key: const ValueKey('list'), child: _list(context)),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final habits = s.habits.values.where((h) => !h.archived).toList()..sort((a, b) => a.order.compareTo(b.order));
    final todays = habits.where((h) => h.scheduledOn(today)).toList();
    final resting = habits.where((h) => !h.scheduledOn(today)).toList();
    final done = todays.where((h) => h.doneOn(today)).length;
    final archived = s.habits.values.where((h) => h.archived).toList();

    Widget group(String t, {String? trailing}) => Padding(
          padding: const EdgeInsets.fromLTRB(Sp.sm + 2, Sp.xl, Sp.sm + 2, Sp.sm),
          child: Row(children: [
            Text(t, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            const Spacer(),
            if (trailing != null) Text(trailing, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        );

    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 620;
      final pad = narrow ? Sp.md : Sp.xl;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageHead(
          title: 'Hábitos',
          sub: habits.isEmpty ? 'Empieza con uno pequeño' : (todays.isEmpty ? 'Hoy todos descansan' : '$done de ${todays.length} hechos hoy'),
          onMenu: onMenu,
          maxWidth: narrow ? null : 760,
          actions: [Btn('Nuevo hábito', icon: Ic.plus, onTap: () => editHabit(context, null))],
        ),
        Expanded(
          child: habits.isEmpty
              ? const _Gallery()
              : ListView(padding: EdgeInsets.fromLTRB(pad, 0, pad, Sp.x3 + 12), children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (todays.isNotEmpty) ...[
                          group('Hoy', trailing: narrow ? null : 'Últimos 7 días'),
                          _Group(children: [for (final h in todays) _HabitRow(habit: h, narrow: narrow)]),
                        ],
                        if (resting.isNotEmpty) ...[
                          group('Descansan hoy'),
                          _Group(children: [for (final h in resting) _HabitRow(habit: h, narrow: narrow)]),
                        ],
                        const SizedBox(height: Sp.x2),
                        _Consistency(habits: habits),
                        if (archived.isNotEmpty) ...[
                          group('Archivados'),
                          for (final h in archived)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2, vertical: Sp.xs),
                              child: Row(children: [
                                Glyph(h.emoji, color: h.colorValue, size: 16),
                                const SizedBox(width: Sp.md),
                                Expanded(child: Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: Fs.md, fontWeight: FontWeight.w500))),
                                Btn('Recuperar', dense: true, onTap: () => s.saveHabit(h..archived = false)),
                              ]),
                            ),
                        ],
                      ]),
                    ),
                  ),
                ]),
        ),
      ]);
    });
  }
}

class _HabitRow extends StatefulWidget {
  const _HabitRow({required this.habit, required this.narrow});
  final Habit habit;
  final bool narrow;
  @override
  State<_HabitRow> createState() => _HabitRowState();
}

class _HabitRowState extends State<_HabitRow> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final h = widget.habit;
    final today = dateOnly(DateTime.now());
    final count = h.countOn(today);
    final done = h.doneOn(today);
    final streak = h.currentStreak(today);
    final scheduled = h.scheduledOn(today);
    final sub = !scheduled
        ? 'Descansa hoy'
        : h.goal > 1
            ? '$count de ${h.goal}${h.unit.isEmpty ? '' : ' ${h.unit}'}'
            : (done ? 'Hecho' : (h.part == HabitPart.any ? 'Pendiente' : _partNames[h.part]!));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => HabitNav.open.value = h.id,
        onSecondaryTap: () => editHabit(context, h),
        child: AnimatedContainer(
          duration: Mo.fast,
          curve: Mo.ease,
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2),
          decoration: BoxDecoration(color: _h ? C.hover : Colors.transparent, borderRadius: BorderRadius.circular(R.md)),
          child: Row(children: [
            Opacity(
              opacity: scheduled ? 1 : .45,
              child: _HabitButton(habit: h, count: count, done: done, color: h.colorValue, onTap: () => s.habitTap(h, today)),
            ),
            const SizedBox(width: Sp.md + 2),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Glyph(h.emoji, color: h.colorValue, size: 14),
                  const SizedBox(width: Sp.sm),
                  Flexible(
                    child: Text(h.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          fontSize: Fs.md,
                          color: done ? C.muted : C.text,
                          decoration: done ? TextDecoration.lineThrough : null,
                          decorationColor: C.dim,
                        )),
                  ),
                ]),
                const SizedBox(height: 3),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
            ),
            if (!widget.narrow) ...[const SizedBox(width: Sp.lg), _WeekStrip(habit: h)],
            const SizedBox(width: Sp.lg),
            Tooltip(
              message: streak > 0 ? 'Racha: $streak días' : 'Sin racha',
              child: SizedBox(
                width: 40,
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Icon(streak > 0 ? IcF.flame : Ic.flame, size: 14, color: streak > 0 ? C.amber : C.ghost),
                  const SizedBox(width: 4),
                  Text('$streak',
                      style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: streak > 0 ? C.text2 : C.dim, fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Consistency extends StatelessWidget {
  const _Consistency({required this.habits});
  final List<Habit> habits;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    return LayoutBuilder(builder: (context, box) {
    final weeks = ((box.maxWidth - 2 * (Sp.lg + 2) - 26) / 18).floor().clamp(10, 53);
    final start = today.subtract(Duration(days: today.weekday - 1 + (weeks - 1) * 7));
    double ratio(DateTime d) {
      final sch = habits.where((h) => h.scheduledOn(d) && !h.createdAt.isAfter(d.add(const Duration(days: 1)))).toList();
      if (sch.isEmpty) return -1;
      return sch.where((h) => h.doneOn(d)).length / sch.length;
    }

    var perfect = 0;
    for (var i = 0; i < weeks * 7; i++) {
      final d = start.add(Duration(days: i));
      if (!d.isAfter(today) && ratio(d) == 1) perfect++;
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(Sp.lg + 2, Sp.lg, Sp.lg + 2, Sp.lg + 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
              child: Text('Constancia',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
          const SizedBox(width: Sp.sm),
          Text(perfect == 1 ? '1 día completo' : '$perfect días completos',
              style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: Sp.md + 2),
        LayoutBuilder(builder: (context, c) {
          final cell = ((c.maxWidth - 26) / weeks - 4).clamp(8.0, 16.0);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              for (var r = 0; r < 7; r++)
                SizedBox(
                  height: cell + 4,
                  width: 20,
                  child: r.isEven
                      ? Align(alignment: Alignment.centerLeft, child: Text(weekdayShort[r], style: const TextStyle(fontSize: 11, color: C.dim, fontWeight: FontWeight.w500, height: 1)))
                      : null,
                ),
            ]),
            const SizedBox(width: 6),
            for (var w = 0; w < weeks; w++)
              Column(children: [
                for (var r = 0; r < 7; r++)
                  Builder(builder: (_) {
                    final d = start.add(Duration(days: w * 7 + r));
                    final future = d.isAfter(today);
                    final v = future ? -1.0 : ratio(d);
                    return Tooltip(
                      message: future ? '' : '${fmtShortDay(d, today)} · ${v < 0 ? 'sin hábitos' : '${(v * 100).round()} %'}',
                      child: Container(
                        width: cell,
                        height: cell,
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: future ? Colors.transparent : (v <= 0 ? C.s4 : C.text.withValues(alpha: .18 + v * .6)),
                          borderRadius: BorderRadius.circular(3),
                          border: d == today ? Border.all(color: C.amber, width: 1.2) : (future ? Border.all(color: C.lineSoft) : null),
                        ),
                      ),
                    );
                  }),
              ]),
          ]);
        }),
      ]),
    );
    });
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.habit});
  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final c = habit.colorValue;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 6; i >= 0; i--)
        Builder(builder: (_) {
          final d = today.subtract(Duration(days: i));
          final done = habit.doneOn(d);
          final partial = habit.countOn(d) > 0 && !done;
          final sched = habit.scheduledOn(d);
          return Tooltip(
            message: '${toBeginningOfSentenceCase(DateFormat('EEEE d', 'es').format(d))} · ${done ? 'hecho' : (partial ? 'a medias' : (sched ? 'sin hacer' : 'descanso'))}',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => AppState.instance.habitTap(habit, d, set: done ? 0 : habit.goal),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 8),
                  child: AnimatedContainer(
                    duration: Mo.fast,
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: done ? c : (partial ? c.withValues(alpha: .3) : (sched ? C.s4 : Colors.transparent)),
                      borderRadius: BorderRadius.circular(R.xs - 1),
                      border: d == today ? Border.all(color: C.text2, width: 1.2) : (sched || done ? null : Border.all(color: C.line)),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
    ]);
  }
}

class _HabitButton extends StatefulWidget {
  const _HabitButton({required this.habit, required this.count, required this.done, required this.color, required this.onTap});
  final Habit habit;
  final int count;
  final bool done;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_HabitButton> createState() => _HabitButtonState();
}

class _HabitButtonState extends State<_HabitButton> {
  bool _h = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.habit.goal;
    final v = g <= 0 ? 0.0 : (widget.count / g).clamp(0.0, 1.0);
    final c = widget.color;
    return Tooltip(
      message: widget.done ? 'Desmarcar' : (g > 1 ? 'Sumar uno · mantén pulsado para escribir' : 'Marcar como hecho'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: () {
            haptic(!widget.done);
            widget.onTap();
          },
          onLongPress: g > 1
              ? () async {
                  final r = await askText(context, widget.habit.name, initial: '${widget.count}', hint: widget.habit.unit.isEmpty ? 'Cantidad' : 'Cantidad en ${widget.habit.unit}');
                  final n = int.tryParse(r ?? '');
                  if (n != null) AppState.instance.habitTap(widget.habit, DateTime.now(), set: n);
                }
              : null,
          child: AnimatedOpacity(
            opacity: _down ? .8 : 1,
            duration: const Duration(milliseconds: 90),
            child: SizedBox(
              width: 34,
              height: 34,
              child: Stack(alignment: Alignment.center, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.done ? 0 : v),
                  duration: Mo.slow,
                  curve: Mo.ease,
                  builder: (_, x, __) => CustomPaint(size: const Size(34, 34), painter: _RingPainter(x, c, _h ? C.faint : C.dim)),
                ),
                AnimatedContainer(
                  duration: Mo.base,
                  curve: Mo.ease,
                  width: widget.done ? 34 : 0,
                  height: widget.done ? 34 : 0,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                ),
                AnimatedSwitcher(
                  duration: Mo.fast,
                  child: widget.done
                      ? Icon(Ic.mCheckRounded, key: const ValueKey('d'), size: 19, color: onAccent(c))
                      : g > 1
                          ? Text('${widget.count}',
                              key: const ValueKey('n'),
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: widget.count > 0 ? C.text : C.faint, fontFeatures: const [FontFeature.tabularFigures()]))
                          : Icon(Ic.mCheckRounded, key: const ValueKey('o'), size: 16, color: _h ? C.muted : Colors.transparent),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.track);
  final double v;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);
    canvas.drawArc(r, 0, pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = track);
    if (v > 0) {
      canvas.drawArc(r, -pi / 2, pi * 2 * v.clamp(0, 1), false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.track != track;
}

class _Gallery extends StatelessWidget {
  const _Gallery();

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(Sp.xl), children: [
      const EmptyState(icon: Ic.flame, title: 'Empieza un hábito', subtitle: 'Elige uno de la galería o crea el tuyo con «Nuevo hábito».'),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Wrap(spacing: Sp.sm, runSpacing: Sp.sm, alignment: WrapAlignment.center, children: [
            for (final (name, emoji, color, goal, unit) in habitPresets)
              Hover(
                onTap: () => AppState.instance.saveHabit(Habit(id: newId(), name: name, emoji: emoji, color: color, goal: goal, unit: unit, createdAt: DateTime.now())),
                color: C.s4,
                padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
                builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
                  Glyph(emoji, color: Color(color), size: 15),
                  const SizedBox(width: Sp.sm),
                  Text(name, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.text2)),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }
}

const habitGlyphs = ['star', 'drop', 'book', 'leaf', 'person', 'moon', 'phoneOff', 'student', 'walk', 'apple', 'pen', 'barbell', 'music', 'brain', 'sun', 'coffee', 'money', 'heart', 'fire', 'target'];

Future<void> editHabit(BuildContext context, Habit? h) async {
  final s = AppState.instance;
  final name = TextEditingController(text: h?.name ?? '');
  final unit = TextEditingController(text: h?.unit ?? '');
  var emoji = h?.emoji ?? 'star';
  var color = h?.color ?? listColors[6];
  var goal = h?.goal ?? 1;
  var days = [...?h?.weekdays];
  var part = h?.part ?? HabitPart.any;
  var freq = (h?.everyDays ?? 0) > 1 ? 'every' : ((h?.timesPerWeek ?? 0) > 0 ? 'times' : 'days');
  var times = (h?.timesPerWeek ?? 0) > 0 ? h!.timesPerWeek : 3;
  var every = (h?.everyDays ?? 0) > 1 ? h!.everyDays : 2;
  int? reminder = h?.reminder;
  DateTime? end = h?.end;
  var target = h?.targetDays ?? 0;
  final r = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final tq = Tq.of(ctx);
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(h == null ? 'Nuevo hábito' : 'Editar hábito', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(controller: name, autofocus: h == null, decoration: const InputDecoration(hintText: 'Nombre')),
            const SizedBox(height: 12),
            GlyphPicker(value: emoji, color: Color(color), onChanged: (k) => set(() => emoji = k), keys: habitGlyphs),
            const SizedBox(height: 12),
            ColorDots(value: color, onChanged: (c) => set(() => color = c)),
            const SizedBox(height: 16),
            Text('Frecuencia', style: TextStyle(color: tq.muted, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              Pill(label: 'Días concretos', selected: freq == 'days', color: Color(color), onTap: () => set(() => freq = 'days')),
              Pill(label: 'Veces por semana', selected: freq == 'times', color: Color(color), onTap: () => set(() => freq = 'times')),
              Pill(label: 'Cada X días', selected: freq == 'every', color: Color(color), onTap: () => set(() => freq = 'every')),
            ]),
            const SizedBox(height: 10),
            if (freq == 'times')
              Row(children: [
                Text('$times veces a la semana'),
                const Spacer(),
                IconButton.filledTonal(onPressed: times > 1 ? () => set(() => times--) : null, icon: const Icon(Ic.mRemove, size: 18)),
                const SizedBox(width: 8),
                IconButton.filledTonal(onPressed: times < 6 ? () => set(() => times++) : null, icon: const Icon(Ic.mAdd, size: 18)),
              ]),
            if (freq == 'every')
              Row(children: [
                Text('Cada $every días'),
                const Spacer(),
                IconButton.filledTonal(onPressed: every > 2 ? () => set(() => every--) : null, icon: const Icon(Ic.mRemove, size: 18)),
                const SizedBox(width: 8),
                IconButton.filledTonal(onPressed: every < 60 ? () => set(() => every++) : null, icon: const Icon(Ic.mAdd, size: 18)),
              ]),
            if (freq == 'days')
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var d = 1; d <= 7; d++)
                Pressable(
                  onTap: () => set(() => days.contains(d) ? days.remove(d) : days.add(d)),
                  child: AnimatedContainer(
                    duration: springMs,
                    curve: spring,
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: days.isEmpty || days.contains(d) ? Color(color) : tq.surface2, shape: BoxShape.circle),
                    child: Text(weekdayShort[d - 1],
                        style: TextStyle(fontWeight: FontWeight.w500, color: days.isEmpty || days.contains(d) ? onAccent(Color(color)) : tq.text)),
                  ),
                ),
            ]),
            if (freq == 'days') Text(days.isEmpty ? 'Todos los días' : '${days.length} días a la semana', style: const TextStyle(color: C.muted, fontSize: Fs.xs)),
            const SizedBox(height: 16),
            Row(children: [
              const Text('Objetivo diario'),
              const Spacer(),
              IconButton.filledTonal(onPressed: goal > 1 ? () => set(() => goal--) : null, icon: const Icon(Ic.mRemove, size: 18)),
              SizedBox(width: 44, child: Text('$goal', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
              IconButton.filledTonal(onPressed: () => set(() => goal++), icon: const Icon(Ic.mAdd, size: 18)),
            ]),
            if (goal > 1) TextField(controller: unit, decoration: const InputDecoration(hintText: 'Unidad (vasos, páginas…)')),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final p in HabitPart.values)
                Pill(label: _partNames[p]!, selected: part == p, color: Color(color), onTap: () => set(() => part = p)),
            ]),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Ic.bell, size: 18),
              title: Text(reminder == null ? 'Sin aviso' : 'Aviso a las ${(reminder! ~/ 60).toString().padLeft(2, '0')}:${(reminder! % 60).toString().padLeft(2, '0')}'),
              trailing: reminder == null ? null : IconButton(icon: const Icon(Ic.mClose, size: 16), onPressed: () => set(() => reminder = null)),
              onTap: () async {
                final t = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: (reminder ?? 540) ~/ 60, minute: (reminder ?? 540) % 60));
                if (t != null) set(() => reminder = t.hour * 60 + t.minute);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Ic.target, size: 18),
              title: Text(target == 0 ? 'Sin objetivo de días' : 'Objetivo: $target días'),
              onTap: () async {
                final v = await showDialog<int>(
                  context: ctx,
                  builder: (c2) => SimpleDialog(title: const Text('Objetivo de días'), children: [
                    for (final n in [0, 7, 21, 30, 66, 100, 365])
                      SimpleDialogOption(onPressed: () => Navigator.pop(c2, n), child: Text(n == 0 ? 'Sin objetivo' : '$n días')),
                  ]),
                );
                if (v != null) set(() => target = v);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Ic.calendarX, size: 18),
              title: Text(end == null ? 'Sin fecha de fin' : 'Termina el ${DateFormat('d MMM y', 'es').format(end!)}'),
              trailing: end == null ? null : IconButton(icon: const Icon(Ic.mClose, size: 16), onPressed: () => set(() => end = null)),
              onTap: () async {
                final d = await showDatePicker(context: ctx, firstDate: DateTime.now(), lastDate: DateTime(2100), initialDate: end ?? DateTime.now().add(const Duration(days: 30)));
                if (d != null) set(() => end = d);
              },
            ),
            const SizedBox(height: 20),
            Row(children: [
              if (h != null) ...[
                TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Borrar', style: TextStyle(color: C.red))),
                TextButton(onPressed: () => Navigator.pop(ctx, 'archive'), child: const Text('Archivar')),
              ],
              const Spacer(),
              FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('Guardar')),
            ]),
          ]),
        ),
      );
    }),
  );
  if (!context.mounted) return;
  if (r == 'ok' && name.text.trim().isNotEmpty) {
    final x = h ?? Habit(id: newId(), name: '', createdAt: DateTime.now(), order: s.habits.length.toDouble());
    x
      ..name = name.text.trim()
      ..emoji = emoji
      ..color = color
      ..goal = goal
      ..unit = unit.text.trim()
      ..weekdays = freq == 'days' && days.length < 7 ? days : []
      ..timesPerWeek = freq == 'times' ? times : 0
      ..everyDays = freq == 'every' ? every : 0
      ..reminder = reminder
      ..end = end
      ..targetDays = target
      ..part = part;
    s.saveHabit(x);
  } else if (r == 'delete' && h != null) {
    s.deleteHabit(h);
    HabitNav.open.value = null;
    toast(context, 'Hábito borrado', undo: true);
  } else if (r == 'archive' && h != null) {
    s.saveHabit(h..archived = true, label: 'Archivar hábito');
    HabitNav.open.value = null;
  }
}

class HabitDetailPage extends StatefulWidget {
  const HabitDetailPage({super.key, required this.id});
  final String id;

  @override
  State<HabitDetailPage> createState() => _HabitDetailPageState();
}

const _moodIcons = [Ic.cloudRain, Ic.cloud, Ic.cloudSun, Ic.sun, Ic.sparkle];
const _moodNames = ['Muy mal', 'Mal', 'Normal', 'Bien', 'Genial'];

class _HabitDetailPageState extends State<HabitDetailPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  String _freq(Habit h) {
    if (h.timesPerWeek > 0) return '${h.timesPerWeek} veces por semana';
    if (h.everyDays > 1) return 'Cada ${h.everyDays} días';
    if (h.weekdays.isNotEmpty && h.weekdays.length < 7) return [for (final d in h.weekdays) weekdayShort[d - 1]].join(' · ');
    return 'Todos los días';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final h = s.habits[widget.id];
    if (h == null) return const SizedBox();
    final today = dateOnly(DateTime.now());
    final first = _month;
    final lead = (first.weekday - s.weekStart) % 7;
    final daysIn = DateTime(first.year, first.month + 1, 0).day;
    final total = h.log.values.fold<int>(0, (a, b) => a + b);
    final doneDays = h.log.keys.where((k) => h.doneOn(DateTime.parse(k))).length;
    final mood = h.mood[dayKey(today)];
    final color = h.colorValue;
    final doneToday = h.doneOn(today);

    Widget card({required Widget child, EdgeInsets padding = const EdgeInsets.all(Sp.lg)}) => Container(
          padding: padding,
          decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line), boxShadow: kDepth),
          child: child,
        );
    Widget title(String t, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: Row(children: [
            Expanded(child: Text(t, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text))),
            ?trailing,
          ]),
        );

    final calendar = card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        title(
          toBeginningOfSentenceCase(DateFormat('MMMM y', 'es').format(_month)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconBtn(Ic.chevronLeft, size: 28, iconSize: 14, tip: 'Mes anterior', onTap: () => setState(() => _month = DateTime(_month.year, _month.month - 1))),
            IconBtn(Ic.chevronRight, size: 28, iconSize: 14, tip: 'Mes siguiente', onTap: () => setState(() => _month = DateTime(_month.year, _month.month + 1))),
          ]),
        ),
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(child: Text(weekdayShort[(s.weekStart - 1 + i) % 7], textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: C.dim))),
        ]),
        const SizedBox(height: Sp.sm),
        for (var w = 0; w * 7 < lead + daysIn; w++)
          Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Builder(builder: (_) {
                  final n = w * 7 + i - lead + 1;
                  if (n < 1 || n > daysIn) return const SizedBox(height: 40);
                  final d = DateTime(first.year, first.month, n);
                  final done = h.doneOn(d);
                  final part = h.countOn(d) > 0 && !done;
                  final future = d.isAfter(today);
                  return MouseRegion(
                    cursor: future ? MouseCursor.defer : SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: future ? null : () => s.habitTap(h, d, set: done ? 0 : h.goal),
                      child: Center(
                        child: AnimatedContainer(
                          duration: Mo.fast,
                          width: 34,
                          height: 34,
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: done ? color.withValues(alpha: .9) : (part ? color.withValues(alpha: .25) : Colors.transparent),
                            borderRadius: BorderRadius.circular(R.sm),
                            border: d == today ? Border.all(color: C.text2, width: 1.2) : null,
                          ),
                          child: Text('$n',
                              style: TextStyle(
                                fontSize: Fs.xs,
                                fontWeight: FontWeight.w600,
                                color: done ? onAccent(color) : (future ? C.dim : C.text2),
                                fontFeatures: const [FontFeature.tabularFigures()],
                              )),
                        ),
                      ),
                    ),
                  );
                }),
              ),
          ]),
        if (h.targetDays > 0) ...[
          const SizedBox(height: Sp.md),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(minHeight: 4, value: (doneDays / h.targetDays).clamp(0, 1), color: color, backgroundColor: C.s5),
              ),
            ),
            const SizedBox(width: Sp.md),
            Text('$doneDays de ${h.targetDays} días', style: const TextStyle(fontSize: Fs.xs, color: C.muted, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ],
      ]),
    );

    final stats = GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: Sp.sm + 2,
      crossAxisSpacing: Sp.sm + 2,
      childAspectRatio: 1.7,
      children: [
        _Stat(label: 'Racha', value: '${h.currentStreak(today)}', icon: IcF.flame, color: C.amber),
        _Stat(label: 'Mejor racha', value: '${h.bestStreak()}', icon: Ic.trophy),
        _Stat(label: 'Últimos 30 días', value: '${(h.rate(today) * 100).round()} %', icon: Ic.chartPie),
        _Stat(label: h.unit.isEmpty || h.goal <= 1 ? 'Veces en total' : 'Total de ${h.unit}', value: '$total', icon: Ic.sigma),
      ],
    );

    final todayCard = card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        title('Hoy'),
        Btn(doneToday ? 'Hecho hoy' : 'Marcar hecho', icon: doneToday ? IcF.circleCheck : Ic.circleCheck, primary: !doneToday, onTap: () => s.habitTap(h, today, set: doneToday ? 0 : h.goal)),
        const SizedBox(height: Sp.lg),
        const Text('¿Cómo te ha ido?', style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
        const SizedBox(height: Sp.xs),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var m = 1; m <= 5; m++)
            IconBtn(_moodIcons[m - 1], tip: _moodNames[m - 1], on: mood == m, color: mood == m ? C.text : null, onTap: () => s.habitMood(h, today, mood == m ? null : m)),
        ]),
        const SizedBox(height: Sp.sm),
        _NoteField(habit: h),
      ]),
    );

    final history = h.notes.isEmpty
        ? null
        : card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              title('Notas', trailing: Text('${h.notes.length}', style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
              for (final k in (h.notes.keys.toList()..sort((a, b) => b.compareTo(a))).take(30))
                Padding(
                  padding: const EdgeInsets.only(bottom: Sp.md),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(toBeginningOfSentenceCase(DateFormat("EEEE d 'de' MMMM", 'es').format(DateTime.parse(k))), style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
                        const SizedBox(height: 3),
                        Text(h.notes[k]!, style: const TextStyle(fontSize: Fs.md, color: C.text2, height: 1.45)),
                      ]),
                    ),
                    if (h.mood[k] != null) ...[
                      const SizedBox(width: Sp.md),
                      Tooltip(message: _moodNames[h.mood[k]! - 1], child: Icon(_moodIcons[h.mood[k]! - 1], size: 16, color: C.faint)),
                    ],
                  ]),
                ),
            ]),
          );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: h.name,
        sub: [_freq(h), if (h.goal > 1) '${h.goal} ${h.unit.isEmpty ? 'veces' : h.unit} al día'].join(' · '),
        leading: IconBtn(Ic.chevronLeft, tip: 'Hábitos', onTap: () => HabitNav.open.value = null),
        actions: [
          Glyph(h.emoji, color: color, size: 16, boxed: true),
          const SizedBox(width: Sp.sm),
          Btn('Editar', icon: Ic.pencil, dense: true, onTap: () => editHabit(context, h)),
        ],
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 860;
          return ListView(padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xs, Sp.xl, Sp.x3), children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: wide
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: calendar),
                        const SizedBox(width: Sp.lg),
                        SizedBox(
                          width: 320,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            stats,
                            const SizedBox(height: Sp.lg),
                            todayCard,
                            if (history != null) ...[const SizedBox(height: Sp.lg), history],
                          ]),
                        ),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        stats,
                        const SizedBox(height: Sp.lg),
                        todayCard,
                        const SizedBox(height: Sp.lg),
                        calendar,
                        if (history != null) ...[const SizedBox(height: Sp.lg), history],
                      ]),
              ),
            ),
          ]);
        }),
      ),
    ]);
  }
}

class _NoteField extends StatefulWidget {
  const _NoteField({required this.habit});
  final Habit habit;

  @override
  State<_NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<_NoteField> {
  late final _c = TextEditingController(text: widget.habit.notes[dayKey(DateTime.now())] ?? '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Field(
      controller: _c,
      maxLines: null,
      hint: 'Nota de hoy: cómo fue, cómo te sentiste',
      onChanged: (v) {
        final h = widget.habit;
        final k = dayKey(DateTime.now());
        if (v.trim().isEmpty) {
          h.notes.remove(k);
        } else {
          h.notes[k] = v;
        }
        AppState.instance.saveHabit(h, label: 'Nota del hábito');
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon, this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.md, Sp.md, Sp.md),
        decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line), boxShadow: kDepth),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            Icon(icon, size: 14, color: color ?? C.faint),
            const SizedBox(width: 6),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500))),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.x2, color: C.text, height: 1.1, letterSpacing: -.5, fontFeatures: [FontFeature.tabularFigures()])),
          ),
        ]),
      );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Sp.xs + 2),
        decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line), boxShadow: kDepth),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}
