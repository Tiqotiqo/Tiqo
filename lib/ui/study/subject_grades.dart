part of 'study_view.dart';

String gradeText(double v) {
  final t = v.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
  return Lang.es ? t.replaceAll('.', ',') : t;
}

TermMode get _termMode => termModeOf(AppState.instance.setting<String>('studyTerms', 'tri'));

double? _parseNum(String t) => double.tryParse(t.replaceAll(',', '.').replaceAll('%', '').trim());

@visibleForTesting
Future<void> debugEditExam(BuildContext context, Subject s) => _editExam(context, s, e: s.nextExam);

Future<void> _editExam(BuildContext context, Subject s, {Exam? e}) async {
  final title = TextEditingController(text: e?.title ?? '');
  String num(double? v) => v == null ? '' : v.toString().replaceAll(RegExp(r'\.0$'), '');
  final weight = TextEditingController(text: num(e?.weight));
  final grade = TextEditingController(text: num(e?.grade));
  var kind = e?.kind ?? Exam.kinds.first;
  var date = e?.date ?? addDays(dateOnly(DateTime.now()), 14);
  var term = e?.term;
  final mode = _termMode;
  final picked = {...e?.topicIds ?? const <String>[]};
  final ok = await showSqDialog<bool>(
    context,
    width: 480,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 18, bottom: Sp.sm), child: Text(t, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)));
      final past = _daysTo(date) <= 0;
      final auto = termAt(date, mode).n;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .86),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
            child: Text(e == null ? tr('New assessment', 'Nueva prueba') : tr('Edit assessment', 'Editar prueba'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4)),
          ),
          Flexible(
            child: EdgeFade(
              top: 24,
              bottom: 32,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, Sp.sm),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Field(controller: title, hint: tr('Name: Chapter 3, Final…', 'Nombre: Tema 3, Final…'), autofocus: e == null, onSubmit: (_) => Navigator.pop(ctx, true)),
                  const SizedBox(height: Sp.md),
                  Wrap(spacing: 6, runSpacing: 6, children: [for (final k in Exam.kinds) Chip2(Exam.label(k), on: kind == k, color: C.text, onTap: () => set(() => kind = k))]),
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
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (var i = 1; i <= (mode == TermMode.tri ? 3 : 2); i++) Chip2(termName(i, mode), on: (term ?? auto) == i, color: C.text, onTap: () => set(() => term = i == auto ? null : i)),
                    ]),
                  ],
                  label(tr('How much it counts', 'Cuánto cuenta')),
                  Row(children: [
                    Expanded(child: Field(controller: weight, hint: tr('Weight %', 'Peso %'), keyboard: const TextInputType.numberWithOptions(decimal: true))),
                    const SizedBox(width: Sp.sm),
                    Expanded(child: Field(controller: grade, hint: past ? tr('Grade out of 10', 'Nota sobre 10') : tr('Grade, when you have it', 'Nota, cuando la tengas'), keyboard: const TextInputType.numberWithOptions(decimal: true))),
                  ]),
                  if (s.topics.isNotEmpty) ...[
                    label(tr('What it covers', 'Qué entra')),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      Chip2(tr('Everything', 'Todo'), on: picked.isEmpty, color: C.text, onTap: () => set(picked.clear)),
                      for (final t in s.topics) Chip2(t.name, on: picked.contains(t.id), color: C.text, onTap: () => set(() => picked.contains(t.id) ? picked.remove(t.id) : picked.add(t.id))),
                    ]),
                  ],
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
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

/// Evaluación: la media manda, su camino se ve en puntos y debajo cada objetivo dice qué nota pide.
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
    final c = Color(s.color);
    if (s.exams.isEmpty) {
      return ListView(padding: EdgeInsets.fromLTRB(p._px, Sp.sm, p._px, p._pb), children: [
        _Blank(
          icon: Ic.calendarDays,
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
      final wide = box.maxWidth > 860;
      final next = nextUngraded(list);
      final path = runningAverage(list);
      final add = Btn(tr('New assessment', 'Nueva prueba'), icon: Ic.plus, primary: true, pill: !narrow, onTap: () => _editExam(context, s));
      final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Average', 'Media'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
        const SizedBox(height: Sp.sm),
        if (avg == null)
          Text(tr('No grades yet', 'Aún sin notas'), style: const TextStyle(fontSize: Fs.x3, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -1, color: C.faint))
        else
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.base,
              child: Text(Lang.es ? avg.toStringAsFixed(2).replaceAll('.', ',') : avg.toStringAsFixed(2), key: ValueKey(avg.toStringAsFixed(2)), style: const TextStyle(fontSize: 64, height: 1, fontWeight: FontWeight.w700, letterSpacing: -2.5, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            if (s.goal != null) ...[const SizedBox(width: Sp.md), Flexible(child: Text(tr('goal ${gradeText(s.goal!)}', 'objetivo ${gradeText(s.goal!)}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.faint)))],
          ]),
        const SizedBox(height: Sp.md),
        if (line != null) Text(line, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, height: 1.35, color: C.text2)),
        const SizedBox(height: 2),
        Text(facts, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
      ]);
      final chart = path.length < 2
          ? null
          : _Box(
              padding: const EdgeInsets.all(Sp.xl - 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(tr('How it has moved', 'Cómo se ha movido'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.text))),
                  _Key(C.text, tr('average', 'media')),
                  const SizedBox(width: Sp.md),
                  _Key(c, tr('grade', 'nota')),
                ]),
                const SizedBox(height: Sp.lg),
                GradePath(path: path, goal: s.goal, color: c, height: 150),
              ]),
            );
      final ladder = next == null || missing
          ? null
          : _Box(
              padding: const EdgeInsets.all(Sp.xl - 4),
              child: _Ladder(exams: list, next: next, goal: s.goal, onGoal: (g) {
                haptic();
                s.goal = s.goal == g ? null : g;
                Vault.instance.saveSubject(s);
              }),
            );
      return ListView(padding: EdgeInsets.fromLTRB(p._px, Sp.sm, p._px, p._pb), children: [
        if (terms.length > 1 || (mode != TermMode.none && !narrow)) ...[
          Row(children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  if (terms.length > 1) ...[
                    _PillTab(tr('Whole course', 'Todo el curso'), on: pick == null, onTap: () => setState(() => _term = null)),
                    for (final t in terms) _PillTab('${termName(t.n, mode)}${manyYears ? ' · ${t.year % 100}/${(t.year + 1) % 100}' : ''}', on: pick == t, onTap: () => setState(() => _term = t)),
                  ],
                ]),
              ),
            ),
            if (!narrow) add,
          ]),
          const SizedBox(height: Sp.lg),
        ],
        Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.xs), child: head),
        if (narrow || (mode == TermMode.none && terms.length <= 1)) ...[const SizedBox(height: Sp.lg), Align(alignment: Alignment.centerLeft, child: add)],
        const SizedBox(height: Sp.xl),
        if (chart != null && ladder != null && wide)
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: chart), const SizedBox(width: Sp.lg), Expanded(child: ladder)]))
        else ...[
          ?chart,
          if (chart != null && ladder != null) const SizedBox(height: Sp.md),
          ?ladder,
        ],
        if (chart != null || ladder != null) const SizedBox(height: Sp.xl),
        _SectionHead(tr('Assessments', 'Pruebas'), trailing: Builder(builder: (b) => IconBtn(Ic.ellipsis, tip: tr('How the course is split', 'Cómo se divide el curso'), onTap: () => _modeMenu(b)))),
        _Box(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [for (final e in list) _ExamLine(key: ValueKey(e.id), e: e, p: p, color: c, narrow: narrow)]),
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

class _Key extends StatelessWidget {
  const _Key(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
      ]);
}

/// La media después de cada nota, sobre el mismo panel de puntos que el resto de gráficas.
class GradePath extends StatelessWidget {
  const GradePath({super.key, required this.path, required this.color, this.goal, this.height = 150});
  final List<(Exam, double)> path;
  final double? goal;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final all = [for (final (e, a) in path) ...[e.grade!, a], ?goal];
    final lo = (all.reduce(min) - .6).floorToDouble().clamp(0.0, 9.0);
    final hi = max(lo + 2, (all.reduce(max) + .4).ceilToDouble().clamp(1.0, 10.0));
    const axis = TextStyle(fontSize: Fs.xxs, height: 1, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]);
    return SizedBox(
      height: height,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Column(children: [
            Expanded(
              child: Stack(children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: reduceMotion ? Duration.zero : Mo.panel * 3,
                      curve: Mo.settle,
                      builder: (_, t, _) => CustomPaint(painter: _PathPainter([for (final (e, a) in path) (e.grade!, a)], goal, color, lo, hi, t)),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Row(children: [
                    for (final (e, a) in path)
                      Expanded(child: Tooltip(message: tr('${e.title}: ${gradeText(e.grade!)} · average ${gradeText(a)}', '${e.title}: ${gradeText(e.grade!)} · media ${gradeText(a)}'), child: const SizedBox.expand())),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: Sp.sm),
            Row(children: [
              for (final (i, (e, _)) in path.indexed)
                Expanded(child: path.length > 9 && i.isOdd ? const SizedBox.shrink() : Text(DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(e.date), textAlign: TextAlign.center, maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: axis)),
            ]),
          ]),
        ),
        SizedBox(
          width: 22,
          child: Padding(
            padding: const EdgeInsets.only(bottom: Fs.xxs + Sp.sm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('${hi.round()}', style: axis), Text('${lo.round()}', style: axis)]),
          ),
        ),
      ]),
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter(this.path, this.goal, this.color, this.lo, this.hi, this.t);
  final List<(double, double)> path;
  final double? goal;
  final Color color;
  final double lo, hi, t;

  @override
  void paint(Canvas canvas, Size size) {
    const want = 9.0;
    final rows = max(4, (size.height / want).round());
    final cols = max(8, (size.width / want).round());
    final px = size.width / cols, py = size.height / rows;
    int row(double v) => ((v - lo) / (hi - lo) * (rows - 1)).round().clamp(0, rows - 1);
    double y(int r) => size.height - (r + .5) * py;
    double at(double x) {
      final f = x / size.width * path.length - .5;
      if (f <= 0) return path.first.$2;
      final i = f.floor();
      if (i >= path.length - 1) return path.last.$2;
      final k = f - i;
      final e = k * k * (3 - 2 * k);
      return path[i].$2 + (path[i + 1].$2 - path[i].$2) * e;
    }

    final g = goal == null ? -1 : row(goal!);
    final p = Paint();
    final first = size.width / path.length * .5;
    for (var i = 0; i < cols; i++) {
      final x = (i + .5) * px;
      final on = x >= first - px && x <= size.width * t;
      final r = row(at(x));
      for (var j = 0; j < rows; j++) {
        final lit = on && j == r;
        p.color = lit ? C.text : (j == g && i.isEven ? C.dim : C.active);
        canvas.drawCircle(Offset(x, y(j)), want * (lit ? .3 : .22), p);
      }
    }
    for (var i = 0; i < path.length; i++) {
      final x = size.width / path.length * (i + .5);
      final v = ((t - x / size.width) * 6 + .4).clamp(0.0, 1.0);
      if (v == 0) continue;
      final c = Offset((x / px).floor() * px + px / 2, y(row(path[i].$1)));
      canvas.drawCircle(c, want * .72 * v, Paint()..color = C.s2);
      canvas.drawCircle(c, want * .5 * v, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_PathPainter o) => o.t != t || o.goal != goal || o.color != color || !listEquals(o.path, path);
}

/// Qué nota pide cada final posible. Diez puntos por columna: cuantos más encendidos, más cuesta. Tocar una la hace objetivo.
class _Ladder extends StatelessWidget {
  const _Ladder({required this.exams, required this.next, required this.goal, required this.onGoal});
  final List<Exam> exams;
  final Exam next;
  final double? goal;
  final ValueChanged<double> onGoal;

  @override
  Widget build(BuildContext context) {
    final marks = <double>{5, 6, 7, 8, 9, 10, ?goal}.toList()..sort();
    final others = exams.where((e) => e.grade == null && e.id != next.id).isNotEmpty;
    final known = averageOf(exams) != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('What you need in ${next.title}', 'Lo que necesitas en ${next.title}'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.text)),
      const SizedBox(height: 2),
      Text(
        !others ? tr('To finish the course with…', 'Para acabar el curso con un…') : (known ? tr('To finish with…, if the rest goes like your average', 'Para acabar con un…, si el resto va como tu media') : tr('To finish with…, if the rest goes the same', 'Para acabar con un…, si el resto va igual')),
        style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint),
      ),
      const SizedBox(height: Sp.md),
      Row(children: [for (final m in marks) Expanded(child: _step(m))]),
    ]);
  }

  Widget _step(double mark) {
    final need = needInNext(exams, next, mark) ?? 0;
    final on = goal == mark;
    final safe = need <= 0, never = need > 10.049;
    final lit = safe || never ? 0 : need.ceil().clamp(1, 10);
    const fig = [FontFeature.tabularFigures()];
    return Tooltip(
      message: safe ? tr('Already secured', 'Ya asegurado') : (never ? tr('Out of reach: it would take ${gradeText(need)}', 'Fuera de alcance: haría falta un ${gradeText(need)}') : (on ? tr('Your goal', 'Tu objetivo') : tr('Make it my goal', 'Ponerlo de objetivo'))),
      waitDuration: const Duration(milliseconds: 400),
      child: Hover(
        onTap: () => onGoal(mark),
        r: R.md,
        scale: .97,
        color: on ? C.picked : Colors.transparent,
        padding: const EdgeInsets.symmetric(vertical: Sp.sm),
        builder: (h) => Column(children: [
          SizedBox(
            height: 20,
            child: safe
                ? const Icon(Ic.check, size: 15, color: C.text2)
                : FittedBox(fit: BoxFit.scaleDown, child: Text(never ? '—' : gradeText(max(.1, need)), style: TextStyle(fontSize: Fs.md, height: 1.2, fontWeight: FontWeight.w700, color: never ? C.dim : C.text, fontFeatures: fig))),
          ),
          const SizedBox(height: Sp.sm),
          for (var i = 9; i >= 0; i--)
            AnimatedContainer(
              duration: reduceMotion ? Duration.zero : Mo.slow,
              width: 5,
              height: 5,
              margin: const EdgeInsets.symmetric(vertical: 1.5),
              decoration: BoxDecoration(color: i < lit ? (on ? C.text : dotRest) : (on ? const Color(0x24FFFFFF) : C.active), shape: BoxShape.circle),
            ),
          const SizedBox(height: Sp.sm),
          Text(gradeText(mark), style: TextStyle(fontSize: Fs.sm, height: 1.2, fontWeight: FontWeight.w700, color: on ? C.text : C.faint, fontFeatures: fig)),
        ]),
      ),
    );
  }
}

class _ExamLine extends StatelessWidget {
  const _ExamLine({super.key, required this.e, required this.p, required this.color, required this.narrow});
  final Exam e;
  final _SubjectPageState p;
  final Color color;
  final bool narrow;

  Future<void> _menu(BuildContext b) async {
    final r = await menuAt(b, p._below(b), [
      MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil),
      if (_daysTo(e.date) > 0) MenuOpt('plan', tr('Study plan until the day', 'Plan de estudio hasta el día'), icon: Ic.calendarPlus),
      MenuOpt('test', tr('AI practice quiz', 'Test de práctica con IA'), icon: Ic.sparkle),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!p.mounted || r == null) return;
    switch (r) {
      case 'edit':
        _editExam(p.context, p.s, e: e);
      case 'plan':
        p._plan(e);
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
            Text(tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: fig)),
          ]);
    return Builder(
      builder: (row) => GestureDetector(
        onSecondaryTapUp: (_) => _menu(row),
        onLongPress: touchUI(context) ? () => _menu(row) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Hover(
            r: R.lg - 2,
            onTap: () => _editExam(context, s, e: e),
            padding: EdgeInsets.fromLTRB(narrow ? Sp.xs : Sp.md, Sp.md, narrow ? Sp.xs : Sp.md, Sp.md),
            builder: (h) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: narrow ? 44 : 52,
                child: Column(children: [
                  Text(DateFormat('d', Lang.code).format(e.date), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, height: 1.15, letterSpacing: -.4, color: past ? C.faint : C.text, fontFeatures: fig)),
                  Text(DateFormat('MMM', Lang.code).format(e.date), maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.xs, color: C.faint)),
                ]),
              ),
              SizedBox(width: narrow ? Sp.sm : Sp.lg),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.base, height: 1.3, color: past ? C.text2 : C.text)),
                  const SizedBox(height: 2),
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: !past && days <= 7 ? C.text2 : C.muted)),
                  if (dots != null) ...[const SizedBox(height: Sp.sm), dots],
                ]),
              ),
              const SizedBox(width: Sp.sm),
              _NumBox(key: ValueKey('w${e.id}${e.weight}'), value: e.weight, hint: tr('weight', 'peso'), suffix: ' %', hot: h, onChanged: (v) {
                e.weight = v;
                p._save();
              }),
              const SizedBox(width: Sp.xs),
              _NumBox(key: ValueKey('g${e.id}${e.grade}'), value: e.grade, hint: tr('grade', 'nota'), strong: true, hot: h, top: 10, onChanged: (v) {
                e.grade = v;
                p._save();
              }),
              if (!narrow) AnimatedOpacity(duration: Mo.fast, opacity: h ? 1 : 0, child: Padding(padding: const EdgeInsets.only(left: Sp.xs, top: 3), child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: 30, iconSize: 15, tip: tr('Options', 'Opciones'), onTap: () => _menu(b))))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Un número que se escribe en su sitio (peso, nota). Se guarda al salir o con Intro; el fondo solo aparece al acercarse.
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
        decoration: BoxDecoration(color: _f.hasFocus ? C.picked : (widget.hot || (widget.value == null && touchUI(context)) ? C.active : Colors.transparent), borderRadius: BorderRadius.circular(R.sm)),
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
            hintStyle: const TextStyle(color: C.dim, fontSize: Fs.xs, fontWeight: FontWeight.w600),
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

/// Las medias de todas las asignaturas sobre una misma regla del 0 al 10.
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
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _PillTab(tr('Whole course', 'Todo el curso'), on: pick == null, onTap: () => setState(() => _term = null)),
              for (final t in terms) _PillTab('${termName(t.n, mode)}${years ? ' · ${t.year % 100}/${(t.year + 1) % 100}' : ''}', on: pick == t, onTap: () => setState(() => _term = t)),
            ]),
          ),
        ),
      _Box(
        padding: const EdgeInsets.all(6),
        child: Column(children: [
          for (final (s, a) in rows)
            Hover(
              onTap: () => widget.onOpen(s),
              r: R.lg - 2,
              padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: 10),
              builder: (_) => LayoutBuilder(builder: (context, b) {
                final narrow = b.maxWidth < 480;
                final name = Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text));
                final rule = _Rule(value: a, goal: s.goal, color: Color(s.color));
                return Row(children: [
                  Icon(subjectIcon(s), size: 16, color: Color(s.color)),
                  const SizedBox(width: Sp.md),
                  if (narrow) Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, const SizedBox(height: Sp.sm), rule])) else ...[SizedBox(width: 170, child: name), const SizedBox(width: Sp.lg), Expanded(child: rule)],
                  SizedBox(width: 52, child: Text(gradeText(a), textAlign: TextAlign.end, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()]))),
                ]);
              }),
            ),
        ]),
      ),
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
          builder: (_, v, _) => CustomPaint(size: const Size(double.infinity, 12), painter: _RulePainter(v, goal, color)),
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
      p.color = at <= v ? dotRest : C.active;
      canvas.drawCircle(Offset(4 + i * step, y), 2, p);
    }
    double x(double g) => 4 + (g / 10 * n).round().clamp(0, n) * step;
    if (goal != null) canvas.drawCircle(Offset(x(goal!), y), 4.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = C.muted);
    canvas.drawCircle(Offset(x(v), y), 4, p..color = color);
  }

  @override
  bool shouldRepaint(_RulePainter o) => o.v != v || o.goal != goal || o.color != color;
}
