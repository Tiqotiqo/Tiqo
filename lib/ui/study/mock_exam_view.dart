part of 'study_view.dart';

class MockPlan {
  MockPlan(this.subjectId, {Set<String>? topics, this.exam}) : topics = {...?topics};
  final String subjectId;
  final Set<String> topics;
  final String? exam;
  MockRun? run;
}

abstract final class Mocks {
  static void open(Subject s, {Exam? exam, Topic? topic}) {
    if (Nav.instance.dest != Dest.study) Nav.instance.go(Dest.study);
    final want = {if (topic != null) topic.id, ...?exam?.topicIds};
    final enough = mockReady(mockPool(StudyCards.of(s), topics: want));
    StudyNav.mock.value = MockPlan(s.id, exam: enough ? exam?.title : null, topics: enough ? want : null);
  }

  static bool ready(Subject s) => mockReady(mockPool(StudyCards.of(s)));

  static String _key(String id) => 'mocks:$id';

  static List<double> past(Subject s) => [for (final x in AppState.instance.setting<List>(_key(s.id), const [])) if (x is num) x.toDouble()];

  static void keep(Subject s, double grade) {
    final all = [...past(s), double.parse(grade.toStringAsFixed(2))];
    AppState.instance.setSetting(_key(s.id), all.length > 12 ? all.sublist(all.length - 12) : all);
  }

  static void forget(Subject s) => AppState.instance.setSettingQuiet(_key(s.id), null);
}

class _MockExam extends StatefulWidget {
  const _MockExam({required this.plan, required this.onClose});
  final MockPlan plan;
  final VoidCallback onClose;

  @override
  State<_MockExam> createState() => _MockExamState();
}

class _MockExamState extends State<_MockExam> {
  final _keys = FocusNode();
  Timer? _tick;
  int _dir = 1;
  bool _asking = false;

  int _count = AppState.instance.setting<int>('mockCount', 10);
  int _pace = AppState.instance.setting<int>('mockPace', 60);
  bool _minus = AppState.instance.setting<bool>('mockMinus', false);

  MockPlan get plan => widget.plan;
  MockRun? get run => plan.run;
  Subject? get _subject => Vault.instance.subjects[plan.subjectId];

  @override
  void initState() {
    super.initState();
    TiqoContext.show(this, _view);
    if (run != null && run!.end == null) _watch();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
  }

  @override
  void dispose() {
    TiqoContext.hide(this);
    _tick?.cancel();
    _keys.dispose();
    super.dispose();
  }

  TiqoView? _view() {
    final s = _subject, r = run;
    if (s == null) return null;
    if (r == null || r.end == null) return TiqoView(kind: 'subject', title: s.name, text: r == null ? subjectContext(s) : tr('Taking a mock exam right now. Don\'t give away answers.', 'Está haciendo un examen de prueba. No le des respuestas.'));
    return TiqoView(
      kind: 'subject',
      title: tr('Mock exam · ${s.name}', 'Examen de prueba · ${s.name}'),
      text: [
        tr('Mock exam grade: ${gradeText(r.grade)}. ${r.ok} right out of ${r.questions.length}.', 'Nota del examen de prueba: ${gradeText(r.grade)}. ${r.ok} bien de ${r.questions.length}.'),
        for (final q in r.missed.take(12)) tr('Missed: ${q.card.card.question} → ${q.card.card.answer}', 'Fallada: ${q.card.card.question} → ${q.card.card.answer}'),
      ].join('\n'),
    );
  }

  void _watch() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final r = run;
      if (r == null || r.end != null) return _tick?.cancel();
      if ((r.left(DateTime.now())?.inMilliseconds ?? 1) <= 0) {
        _hand(auto: true);
        return;
      }
      setState(() {});
    });
  }

  List<DeckCard> _pool(Subject s) => mockPool(StudyCards.of(s), topics: plan.topics);

  void _begin(Subject s) {
    final pool = _pool(s);
    if (!mockReady(pool)) return;
    final n = min(_count, pool.length);
    haptic(true);
    final st = AppState.instance;
    st.setSettingQuiet('mockCount', _count);
    st.setSettingQuiet('mockPace', _pace);
    st.setSettingQuiet('mockMinus', _minus);
    setState(() {
      _dir = 1;
      plan.run = MockRun(
        subjectId: s.id,
        questions: buildMock(pool, StudyCards.of(s), n, Random()),
        start: DateTime.now(),
        limit: _pace == 0 ? null : Duration(seconds: _pace * n),
        minus: _minus,
      );
    });
    _watch();
    _keys.requestFocus();
  }

  void _go(int to) {
    final r = run!;
    if (to < 0 || to >= r.questions.length || to == r.at) return;
    setState(() {
      _dir = to > r.at ? 1 : -1;
      r.at = to;
    });
  }

  void _pick(int i) {
    final q = run!.questions[run!.at];
    if (i >= q.options.length) return;
    haptic();
    setState(() => q.picked = q.picked == i ? null : i);
  }

  void _next() => run!.at == run!.questions.length - 1 ? _hand() : _go(run!.at + 1);

  Future<void> _hand({bool auto = false}) async {
    final r = run!;
    if (!auto && r.blank > 0) {
      if (_asking) return;
      _asking = true;
      final ok = await confirmSq(context, tr('Hand it in?', '¿Lo entregas?'), r.blank == 1 ? tr('You left 1 question blank.', 'Te dejas 1 pregunta en blanco.') : tr('You left ${r.blank} questions blank.', 'Te dejas ${r.blank} preguntas en blanco.'), ok: tr('Hand it in', 'Entregar'));
      _asking = false;
      if (!mounted || r.end != null) return;
      if (!ok) return _keys.requestFocus();
    }
    if (auto && _asking) Navigator.of(context, rootNavigator: true).maybePop(false);
    _tick?.cancel();
    final now = DateTime.now();
    final s = _subject;
    haptic(true);
    setState(() => r.end = now);
    if (r.grade >= 5) MascotCheer.fire();
    if (s == null) return;
    final fresh = {for (final c in StudyCards.of(s)) c.card.id: c};
    for (final q in r.missed) {
      final c = fresh[q.card.card.id];
      if (c != null) Deck.rate(Vault.instance, c, c.memory, Grade.again, now);
    }
    Mocks.keep(s, r.grade);
    final min_ = (r.used(now).inSeconds / 60).round();
    if (min_ > 0 && !FocusController.instance.running) {
      final k = dayKey(now);
      s.log[k] = (s.log[k] ?? 0) + min_;
      Vault.instance.saveSubject(s);
    }
    _keys.requestFocus();
  }

  Future<void> _leave() async {
    final r = run;
    if (r != null && r.end == null && r.blank < r.questions.length) {
      if (_asking) return;
      _asking = true;
      final ok = await confirmSq(context, tr('Leave the exam?', '¿Dejar el examen?'), tr('What you have answered is lost.', 'Se pierde lo que has contestado.'), ok: tr('Leave', 'Salir'));
      _asking = false;
      if (!mounted) return;
      if (!ok) return _keys.requestFocus();
    }
    widget.onClose();
  }

  void _missedRound(Subject s) {
    final fresh = {for (final c in StudyCards.of(s)) c.card.id: c};
    final cards = [for (final q in run!.toReview) ?fresh[q.card.card.id]];
    widget.onClose();
    StudyCards.open(CardRound(cards, title: s.name, subjectId: s.id));
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      _leave();
      return KeyEventResult.handled;
    }
    final kb = HardwareKeyboard.instance;
    if (kb.isControlPressed || kb.isAltPressed || kb.isMetaPressed || !n.hasPrimaryFocus) return KeyEventResult.ignored;
    final s = _subject, r = run;
    final enter = k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter;
    if (r == null) {
      if (!enter || s == null) return KeyEventResult.ignored;
      _begin(s);
      return KeyEventResult.handled;
    }
    if (r.end != null) {
      if (!enter) return KeyEventResult.ignored;
      s != null && r.missed.isNotEmpty ? _missedRound(s) : widget.onClose();
      return KeyEventResult.handled;
    }
    if (enter) {
      _next();
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _go(r.at + 1);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _go(r.at - 1);
    } else {
      final i = '1234abcd'.indexOf((e.character ?? ' ').toLowerCase());
      if (i < 0) return KeyEventResult.ignored;
      _pick(i % 4);
    }
    return KeyEventResult.handled;
  }

  Paper _paper = Paper.now;

  @override
  Widget build(BuildContext context) {
    context.watch<Vault>();
    _paper = Paper.watch(context);
    final s = _subject;
    if (s == null) return const SizedBox.expand();
    final r = run;
    final small = _small(context);
    return Focus(
      focusNode: _keys,
      onKeyEvent: _key,
      child: LayoutBuilder(builder: (context, box) {
        final side = _sideOf(box.maxWidth);
        return Column(children: [
          Padding(padding: EdgeInsets.fromLTRB(side, small ? Sp.sm : Sp.lg, side, Sp.sm), child: _top(r)),
          if (r != null && r.end == null && r.limit != null) Padding(padding: EdgeInsets.symmetric(horizontal: side), child: _TimeLine(1 - r.used(DateTime.now()).inMilliseconds / max(1, r.limit!.inMilliseconds), hurry: (r.left(DateTime.now())?.inSeconds ?? 99) < 60)),
          Expanded(
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.panel,
              reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
              switchInCurve: Mo.enter,
              switchOutCurve: Mo.exit,
              child: KeyedSubtree(
                key: ValueKey(r == null ? 'setup' : (r.end == null ? 'live' : 'end')),
                child: r == null ? _setup(s, side) : (r.end == null ? _live(s, r, side) : _end(s, r, side)),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _top(MockRun? r) {
    final small = _small(context);
    final live = r != null && r.end == null;
    final left = live ? r.left(DateTime.now()) : null;
    final clock = live ? (left ?? r.used(DateTime.now())) : null;
    final hurry = left != null && left.inSeconds < 60;
    return Row(children: [
      small ? MRound(Ic.x, tip: tr('Leave (Esc)', 'Salir (Esc)'), onTap: _leave) : IconBtn(Ic.x, tip: tr('Leave (Esc)', 'Salir (Esc)'), size: 40, fill: C.fill, onTap: _leave),
      const SizedBox(width: Sp.lg),
      Expanded(
        child: !live
            ? const SizedBox.shrink()
            : Center(
                child: r.questions.length > (small ? 12 : 30)
                    ? SizedBox(width: small ? double.infinity : 420, child: DotTrack((r.questions.length - r.blank) / r.questions.length))
                    : _dots(r),
              ),
      ),
      const SizedBox(width: Sp.lg),
      if (r?.end == null) ...[const PaperButton(), const SizedBox(width: Sp.sm)],
      SizedBox(
        width: small ? 56 : 72,
        child: clock == null
            ? null
            : Semantics(
                label: left == null ? tr('Time used', 'Tiempo usado') : tr('Time left', 'Tiempo restante'),
                child: Text(
                  '${clock.inMinutes}:${(clock.inSeconds % 60).toString().padLeft(2, '0')}',
                  key: const ValueKey('mock-clock'),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, letterSpacing: -.3, color: hurry ? C.late : C.text, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
      ),
    ]);
  }

  Widget _dots(MockRun r) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, q) in r.questions.indexed)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _go(i),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 3, vertical: touchUI(context) ? 16 : 10),
                child: AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : Mo.slow,
                  curve: Mo.settle,
                  width: i == r.at ? 20 : 8,
                  height: 8,
                  decoration: BoxDecoration(color: q.blank ? (i == r.at ? C.dim : (C.light ? C.ghost : C.s7)) : (i == r.at ? C.text : C.muted), borderRadius: BorderRadius.circular(R.pill)),
                ),
              ),
            ),
          ),
      ]);

  Widget _page(double side, List<Widget> children, {double width = 560}) => Center(
        child: EdgeFade(
          top: 20,
          bottom: 28,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(side, Sp.lg, side, MediaQuery.paddingOf(context).bottom + Sp.x2),
            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
          ),
        ),
      );

  Widget _title(String t) => Text(t, style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.15, color: C.text));

  Widget _setup(Subject s, double side) {
    final c = pigment(Color(s.color));
    final all = mockPool(StudyCards.of(s));
    final pool = _pool(s);
    final ok = mockReady(pool);
    final n = min(_count, pool.length);
    final per = <String, int>{};
    for (final x in all) {
      if (x.topicId != null) per[x.topicId!] = (per[x.topicId!] ?? 0) + 1;
    }
    final topics = [for (final t in s.topics) if (per.containsKey(t.id)) t];
    final past = Mocks.past(s);
    final mins = (_pace * n / 60).ceil();
    TextSpan grey(String x) => TextSpan(text: x, style: SentenceText.grey);
    var o = 0;
    InlineSpan fact(IconData i, String x) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(key: ValueKey('$i$x'), icon: i, text: x, tint: C.text2, order: o++));
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: Sp.xl, bottom: Sp.md), child: Text(t, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted)));
    Widget row(List<_Filter> items) => Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [for (final f in items) _Filters([f], color: c)._face(context, f)]);
    final counts = <int>{for (final x in const [5, 10, 20]) if (x < pool.length) x, pool.length}.toList();
    return _page(side, [
      _title(plan.exam == null ? tr('Mock exam', 'Examen de prueba') : tr('Practice for ${plan.exam}', 'Ensayo de ${plan.exam}')),
      const SizedBox(height: Sp.md),
      if (ok)
        SentenceText([
          fact(Ic.cards, n == 1 ? tr('1 question', '1 pregunta') : tr('$n questions', '$n preguntas')),
          grey(tr(' from your cards of ', ' de tus tarjetas de ')),
          fact(subjectIcon(s), plan.topics.length == 1 ? (s.topics.where((t) => plan.topics.contains(t.id)).firstOrNull?.name ?? s.name) : s.name),
          grey(_pace == 0 ? tr(', no rush.', ', sin prisa.') : tr(' in ', ' en ')),
          if (_pace > 0) ...[fact(Ic.clock, '$mins min'), grey('.')],
        ])
      else
        SentenceText([grey(tr('You need at least $mockLeast cards with different answers. ${plan.topics.isEmpty ? 'Add a few more to the subject.' : 'Pick more topics or add a few more.'}', 'Hacen falta al menos $mockLeast tarjetas con respuestas distintas. ${plan.topics.isEmpty ? 'Añade alguna más a la asignatura.' : 'Elige más temas o añade alguna más.'}'))]),
      if (topics.length > 1) ...[
        label(tr('What it covers', 'Qué entra')),
        row([
          _Filter(tr('Everything', 'Todo'), on: plan.topics.isEmpty, count: all.length, onTap: () => setState(plan.topics.clear)),
          for (final t in topics) _Filter(t.name, on: plan.topics.contains(t.id), count: per[t.id], onTap: () => setState(() => plan.topics.contains(t.id) ? plan.topics.remove(t.id) : plan.topics.add(t.id))),
        ]),
      ],
      if (ok) ...[
        if (counts.length > 1) ...[
          label(tr('Questions', 'Preguntas')),
          row([for (final x in counts) _Filter(x == pool.length ? tr('All $x', 'Las $x') : '$x', on: n == x, onTap: () => setState(() => _count = x == pool.length ? 999 : x))]),
        ],
        label(tr('Time', 'Tiempo')),
        row([
          for (final (v, t) in [(60, tr('1 min each', '1 min por pregunta')), (30, tr('30 s each', '30 s por pregunta')), (0, tr('No limit', 'Sin límite'))]) _Filter(t, on: _pace == v, onTap: () => setState(() => _pace = v)),
        ]),
        const SizedBox(height: Sp.xl),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Wrong answers subtract', 'Las falladas restan'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
              Text(tr('Three wrong take away one right. Blanks don\'t.', 'Tres mal quitan una bien. En blanco no resta.'), style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: C.faint)),
            ]),
          ),
          const SizedBox(width: Sp.md),
          Toggle(_minus, (v) => setState(() => _minus = v)),
        ]),
      ],
      const SizedBox(height: Sp.x2),
      if (past.length > 1) ...[_PastMocks(past, color: c), const SizedBox(height: Sp.x2)],
      Align(
        alignment: Alignment.centerLeft,
        child: ok
            ? Btn(tr('Start the exam', 'Empezar el examen'), primary: true, pill: true, onTap: () => _begin(s))
            : Btn(tr('Add cards', 'Añadir tarjetas'), icon: Ic.plus, primary: true, pill: true, onTap: () {
                widget.onClose();
                StudyNav.jump.value = null;
                StudyNav.jump.value = (s.id, 'cards');
              }),
      ),
    ]);
  }

  Widget _live(Subject s, MockRun r, double side) {
    final q = r.questions[r.at];
    final small = _small(context);
    final last = r.at == r.questions.length - 1;
    final p = _paper;
    final buttons = Row(children: [
      AnimatedOpacity(
        duration: Mo.fast,
        opacity: r.at == 0 ? 0 : 1,
        child: IgnorePointer(ignoring: r.at == 0, child: Btn(tr('Back', 'Anterior'), pill: true, fill: pageFill(context), onTap: () => _go(r.at - 1))),
      ),
      const Spacer(),
      Btn(last ? tr('Hand it in', 'Entregar') : (q.blank ? tr('Leave blank', 'Dejar en blanco') : tr('Next', 'Siguiente')), primary: last || !q.blank, pill: true, fill: pageFill(context), onTap: _next),
    ]);
    return Column(children: [
      Expanded(
        child: AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : Mo.panel,
          reverseDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 90),
          switchInCurve: Mo.enter,
          switchOutCurve: Mo.exit,
          layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [...old, ?now]),
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: AnimatedBuilder(animation: a, child: c, builder: (_, c) => Transform.translate(offset: Offset(a.status == AnimationStatus.reverse ? 0 : 36.0 * _dir * (1 - a.value), 0), child: c))),
          child: KeyedSubtree(
            key: ValueKey(r.at),
            child: _page(side, width: 700, [
              Text(
                [tr('Question ${r.at + 1} of ${r.questions.length}', 'Pregunta ${r.at + 1} de ${r.questions.length}'), if (q.card.topic != null) q.card.topic!.name].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted),
              ),
              const SizedBox(height: Sp.md),
              PaperSheet(
                paper: p,
                padding: EdgeInsets.symmetric(horizontal: small ? Sp.lg : Sp.x2, vertical: small ? Sp.xl : Sp.x2),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: small ? 72 : 96),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: CardText.of(q.card.card, size: q.card.card.question.length > 140 ? Fs.lg : (small || q.card.card.question.length > 60 ? Fs.x2 : Fs.x3), align: TextAlign.start, color: p.ink),
                  ),
                ),
              ),
              const SizedBox(height: Sp.lg),
              LayoutBuilder(builder: (context, box) {
                final two = box.maxWidth >= 560 && q.options.every((t) => t.length <= 34);
                final tone = pigment(Color(s.color));
                final all = [for (final (i, t) in q.options.indexed) _Option(tone: tone, letter: 'abcd'[i], text: t, on: q.picked == i, some: !q.blank, onTap: () => _pick(i))];
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (two)
                    for (var i = 0; i < all.length; i += 2) ...[
                      if (i > 0) const SizedBox(height: Sp.sm),
                      IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(child: all[i]),
                          const SizedBox(width: Sp.sm),
                          Expanded(child: i + 1 < all.length ? all[i + 1] : const SizedBox()),
                        ]),
                      ),
                    ]
                  else
                    for (final (i, o) in all.indexed) ...[if (i > 0) const SizedBox(height: Sp.sm), o],
                ]);
              }),
            ]),
          ),
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(side, Sp.sm, side, MediaQuery.paddingOf(context).bottom + (small ? Sp.lg : Sp.xl)),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              buttons,
              if (!small) ...[
                const SizedBox(height: Sp.md),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 1; i <= q.options.length; i++) ...[Kbd('$i'), const SizedBox(width: 6)],
                  Text(tr('to answer,', 'para responder,'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                  const SizedBox(width: 6),
                  Kbd(tr('Enter', 'Intro')),
                  const SizedBox(width: 6),
                  Text(tr('to go on', 'para seguir'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                ]),
              ],
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _end(Subject s, MockRun r, double side) {
    final c = pigment(Color(s.color));
    final past = Mocks.past(s);
    final before = past.length > 1 ? past[past.length - 2] : null;
    final used = r.used(r.end!);
    final missed = r.missed;
    final topics = [for (final t in r.byTopic) if (t.$1 != null) t];
    var o = 0;
    TextSpan grey(String x) => TextSpan(text: x, style: SentenceText.grey);
    InlineSpan fact(IconData i, String x) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: i, text: x, tint: C.text2, order: o++));
    final mins = used.inSeconds < 60 ? '${used.inSeconds} s' : '${(used.inSeconds / 60).round()} min';
    final g = r.grade;
    final weak = r.weakest;
    return _page(side, width: 640, [
      Text(tr('Your grade', 'Tu nota'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
      const SizedBox(height: Sp.xs),
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: g),
          duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 1100),
          curve: Mo.settle,
          builder: (_, v, _) => Text(gradeText(v), key: const ValueKey('mock-grade'), style: TextStyle(fontSize: 64, height: 1, fontWeight: FontWeight.w700, letterSpacing: -2.5, color: C.text, fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        const SizedBox(width: Sp.sm),
        Text(tr('out of 10', 'sobre 10'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.muted)),
      ]),
      const SizedBox(height: Sp.lg),
      Semantics(
        label: tr('${r.ok} of ${r.questions.length} right', '${r.ok} de ${r.questions.length} bien'),
        child: BrushBand(tones: [for (final q in r.questions.take(60)) q.ok ? c : null], height: 30, still: reduceMotion),
      ),
      const SizedBox(height: Sp.xl),
      SentenceText([
        fact(Ic.circleCheck, tr('${r.ok} of ${r.questions.length}', '${r.ok} de ${r.questions.length}')),
        grey(tr(' right in ', ' bien en ')),
        fact(Ic.clock, mins),
        if (r.blank > 0) grey(r.blank == 1 ? tr(', 1 blank', ', 1 en blanco') : tr(', ${r.blank} blank', ', ${r.blank} en blanco')),
        grey('. '),
        if (before != null) ...[grey(tr('Last time you got ', 'La vez anterior sacaste un ')), fact(Ic.chartColumn, gradeText(before)), grey('. ')],
        if (missed.isEmpty) grey(tr('Not one wrong.', 'Ni una mal.')),
      ]),
      const SizedBox(height: Sp.xl),
      if (missed.isNotEmpty) ...[
        _Box(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(weak == null ? tr('Go over what you missed', 'Repasa lo que has fallado') : tr('Start with ${weak.$1.name}', 'Empieza por ${weak.$1.name}'), style: TextStyle(fontSize: Fs.xl, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text)),
            const SizedBox(height: Sp.xs),
            Text(
              [
                if (weak != null) tr('You missed ${weak.$2} of ${weak.$3} there.', 'Ahí has fallado ${weak.$2} de ${weak.$3}.'),
                missed.length == 1 ? tr('1 card to go over, 1 min.', '1 tarjeta que repasar, 1 min.') : tr('${missed.length} cards to go over, about ${cardMinutes(missed.length)} min.', '${missed.length} tarjetas que repasar, unos ${cardMinutes(missed.length)} min.'),
              ].join(' '),
              style: TextStyle(fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w500, color: C.muted),
            ),
            const SizedBox(height: Sp.lg),
            Btn(tr('Review now', 'Repasar ahora'), icon: IcF.play, primary: true, pill: true, onTap: () => _missedRound(s)),
          ]),
        ),
        const SizedBox(height: Sp.md),
      ],
      Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
        if (missed.isEmpty) Btn(tr('Finish', 'Terminar'), primary: true, pill: true, onTap: widget.onClose),
        Btn(tr('Another exam', 'Otro examen'), icon: Ic.rotateCcw, pill: true, fill: pageFill(context), onTap: () => setState(() => plan.run = null)),
        if (missed.isNotEmpty) Btn(tr('Leave it for later', 'Dejarlo para luego'), pill: true, ghost: true, onTap: widget.onClose),
      ]),
      if (topics.length > 1) ...[
        const SizedBox(height: Sp.x2),
        _SectionHead(tr('By topic', 'Por temas')),
        _Box.list([
          for (final (t, ok, n) in topics)
            _Line(
              onTap: () {
                widget.onClose();
                openStudy(s, topic: t);
              },
              v: Sp.sm + 2,
              builder: (h) => Row(children: [
                Expanded(child: Text(t!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
                const SizedBox(width: Sp.md),
                SizedBox(width: min(9.0 * n * 1.8, 120), child: DotTrack.count(ok, n, color: c, dot: 8)),
                const SizedBox(width: Sp.md),
                SizedBox(width: 40, child: Text('$ok/$n', textAlign: TextAlign.end, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: const [FontFeature.tabularFigures()]))),
                const SizedBox(width: Sp.sm),
                Icon(IcF.play, size: 13, color: h ? C.text : C.faint),
              ]),
            ),
        ]),
      ],
      if (missed.isNotEmpty) ...[
        const SizedBox(height: Sp.x2),
        _SectionHead(tr('What to look at again', 'Qué volver a mirar'), meta: '${missed.length}'),
        _Box(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, q) in missed.indexed) ...[
              if (i > 0) Padding(padding: const EdgeInsets.symmetric(vertical: Sp.lg), child: Divider(height: 1, color: C.line)),
              CardText.of(q.card.card, size: Fs.md, align: TextAlign.start),
              const SizedBox(height: Sp.sm),
              if (!q.blank) _Verdict(q.options[q.picked!], ok: false),
              _Verdict(q.card.card.answer, ok: true),
            ],
          ]),
        ),
      ],
    ]);
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict(this.text, {required this.ok});
  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Sp.xs),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 3), child: Icon(ok ? Ic.check : Ic.close, size: 14, color: ok ? C.text : C.late)),
          const SizedBox(width: Sp.sm),
          Expanded(child: CardText(text, size: Fs.md, align: TextAlign.start, color: ok ? C.text : C.faint)),
        ]),
      );
}

class _TimeLine extends StatelessWidget {
  const _TimeLine(this.left, {required this.hurry});
  final double left;
  final bool hurry;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          height: 3,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(color: C.fill, borderRadius: BorderRadius.circular(R.pill)),
          child: FractionallySizedBox(
            widthFactor: left.clamp(0, 1),
            child: AnimatedContainer(duration: Mo.slow, decoration: BoxDecoration(color: hurry ? C.late : C.muted, borderRadius: BorderRadius.circular(R.pill))),
          ),
        ),
      );
}

class _Option extends StatelessWidget {
  const _Option({required this.tone, required this.letter, required this.text, required this.on, required this.some, required this.onTap});
  final Color tone;
  final String letter;
  final String text;
  final bool on;

  final bool some;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        child: Hover(
          onTap: onTap,
          r: R.md,
          scale: .985,
          color: on ? _tint(tone, C.light ? .2 : .26) : (pageFill(context) ?? C.fill),
          builder: (h) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: on ? 1 : 0),
              duration: reduceMotion ? Duration.zero : (on ? Mo.panel : Mo.fast),
              curve: Mo.settle,
              builder: (_, v, child) => CustomPaint(painter: _Edge(v, tone, letter.codeUnitAt(0), C.light), child: child),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md),
                child: Row(children: [
                  SizedBox(width: 24, child: Text(letter, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: Fs.md, height: 1.2, fontWeight: FontWeight.w700, color: on || h ? C.text : C.faint))),
                  const SizedBox(width: Sp.sm),
                  Expanded(child: CardText(text, size: Fs.lg, align: TextAlign.start, color: on || h || !some ? C.text : C.muted)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Edge extends CustomPainter {
  const _Edge(this.v, this.tone, this.seed, this.light);
  final double v;
  final Color tone;
  final int seed;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    if (v < .01) return;
    final all = Rect.fromLTWH(5, 9, 6, size.height - 18);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, 16, all.top + all.height * v));
    paintDab(canvas, all, tone, seed, radius: 3);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Edge o) => o.v != v || o.tone != tone || o.light != light;
}

class _PastMocks extends StatelessWidget {
  const _PastMocks(this.past, {required this.color});
  final List<double> past;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Your last one', 'El último'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
            Text(gradeText(past.last), style: TextStyle(fontSize: Fs.x3, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -1, color: C.text, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
        for (final (i, g) in past.indexed)
          Tooltip(
            message: gradeText(g),
            child: Padding(
              padding: const EdgeInsets.only(left: Sp.sm),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (var y = 9; y >= 0; y--)
                  Container(width: 4, height: 4, margin: const EdgeInsets.only(top: 2), decoration: BoxDecoration(color: y < g.round() ? (i == past.length - 1 ? dotInk(color) : dotRest) : C.active, shape: BoxShape.circle)),
              ]),
            ),
          ),
      ]);
}
