import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/stats.dart';
import '../common.dart';
import '../dots.dart';
import '../glyph.dart';
import '../kit.dart';
import '../today/day_sentence.dart';
import 'stats_flow.dart';
import '../../app/lang.dart';

final _weekdays = Lang.es ? ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'] : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _tab = [FontFeature.tabularFigures()];

class StatsView extends StatefulWidget {
  const StatsView({super.key, this.onMenu});
  final VoidCallback? onMenu;
  static double debugScroll = 0;

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  int _days = 7;
  bool _allDone = false, _focus = false;
  late final _scroll = ScrollController(initialScrollOffset: StatsView.debugScroll);
  _Memo? _memo;
  bool _stale = true;

  String get _prev => switch (_days) { 7 => tr('last week', 'la semana pasada'), 30 => tr('the 30 days before', 'los 30 días anteriores'), 90 => tr('the 90 days before', 'los 90 días anteriores'), _ => tr('last year', 'el año pasado') };

  void _invalidate() => _stale = true;

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_invalidate);
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_invalidate);
    _scroll.dispose();
    super.dispose();
  }

  _Memo _data(AppState s) {
    final m = _memo;
    if (!_stale && m != null && m.st.days == _days && m.st.today == dateOnly(DateTime.now())) return m;
    _stale = false;
    return _memo = _Memo(s, _days);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final memo = _data(s);
    final st = memo.st;
    final prioNames = [tr('No priority', 'Sin prioridad'), tr('Low', 'Baja'), tr('Medium', 'Media'), tr('High', 'Alta')];
    final onTime = memo.onTimePct;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: tr('Overview', 'Resumen'),
        phoneSub: '',
        onMenu: widget.onMenu,
        maxWidth: 1080,
        actions: [
          SizedBox(
            width: 300,
            child: SegTabs<int>(
              dense: true,
              items: [(7, tr('7 days', '7 días'), null), (30, tr('30 days', '30 días'), null), (90, tr('90 days', '90 días'), null), (365, tr('Year', 'Año'), null)],
              value: _days,
              onChanged: (v) => setState(() => _days = v),
            ),
          ),
        ],
      ),
      Expanded(
        child: EdgeFade(
          top: 24,
          bottom: 48,
          child: LayoutBuilder(builder: (context, c) {
            const gap = 44.0;
            final pad = c.maxWidth > 700 ? Sp.xl + 2 : Sp.lg;
            final wide = c.maxWidth - pad * 2 >= 820;
            Widget two(Widget a, Widget b) => wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: a),
                      const SizedBox(width: gap),
                      Expanded(child: b),
                    ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: gap), b]);

            return ListView(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(pad, Sp.xs, pad, 120),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _Story(memo: memo, prev: _prev),
                      const SizedBox(height: Sp.x3),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: 240,
                          child: SegTabs<bool>(dense: true, items: [(false, tr('Tasks', 'Tareas'), null), (true, tr('Focus', 'Concentración'), null)], value: _focus, onChanged: (v) => setState(() => _focus = v)),
                        ),
                      ),
                      const SizedBox(height: Sp.lg),
                      FlowChart(
                        data: _focus ? memo.focus : memo.tasks,
                        vs: _prev,
                        empty: _focus
                            ? Column(mainAxisSize: MainAxisSize.min, children: [
                                Text(tr('No sessions in this period', 'Sin sesiones en este periodo'), style: TextStyle(color: C.faint, fontSize: Fs.md, fontWeight: FontWeight.w500)),
                                const SizedBox(height: Sp.md),
                                Btn(tr('Start a session', 'Empezar una sesión'), icon: IcF.play, dense: true, onTap: () => Nav.instance.go(Dest.focus)),
                              ])
                            : null,
                      ),
                      const SizedBox(height: gap),
                      _Figures(wide: wide, items: [
                        (tr('Focus', 'Concentración'), statTime(st.focusTotal), st.focusTotal == 0 ? tr('No sessions yet', 'Aún sin sesiones') : tr('${statTime((st.focusTotal / _days).round())} a day', '${statTime((st.focusTotal / _days).round())} al día')),
                        (tr('On time', 'A tiempo'), onTime == null ? '–' : '$onTime %', tr('${st.onTime} of ${st.dated} with a date', '${st.onTime} de ${st.dated} con fecha')),
                        (tr('Streak', 'Racha'), '${st.streak} ${st.streak == 1 ? tr('day', 'día') : tr('days', 'días')}', st.streak > 0 && st.streak >= st.bestStreak ? tr('Your best so far', 'La mejor hasta ahora') : tr('Best: ${st.bestStreak}', 'Mejor: ${st.bestStreak}')),
                        (tr('Level ${st.level}', 'Nivel ${st.level}'), '${st.score}', tr('points so far', 'puntos ganados')),
                      ]),
                      const SizedBox(height: gap),
                      two(
                        _Part(
                          title: tr('When you do it', 'Cuándo lo haces'),
                          child: RhythmChart(done: st.done, rest: st.done.isEmpty ? tr('Complete tasks to see your rhythm.', 'Completa tareas para ver tu ritmo.') : tr('Mostly on ${_weekdays[st.bestWeekday]}s, around ${st.bestHour}:00.', 'Sobre todo los ${_weekdays[st.bestWeekday]}, hacia las ${st.bestHour}:00.')),
                        ),
                        _Part(
                          title: tr('Last 12 weeks', 'Últimas 12 semanas'),
                          child: BalanceChart(
                            done: memo.done12,
                            made: memo.made,
                            today: st.today,
                            rest: memo.totalMade == 0 && memo.totalDone == 0
                                ? tr('No activity yet.', 'Aún no hay movimiento.')
                                : (memo.totalDone >= memo.totalMade ? tr('You complete more than you add: your list is shrinking.', 'Completas más de lo que apuntas: tu lista se vacía.') : tr('You add more than you complete: your list is growing.', 'Apuntas más de lo que completas: tu lista crece.')),
                          ),
                        ),
                      ),
                      const SizedBox(height: gap),
                      _Part(
                        title: tr('Last year', 'Último año'),
                        meta: tr('${memo.yearTotal} completed', '${memo.yearTotal} completadas'),
                        child: _YearHeat(data: st.year, today: st.today, color: pigment(C.blue)),
                      ),
                      const SizedBox(height: gap),
                      Builder(builder: (context) {
                        final prio = [for (var i = 3; i >= 0; i--) if (st.byPriority[i] > 0) (prioNames[i], st.byPriority[i], priorityColor(Priority.values[i], C.dim))];
                        final tags = st.byTag.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
                        final hs = memo.habits;
                        final left = <Widget>[
                          if (prio.length > 1) ShareLine(title: tr('By priority', 'Por prioridad'), parts: prio),
                          if (tags.length > 1) ShareLine(title: tr('By tag', 'Por etiqueta'), parts: [for (final e in tags) ('#${e.key}', e.value, tagColor(e.key))]),
                          if (st.estimateMin > 0 && st.realMin > 0)
                            Text(
                              tr('You estimated ${statTime(st.estimateMin)} and logged ${statTime(st.realMin)} of Focus. ', 'Estimaste ${statTime(st.estimateMin)} y registraste ${statTime(st.realMin)} de Focus. ') +
                                  (st.realMin > st.estimateMin * 1.2 ? tr('You usually take longer than you think.', 'Sueles tardar más de lo que calculas.') : (st.realMin < st.estimateMin * .8 ? tr('You\'re faster than you think.', 'Vas más rápido de lo que calculas.') : tr('Your estimates are on track.', 'Tus estimaciones van bien.'))),
                              style: TextStyle(fontSize: Fs.md, color: C.muted, height: 1.45, fontWeight: FontWeight.w500),
                            ),
                          if (hs.isNotEmpty && destOn(Dest.habits))
                            _Part(title: tr('Habits', 'Hábitos'), meta: '${(st.habitRate * 100).round()} %', child: Column(children: [for (final (h, rate, streak) in hs) _HabitRow(h: h, rate: rate, streak: streak)])),
                        ];
                        final doneCard = _DoneCard(
                          done: st.done,
                          all: _allDone,
                          today: st.today,
                          onToggle: () => setState(() => _allDone = !_allDone),
                          onCopy: () {
                            Clipboard.setData(ClipboardData(text: s.summary(st.from, addDays(st.today, 1))));
                            toast(context, tr('Summary copied', 'Resumen copiado'));
                          },
                        );
                        if (left.isEmpty) return doneCard;
                        final col = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, r) in left.indexed) ...[if (i > 0) const SizedBox(height: Sp.x3), r]]);
                        return two(col, doneCard);
                      }),
                    ]),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    ]);
  }
}

class _Memo {
  _Memo(AppState s, int days) : st = Stats(s, days) {
    final dated = st.done.where((t) => t.due != null).toList();
    final ok = dated.where((t) => !dateOnly(t.completedAt!).isAfter(dateOnly(t.due!))).length;
    onTimePct = dated.isEmpty ? null : (ok / dated.length * 100).round();
    final monday = addDays(st.today, -(st.today.weekday - 1));
    int wk(DateTime d) {
      final diff = calDays(d, monday) + d.weekday - 1;
      return diff < 0 ? 12 : 11 - diff ~/ 7;
    }
    for (final t in s.tasks.values) {
      if (t.isNote || t.template || t.deletedAt != null) continue;
      final a = wk(t.createdAt);
      if (a >= 0 && a < 12) made[a]++;
      if (t.isDone && t.completedAt != null) {
        final b = wk(t.completedAt!);
        if (b >= 0 && b < 12) done12[b]++;
      }
    }
    totalDone = done12.fold<double>(0, (a, b) => a + b);
    totalMade = made.fold<double>(0, (a, b) => a + b);
    yearTotal = st.year.values.fold<int>(0, (a, b) => a + b);
    habits = [for (final h in s.activeHabits.take(7)) (h, h.rate(st.today, days: days), h.currentStreak(st.today))];
    for (final t in s.tasks.values) {
      if (!t.isDone || t.completedAt == null || t.isNote || t.template || t.deletedAt != null) continue;
      final l = s.listOf(t);
      tasks.add(dateOnly(t.completedAt!), l?.name ?? tr('Inbox', 'Bandeja de entrada'), l?.colorValue ?? C.blue, 1);
    }
    for (final x in s.sessions.values) {
      final sub = x.subjectId == null ? null : Vault.instance.subjects[x.subjectId];
      final t = x.taskId == null ? null : s.tasks[x.taskId], l = t == null ? null : s.listOf(t);
      focus.add(dateOnly(x.start), sub?.name ?? l?.name ?? tr('Free session', 'Sesión libre'), sub != null ? Color(sub.color) : (l?.colorValue ?? Dk.amber), x.minutes);
    }
  }

  final Stats st;
  late final int? onTimePct;
  final made = List.filled(12, 0.0), done12 = List.filled(12, 0.0);
  late final double totalDone, totalMade;
  late final int yearTotal;
  late final List<(Habit, double, int)> habits;
  late final tasks = FlowData(st.days, st.today, minutes: false), focus = FlowData(st.days, st.today, minutes: true);
}

class _Story extends StatelessWidget {
  const _Story({required this.memo, required this.prev});
  final _Memo memo;
  final String prev;

  @override
  Widget build(BuildContext context) {
    final st = memo.st, n = st.done.length, diff = n - memo.tasks.totalBefore;
    var o = 0;
    TextSpan grey(String t) => TextSpan(text: t, style: SentenceText.grey);
    InlineSpan fact(IconData i, String t, {Color? tint, VoidCallback? tap}) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: i, text: t, tint: tint ?? C.text, order: o++, onTap: tap));
    return SentenceText([
      if (n == 0)
        grey(tr('Nothing finished in this period yet. ', 'Aún no has acabado nada en este periodo. '))
      else ...[
        grey(tr('You finished ', 'Has acabado ')),
        fact(Ic.circleCheck, n == 1 ? tr('1 task', '1 tarea') : tr('$n tasks', '$n tareas')),
        if (memo.tasks.totalBefore == 0) grey('. ') else grey(diff == 0 ? tr(', the same as $prev. ', ', igual que $prev. ') : tr(', ${diff.abs()} ${diff > 0 ? 'more' : 'fewer'} than $prev. ', ', ${diff.abs()} ${diff > 0 ? 'más' : 'menos'} que $prev. ')),
        if (n > 2) ...[
          grey(tr('Your best day is ', 'Tu mejor día es el ')),
          fact(Ic.calendar, _weekdays[st.bestWeekday]),
          grey(tr(' and your best hour ', ' y tu mejor hora, las ')),
          fact(Ic.clock, '${st.bestHour}:00'),
          grey('. '),
        ],
      ],
      if (st.overdue > 0) ...[
        grey(tr('Still ', 'Te quedan ')),
        fact(Ic.clockAlert, Lang.es ? '${st.overdue} ${st.overdue == 1 ? 'vencida' : 'vencidas'}' : '${st.overdue} overdue', tint: C.late, tap: () => Nav.instance.select(const Sel.smart(SmartList.today))),
        grey('.'),
      ],
    ]);
  }
}

class _Figures extends StatelessWidget {
  const _Figures({required this.items, required this.wide});
  final List<(String, String, String)> items;
  final bool wide;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / (wide ? items.length : 2);
        return Wrap(runSpacing: Sp.xl, children: [
          for (final (name, value, note) in items)
            SizedBox(
              width: w,
              child: Padding(
                padding: const EdgeInsets.only(right: Sp.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted)),
                  const SizedBox(height: Sp.xs),
                  FitText(value, minScale: .6, style: TextStyle(fontSize: Fs.x3, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -1.1, color: C.text, fontFeatures: _tab)),
                  const SizedBox(height: 2),
                  Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: _tab)),
                ]),
              ),
            ),
        ]);
      });
}

class _Part extends StatelessWidget {
  const _Part({required this.title, required this.child, this.meta});
  final String title;
  final String? meta;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text))),
          if (meta != null) ...[const SizedBox(width: Sp.md), Text(meta!, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: _tab))],
        ]),
        const SizedBox(height: Sp.sm),
        child,
      ]);
}

/// Un hábito: su icono dentro de un anillo que se llena con lo cumplido.
class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.h, required this.rate, required this.streak});
  final Habit h;
  final double rate;
  final int streak;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 54,
        child: Row(children: [
          SizedBox(
            width: 38,
            height: 38,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: rate.clamp(0, 1).toDouble()),
              duration: Mo.slow * 2,
              curve: Mo.settle,
              builder: (_, v, child) => CustomPaint(painter: _Ring(segments: [(v, h.colorValue)], stroke: 3.5, gap: 0), child: child),
              child: Center(child: Glyph(h.emoji, size: 15, color: C.ink(h.colorValue))),
            ),
          ),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
              Text(streak > 1 ? tr('$streak days in a row', '$streak días seguidos') : tr('No streak yet', 'Sin racha aún'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
            ]),
          ),
          Text('${(rate * 100).round()} %', style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, color: C.text, fontFeatures: _tab)),
        ]),
      );
}

/// Anillo por segmentos (fracciones de 0 a 1 que suman como mucho 1), con un hueco entre ellos.
class _Ring extends CustomPainter {
  const _Ring({required this.segments, this.stroke = 8, this.gap = .035});
  final List<(double, Color)> segments;
  final double stroke;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = C.s6;
    canvas.drawArc(r, 0, 2 * pi, false, track);
    final many = segments.where((x) => x.$1 > 0).length > 1;
    var a = -pi / 2;
    for (final (f, c) in segments) {
      if (f <= 0) continue;
      final sweep = 2 * pi * f;
      final g = many ? 2 * pi * gap : 0.0;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = c;
      if (sweep - g > 0.001) canvas.drawArc(r, a + g / 2, sweep - g, false, p);
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(_Ring old) => old.segments != segments || old.stroke != stroke;
}

class _YearHeat extends StatelessWidget {
  const _YearHeat({required this.data, required this.today, required this.color});
  final Map<DateTime, int> data;
  final DateTime today;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final peak = data.values.fold<int>(1, max);
    final start = addDays(today, -(52 * 7 + today.weekday - 1));
    Widget dot(double f, double cell, {bool ring = false}) => Container(
          width: cell,
          height: cell,
          margin: const EdgeInsets.all(1.5),
          alignment: Alignment.center,
          decoration: ring ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.text, width: 1)) : null,
          child: Container(
            width: max(1.5, cell * (f == 0 ? .3 : .45 + .5 * f) - (ring ? 3 : 0)),
            height: max(1.5, cell * (f == 0 ? .3 : .45 + .5 * f) - (ring ? 3 : 0)),
            decoration: BoxDecoration(color: f == 0 ? C.s7 : Color.lerp(dotRest, dotInk(color), f), shape: BoxShape.circle),
          ),
        );
    return LayoutBuilder(builder: (context, c) {
      final cell = ((c.maxWidth - 53 * 3) / 53).clamp(6.0, 18.0);
      final col = cell + 3;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              height: 18,
              width: col * 53,
              child: Stack(children: [
                for (var w = 0; w < 53; w++)
                  if (addDays(start, w * 7).day <= 7)
                    Positioned(
                      left: w * col,
                      child: Text(DateFormat('MMM', Lang.code).format(addDays(start, w * 7)).replaceAll('.', ''),
                          style: TextStyle(fontSize: Fs.xxs, color: C.faint)),
                    ),
              ]),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var w = 0; w < 53; w++)
                Column(children: [
                  for (var d = 0; d < 7; d++)
                    Builder(builder: (_) {
                      final day = addDays(start, w * 7 + d);
                      if (day.isAfter(today)) return SizedBox(width: col, height: col);
                      final n = data[day] ?? 0;
                      return Tooltip(
                        message: '${DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(day)} · $n ${n == 1 ? tr('completed', 'completada') : tr('completed', 'completadas')}',
                        child: dot(n / peak, cell, ring: day == today),
                      );
                    }),
                ]),
            ]),
          ]),
        ),
        const SizedBox(height: Sp.md),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Text(tr('Less', 'Menos'), style: TextStyle(fontSize: Fs.xxs, color: C.faint)),
          const SizedBox(width: 6),
          for (final f in [0, 1, 2, 3, 4])
            dot(f / 4, 11),
          const SizedBox(width: 6),
          Text(tr('More', 'Más'), style: TextStyle(fontSize: Fs.xxs, color: C.faint)),
        ]),
      ]);
    });
  }
}

/// Lo hecho, agrupado por día y corto: las seis últimas y un botón para ver el resto, en vez de una lista de 80 filas.
class _DoneCard extends StatelessWidget {
  const _DoneCard({required this.done, required this.all, required this.today, required this.onToggle, required this.onCopy});
  final List<Task> done;
  final bool all;
  final DateTime today;
  final VoidCallback onToggle, onCopy;

  static const _few = 6;

  String _day(DateTime d) {
    if (d == today) return tr('Today', 'Hoy');
    if (d == addDays(today, -1)) return tr('Yesterday', 'Ayer');
    return toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(d));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final list = [...done]..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
    final shown = all ? list.take(200).toList() : list.take(_few).toList();
    final groups = <DateTime, List<Task>>{};
    for (final t in shown) {
      groups.putIfAbsent(dateOnly(t.completedAt!), () => []).add(t);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Done', 'Lo hecho'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text)),
              const SizedBox(height: Sp.xs),
              Text(list.length == 1 ? tr('1 task', '1 tarea') : tr('${list.length} tasks', '${list.length} tareas'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: _tab)),
            ]),
          ),
          // El icono (no su caja) acaba en el mismo borde que la columna de horas.
          Transform.translate(offset: const Offset(8, -6), child: IconBtn(Ic.copy, tip: tr('Copy summary', 'Copiar resumen'), onTap: onCopy)),
        ]),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Sp.md),
            child: Text(tr('You haven\'t completed anything in this period yet.', 'Aún no has completado nada en este periodo.'), style: TextStyle(color: C.faint, fontSize: Fs.sm)),
          ),
        for (final e in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: Sp.md, bottom: 2),
            child: Text(_day(e.key), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
          ),
          for (final t in e.value)
            SizedBox(
              height: 34,
              child: Row(children: [
                Icon(IcF.circleCheck, size: 16, color: pigment(s.colorOf(t))),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2))),
                const SizedBox(width: Sp.md),
                Text(fmtTime(t.completedAt!), style: TextStyle(color: C.faint, fontSize: Fs.xs, fontFeatures: _tab)),
              ]),
            ),
        ],
        if (list.length > _few) ...[
          const SizedBox(height: Sp.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: Btn(all ? tr('Show less', 'Ver menos') : tr('See all ${list.length}', 'Ver las ${list.length}'), dense: true, onTap: onToggle),
          ),
        ],
      ]);
  }
}
