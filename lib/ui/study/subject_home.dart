part of 'study_view.dart';

/// Resumen de la asignatura: Tiqo lo cuenta en una frase, el próximo examen manda y lo vacío no ocupa sitio.
class _HomeTab extends StatelessWidget {
  const _HomeTab(this.p);
  final _SubjectPageState p;

  @override
  Widget build(BuildContext context) {
    final s = p.s;
    final c = Color(s.color);
    final now = DateTime.now();
    final ex = s.nextExam;
    final review = s.dueForReview(now);
    final recent = [...s.items]..sort((a, b) => b.added.compareTo(a.added));
    final slug = _slug(s);
    final tasks = AppState.instance.tasks.values.where((t) => t.isOpen && !t.template && t.tags.contains(slug)).toList()..sort((a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)));
    final cards = StudyCards.today(subjectId: s.id);

    final reviewSec = _Section(
      title: tr('To review today', 'Para repasar hoy'),
      meta: '${review.length}',
      child: Column(children: [for (final t in review.take(5)) _ReviewRow(s: s, t: t, inside: true)]),
    );
    final tasksSec = _Section(
      title: tr('Tasks', 'Tareas'),
      meta: '${tasks.length}',
      trailing: _More(tr('See all', 'Ver todas'), () => p.go('tasks')),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.xs), child: Column(children: [for (final t in tasks.take(4)) TaskTile(key: ValueKey(t.id), task: t, dense: true)])),
    );
    final materialsSec = _Section(
      title: tr('Materials', 'Materiales'),
      meta: recent.isEmpty ? null : '${s.items.length}',
      trailing: Builder(builder: (b) => _More(tr('Add', 'Añadir'), () => p._addMenu(p._below(b)))),
      child: recent.isEmpty
          ? _Empty(tr('Notes, PDFs and links of the course, one tap away.', 'Apuntes, PDFs y enlaces del curso, a un toque.'))
          : Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Column(children: [for (final i in recent.take(5)) p._itemRow(i)])),
    );

    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth > 860;
      final gap = wide ? Sp.x3 : Sp.x2;
      final side = [if (review.isNotEmpty) reviewSec, if (tasks.isNotEmpty) tasksSec];
      final blocks = <Widget>[
        Padding(padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, 0), child: _talk(context, cards.length)),
        SizedBox(height: wide ? Sp.xl : Sp.lg),
        _ExamHero(p: p, ex: ex, color: c, cards: cards.length, wide: wide),
        SizedBox(height: gap),
        _week(c, ex, box.maxWidth),
        SizedBox(height: gap),
        if (wide && side.isNotEmpty)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, w) in side.indexed) ...[if (i > 0) SizedBox(height: gap), w]])),
            const SizedBox(width: Sp.xl),
            Expanded(child: materialsSec),
          ])
        else
          for (final (i, w) in [...side, materialsSec].indexed) ...[if (i > 0) SizedBox(height: gap), w],
      ];
      var order = 0;
      return ListView(
        padding: EdgeInsets.fromLTRB(p._px, Sp.xs, p._px, p._pb),
        children: [for (final w in blocks) w is SizedBox ? w : Entrance(delay: Duration(milliseconds: 60 * order++), offset: 16, child: w)],
      );
    });
  }

  Widget _talk(BuildContext context, int cards) {
    final s = p.s;
    final now = DateTime.now();
    final today = dateOnly(now);
    final week = [for (var i = 0; i < 7; i++) s.log[dayKey(addDays(today, -i))] ?? 0].fold<int>(0, (a, b) => a + b);
    final avg = s.average;
    final next = nextUngraded(s.exams);
    final need = s.goal == null || next == null ? null : needInNext(s.exams, next, s.goal!);
    var o = 0;
    TextSpan grey(String t) => TextSpan(text: t, style: SentenceText.grey);
    InlineSpan fact(IconData i, String t, VoidCallback tap) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: i, text: t, tint: C.text2, order: o++, onTap: tap));
    return SentenceText([
      if (cards > 0) ...[
        fact(Ic.cards, cards == 1 ? tr('1 card', '1 tarjeta') : tr('$cards cards', '$cards tarjetas'), () => StudyCards.start(s)),
        grey(cards == 1 ? tr(' is waiting for you. ', ' te espera. ') : tr(' are waiting for you. ', ' te esperan. ')),
      ],
      if (week > 0) ...[
        grey(tr('This week: ', 'Esta semana llevas ')),
        fact(Ic.clock, studyTime(week), () => p.go('time')),
        grey('. '),
      ] else ...[
        grey(tr('Nothing studied this week yet, ', 'Esta semana aún nada, ')),
        fact(Ic.timer, tr('start now', 'empieza ahora'), p._focus),
        grey('. '),
      ],
      if (avg != null) ...[
        grey(tr('Your average is ', 'Llevas un ')),
        fact(Ic.chartColumn, gradeText(avg), () => p.go('exams')),
        if (need == null || need > 10 || need <= 0) grey('.'),
      ],
      if (need != null && need > 0 && need <= 10) ...[
        grey(avg == null ? tr('To reach ${gradeText(s.goal!)} you need ', 'Para el ${gradeText(s.goal!)} necesitas un ') : tr(' and to end on ${gradeText(s.goal!)} you need ', ' y para acabar en ${gradeText(s.goal!)} necesitas un ')),
        fact(Ic.target, gradeText(need), () => p.go('exams')),
        grey(tr(' in ${next!.title}.', ' en ${next.title}.')),
      ],
    ]);
  }

  Widget _week(Color c, Exam? ex, double w) {
    final s = p.s;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SectionHead(tr('This week', 'Esta semana'), meta: w < 600 ? null : tr('1 dot = 10 min', '1 punto = 10 min'), trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        _More('+15 min', () => p._log(15)),
        const SizedBox(width: 6),
        _More(tr('Study now', 'Estudiar'), p._focus, icon: Ic.timer),
      ])),
      _SubjectWeek(subject: s, color: c, exam: ex, onEdit: () => editSubject(p.context, s)),
    ]);
  }
}

class _ExamHero extends StatelessWidget {
  const _ExamHero({required this.p, required this.ex, required this.color, required this.cards, required this.wide});
  final _SubjectPageState p;
  final Exam? ex;
  final Color color;
  final int cards;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final s = p.s;
    final e = ex;
    final days = e == null ? null : max(0, _daysTo(e.date));
    final topics = e == null || e.topicIds.isEmpty ? s.topics : [for (final t in s.topics) if (e.topicIds.contains(t.id)) t];
    final ready = e == null ? s.progress : _ready(s, e);
    final mastered = topics.where((t) => t.status == 3).length;
    final left = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(e == null ? tr('No exam in sight', 'Ningún examen a la vista') : _examName(e), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
      const SizedBox(height: Sp.sm),
      if (e != null) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          if (days == 0)
            Text(tr("It's today", 'Es hoy'), style: const TextStyle(fontSize: 48, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -1.8, color: C.text))
          else ...[
            CountUp(days!, style: const TextStyle(fontSize: 64, height: 1, fontWeight: FontWeight.w700, letterSpacing: -2.5, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
            const SizedBox(width: Sp.sm),
            Text(days == 1 ? tr('day left', 'día') : tr('days left', 'días'), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.muted)),
          ],
        ]),
        const SizedBox(height: Sp.xs),
        Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(e.date)), style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2)),
      ] else
        Text(tr('Add the date and Tiqo spreads the study for you.', 'Pon la fecha y Tiqo te reparte el estudio.'), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text2, height: 1.3)),
      const SizedBox(height: Sp.xl),
      Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
        if (e != null)
          Btn(tr('Study plan', 'Plan de estudio'), icon: Ic.calendarPlus, primary: true, pill: true, onTap: () => p._plan(e))
        else
          Btn(tr('Add exam', 'Añadir examen'), icon: Ic.calendarPlus, primary: true, pill: true, onTap: () => _editExam(p.context, s)),
        if (cards > 0) Btn(tr('Review cards', 'Repasar tarjetas'), icon: Ic.cards, pill: true, onTap: () => StudyCards.start(s)),
      ]),
    ]);
    final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text(tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
        const SizedBox(width: Sp.md),
        Expanded(child: Text(topics.isEmpty ? '' : tr('$mastered of ${topics.length} mastered', '$mastered de ${topics.length} dominados'), textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint))),
      ]),
      const SizedBox(height: Sp.md),
      if (topics.isEmpty || topics.length > 10)
        _TopicDots(topics: topics, color: color, onTap: () => p.go('topics'))
      else
        LayoutBuilder(builder: (context, b) {
          final two = topics.length > 5 && b.maxWidth > 340;
          final w = two ? (b.maxWidth - Sp.md) / 2 : b.maxWidth;
          return Wrap(spacing: Sp.md, children: [for (final t in topics) SizedBox(width: w, child: _TopicStep(t: t, color: color, onChanged: p._save))]);
        }),
      if (topics.isNotEmpty) ...[
        const SizedBox(height: Sp.sm),
        Text(tr('Tap a topic to move it forward', 'Toca un tema para avanzarlo'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim)),
      ],
    ]);
    return Panel(
      r: R.xl,
      color: C.s3,
      padding: EdgeInsets.all(wide ? Sp.xl + 4 : Sp.xl - 4),
      child: wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: left), const SizedBox(width: Sp.x3), Expanded(child: right)])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, const SizedBox(height: Sp.xl), right]),
    );
  }
}

String _examName(Exam e) => e.title.toLowerCase().contains(Exam.label(e.kind).toLowerCase()) ? e.title : '${Exam.label(e.kind)} · ${e.title}';

class _TopicStep extends StatelessWidget {
  const _TopicStep({required this.t, required this.color, required this.onChanged});
  final Topic t;
  final Color color;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: const Offset(-Sp.sm, 0),
        child: Hover(
          r: R.md,
          scale: .98,
          onTap: () {
            haptic();
            t.status = (t.status + 1) % 4;
            t.last = DateTime.now();
            onChanged();
          },
          padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: touchUI(context) ? 9 : 6),
          builder: (h) => Row(children: [
            _TopicMark(status: t.status, color: color, size: 16),
            const SizedBox(width: Sp.md),
            Expanded(child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: t.status == 0 ? C.muted : C.text))),
            const SizedBox(width: Sp.sm),
            Text(topicStates[t.status.clamp(0, 3)], style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: h ? C.text2 : C.dim)),
          ]),
        ),
      );
}

class _TopicMark extends StatelessWidget {
  const _TopicMark({required this.status, required this.color, this.size = 20});
  final int status;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final st = status.clamp(0, 3);
    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : Mo.base,
      transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Mo.pop), child: c),
      child: _TopicDot(key: ValueKey(st), status: st, color: color, size: size),
    );
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title, {this.meta, this.trailing});
  final String title;
  final String? meta;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Sp.md),
        child: SizedBox(
          height: touchUI(context) ? 40 : 30,
          child: Row(children: [
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text))),
                if (meta != null) ...[const SizedBox(width: Sp.md), Flexible(child: Text(meta!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)))],
              ]),
            ),
            ?trailing,
          ]),
        ),
      );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.meta, this.trailing});
  final String title;
  final String? meta;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _SectionHead(title, meta: meta, trailing: trailing),
        _Box(padding: const EdgeInsets.symmetric(vertical: 6), child: child),
      ]);
}

class _More extends StatelessWidget {
  const _More(this.label, this.onTap, {this.icon});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => MediaQuery.sizeOf(context).width < 600 ? MLink(label, onTap: onTap) : Btn(label, icon: icon, dense: true, onTap: onTap);
}

/// La semana de un vistazo: las clases a su hora, el examen y, en puntos, lo que se ha estudiado cada día.
class _SubjectWeek extends StatelessWidget {
  const _SubjectWeek({required this.subject, required this.color, required this.onEdit, this.exam});
  final Subject subject;
  final Color color;
  final Exam? exam;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final monday = addDays(today, -(today.weekday - 1));
    return LayoutBuilder(builder: (context, box) {
      final phone = box.maxWidth < 600;
      final gap = phone ? 4.0 : 6.0;
      final pad = phone ? 6.0 : Sp.sm;
      return _Box(
        padding: EdgeInsets.all(pad),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var d = 1; d <= 7; d++) ...[
              if (d > 1) SizedBox(width: gap),
              Expanded(child: _day(d, addDays(monday, d - 1), today, phone, (phone ? M.radius : R.xl) - pad)),
            ],
          ]),
        ),
      );
    });
  }

  Widget _day(int d, DateTime date, DateTime today, bool phone, double r) {
    final isToday = date == today;
    final isExam = exam != null && dateOnly(exam!.date) == date;
    final slots = [for (final x in subject.slots) if (x.day == d) x]..sort((a, b) => a.start.compareTo(b.start));
    final min_ = subject.log[dayKey(date)] ?? 0;
    final dots = (min_ / 10).ceil();
    const fig = [FontFeature.tabularFigures()];
    return Tooltip(
      message: [if (min_ > 0) studyTime(min_), for (final sl in slots) '${_clock(sl.start)} – ${_clock(sl.end)}', if (isExam) exam!.title].join(' · '),
      waitDuration: const Duration(milliseconds: 400),
      child: Hover(
        onTap: onEdit,
        r: r,
        color: isToday ? C.s6 : Colors.transparent,
        padding: EdgeInsets.fromLTRB(phone ? 5 : Sp.md, phone ? 8 : Sp.md, phone ? 5 : Sp.md, phone ? 8 : Sp.md),
        builder: (_) => Column(crossAxisAlignment: phone ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: phone ? weekdayShort[d - 1] : _days[d - 1]),
                TextSpan(text: phone ? '\n${date.day}' : '  ${date.day}', style: TextStyle(color: isToday ? C.text : C.dim)),
              ]),
              textAlign: phone ? TextAlign.center : TextAlign.start,
              style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w700, color: isToday ? C.text : C.faint, fontFeatures: fig),
            ),
          ),
          const SizedBox(height: Sp.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (isExam) _tag(Exam.label(exam!.kind), C.text, C.onPrimary, phone),
              for (final sl in slots) _tag(_clock(sl.start), Color.alphaBlend(color.withValues(alpha: .26), C.s4), C.text, phone),
            ]),
          ),
          const SizedBox(height: Sp.md),
          const Spacer(),
          SizedBox(
            height: 24,
            child: Align(
              alignment: phone ? Alignment.bottomCenter : Alignment.bottomLeft,
              child: Wrap(spacing: phone ? 3 : 4, runSpacing: phone ? 3 : 4, alignment: phone ? WrapAlignment.center : WrapAlignment.start, children: [
                for (var i = 0; i < min(phone ? 8 : 14, max(1, dots)); i++) Container(width: phone ? 5 : 6, height: phone ? 5 : 6, decoration: BoxDecoration(color: i < dots ? color : C.active, shape: BoxShape.circle)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _tag(String t, Color bg, Color fg, bool phone) => Container(
        margin: const EdgeInsets.only(bottom: 4),
        height: 22,
        alignment: phone ? Alignment.center : Alignment.centerLeft,
        padding: EdgeInsets.symmetric(horizontal: phone ? 2 : Sp.sm),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(R.xs)),
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(t, maxLines: 1, style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w700, color: fg, fontFeatures: const [FontFeature.tabularFigures()]))),
      );
}
