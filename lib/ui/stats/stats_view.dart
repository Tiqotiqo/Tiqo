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
import '../../logic/stats.dart';
import '../common.dart';
import '../glyph.dart';
import '../kit.dart';
import '../../app/lang.dart';

final _weekdays = Lang.es ? ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'] : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _tab = [FontFeature.tabularFigures()];

String _hm(int m) => m < 60 ? '$m min' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';

class StatsView extends StatefulWidget {
  const StatsView({super.key, this.onMenu});
  final VoidCallback? onMenu;
  static double debugScroll = 0;

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  int _days = 7;
  bool _allDone = false;
  late final _scroll = ScrollController(initialScrollOffset: StatsView.debugScroll);
  _Memo? _memo;
  bool _stale = true;

  String get _prev => switch (_days) { 7 => tr('last week', 'la semana pasada'), 30 => tr('the 30 days before', 'los 30 días anteriores'), 90 => tr('the 90 days before', 'los 90 días anteriores'), _ => tr('last year', 'el año pasado') };

  String get _period => switch (_days) { 7 => tr('this week', 'esta semana'), 30 => tr('these 30 days', 'estos 30 días'), 90 => tr('these 90 days', 'estos 90 días'), _ => tr('this year', 'este año') };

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
    final labels = _days <= 7 ? [for (var i = 0; i < _days; i++) weekdayShort[addDays(st.from, i).weekday - 1]] : null;
    final prioNames = [tr('No priority', 'Sin prioridad'), tr('Low', 'Baja'), tr('Medium', 'Media'), tr('High', 'Alta')];
    final onTime = memo.onTimePct;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: tr('Overview', 'Resumen'),
        sub: tr('What you\'ve done $_period and when you\'re most productive', 'Lo que has hecho $_period y cuándo rindes más'),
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
            final pad = c.maxWidth > 700 ? Sp.xl + 2 : Sp.lg;
            final wide = c.maxWidth - pad * 2 >= 820;
            Widget two(Widget a, Widget b, {int fa = 1, int fb = 1}) => wide
                ? IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(flex: fa, child: a),
                      const SizedBox(width: Sp.md),
                      Expanded(flex: fb, child: b),
                    ]),
                  )
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: Sp.md), b]);

            return ListView(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(pad, Sp.xs, pad, 120),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (st.overdue > 0) ...[_Overdue(n: st.overdue), const SizedBox(height: Sp.md)],

                      two(
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(tr('Tasks completed', 'Tareas completadas'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
                            const SizedBox(height: Sp.xs),
                            CountUp(st.done.length, style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -2, height: 1.05, fontFeatures: _tab)),
                            const SizedBox(height: Sp.sm),
                            _Delta(now: st.done.length, before: memo.prevDone, vs: _prev),
                            const SizedBox(height: 2),
                            Text(tr('${st.avgPerDay.toStringAsFixed(1)} per day · ${st.created} created', '${st.avgPerDay.toStringAsFixed(1)} al día · ${st.created} creadas'),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: _tab)),
                            const SizedBox(height: Sp.xl),
                            _Bars(values: st.perDay, color: C.green, labels: labels, highlight: _days - 1, height: 188, average: true),
                          ]),
                        ),
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            _Label(tr('At a glance', 'De un vistazo')),
                            const SizedBox(height: Sp.xs),
                            const SizedBox(height: Sp.xs),
                            _KeyRow(icon: Ic.clockCheck, label: tr('On time', 'A tiempo'), hint: tr('Done by their date', 'Hechas antes de su fecha'), value: onTime == null ? '–' : '$onTime %'),
                            _KeyRow(icon: Ic.timer, label: tr('Focus', 'Concentración'), hint: tr('Time in sessions', 'Tiempo en sesiones'), value: _hm(st.focusTotal)),
                            _KeyRow(icon: Ic.lightning, label: tr('Streak', 'Racha'), hint: tr('Best: ${st.bestStreak} days', 'Mejor: ${st.bestStreak} días'), value: '${st.streak} ${st.streak == 1 ? tr('day', 'día') : tr('days', 'días')}'),
                            if (destOn(Dest.habits)) _KeyRow(icon: Ic.flame, label: tr('Habits', 'Hábitos'), hint: tr('Days you kept them', 'Días cumplidos'), value: '${(st.habitRate * 100).round()} %'),
                            _KeyRow(icon: Ic.trophy, label: tr('Level ${st.level}', 'Nivel ${st.level}'), hint: tr('Points so far', 'Puntos ganados'), value: '${st.score} pts'),
                          ]),
                        ),
                        fa: 3,
                        fb: 2,
                      ),
                      const SizedBox(height: Sp.md),

                      two(
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _Head(tr('Focus per day', 'Concentración por día'), trailing: _hm(st.focusTotal)),
                            const SizedBox(height: Sp.lg),
                            if (st.focusTotal == 0)
                              SizedBox(
                                height: 132,
                                child: Center(
                                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                                    Text(tr('No sessions in this period', 'Sin sesiones en este periodo'), style: TextStyle(color: C.faint, fontSize: Fs.sm)),
                                    const SizedBox(height: Sp.md),
                                    Btn(tr('Start a session', 'Empezar una sesión'), icon: IcF.play, dense: true, onTap: () => Nav.instance.go(Dest.focus)),
                                  ]),
                                ),
                              )
                            else
                              _Bars(values: st.focusPerDay, color: C.amber, labels: labels, highlight: _days - 1, unit: ' min', height: 132),
                          ]),
                        ),
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _Head(tr('When you\'re most productive', 'Cuándo rindes más'),
                                sub: st.done.isEmpty ? tr('Complete tasks to see your rhythm.', 'Completa tareas para ver tu ritmo.') : tr('Your best day is ${_weekdays[st.bestWeekday]}; your best hour, ${st.bestHour}:00.', 'Tu mejor día es el ${_weekdays[st.bestWeekday]}; tu mejor hora, las ${st.bestHour}:00.')),
                            const SizedBox(height: Sp.lg),
                            _Bars(values: st.byWeekday, color: C.teal, labels: weekdayShort, highlight: st.done.isEmpty ? -1 : st.bestWeekday, height: 132),
                          ]),
                        ),
                      ),
                      const SizedBox(height: Sp.md),

                      if (st.done.isNotEmpty) ...[
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _Head(tr('By hour of the day', 'Por hora del día')),
                            const SizedBox(height: Sp.lg),
                            _Bars(values: st.byHour, color: C.violet, labels: [for (var h = 0; h < 24; h++) h % 3 == 0 ? '$h' : ''], highlight: st.bestHour, height: 96),
                          ]),
                        ),
                        const SizedBox(height: Sp.md),
                      ],

                      two(
                        _Card(
                          child: Builder(builder: (context) {
                            final made = memo.made, done = memo.done12;
                            final totalDone = memo.totalDone, totalMade = memo.totalMade;
                            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              _Head(tr('Last 12 weeks', 'Últimas 12 semanas'),
                                  sub: totalMade == 0 && totalDone == 0
                                      ? tr('No activity yet.', 'Aún no hay movimiento.')
                                      : (totalDone >= totalMade ? tr('You complete more than you add: your list is shrinking.', 'Completas más de lo que apuntas: tu lista se vacía.') : tr('You add more than you complete: your list is growing.', 'Apuntas más de lo que completas: tu lista crece.'))),
                              const SizedBox(height: Sp.lg),
                              _WeekPairs(done: done, made: made, today: st.today),
                              const SizedBox(height: Sp.md),
                              Row(children: [
                                _Legend(color: C.green, label: tr('Done ${totalDone.round()}', 'Hechas ${totalDone.round()}')),
                                const SizedBox(width: Sp.lg),
                                _Legend(color: C.ghost, label: tr('Created ${totalMade.round()}', 'Creadas ${totalMade.round()}')),
                              ]),
                            ]);
                          }),
                        ),
                        _Card(
                          child: Builder(builder: (context) {
                            final hs = memo.habits;
                            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              _Head(tr('Habits', 'Hábitos'), trailing: hs.isEmpty ? null : '${(st.habitRate * 100).round()} %'),
                              const SizedBox(height: Sp.md),
                              if (hs.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: Sp.xl),
                                  child: Column(children: [
                                    Text(tr('No habits yet', 'Sin hábitos todavía'), style: TextStyle(color: C.faint, fontSize: Fs.sm)),
                                    const SizedBox(height: Sp.md),
                                    Btn(tr('Create habit', 'Crear hábito'), icon: Ic.plus, dense: true, onTap: () => Nav.instance.go(Dest.habits)),
                                  ]),
                                )
                              else
                                for (final (h, rate, streak) in hs) _HabitRow(h: h, rate: rate, streak: streak),
                            ]);
                          }),
                        ),
                        fa: 3,
                        fb: 2,
                      ),
                      const SizedBox(height: Sp.md),

                      _Card(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _Head(tr('Last year', 'Último año'), trailing: tr('${memo.yearTotal} completed', '${memo.yearTotal} completadas')),
                          const SizedBox(height: Sp.lg),
                          _YearHeat(data: st.year, today: st.today, color: C.green, empty: C.s4),
                        ]),
                      ),
                      const SizedBox(height: Sp.md),

                      if (st.estimateMin > 0) ...[
                        _Card(
                          child: Row(children: [
                            const Icon(Ic.hourglass, size: 18, color: C.faint),
                            const SizedBox(width: Sp.md),
                            Expanded(
                              child: Text(
                                tr('You estimated ${_hm(st.estimateMin)} and logged ${_hm(st.realMin)} of Focus. ', 'Estimaste ${_hm(st.estimateMin)} y registraste ${_hm(st.realMin)} de Focus. ') +
                                (st.realMin > st.estimateMin * 1.2 ? tr('You usually take longer than you think.', 'Sueles tardar más de lo que calculas.') : (st.realMin < st.estimateMin * .8 ? tr('You\'re faster than you think.', 'Vas más rápido de lo que calculas.') : tr('Your estimates are on track.', 'Tus estimaciones van bien.'))),
                                style: const TextStyle(fontSize: Fs.sm, color: C.text2, height: 1.45),
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(height: Sp.md),
                      ],

                      Builder(builder: (context) {
                        final rankings = <Widget>[
                          if (st.done.isNotEmpty) ...[
                            _Card(child: _Ranking(title: tr('By list', 'Por lista'), m: st.byList, total: st.done.length, color: (n) => s.lists.values.where((l) => l.name == n).firstOrNull?.colorValue ?? C.blue)),
                            _Card(
                              child: _Ranking(
                                title: tr('By priority', 'Por prioridad'),
                                m: {for (var i = 3; i >= 0; i--) if (st.byPriority[i] > 0) prioNames[i]: st.byPriority[i]},
                                total: st.done.length,
                                sorted: false,
                                color: (n) => priorityColor(Priority.values[prioNames.indexOf(n)], C.dim),
                              ),
                            ),
                            if (st.byTag.isNotEmpty)
                              _Card(child: _Ranking(title: tr('By tag', 'Por etiqueta'), m: {for (final e in st.byTag.entries) '#${e.key}': e.value}, total: st.done.length, color: (n) => tagColor(n.substring(1)))),
                          ],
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
                        if (rankings.isEmpty) return doneCard;
                        // En ancho: los anillos apilados a la izquierda y lo hecho a la derecha, en vez de una tira larga.
                        if (!wide) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final r in rankings) ...[r, const SizedBox(height: Sp.md)], doneCard]);
                        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, r) in rankings.indexed) ...[if (i > 0) const SizedBox(height: Sp.md), r]])),
                          const SizedBox(width: Sp.md),
                          Expanded(child: doneCard),
                        ]);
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
    final before = addDays(st.from, -days);
    prevDone = s.tasks.values.where((t) => t.isDone && t.completedAt != null && !t.isNote && t.deletedAt == null && !dateOnly(t.completedAt!).isBefore(before) && dateOnly(t.completedAt!).isBefore(st.from)).length;
  }

  final Stats st;
  late final int? onTimePct;
  final made = List.filled(12, 0.0), done12 = List.filled(12, 0.0);
  late final double totalDone, totalMade;
  late final int yearTotal;
  late final List<(Habit, double, int)> habits;
  late final int prevDone;
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
      ]);
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Panel(padding: const EdgeInsets.all(Sp.lg + 2), r: R.lg, color: C.s3, child: child);
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text));
}

class _Head extends StatelessWidget {
  const _Head(this.title, {this.sub, this.trailing});
  final String title;
  final String? sub;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
          if (trailing != null) Text(trailing!, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: _tab)),
        ]),
        if (sub != null) ...[
          const SizedBox(height: 3),
          Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.4)),
        ],
      ]);
}

/// Icono dentro de un círculo, como las filas de Revolut: el círculo da sitio al icono y alinea la columna.
class _Round extends StatelessWidget {
  const _Round({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: C.s7, shape: BoxShape.circle),
        child: Icon(icon, size: 17, color: C.text2),
      );
}

class _KeyRow extends StatelessWidget {
  const _KeyRow({required this.icon, required this.label, required this.value, this.hint});
  final IconData icon;
  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 58,
        child: Row(children: [
          _Round(icon: icon),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
              if (hint != null) Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: _tab)),
            ]),
          ),
          const SizedBox(width: Sp.sm),
          Text(value, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, color: C.text, fontFeatures: _tab)),
        ]),
      );
}

/// Cuánto cambia frente al periodo anterior: flecha y cifra en verde o rojo, el resto en gris.
class _Delta extends StatelessWidget {
  const _Delta({required this.now, required this.before, required this.vs});
  final int now, before;
  final String vs;

  @override
  Widget build(BuildContext context) {
    final d = now - before;
    if (d == 0) return Text(tr('Same as $vs', 'Igual que $vs'), style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w600));
    final up = d > 0;
    final c = up ? C.green : C.red;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(up ? IcF.arrowUp : IcF.arrowDown, size: 14, color: c),
      const SizedBox(width: 3),
      Text('${d.abs()}', style: TextStyle(fontSize: Fs.sm, color: c, fontWeight: FontWeight.w700, fontFeatures: _tab)),
      Flexible(child: Text(tr(' ${up ? 'more' : 'fewer'} than $vs', ' ${up ? 'más' : 'menos'} que $vs'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w600))),
    ]);
  }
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
              child: Center(child: Glyph(h.emoji, size: 15, color: h.colorValue)),
            ),
          ),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
              Text(streak > 1 ? tr('$streak days in a row', '$streak días seguidos') : tr('No streak yet', 'Sin racha aún'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
            ]),
          ),
          Text('${(rate * 100).round()} %', style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, color: C.text, fontFeatures: _tab)),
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

class _Overdue extends StatelessWidget {
  const _Overdue({required this.n});
  final int n;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xs + 2, Sp.xs + 2, Sp.xs + 2),
        decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.lg)),
        child: Row(children: [
          const Icon(Ic.triangleAlert, size: 16, color: C.red),
          const SizedBox(width: Sp.sm + 2),
          Expanded(child: Text(n == 1 ? tr('You have 1 overdue task', 'Tienes 1 tarea vencida') : tr('You have $n overdue tasks', 'Tienes $n tareas vencidas'), style: const TextStyle(fontSize: Fs.sm, color: C.text2))),
          Btn(tr('View', 'Ver'), dense: true, ghost: true, onTap: () => Nav.instance.select(const Sel.smart(SmartList.today))),
        ]),
      );
}

class _Bars extends StatelessWidget {
  const _Bars({required this.values, required this.color, this.labels, this.highlight = -1, this.unit = '', this.height = 140, this.average = false});
  final List<int> values;
  final Color color;
  final List<String>? labels;
  final int highlight;
  final String unit;
  final double height;
  final bool average;

  @override
  Widget build(BuildContext context) {
    final step = values.length > 31 ? (values.length / 30).ceil() : 1;
    final shown = <int>[];
    for (var i = 0; i < values.length; i += step) {
      shown.add(values.skip(i).take(step).fold(0, (a, b) => a + b));
    }
    final hi = step == 1 ? highlight : (highlight < 0 ? -1 : shown.length - 1);
    final peak = shown.fold<int>(0, max);
    final top = max(1, peak);
    final avg = shown.isEmpty ? 0.0 : shown.fold<int>(0, (a, b) => a + b) / shown.length;
    final labelH = labels == null ? 0.0 : 20.0;
    final plotH = height - labelH;
    if (peak == 0) {
      return SizedBox(
        height: height,
        child: Center(child: Text(tr('Nothing in this period yet', 'Aún no hay nada en este periodo'), style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500))),
      );
    }
    final gap = shown.length > 20 ? 2.0 : (shown.length > 12 ? 4.0 : 0.0);

    final every = labels == null || shown.length <= 12 || labels!.any((l) => l.isEmpty) ? 1 : (shown.length / 7).ceil();
    final widest = labels == null ? 0.0 : labels!.fold<double>(0, (a, l) => max(a, l.length * 8.0 + 8));
    return SizedBox(
      height: height,
      child: Stack(children: [
        // Rejilla suave de cuatro líneas y el máximo a la derecha, como las gráficas de Revolut.
        for (var g = 0; g < 4; g++) Positioned(left: 0, right: 34, top: 14 + (plotH - 15) * g / 4, child: const Divider(height: 1, thickness: 1, color: C.line)),
        Positioned(
          right: 0,
          top: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.xs)),
            child: Text('$peak$unit', style: const TextStyle(fontSize: Fs.xxs, color: C.muted, fontWeight: FontWeight.w600, fontFeatures: _tab)),
          ),
        ),
        Positioned(left: 0, right: 34, top: plotH - 1, child: const Divider(height: 1, thickness: 1.5, color: C.lineStrong)),
        if (average && avg > 0)
          Positioned(
            left: 0,
            right: 34,
            top: 14 + (plotH - 15) * (1 - avg / top),
            child: Tooltip(message: 'Media: ${avg.toStringAsFixed(1)}$unit', child: const SizedBox(height: 1, child: CustomPaint(painter: _Dash()))),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 14, right: 34),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < shown.length; i++)
              Expanded(
                child: Tooltip(
                  message: '${shown[i]}$unit',
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: gap / 2),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: shown[i] / top),
                        duration: Mo.panel,
                        curve: Mo.ease,
                        builder: (_, v, __) => FractionallySizedBox(
                          widthFactor: shown.length <= 12 ? .62 : 1,
                          child: Container(
                            height: shown[i] == 0 ? 3 : max(4.0, (plotH - 15) * v),
                            decoration: BoxDecoration(
                              // La barra que importa en su color; las demás, en un tono apagado del mismo color.
                              color: shown[i] == 0 ? C.s4 : (i == hi || hi < 0 ? color : Color.lerp(color, C.s4, .72)),
                              borderRadius: BorderRadius.vertical(top: Radius.circular(shown.length <= 12 ? 6 : 3), bottom: const Radius.circular(2)),
                            ),
                          ),
                        ),
                      ),
                      if (labels != null)
                        SizedBox(
                          height: labelH,
                          child: i % every != 0 && i != hi
                              ? null
                              : OverflowBox(
                                  maxWidth: widest + 8,
                                  alignment: Alignment.bottomCenter,
                                  child: Text(labels![i],
                                      maxLines: 1,
                                      softWrap: false,
                                      style: TextStyle(fontSize: Fs.xxs, color: i == hi ? C.text2 : C.faint, fontWeight: i == hi ? FontWeight.w600 : FontWeight.w500)),
                                ),
                        ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _WeekPairs extends StatelessWidget {
  const _WeekPairs({required this.done, required this.made, required this.today});
  final List<double> done, made;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final top = max(1.0, [...done, ...made].reduce(max));
    final monday = addDays(today, -(today.weekday - 1));
    final fmt = DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code);
    const plot = 120.0;
    return SizedBox(
      height: plot + 22,
      child: Stack(children: [
        for (var i = 1; i <= 3; i++) Positioned(left: 0, right: 0, top: plot * (i - 1) / 3, child: const Divider(height: 1, thickness: 1, color: C.line)),
        Positioned(left: 0, right: 0, top: plot - 1, child: const Divider(height: 1, thickness: 1.5, color: C.lineStrong)),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < 12; i++)
            Expanded(
              child: Tooltip(
                message: tr('Week of ${fmt.format(addDays(monday, -7 * (11 - i))).replaceAll('.', '')} · ${done[i].round()} done · ${made[i].round()} created', 'Semana del ${fmt.format(addDays(monday, -7 * (11 - i))).replaceAll('.', '')} · ${done[i].round()} hechas · ${made[i].round()} creadas'),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  SizedBox(
                    height: plot,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (final (v, c) in [(done[i], C.green), (made[i], C.ghost)]) ...[
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: v / top),
                          duration: Mo.panel,
                          curve: Mo.ease,
                          builder: (_, k, _) => Container(
                            width: 9,
                            height: v == 0 ? 2 : max(3.0, (plot - 6) * k),
                            decoration: BoxDecoration(color: v == 0 ? C.s3 : c, borderRadius: const BorderRadius.vertical(top: Radius.circular(5), bottom: Radius.circular(2))),
                          ),
                        ),
                        const SizedBox(width: 3),
                      ],
                    ]),
                  ),
                  SizedBox(
                    height: 22,
                    child: i % 3 != 2 && i != 11
                        ? null
                        : OverflowBox(
                            maxWidth: 80,
                            alignment: Alignment.bottomCenter,
                            child: Text(i == 11 ? tr('This', 'Esta') : fmt.format(addDays(monday, -7 * (11 - i))).replaceAll('.', ''),
                                maxLines: 1, softWrap: false, style: TextStyle(fontSize: Fs.xxs, color: i == 11 ? C.text2 : C.faint, fontWeight: i == 11 ? FontWeight.w600 : FontWeight.w500)),
                          ),
                  ),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _Dash extends CustomPainter {
  const _Dash();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = C.dim
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, 0), Offset(min(x + 3, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_Dash old) => false;
}

class _Ranking extends StatelessWidget {
  const _Ranking({required this.title, required this.m, required this.total, required this.color, this.sorted = true});
  final String title;
  final Map<String, int> m;
  final int total;
  final Color Function(String) color;
  final bool sorted;

  @override
  Widget build(BuildContext context) {
    final entries = m.entries.toList();
    if (sorted) entries.sort((a, b) => b.value.compareTo(a.value));
    final shown = entries.take(5).toList();
    final sum = max(1, entries.fold<int>(0, (a, e) => a + e.value));
    final lead = shown.isEmpty ? null : shown.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Cabecera como las tarjetas de gastos de Revolut: dato a la izquierda, anillo a la derecha.
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
            const SizedBox(height: Sp.xs),
            if (lead != null) ...[
              FitText(lead.key, minScale: .7, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4)),
              const SizedBox(height: 2),
              Text(tr('${lead.value} of $sum tasks', '${lead.value} de $sum tareas'), style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: _tab)),
            ] else
              Text(tr('Nothing yet.', 'Nada todavía.'), style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
          ]),
        ),
        const SizedBox(width: Sp.md),
        SizedBox(
          width: 76,
          height: 76,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Mo.slow * 2,
            curve: Mo.settle,
            builder: (_, k, _) => CustomPaint(
              painter: _Ring(segments: [for (final e in entries) (e.value / sum * k, color(e.key))]),
              child: Center(
                child: lead == null
                    ? null
                    : Text('${(lead.value / sum * 100 * k).round()} %', style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.text, fontFeatures: _tab)),
              ),
            ),
          ),
        ),
      ]),
      const SizedBox(height: Sp.md),
      for (final e in shown)
        SizedBox(
          height: 32,
          child: Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color(e.key), shape: BoxShape.circle)),
            const SizedBox(width: Sp.sm + 2),
            Expanded(child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.text2, fontWeight: FontWeight.w500))),
            Text('${e.value}', style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: C.text, fontFeatures: _tab)),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48),
              child: Text('${(e.value / sum * 100).round()} %', maxLines: 1, softWrap: false, textAlign: TextAlign.end, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: _tab)),
            ),
          ]),
        ),
    ]);
  }
}

class _YearHeat extends StatelessWidget {
  const _YearHeat({required this.data, required this.today, required this.color, required this.empty});
  final Map<DateTime, int> data;
  final DateTime today;
  final Color color;
  final Color empty;

  @override
  Widget build(BuildContext context) {
    final peak = data.values.fold<int>(1, max);
    final start = addDays(today, -(52 * 7 + today.weekday - 1));
    Color shade(int n) => n == 0 ? empty : color.withValues(alpha: .25 + .75 * n / peak);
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
                          style: const TextStyle(fontSize: Fs.xxs, color: C.faint)),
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
                        child: Container(
                          width: cell,
                          height: cell,
                          margin: const EdgeInsets.all(1.5),
                          decoration: BoxDecoration(
                            color: shade(n),
                            borderRadius: BorderRadius.circular(2.5),
                            border: day == today ? Border.all(color: C.amber, width: 1) : null,
                          ),
                        ),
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
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(color: f == 0 ? empty : color.withValues(alpha: .25 + .75 * f / 4), borderRadius: BorderRadius.circular(2)),
            ),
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
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Done', 'Lo hecho'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
              const SizedBox(height: Sp.xs),
              Text(list.length == 1 ? tr('1 task', '1 tarea') : tr('${list.length} tasks', '${list.length} tareas'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4, fontFeatures: _tab)),
            ]),
          ),
          // El icono (no su caja) acaba en el mismo borde que la columna de horas.
          Transform.translate(offset: const Offset(8, -6), child: IconBtn(Ic.copy, tip: tr('Copy summary', 'Copiar resumen'), onTap: onCopy)),
        ]),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Sp.md),
            child: Text(tr('You haven\'t completed anything in this period yet.', 'Aún no has completado nada en este periodo.'), style: const TextStyle(color: C.faint, fontSize: Fs.sm)),
          ),
        for (final e in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: Sp.md, bottom: 2),
            child: Text(_day(e.key), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
          ),
          for (final t in e.value)
            SizedBox(
              height: 34,
              child: Row(children: [
                Icon(IcF.circleCheck, size: 16, color: s.colorOf(t)),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2))),
                const SizedBox(width: Sp.md),
                Text(fmtTime(t.completedAt!), style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontFeatures: _tab)),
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
      ]),
    );
  }
}
