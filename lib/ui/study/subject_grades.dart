part of 'study_view.dart';

String gradeText(double v) {
  final t = v.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
  return Lang.es ? t.replaceAll('.', ',') : t;
}

TermMode get _termMode => termModeOf(AppState.instance.setting<String>('studyTerms', 'tri'));

double? _parseNum(String t) => double.tryParse(t.replaceAll(',', '.').replaceAll('%', '').trim());

@visibleForTesting
Future<void> debugEditExam(BuildContext context, Subject s) => _editExam(context, s, e: s.nextExam);

Future<void> _editExam(BuildContext context, Subject s, {Exam? e, DateTime? day}) async {
  final title = TextEditingController(text: e?.title ?? '');
  String num(double? v) => v == null ? '' : v.toString().replaceAll(RegExp(r'\.0$'), '');
  final weight = TextEditingController(text: num(e?.weight));
  final grade = TextEditingController(text: num(e?.grade));
  var kind = e?.kind ?? Exam.kinds.first;
  var date = e?.date ?? day ?? addDays(dateOnly(DateTime.now()), 14);
  var term = e?.term;
  final mode = _termMode;
  final picked = {...e?.topicIds ?? const <String>[]};
  final ok = await showSqDialog<bool>(
    context,
    width: 480,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget label(String t) => Padding(padding: const EdgeInsets.only(top: Sp.lg, bottom: Sp.sm), child: Text(t, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)));
      final past = _daysTo(date) <= 0;
      final auto = termAt(date, mode).n;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .86),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.lg),
            child: Text(e == null ? tr('New assessment', 'Nueva prueba') : tr('Edit assessment', 'Editar prueba'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4)),
          ),
          Flexible(
            child: EdgeFade(
              top: 24,
              bottom: 32,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.sm),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Field(controller: title, hint: tr('Name: Chapter 3, Final…', 'Nombre: Tema 3, Final…'), autofocus: e == null, onSubmit: (_) => Navigator.pop(ctx, true)),
                  const SizedBox(height: Sp.md),
                  Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [for (final k in Exam.kinds) Chip2(Exam.label(k), raised: true, on: kind == k, color: C.text, onTap: () => set(() => kind = k))]),
                  label(tr('When', 'Cuándo')),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Btn('${DateFormat(Lang.es ? "EEE d 'de' MMM y" : 'EEE, MMM d, y', Lang.code).format(date)} · ${_inDays(_daysTo(date))}', icon: Ic.calendar, onTap: () async {
                      final d = await pickDateSq(context: ctx, firstDate: addDays(DateTime.now(), -730), lastDate: addDays(DateTime.now(), 730), initialDate: date);
                      if (d != null) set(() => date = d);
                    }),
                  ),
                  if (mode != TermMode.none) ...[
                    const SizedBox(height: Sp.sm),
                    Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
                      for (var i = 1; i <= (mode == TermMode.tri ? 3 : 2); i++) Chip2(termName(i, mode), raised: true, on: (term ?? auto) == i, color: C.text, onTap: () => set(() => term = i == auto ? null : i)),
                    ]),
                  ],
                  label(tr('How much it counts', 'Cuánto cuenta')),
                  Row(children: [
                    Expanded(child: Field(controller: weight, hint: tr('Weight %', 'Peso %'), keyboard: const TextInputType.numberWithOptions(decimal: true))),
                    const SizedBox(width: Sp.sm),
                    Expanded(child: Field(controller: grade, hint: past ? tr('Grade out of 10', 'Nota sobre 10') : tr('Grade, later', 'Nota, después'), keyboard: const TextInputType.numberWithOptions(decimal: true))),
                  ]),
                  if (s.topics.isNotEmpty) ...[
                    label(tr('What it covers', 'Qué entra')),
                    Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
                      Chip2(tr('Everything', 'Todo'), raised: true, on: picked.isEmpty, color: C.text, onTap: () => set(picked.clear)),
                      for (final t in s.topics) Chip2(t.name, raised: true, on: picked.contains(t.id), color: C.text, onTap: () => set(() => picked.contains(t.id) ? picked.remove(t.id) : picked.add(t.id))),
                    ]),
                  ],
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.md, Sp.xl, Sp.xl),
            child: dialogActions(ctx, ok: e == null ? tr('Add', 'Añadir') : tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
          ),
        ]),
      );
    }),
  );
  if (ok != true) return;
  final x = e ?? Exam(id: Vault.instance.newId(), title: '', date: date);
  x
    ..title = title.text.trim().isEmpty ? Exam.label(kind) : title.text.trim()
    ..kind = kind
    ..date = date
    ..term = term
    ..weight = _parseNum(weight.text)
    ..grade = _parseNum(grade.text)?.clamp(0, 10).toDouble()
    ..topicIds = picked.length == s.topics.length ? [] : [for (final t in s.topics) if (picked.contains(t.id)) t.id];
  if (e == null) s.exams.add(x);
  Vault.instance.saveSubject(s);
}

class _GradesTab extends StatefulWidget {
  const _GradesTab(this.p);
  final _SubjectPageState p;
  @override
  State<_GradesTab> createState() => _GradesTabState();
}

class _GradesTabState extends State<_GradesTab> {
  Term? _term;

  _SubjectPageState get p => widget.p;
  Subject get s => p.s;

  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(s.color));
    if (s.exams.isEmpty) {
      return ListView(padding: p._pad, children: [
        _Blank(
          color: c,
          icon: Ic.chartColumn,
          title: tr('Your grades, one by one', 'Tus notas, una a una'),
          text: tr('Add exams, labs and assignments with their weight. Tiqo works out your average and what you need in the next one.', 'Apunta exámenes, prácticas y trabajos con su peso. Tiqo saca tu media y lo que necesitas en la siguiente.'),
          action: tr('New assessment', 'Nueva prueba'),
          onAction: () => _editExam(context, s),
        ),
      ]);
    }
    final mode = _termMode;
    final terms = {for (final e in s.exams) termOf(e, mode)}.toList()..sort((a, b) => a.year != b.year ? a.year - b.year : a.n - b.n);
    final pick = terms.contains(_term) ? _term : null;
    final list = [for (final e in s.exams) if (pick == null || termOf(e, mode) == pick) e]..sort((a, b) => a.date.compareTo(b.date));
    final avg = averageOf(list);
    final manyYears = terms.map((t) => t.year).toSet().length > 1;
    final totalW = list.fold<double>(0, (a, e) => a + (e.weight ?? 0));
    final missing = totalW > 0 && list.any((e) => (e.weight ?? 0) <= 0);
    final rest = s.goal == null ? null : needInRest(list, s.goal!);
    final line = missing
        ? tr('Give every assessment a weight to know what you need', 'Pon peso a todas las pruebas para saber qué necesitas')
        : rest == null
            ? (s.goal != null && avg != null ? (avg >= s.goal! ? tr('All graded, and above your goal', 'Todo evaluado, y por encima de tu objetivo') : tr('All graded', 'Todo evaluado')) : null)
            : rest <= 0
                ? tr('Your ${gradeText(s.goal!)} is already secured', 'Tu ${gradeText(s.goal!)} ya está asegurado')
                : rest > 10
                    ? tr('${gradeText(s.goal!)} is out of reach now', 'Al ${gradeText(s.goal!)} ya no se llega')
                    : tr('${gradeText(rest)} on average in what is left takes you to ${gradeText(s.goal!)}', 'Con un ${gradeText(rest)} de media en lo que queda acabas en ${gradeText(s.goal!)}');
    final facts = [
      '${list.length} ${list.length == 1 ? tr('assessment', 'prueba') : tr('assessments', 'pruebas')}',
      if (totalW > 0) tr('weights add up to ${totalW.round()} %', 'los pesos suman ${totalW.round()} %'),
    ].join(' · ');
    return LayoutBuilder(builder: (context, box) {
      final narrow = box.maxWidth < 600;
      final next = nextUngraded(list);
      final need = next == null || missing || avg == null ? null : needInNext(list, next, s.goal ?? 5);
      final view = GradeView.now;
      final add = Btn(tr('New assessment', 'Nueva prueba'), icon: Ic.plus, primary: _small(context), pill: true, onTap: () => _editExam(context, s));
      final head = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        if (avg != null) ...[
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Average', 'Media'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.base,
              child: Text(Lang.es ? avg.toStringAsFixed(2).replaceAll('.', ',') : avg.toStringAsFixed(2), key: ValueKey(avg.toStringAsFixed(2)), style: TextStyle(fontSize: 44, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -1.8, color: C.text, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ]),
          const SizedBox(width: Sp.xl),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(line ?? (avg == null ? tr('No grades yet', 'Aún sin notas') : tr('This is how you are doing', 'Así vas')), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, height: 1.35, color: C.text)),
            const SizedBox(height: 2),
            Text(facts, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
          ]),
        ),
        if (!narrow) ...[const SizedBox(width: Sp.lg), add],
      ]);
      final views = SegTabs<GradeView>(
        items: [(GradeView.cards, tr('Cards', 'Tarjetas'), null), (GradeView.list, tr('List', 'Lista'), null), (GradeView.course, tr('Course', 'Curso'), null)],
        value: view,
        onChanged: GradeView.set,
      );
      final split = Builder(builder: (b) => IconBtn(Ic.ellipsis, fill: _small(context) ? M.card : C.s4, tip: tr('How the course is split', 'Cómo se divide el curso'), onTap: () => _modeMenu(b)));
      final filters = terms.length < 2
          ? null
          : _Filters([
              _Filter(tr('Whole course', 'Todo el curso'), on: pick == null, onTap: () => setState(() => _term = null)),
              for (final t in terms) _Filter('${termName(t.n, mode)}${manyYears ? ' · ${t.year % 100}/${(t.year + 1) % 100}' : ''}', on: pick == t, onTap: () => setState(() => _term = t)),
            ], color: c);
      final per = max(1, ((box.maxWidth - p._px * 2 + Sp.md) / (narrow ? 158 : 232)).floor());
      return ListView(padding: p._pad, children: [
        head,
        if (narrow) ...[const SizedBox(height: Sp.lg), Align(alignment: Alignment.centerLeft, child: add)],
        if (next != null && !missing && avg != null) ...[
          const SizedBox(height: Sp.lg),
          _Needs(color: c, exams: list, next: next, goal: s.goal, onGoal: (g) {
            haptic();
            s.goal = s.goal == g ? null : g;
            Vault.instance.saveSubject(s);
          }),
        ],
        SizedBox(height: _gap(context) - Sp.sm),
        if (narrow) ...[
          Row(children: [Expanded(child: views), const SizedBox(width: Sp.sm), split]),
          if (filters != null) ...[const SizedBox(height: Sp.md), filters],
        ] else
          Row(children: [views, const SizedBox(width: Sp.lg), Expanded(child: filters ?? const SizedBox.shrink()), const SizedBox(width: Sp.sm), split]),
        const SizedBox(height: Sp.lg),
        AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : Mo.slow,
          reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
          switchInCurve: Mo.enter,
          switchOutCurve: Mo.exit,
          layoutBuilder: (now, old) => Stack(alignment: Alignment.topCenter, children: [for (final o in old) Positioned(left: 0, right: 0, top: 0, child: o), ?now]),
          child: KeyedSubtree(
            key: ValueKey(view),
            child: switch (view) {
              GradeView.cards => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < list.length; i += per) ...[
                    if (i > 0) const SizedBox(height: Sp.md),
                    Row(children: [
                      for (var j = i; j < i + per; j++) ...[
                        if (j > i) const SizedBox(width: Sp.md),
                        Expanded(
                          child: j >= list.length
                              ? const SizedBox.shrink()
                              : SizedBox(
                                  height: MediaQuery.textScalerOf(context).scale(136).clamp(136.0, 190.0),
                                  child: PostItTarget(key: ValueKey(list[j].id), place: 'e:${list[j].id}', mark: true, child: _GradeTile(line: _ExamLine(e: list[j], p: p, color: c, narrow: narrow), s: s, color: c)),
                                ),
                        ),
                      ],
                    ]),
                  ],
                ]),
              GradeView.list => _Box.list([for (final e in list) PostItTarget(key: ValueKey(e.id), place: 'e:${e.id}', mark: true, child: _ExamLine(e: e, p: p, color: c, narrow: narrow))]),
              GradeView.course => _CourseLine(exams: list, s: s, color: c, p: p, need: need == null || need <= 0 || need > 10 ? null : (next!, need)),
            },
          ),
        ),
      ]);
    });
  }

  Future<void> _modeMenu(BuildContext b) async {
    final mode = _termMode;
    final r = await menuAt<String>(b, p._below(b), [
      MenuOpt('tri', tr('Three terms', 'Por trimestres'), selected: mode == TermMode.tri),
      MenuOpt('sem', tr('Two semesters', 'Por cuatrimestres'), selected: mode == TermMode.sem),
      MenuOpt('none', tr('Whole course only', 'Solo el curso entero'), selected: mode == TermMode.none),
    ]);
    if (r != null) AppState.instance.setSetting('studyTerms', r);
  }
}

class _Needs extends StatelessWidget {
  const _Needs({required this.color, required this.exams, required this.next, required this.goal, required this.onGoal});
  final Color color;
  final List<Exam> exams;
  final Exam next;
  final double? goal;
  final ValueChanged<double> onGoal;

  @override
  Widget build(BuildContext context) {
    final marks = <double>{5, 6, 7, 8, 9, 10, ?goal}.toList()..sort();
    final others = exams.any((e) => e.grade == null && e.id != next.id);
    final pass = needInNext(exams, next, 5) ?? 0;
    final title = pass <= 0
        ? tr('You already pass, whatever happens in ${next.title}', 'Ya apruebas, pase lo que pase en ${next.title}')
        : pass > 10.049
            ? tr('${next.title} alone is not enough to pass', 'Con ${next.title} solo no basta para aprobar')
            : tr('To pass you need ${gradeText(max(.1, pass))} in ${next.title}', 'Para aprobar necesitas un ${gradeText(max(.1, pass))} en ${next.title}');
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w700, color: C.text)),
      const SizedBox(height: 2),
      Text(others ? tr('If the rest goes like your average. Tap a final grade to aim for it.', 'Si el resto va como tu media. Toca una nota final para ir a por ella.') : tr('Tap a final grade to aim for it.', 'Toca una nota final para ir a por ella.'), style: TextStyle(fontSize: Fs.xs, height: 1.4, fontWeight: FontWeight.w500, color: C.faint)),
    ]);
    final row = Row(children: [for (final m in marks) Expanded(child: _step(m))]);
    return _Box(
      padding: EdgeInsets.fromLTRB(_inset(context), Sp.md, _small(context) ? Sp.sm : Sp.md, Sp.md),
      child: LayoutBuilder(
        builder: (_, b) => b.maxWidth < 680
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, const SizedBox(height: Sp.md), row])
            : Row(children: [Expanded(child: text), const SizedBox(width: Sp.xl), SizedBox(width: 68.0 * marks.length, child: row)]),
      ),
    );
  }

  Widget _step(double mark) {
    final need = needInNext(exams, next, mark) ?? 0;
    final on = goal == mark;
    final safe = need <= 0, never = need > 10.049;
    const fig = [FontFeature.tabularFigures()];
    return Tooltip(
      message: safe ? tr('Already secured', 'Ya asegurado') : (never ? tr('Out of reach: it would take ${gradeText(need)}', 'Fuera de alcance: haría falta un ${gradeText(need)}') : (on ? tr('Your goal', 'Tu objetivo') : tr('Make it my goal', 'Ponerlo de objetivo'))),
      waitDuration: const Duration(milliseconds: 400),
      child: Hover(
        onTap: () => onGoal(mark),
        r: R.md,
        scale: .97,
        color: on ? _tint(color, .26) : Colors.transparent,
        padding: const EdgeInsets.symmetric(vertical: Sp.xs + 2),
        builder: (h) => Column(children: [
          SizedBox(
            height: 22,
            child: safe
                ? Icon(Ic.check, size: 16, color: C.text2)
                : FittedBox(fit: BoxFit.scaleDown, child: Text(never ? '–' : gradeText(max(.1, need)), style: TextStyle(fontSize: Fs.lg, height: 1.2, fontWeight: FontWeight.w700, color: never ? C.dim : C.text, fontFeatures: fig))),
          ),
          FittedBox(fit: BoxFit.scaleDown, child: Text(tr('for ${gradeText(mark)}', 'para ${gradeText(mark)}'), maxLines: 1, style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w600, color: on ? C.text2 : C.faint, fontFeatures: fig))),
        ]),
      ),
    );
  }
}

class _ExamLine extends StatelessWidget {
  const _ExamLine({required this.e, required this.p, required this.color, required this.narrow});
  final Exam e;
  final _SubjectPageState p;
  final Color color;
  final bool narrow;

  Future<void> _menu(BuildContext b) async {
    final r = await menuAt(b, p._below(b), [
      MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil),
      if (_daysTo(e.date) > 0) MenuOpt('plan', tr('Study plan until the day', 'Plan de estudio hasta el día'), icon: Ic.calendarPlus),
      if (_daysTo(e.date) >= 0 && Mocks.ready(p.s)) MenuOpt('mock', tr('Mock exam with your cards', 'Examen de prueba con tus tarjetas'), icon: Ic.exam),
      MenuOpt('postit', tr('Add a sticky note', 'Pegar un post-it'), icon: Ic.stickyNote),
      MenuOpt('test', tr('AI practice quiz', 'Test de práctica con IA'), icon: Ic.sparkle),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!p.mounted || r == null) return;
    switch (r) {
      case 'edit':
        _editExam(p.context, p.s, e: e);
      case 'postit':
        newPostIt(p.context, on: 'e:${e.id}');
      case 'plan':
        p._plan(e);
      case 'mock':
        Mocks.open(p.s, exam: e);
      case 'test':
        p._ai(tr('Make me a 10-question quiz (with answers at the end) for "${e.title}" (${Exam.label(e.kind)}).', 'Hazme un test de 10 preguntas (con soluciones al final) para «${e.title}» (${Exam.label(e.kind)}).'));
      case 'delete':
        final s = p.s;
        final at = s.exams.indexOf(e);
        s.exams.remove(e);
        p._save();
        toast(p.context, tr('${e.title} deleted', '${e.title}: borrada'), onUndo: () {
          if (s.exams.contains(e)) return;
          s.exams.insert(min(at, s.exams.length), e);
          Vault.instance.saveSubject(s);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    const fig = [FontFeature.tabularFigures()];
    final s = p.s;
    final days = _daysTo(e.date);
    final past = days < 0;
    bool inExam(Topic t) => e.topicIds.isEmpty || e.topicIds.contains(t.id);
    final ready = _ready(s, e);
    final meta = [
      if (!e.title.toLowerCase().contains(Exam.label(e.kind).toLowerCase())) Exam.label(e.kind),
      if (!narrow) toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(e.date)),
      _inDays(days),
      if (past && e.grade == null) tr('grade missing', 'falta la nota'),
    ].join(' · ');
    final dots = s.topics.isEmpty || e.grade != null
        ? null
        : Row(children: [
            Flexible(
              child: Wrap(spacing: 5, runSpacing: 5, children: [
                for (final t in s.topics)
                  Tooltip(
                    message: '${t.name} · ${inExam(t) ? topicStates[t.status.clamp(0, 3)] : tr('not in this exam', 'no entra')}',
                    waitDuration: const Duration(milliseconds: 250),
                    child: AnimatedOpacity(duration: Mo.fast, opacity: inExam(t) ? 1 : .25, child: _TopicDot(status: t.status.clamp(0, 3), color: color, size: 10)),
                  ),
              ]),
            ),
            const SizedBox(width: Sp.md),
            Text(tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: fig)),
          ]);
    return Builder(
      builder: (row) => GestureDetector(
        onSecondaryTapUp: (_) => _menu(row),
        onLongPress: touchUI(context) ? () => _menu(row) : null,
        child: _Line(
            onTap: () => _editExam(context, s, e: e),
            v: Sp.sm + 2,
            builder: (h) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _DatePlate(e.date, color: color, past: past),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.base, height: 1.3, color: past ? C.text2 : C.text)),
                  const SizedBox(height: 2),
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: !past && days <= 7 ? C.text2 : C.muted)),
                  if (dots != null) ...[const SizedBox(height: Sp.sm), dots],
                ]),
              ),
              const SizedBox(width: Sp.sm),
              if (!narrow) AnimatedOpacity(duration: Mo.fast, opacity: h ? 1 : 0, child: Padding(padding: const EdgeInsets.only(right: Sp.xs, top: 4), child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: 28, iconSize: 16, tip: tr('Options', 'Opciones'), onTap: () => _menu(b))))),
              _NumBox(key: ValueKey('w${e.id}${e.weight}'), value: e.weight, hint: tr('weight', 'peso'), suffix: ' %', hot: h, onChanged: (v) {
                e.weight = v;
                p._save();
              }),
              const SizedBox(width: Sp.xs),
              _NumBox(key: ValueKey('g${e.id}${e.grade}'), value: e.grade, hint: tr('grade', 'nota'), strong: true, hot: h, top: 10, onChanged: (v) {
                e.grade = v;
                p._save();
              }),
            ]),
          ),
      ),
    );
  }
}

class _NumBox extends StatefulWidget {
  const _NumBox({super.key, required this.value, required this.hint, required this.onChanged, this.strong = false, this.hot = false, this.suffix = '', this.top = 1000});
  final double? value;
  final String hint;
  final ValueChanged<double?> onChanged;
  final bool strong;
  final bool hot;
  final String suffix;
  final double top;

  @override
  State<_NumBox> createState() => _NumBoxState();
}

class _NumBoxState extends State<_NumBox> {
  String get _raw => widget.value == null ? '' : widget.value!.toString().replaceAll(RegExp(r'\.0$'), '').replaceAll('.', Lang.es ? ',' : '.');
  late final _c = TextEditingController(text: _raw.isEmpty ? '' : '$_raw${widget.suffix}');
  late final _f = FocusNode()..addListener(_moved);

  void _moved() {
    if (_f.hasFocus) {
      _c.text = _raw;
      _c.selection = TextSelection(baseOffset: 0, extentOffset: _raw.length);
    } else {
      final v = _parseNum(_c.text)?.clamp(0, widget.top).toDouble();
      _c.text = v == null ? '' : '${v.toString().replaceAll(RegExp(r'\.0$'), '').replaceAll('.', Lang.es ? ',' : '.')}${widget.suffix}';
      if (v != widget.value) widget.onChanged(v);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _f.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Mo.fast,
        width: widget.strong ? 56 : 58,
        height: 36,
        decoration: SoftBox(color: _f.hasFocus ? C.picked : (widget.hot || (widget.value == null && touchUI(context)) ? C.active : Colors.transparent), borderRadius: BorderRadius.circular(R.sm)),
        alignment: Alignment.center,
        child: TextField(
          controller: _c,
          focusNode: _f,
          onSubmitted: (_) => _f.unfocus(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textAlign: TextAlign.center,
          cursorColor: C.text,
          style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], fontSize: widget.strong ? Fs.xl : Fs.sm, height: 1.2, color: widget.strong ? C.text : C.muted, fontWeight: widget.strong ? FontWeight.w700 : FontWeight.w600),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(color: C.dim, fontSize: Fs.xs, fontWeight: FontWeight.w600),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isDense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      );
}

class _CourseGrades extends StatefulWidget {
  const _CourseGrades({required this.subjects, required this.onOpen});
  final List<Subject> subjects;
  final ValueChanged<Subject> onOpen;

  @override
  State<_CourseGrades> createState() => _CourseGradesState();
}

class _CourseGradesState extends State<_CourseGrades> {
  Term? _term;

  @override
  Widget build(BuildContext context) {
    final mode = _termMode;
    final graded = [for (final s in widget.subjects) for (final e in s.exams) if (e.grade != null) e];
    final terms = {for (final e in graded) termOf(e, mode)}.toList()..sort((a, b) => a.year != b.year ? a.year - b.year : a.n - b.n);
    final pick = terms.contains(_term) ? _term : null;
    final years = terms.map((t) => t.year).toSet().length > 1;
    final rows = [
      for (final s in widget.subjects)
        if (averageOf(s.exams.where((e) => pick == null || termOf(e, mode) == pick)) case final double a) (s, a),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    final mean = rows.fold<double>(0, (a, r) => a + r.$2) / rows.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SectionHead(tr('Grades', 'Notas'), meta: rows.length < 2 ? null : tr('${gradeText(mean)} across ${rows.length} subjects', '${gradeText(mean)} entre ${rows.length} asignaturas')),
      if (terms.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: _Filters([
              _Filter(tr('Whole course', 'Todo el curso'), on: pick == null, onTap: () => setState(() => _term = null)),
              for (final t in terms) _Filter('${termName(t.n, mode)}${years ? ' · ${t.year % 100}/${(t.year + 1) % 100}' : ''}', on: pick == t, onTap: () => setState(() => _term = t)),
            ]),
        ),
      _Box.list([
          for (final (s, a) in rows)
            _Line(
              onTap: () => widget.onOpen(s),
              v: Sp.sm + 2,
              builder: (_) => LayoutBuilder(builder: (context, b) {
                final narrow = b.maxWidth < 480;
                final name = Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text));
                final rule = _Rule(value: a, goal: s.goal, color: pigment(Color(s.color)));
                return Row(children: [
                  SizedBox(width: 20, child: Icon(subjectIcon(s), size: 18, color: C.ink(pigment(Color(s.color))))),
                  const SizedBox(width: Sp.md),
                  if (narrow) Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, const SizedBox(height: Sp.sm), rule])) else ...[SizedBox(width: 170, child: name), const SizedBox(width: Sp.lg), Expanded(child: rule)],
                  SizedBox(width: 52, child: Text(gradeText(a), textAlign: TextAlign.end, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()]))),
                ]);
              }),
            ),
      ]),
    ]);
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.value, required this.color, this.goal});
  final double value;
  final double? goal;
  final Color color;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: goal == null ? '' : tr('goal ${gradeText(goal!)}', 'objetivo ${gradeText(goal!)}'),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: reduceMotion ? Duration.zero : Mo.panel * 2,
          curve: Mo.settle,
          builder: (_, v, _) => CustomPaint(size: const Size(double.infinity, 12), painter: _RulePainter(v, goal, dotInk(color))),
        ),
      );
}

class _RulePainter extends CustomPainter {
  _RulePainter(this.v, this.goal, this.color);
  final double v;
  final double? goal;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final n = size.width > 420 ? 50 : 30;
    final step = (size.width - 8) / n;
    final p = Paint();
    final y = size.height / 2;
    for (var i = 0; i <= n; i++) {
      final at = i / n * 10;
      p.color = at <= v ? Color.lerp(color, _paper, .45)! : C.active;
      canvas.drawCircle(Offset(4 + i * step, y), 2, p);
    }
    double x(double g) => 4 + (g / 10 * n).round().clamp(0, n) * step;
    if (goal != null) canvas.drawCircle(Offset(x(goal!), y), 4.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = C.muted);
    canvas.drawCircle(Offset(x(v), y), 4, p..color = color);
  }

  @override
  bool shouldRepaint(_RulePainter o) => o.v != v || o.goal != goal || o.color != color;
}
