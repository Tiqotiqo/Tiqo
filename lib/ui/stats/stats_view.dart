import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/nav_place.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/stats.dart';
import '../../logic/study_now.dart';
import '../../mobile/m_kit.dart' show M;
import '../common.dart';
import '../dots.dart';
import '../glyph.dart';
import '../kit.dart';
import '../study/study_view.dart' show openStudy;
import '../today/day_sentence.dart';
import 'brush.dart';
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

class _StatsViewState extends State<StatsView> with KeepsPlace {
  @override
  Dest get section => Dest.stats;
  @override
  Object? readPlace() => _days;
  @override
  void restorePlace(Object place) => _days = place as int;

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
        title: tr('Stats', 'Estadísticas'),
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
                                if (memo.next == null) ...[
                                  const SizedBox(height: Sp.md),
                                  Btn(tr('Start a session', 'Empezar una sesión'), icon: IcF.play, dense: true, fill: _onPage(context), onTap: () => Nav.instance.go(Dest.focus)),
                                ],
                              ])
                            : null,
                      ),
                      if (_focus && memo.next != null)
                        _Ask(memo.next!.why, tr('Study ${memo.next!.topic?.name ?? memo.next!.subject!.name}', 'Estudiar ${memo.next!.topic?.name ?? memo.next!.subject!.name}'), IcF.play, () => openStudy(memo.next!.subject!, topic: memo.next!.topic)),
                      const SizedBox(height: gap),
                      _Figures(wide: wide, items: [
                        (tr('Focus', 'Concentración'), statTime(st.focusTotal), memo.focusNote),
                        (tr('On time', 'A tiempo'), onTime == null ? '–' : '$onTime %', memo.onTimeNote ?? tr('${st.onTime} of ${st.dated} with a date', '${st.onTime} de ${st.dated} con fecha')),
                        (tr('Streak', 'Racha'), '${st.streak} ${st.streak == 1 ? tr('day', 'día') : tr('days', 'días')}', st.streak > 0 && st.streak >= st.bestStreak ? tr('Your best so far', 'La mejor hasta ahora') : tr('Best: ${st.bestStreak}', 'Mejor: ${st.bestStreak}')),
                        (tr('Level ${st.level}', 'Nivel ${st.level}'), '${st.score}', tr('points so far', 'puntos ganados')),
                      ]),
                      const SizedBox(height: gap),
                      two(
                        _Part(
                          title: tr('When do you get things done?', '¿Cuándo te cunde más?'),
                          action: st.done.isEmpty ? null : (tr('Start a session', 'Empezar una sesión'), IcF.play, () => Nav.instance.go(Dest.focus)),
                          child: RhythmChart(done: st.done, rest: st.done.isEmpty ? tr('Complete tasks to see your rhythm.', 'Completa tareas para ver tu ritmo.') : tr('Mostly on ${_weekdays[st.bestWeekday]}s, around ${st.bestHour}:00.', 'Sobre todo los ${_weekdays[st.bestWeekday]}, hacia las ${st.bestHour}:00.') + memo.partOfDay),
                        ),
                        _Part(
                          title: tr('Is your list shrinking?', '¿Se vacía tu lista?'),
                          meta: tr('12 weeks', '12 semanas'),
                          action: st.overdue > 0
                              ? (tr('Sort out what is overdue', 'Resolver lo vencido'), Ic.clockAlert, () => Nav.instance.select(const Sel.smart(SmartList.today)))
                              : (memo.totalMade > memo.totalDone ? (tr('Go through the inbox', 'Repasar la bandeja'), Ic.inbox, () => Nav.instance.select(const Sel.smart(SmartList.inbox))) : null),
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
                      if (memo.subjects.isNotEmpty) ...[
                        const SizedBox(height: gap),
                        _Part(
                          title: tr('Which subject gets your time?', '¿A qué asignatura le das tiempo?'),
                          meta: tr('against $_prev', 'frente a $_prev'),
                          child: _Subjects(memo.subjects),
                        ),
                      ],
                      const SizedBox(height: gap),
                      _Part(
                        title: tr('How has your year gone?', '¿Cómo ha ido tu año?'),
                        meta: [tr('${memo.yearTotal} completed', '${memo.yearTotal} completadas'), if (memo.bestMonth != null) tr('best in ${memo.bestMonth}', 'lo mejor, ${memo.bestMonth}')].join(' · '),
                        child: _YearHeat(data: st.year, today: st.today, color: pigment(C.blue)),
                      ),
                      const SizedBox(height: gap),
                      Builder(builder: (context) {
                        final prio = [for (var i = 3; i >= 0; i--) if (st.byPriority[i] > 0) (prioNames[i], st.byPriority[i], priorityColor(Priority.values[i], C.dim))];
                        final tags = st.byTag.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
                        final hs = memo.habits;
                        final left = <Widget>[
                          if (prio.length > 1) ShareLine(title: tr('Does your time go to what matters?', '¿Haces lo importante?'), parts: prio),
                          if (tags.length > 1) ShareLine(title: tr('What is it about?', '¿De qué va lo que haces?'), parts: [for (final e in tags) ('#${e.key}', e.value, tagColor(e.key))]),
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
    final months = <(int, int), int>{};
    st.year.forEach((d, n) => months[(d.year, d.month)] = (months[(d.year, d.month)] ?? 0) + n);
    final top = months.entries.where((e) => e.value > 0).fold<MapEntry<(int, int), int>?>(null, (a, b) => a == null || b.value > a.value ? b : a);
    bestMonth = top == null ? null : DateFormat('MMMM', Lang.code).format(DateTime(top.key.$1, top.key.$2));
    next = studyPicks(Vault.instance.subjects.values, const [], DateTime.now()).where((p) => p.subject != null).firstOrNull;
    habits = [for (final h in s.activeHabits.take(7)) (h, h.rate(st.today, days: days), h.currentStreak(st.today))];
    for (final t in s.tasks.values) {
      if (!t.isDone || t.completedAt == null || t.isNote || t.template || t.deletedAt != null) continue;
      final l = s.listOf(t);
      tasks.add(dateOnly(t.completedAt!), l?.name ?? tr('Inbox', 'Bandeja de entrada'), l?.colorValue ?? C.blue, 1);
    }
    final by = <String, (int, int)>{};
    for (final x in s.sessions.values) {
      final sub = x.subjectId == null ? null : Vault.instance.subjects[x.subjectId];
      final t = x.taskId == null ? null : s.tasks[x.taskId], l = t == null ? null : s.listOf(t);
      if (sub != null) {
        final ago = calDays(dateOnly(x.start), st.today);
        final (now, was) = by[sub.id] ?? (0, 0);
        if (ago >= 0 && ago < days) by[sub.id] = (now + x.minutes, was);
        if (ago >= days && ago < days * 2) by[sub.id] = (now, was + x.minutes);
      }
      focus.add(dateOnly(x.start), sub?.name ?? l?.name ?? tr('Free session', 'Sesión libre'), sub != null ? Color(sub.color) : (l?.colorValue ?? Dk.amber), x.minutes);
    }
    _more(s, by);
  }

  void _more(AppState s, Map<String, (int, int)> by) {
    final days = st.days;
    for (final sub in Vault.instance.subjects.values) {
      final (now, was) = by[sub.id] ?? (0, 0);
      final exam = sub.nextExam, left = exam == null ? null : calDays(st.today, exam.date);
      final near = left != null && left >= 0 && left <= 14;
      if (now > 0 || was > 0 || near) subjects.add((sub, now, was, near ? left : null));
    }
    if (subjects.every((x) => x.$2 == 0)) subjects.clear();
    subjects.sort((a, b) => b.$2.compareTo(a.$2));
    if (subjects.length > 6) subjects.removeRange(6, subjects.length);

    final now = st.focusTotal, was = focus.totalBefore, each = statTime((now / days).round());
    focusNote = now == 0
        ? tr('No sessions yet', 'Aún sin sesiones')
        : (was == 0 || was == now ? tr('$each a day', '$each al día') : tr('$each a day, ${statTime((now - was).abs())} ${now > was ? 'more' : 'less'}', '$each al día, ${statTime((now - was).abs())} ${now > was ? 'más' : 'menos'}'));

    var ok = 0, dated = 0;
    for (final t in s.tasks.values) {
      if (!t.isDone || t.completedAt == null || t.due == null || t.isNote || t.template || t.deletedAt != null) continue;
      final ago = calDays(dateOnly(t.completedAt!), st.today);
      if (ago < days || ago >= days * 2) continue;
      dated++;
      if (!dateOnly(t.completedAt!).isAfter(dateOnly(t.due!))) ok++;
    }
    if (dated > 2 && onTimePct != null) onTimeNote = tr('Before, ${(ok / dated * 100).round()} %', 'Antes, ${(ok / dated * 100).round()} %');

    final n = st.done.length;
    if (n > 4) {
      final parts = [0, 0, 0];
      for (final t in st.done) {
        final h = t.completedAt!.hour;
        parts[h >= 5 && h < 13 ? 0 : (h >= 13 && h < 20 ? 1 : 2)]++;
      }
      final top = parts.indexOf(parts.reduce(max)), pct = (parts[top] / n * 100).round();
      partOfDay = [tr(' The morning takes $pct %.', ' La mañana se lleva el $pct %.'), tr(' The afternoon takes $pct %.', ' La tarde se lleva el $pct %.'), tr(' The night takes $pct %.', ' La noche se lleva el $pct %.')][top];
    }
  }

  final Stats st;

  final subjects = <(Subject, int, int, int?)>[];
  late final String focusNote;
  String? onTimeNote;
  String partOfDay = '';
  late final int? onTimePct;
  final made = List.filled(12, 0.0), done12 = List.filled(12, 0.0);
  late final double totalDone, totalMade;
  late final int yearTotal;
  late final String? bestMonth;
  late final StudyPick? next;
  late final List<(Habit, double, int)> habits;
  late final tasks = FlowData(st.days, st.today, minutes: false), focus = FlowData(st.days, st.today, minutes: true);
}

class _Subjects extends StatelessWidget {
  const _Subjects(this.items);
  final List<(Subject, int, int, int?)> items;

  @override
  Widget build(BuildContext context) {
    final top = items.fold<int>(1, (a, x) => max(a, max(x.$2, x.$3)));
    return LayoutBuilder(builder: (context, c) {
      final tight = c.maxWidth < 560;
      return Column(children: [
        for (final (sub, now, was, exam) in items)
          Hover(
            onTap: () => openStudy(sub),
            r: R.sm,
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
            builder: (h) {
              final diff = now - was;
              final note = exam != null
                  ? (exam == 0 ? tr('exam today', 'examen hoy') : (exam == 1 ? tr('exam tomorrow', 'examen mañana') : tr('exam in $exam days', 'examen en $exam días')))
                  : (was == 0 ? tr('new', 'nueva') : (diff == 0 ? tr('the same', 'igual') : tr('${statTime(diff.abs())} ${diff > 0 ? 'more' : 'less'}', '${statTime(diff.abs())} ${diff > 0 ? 'más' : 'menos'}')));
              return SizedBox(
                height: 40,
                child: Row(children: [
                  SizedBox(width: tight ? 104 : 200, child: Text(sub.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: h ? C.text : C.text2))),
                  const SizedBox(width: Sp.md),
                  Expanded(child: SizedBox(height: 14, child: CustomPaint(painter: _SubjectBar(now / top, was / top, pigment(Color(sub.color)), sub.id.hashCode, C.light)))),
                  const SizedBox(width: Sp.md),
                  SizedBox(width: 74, child: Text(now == 0 ? tr('nothing', 'nada') : statTime(now), textAlign: TextAlign.right, maxLines: 1, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: now == 0 ? C.faint : C.text, fontFeatures: _tab))),
                  if (!tight || exam != null) ...[
                    const SizedBox(width: Sp.md),
                    SizedBox(width: tight ? 82 : 116, child: Text(tight && exam != null ? tr('exam ${exam}d', 'examen ${exam}d') : note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: exam != null ? C.text2 : C.faint, fontFeatures: _tab))),
                  ] else if (items.any((x) => x.$4 != null))
                    const SizedBox(width: Sp.md + 82),
                ]),
              );
            },
          ),
      ]);
    });
  }
}

class _SubjectBar extends CustomPainter {
  _SubjectBar(this.now, this.was, this.color, this.seed, this.light);
  final double now, was;
  final Color color;
  final int seed;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), Paint()
      ..color = C.line
      ..strokeWidth = 1);
    if (now > 0) paintDab(canvas, Rect.fromLTWH(0, 0, max(4, size.width * now), size.height), color, seed, across: true, radius: 5);
    if (was > 0) {
      final x = (size.width * was).clamp(1.0, size.width - 1);
      canvas.drawLine(Offset(x, -3), Offset(x, size.height + 3), Paint()
        ..color = C.muted
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_SubjectBar o) => o.now != now || o.was != was || o.color != color || o.light != light;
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

Color? _onPage(BuildContext context) => C.light && MediaQuery.sizeOf(context).width < 600 ? M.card : null;

class _Part extends StatelessWidget {
  const _Part({required this.title, required this.child, this.meta, this.action});
  final (String, IconData, VoidCallback)? action;
  final String title;
  final String? meta;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: Sp.md, crossAxisAlignment: WrapCrossAlignment.end, children: [
          Text(title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text)),
          if (meta != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(meta!, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: _tab)),
            ),
        ]),
        const SizedBox(height: Sp.sm),
        child,
        if (action != null) ...[
          const SizedBox(height: Sp.md),
          Align(alignment: Alignment.centerLeft, child: Btn(action!.$1, icon: action!.$2, dense: true, fill: _onPage(context), onTap: action!.$3)),
        ],
      ]);
}

class _Ask extends StatelessWidget {
  const _Ask(this.why, this.label, this.icon, this.onTap);
  final String why, label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Sp.lg),
        child: Wrap(spacing: Sp.md, runSpacing: Sp.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(why, style: TextStyle(fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w500, color: C.muted)),
          Btn(label, icon: icon, dense: true, fill: _onPage(context), onTap: onTap),
        ]),
      );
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

class _YearHeat extends StatefulWidget {
  const _YearHeat({required this.data, required this.today, required this.color});
  final Map<DateTime, int> data;
  final DateTime today;
  final Color color;

  @override
  State<_YearHeat> createState() => _YearHeatState();
}

class _YearHeatState extends State<_YearHeat> {
  DateTime? _at;

  @override
  Widget build(BuildContext context) {
    final start = addDays(widget.today, -(52 * 7 + widget.today.weekday - 1));
    final peak = widget.data.values.fold<int>(1, max);
    return LayoutBuilder(builder: (context, c) {
      final col = ((c.maxWidth - 53 * 3) / 53).clamp(6.0, 18.0) + 3;
      void look(Offset o) {
        final w = (o.dx / col).floor(), d = (o.dy / col).floor();
        final day = w < 0 || w > 52 || d < 0 || d > 6 ? null : addDays(start, w * 7 + d);
        final v = day == null || day.isAfter(widget.today) ? null : day;
        if (v != _at) setState(() => _at = v);
      }

      final n = _at == null ? 0 : widget.data[_at] ?? 0;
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
                      child: Text(DateFormat('MMM', Lang.code).format(addDays(start, w * 7)).replaceAll('.', ''), style: TextStyle(fontSize: Fs.xxs, color: C.faint)),
                    ),
              ]),
            ),
            MouseRegion(
              onHover: (e) => look(e.localPosition),
              onExit: (_) => setState(() => _at = null),
              child: GestureDetector(
                onTapDown: (e) => look(e.localPosition),
                child: RepaintBoundary(
                  child: CustomPaint(key: const ValueKey('year-heat'), size: Size(col * 53, col * 7), painter: _HeatPainter(widget.data, start, widget.today, _at, widget.color, peak, C.light)),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: Sp.md),
        Row(children: [
          Expanded(
            child: Text(
              _at == null ? '' : '${DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(_at!)} · $n ${n == 1 ? tr('completed', 'completada') : tr('completed', 'completadas')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: _tab),
            ),
          ),
          Text(tr('Less', 'Menos'), style: TextStyle(fontSize: Fs.xxs, color: C.faint)),
          const SizedBox(width: 6),
          CustomPaint(size: const Size(70, 14), painter: _HeatKey(widget.color, C.light)),
          const SizedBox(width: 6),
          Text(tr('More', 'Más'), style: TextStyle(fontSize: Fs.xxs, color: C.faint)),
        ]),
      ]);
    });
  }
}

void _heatDot(Canvas canvas, Offset at, double cell, double f, Color color) =>
    canvas.drawCircle(at, max(.75, cell * (f == 0 ? .3 : .45 + .5 * f) / 2), Paint()..color = f == 0 ? C.s7 : Color.lerp(dotRest, dotInk(color), f)!);

class _HeatPainter extends CustomPainter {
  _HeatPainter(this.data, this.start, this.today, this.at, this.color, this.peak, this.light);
  final Map<DateTime, int> data;
  final DateTime start, today;
  final DateTime? at;
  final Color color;
  final int peak;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final col = size.width / 53, cell = col - 3;
    for (var i = 0; i < 371; i++) {
      final day = addDays(start, i);
      if (day.isAfter(today)) return;
      final p = Offset((i ~/ 7 + .5) * col, (i % 7 + .5) * col);
      _heatDot(canvas, p, cell - (day == today ? 3 : 0), (data[day] ?? 0) / peak, color);
      if (day == today || day == at) {
        canvas.drawCircle(p, cell / 2, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = day == today ? C.text : C.muted);
      }
    }
  }

  @override
  bool shouldRepaint(_HeatPainter o) => o.data != data || o.start != start || o.at != at || o.light != light || o.color != color;
}

class _HeatKey extends CustomPainter {
  const _HeatKey(this.color, this.light);
  final Color color;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 5; i++) {
      _heatDot(canvas, Offset(i * 14 + 7, 7), 11, i / 4, color);
    }
  }

  @override
  bool shouldRepaint(_HeatKey o) => o.light != light || o.color != color;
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
