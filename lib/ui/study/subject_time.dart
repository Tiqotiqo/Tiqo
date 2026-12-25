part of 'study_view.dart';

class _TimeTab extends StatefulWidget {
  const _TimeTab(this.p);
  final _SubjectPageState p;
  @override
  State<_TimeTab> createState() => _TimeTabState();
}

class _TimeTabState extends State<_TimeTab> {
  _SubjectPageState get p => widget.p;
  Subject get s => p.s;

  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(s.color));
    if (s.minutes == 0) {
      return ListView(padding: p._pad, children: [
        _Blank(
          color: c,
          icon: Ic.clock,
          title: tr('No time here yet', 'Aún no hay tiempo apuntado'),
          text: tr('Each time you study, a brushstroke lands on its day and hour. That is how you see when you study and how much.', 'Cada vez que estudies cae una pincelada en su día y a su hora. Así ves cuándo estudias y cuánto.'),
          action: tr('Study now', 'Estudiar ahora'),
          actionIcon: IcF.play,
          onAction: p.study,
        ),
      ]);
    }
    final small = _small(context);
    final weeks = AppState.instance.setting<int>('studyTimeWeeks', 2).clamp(2, 5);
    final today = dateOnly(DateTime.now());
    final days = [for (var i = weeks * 7 - 1; i >= 0; i--) addDays(today, -i)];
    final mine = [for (final x in AppState.instance.sessions.values) if (x.subjectId == s.id) x];
    final shown = [for (final d in days) studyDay(d, s.log[dayKey(d)] ?? 0, mine)];
    final total = days.fold<int>(0, (a, d) => a + (s.log[dayKey(d)] ?? 0));
    final byTopic = <String, int>{};
    for (final x in mine) {
      if (x.topicId != null && !x.start.isBefore(days.first)) byTopic[x.topicId!] = (byTopic[x.topicId!] ?? 0) + x.minutes;
    }
    final topics = [for (final t in s.topics) if ((byTopic[t.id] ?? 0) > 0) (t, byTopic[t.id]!)]..sort((a, b) => b.$2 - a.$2);
    final range = SegTabs<int>(
      items: [(2, tr('2 weeks', '2 semanas'), null), (5, tr('5 weeks', '5 semanas'), null)],
      value: weeks == 5 ? 5 : 2,
      onChanged: (v) => AppState.instance.setSetting('studyTimeWeeks', v),
    );
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('In these weeks', 'En estas semanas'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
      Text(studyTime(total), style: TextStyle(fontSize: Fs.xl, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text, fontFeatures: const [FontFeature.tabularFigures()])),
    ]);
    return ListView(padding: p._pad, children: [
      _says(mine, today),
      SizedBox(height: _gap(context) - Sp.sm),
      _Box(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (small) ...[head, const SizedBox(height: Sp.md), range] else Row(children: [Expanded(child: head), range]),
          const SizedBox(height: Sp.lg),
          _TimeCanvas(days: days, shown: shown, color: c, subject: s),
        ]),
      ),
      if (topics.isNotEmpty) ...[
        SizedBox(height: _gap(context)),
        _SectionHead(tr('Where it went', 'En qué se ha ido')),
        _Box.list([for (final (t, m) in topics.take(6)) _topicLine(t, m, topics.first.$2, c)]),
      ],
    ]);
  }

  Widget _says(List<FocusSession> mine, DateTime today) {
    final week = [for (var i = 0; i < 7; i++) s.log[dayKey(addDays(today, -i))] ?? 0].fold<int>(0, (a, b) => a + b);
    var run = 0;
    for (var i = 0; i < 365; i++) {
      if ((s.log[dayKey(addDays(today, -i))] ?? 0) > 0) {
        run++;
      } else if (i > 0) {
        break;
      }
    }
    final from = addDays(today, -56);
    final habit = studyHabit([for (final x in mine) if (!x.start.isBefore(from)) x]);
    final ex = s.topics.fold<int>(0, (a, t) => a + t.exercises), ok = s.topics.fold<int>(0, (a, t) => a + t.exercisesOk);
    var o = 0;
    TextSpan grey(String t) => TextSpan(text: t, style: SentenceText.grey);
    InlineSpan fact(IconData i, String t) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: i, text: t, tint: C.ink(pigment(Color(s.color))), order: o++));
    return SentenceText([
      grey(tr('You have put in ', 'Llevas ')),
      fact(Ic.clock, studyTime(s.minutes)),
      if (week > 0 && week < s.minutes) ...[grey(tr(', and ', ', y ')), fact(Ic.chartColumn, studyTime(week)), grey(tr(' in the last seven days', ' en los últimos siete días'))],
      grey('.'),
      if (run > 1) ...[grey(tr(' It is ', ' Van ')), fact(Ic.flame, tr('$run days in a row', '$run días seguidos')), grey('.')],
      if (habit != null) ...[
        grey(tr(' You usually sit down around ', ' Sueles ponerte sobre las ')),
        fact(Ic.timer, _clock(habit.hour * 60)),
        grey(tr(', and your strongest day is ', ', y tu día fuerte es el ')),
        fact(Ic.calendar, DateFormat('EEEE', Lang.code).format(DateTime(2024, 1, habit.weekday))),
        grey('.'),
      ],
      if (ex > 0) ...[grey(tr(' Exercises right: ', ' Ejercicios bien: ')), fact(Ic.circleCheck, tr('$ok of $ex', '$ok de $ex')), grey('.')],
    ]);
  }

  Widget _topicLine(Topic t, int m, int top, Color c) => _Line(
        onTap: () => p.openTopic(t.id),
        v: Sp.sm + 2,
        builder: (h) => LayoutBuilder(builder: (context, box) {
          final narrow = box.maxWidth < 480;
          final name = Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text));
          final bar = SizedBox(height: 12, child: CustomPaint(size: Size.infinite, painter: _StrokePainter(m / top, c, t.id.hashCode)));
          return Row(children: [
            if (narrow) Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, const SizedBox(height: Sp.sm), bar])) else ...[SizedBox(width: 220, child: name), const SizedBox(width: Sp.lg), Expanded(child: bar)],
            SizedBox(width: 96, child: Text(studyTime(m), textAlign: TextAlign.end, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: const [FontFeature.tabularFigures()]))),
          ]);
        }),
      );
}

class _StrokePainter extends CustomPainter {
  _StrokePainter(this.v, this.color, this.seed) : light = C.light;
  final double v;
  final Color color;
  final int seed;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) => paintDab(canvas, Rect.fromLTWH(0, 0, max(size.height, size.width * v.clamp(0.0, 1.0)), size.height), color, seed & 0xffff, across: true, radius: 5);

  @override
  bool shouldRepaint(_StrokePainter o) => o.v != v || o.color != color || o.seed != seed || o.light != light;
}

class _TimeCanvas extends StatelessWidget {
  const _TimeCanvas({required this.days, required this.shown, required this.color, required this.subject});
  final List<DateTime> days;
  final List<({List<StudySpan> spans, int loose})> shown;
  final Color color;
  final Subject subject;

  static const _axis = 44.0, _looseH = 22.0;

  String _tip(int i) {
    final d = days[i], x = shown[i];
    final all = subject.log[dayKey(d)] ?? 0;
    final name = toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(d));
    return [
      '$name · ${all == 0 ? tr('nothing', 'nada') : studyTime(all)}',
      for (final y in x.spans) '${_clock(y.session.start.hour * 60 + y.session.start.minute)}  ${studyTime(y.session.minutes)}${subject.topics.where((t) => t.id == y.session.topicId).map((t) => '  ${t.name}').firstOrNull ?? ''}',
      if (x.loose > 0) tr('${studyTime(x.loose)} with no time of day', '${studyTime(x.loose)} sin hora'),
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final hours = studyHours([for (final x in shown) ...x.spans]);
    final loose = shown.any((x) => x.loose > 0);
    final step = (hours.to - hours.from) > 12 ? 4 : 2;
    final marks = [for (var h = hours.from; h <= hours.to; h++) if ((h - hours.from) % step == 0) h];
    const plot = 230.0;
    final label = TextStyle(fontSize: Fs.xxs, height: 1, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()]);
    final wide = days.length <= 14;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        width: _axis,
        height: plot + (loose ? _looseH + Sp.sm : 0),
        child: Stack(clipBehavior: Clip.none, children: [
          for (final h in marks) Positioned(left: 0, top: (h - hours.from) / (hours.to - hours.from) * plot - 5, child: Text(_clock((h % 24) * 60), style: label)),
          if (loose) Positioned(left: 0, bottom: _looseH / 2 - 5, child: Text(tr('Any time', 'Sin hora'), style: label.copyWith(fontSize: Fs.micro, letterSpacing: -.2))),
        ]),
      ),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: plot + (loose ? _looseH + Sp.sm : 0),
            child: Stack(children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(days.length),
                    tween: Tween(begin: 0, end: 1),
                    duration: reduceMotion ? Duration.zero : Mo.panel * 2,
                    curve: Mo.settle,
                    builder: (_, t, _) => CustomPaint(painter: _TimePainter(shown, hours, marks, color, plot, t)),
                  ),
                ),
              ),
              Positioned.fill(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < days.length; i++)
                    Expanded(child: Tooltip(message: _tip(i), waitDuration: const Duration(milliseconds: 150), child: const SizedBox.expand())),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: Sp.sm),
          Row(children: [
            for (final (i, d) in days.indexed)
              Expanded(
                child: Column(children: [
                  Text(wide || d.weekday == 1 || i == days.length - 1 ? weekdayShort[d.weekday - 1] : '', maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: label.copyWith(color: i == days.length - 1 ? C.text : null)),
                  const SizedBox(height: Sp.xs),
                  SizedBox(
                    height: Fs.xs,
                    child: wide || d.weekday == 1 || i == days.length - 1 ? OverflowBox(maxWidth: 30, child: Text('${d.day}', textAlign: TextAlign.center, maxLines: 1, softWrap: false, style: label.copyWith(color: i == days.length - 1 ? C.text : C.dim))) : null,
                  ),
                ]),
              ),
          ]),
        ]),
      ),
    ]);
  }
}

class _TimePainter extends CustomPainter {
  _TimePainter(this.shown, this.hours, this.marks, this.color, this.plot, this.t) : light = C.light;
  final List<({List<StudySpan> spans, int loose})> shown;
  final ({int from, int to}) hours;
  final List<int> marks;
  final Color color;
  final double plot, t;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final lane = size.width / shown.length;
    final w = min(lane * .72, 34.0);
    double y(double h) => (h - hours.from) / (hours.to - hours.from) * plot;
    final line = Paint()
      ..color = C.lineSoft
      ..strokeWidth = 1;
    for (final h in marks) {
      canvas.drawLine(Offset(0, y(h.toDouble())), Offset(size.width, y(h.toDouble())), line);
    }
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(size.width - lane, 0, lane, size.height), const Radius.circular(R.sm)), Paint()..color = C.veil(.04));
    for (final (i, d) in shown.indexed) {
      final k = (t * 1.6 - i / shown.length * .6).clamp(0.0, 1.0);
      if (k == 0) continue;
      final x = lane * i + (lane - w) / 2;
      for (final p in d.spans) {
        final h = max(8.0, y(p.to) - y(p.from));
        final top = min(y(p.from), plot - h);
        canvas
          ..save()
          ..clipRect(Rect.fromLTWH(x, top, w, h * k));
        paintDab(canvas, Rect.fromLTWH(x, top, w, h), color, p.session.id.hashCode & 0xffff, radius: 6);
        canvas.restore();
      }
      if (d.loose > 0) {
        final h = (6 + d.loose / 60 * 8).clamp(6.0, 22.0) * k;
        paintDab(canvas, Rect.fromLTWH(x, size.height - h, w, h), Color.lerp(color, _paper, .3)!, 31 + i, across: true, radius: 5);
      }
    }
  }

  @override
  bool shouldRepaint(_TimePainter o) => o.t != t || o.light != light || o.color != color || o.hours != hours || o.shown != shown;
}
