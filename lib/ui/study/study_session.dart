part of 'study_view.dart';

class StudyPlan {
  StudyPlan(this.subjectId, {this.topicId, DateTime? since}) : since = since ?? DateTime.now();
  final String subjectId;
  String? topicId;
  final DateTime since;
}

void openStudy(Subject s, {Topic? topic}) {
  final f = FocusController.instance;
  final live = f.running || f.elapsed > 0;
  final same = live && f.subjectId == s.id && (topic == null || f.topicId == topic.id) && (f.stopwatch || f.phase == FocusPhase.work);
  if (!same) {
    if (live) f.stop();
    if (f.phase != FocusPhase.work) f.setMode(f.stopwatch);
    f.setStudy(s.id, topic: topic?.id);
  }
  final since = same ? f.startedAt : null;
  f.start();
  if (Nav.instance.dest != Dest.study) Nav.instance.go(Dest.study);
  StudyNav.session.value = StudyPlan(s.id, topicId: f.topicId, since: since);
}

void resumeStudy() {
  final f = FocusController.instance, id = f.subjectId;
  if (id == null) return;
  if (Nav.instance.dest != Dest.study) Nav.instance.go(Dest.study);
  StudyNav.session.value ??= StudyPlan(id, topicId: f.topicId, since: f.startedAt);
}

int studiedSince(StudyPlan p) => AppState.instance.sessions.values.where((x) => x.subjectId == p.subjectId && !x.start.isBefore(p.since.subtract(const Duration(seconds: 2)))).fold<int>(0, (a, x) => a + x.minutes);

void closeTopic(Subject s, Topic t, int status) {
  t
    ..status = status
    ..last = DateTime.now();
  Vault.instance.saveSubject(s);
}

class _StudySession extends StatefulWidget {
  const _StudySession({super.key, required this.plan, required this.onClose});
  final StudyPlan plan;
  final VoidCallback onClose;

  @override
  State<_StudySession> createState() => _StudySessionState();
}

class _StudySessionState extends State<_StudySession> {
  final _keys = FocusNode();
  late final _note = TextEditingController(text: _topic?.note ?? '');
  bool _ended = false;
  int _minutes = 0;
  int? _status;
  String? _reading;

  Subject? get _subject => Vault.instance.subjects[widget.plan.subjectId];
  Topic? get _topic => _subject?.topics.where((t) => t.id == widget.plan.topicId).firstOrNull;
  FocusController get f => FocusController.instance;

  @override
  void initState() {
    super.initState();
    TiqoContext.show(this, _view);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
  }

  @override
  void dispose() {
    TiqoContext.hide(this);
    _keys.dispose();
    _note.dispose();
    super.dispose();
  }

  TiqoView? _view() {
    final s = _subject;
    if (s == null) return null;
    final t = _topic;
    final n = _reading == null ? null : Vault.instance.notes[_reading];
    return TiqoView(
      kind: 'study',
      title: t == null ? s.name : '${s.name} · ${t.name}',
      text: [
        if (t != null) tr('Studying the topic "${t.name}" right now (${topicStates[t.status.clamp(0, 3)].toLowerCase()}).', 'Estudiando ahora el tema «${t.name}» (${topicStates[t.status.clamp(0, 3)].toLowerCase()}).'),
        if (t != null && t.note.isNotEmpty) tr('My notes on the topic: ${t.note}', 'Mis apuntes del tema: ${t.note}'),
        if (n != null) '${n.title}\n${n.body}',
        subjectContext(s),
      ].join('\n'),
    );
  }

  void refresh(VoidCallback change) => setState(change);

  void _finish() {
    haptic(true);
    f.stop();
    setState(() {
      _minutes = studiedSince(widget.plan);
      _ended = true;
      _status = max(1, _topic?.status ?? 1);
    });
    f.setStudy(null);
    if (_minutes > 0) MascotCheer.fire();
  }

  void _done() {
    final s = _subject, t = _topic;
    if (s != null && t != null && _status != null) closeTopic(s, t, _status!);
    widget.onClose();
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      if (_reading != null) {
        setState(() => _reading = null);
      } else {
        _ended ? _done() : widget.onClose();
      }
      return KeyEventResult.handled;
    }
    if (n.hasPrimaryFocus && !_ended && e.logicalKey == LogicalKeyboardKey.space) {
      f.running ? f.pause() : f.start();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    context.watch<Vault>();
    context.watch<AppState>();
    context.select<FocusController, Object>((x) => (x.running, x.phase, x.stopwatch, x.cycle));
    final s = _subject;
    if (s == null) return const SizedBox.expand();
    return Focus(
      focusNode: _keys,
      onKeyEvent: _key,
      child: LayoutBuilder(builder: (context, box) {
        final side = _sideOf(box.maxWidth);
        final wide = box.maxWidth >= 820;
        return AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : Mo.panel,
          reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
          switchInCurve: Mo.enter,
          switchOutCurve: Mo.exit,
          child: _ended
              ? KeyedSubtree(key: const ValueKey('end'), child: _end(s, side))
              : _DropZone(
                  key: const ValueKey('live'),
                  s: s,
                  topicId: _topic?.id,
                  enabled: StudyNav.round.value == null,
                  child: Column(children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: wide ? 1240 + side * 2 : double.infinity),
                        child: Padding(padding: EdgeInsets.fromLTRB(side, _small(context) ? Sp.sm : Sp.lg, side, Sp.sm), child: _top(s)),
                      ),
                    ),
                    Expanded(
                      child: wide
                          ? LayoutBuilder(builder: (_, room) => _desk(s, room, side))
                          : _reading != null
                              ? _side(s, EdgeInsets.fromLTRB(side, Sp.sm, side, Sp.xl))
                              : EdgeFade(
                                  bottom: 0,
                                  child: ListView(padding: EdgeInsets.fromLTRB(side, Sp.lg, side, MediaQuery.paddingOf(context).bottom + Sp.x2), children: [
                                    _stage(s, box.maxWidth - side * 2),
                                    const SizedBox(height: Sp.x2),
                                    ..._materials(s),
                                  ]),
                                ),
                    ),
                  ]),
                ),
        );
      }),
    );
  }

  Widget _top(Subject s) {
    final small = _small(context);
    void hide() => widget.onClose();
    return Row(children: [
      small ? MRound(Ic.chevronDown, tip: tr('Leave it running', 'Salir sin parar'), onTap: hide) : IconBtn(Ic.chevronDown, size: 40, fill: C.fill, tip: tr('Leave it running (Esc)', 'Salir sin parar (Esc)'), onTap: hide),
      const SizedBox(width: Sp.sm),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: FittedBox(fit: BoxFit.scaleDown, child: Btn(tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi, pill: true, fill: pageFill(context), onTap: () => askTiqo(context, view: _view()))),
        ),
      ),
      const SizedBox(width: Sp.sm),
      Btn(tr('Finish', 'Terminar'), icon: Ic.check, primary: true, pill: true, onTap: _finish),
    ]);
  }

  Widget _stage(Subject s, double w) {
    final c = pigment(Color(s.color));
    final t = _topic;
    final big = !_small(context);
    final locked = f.strict && f.running && !f.stopwatch;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _IconBadge(s, size: big ? 64 : 52),
      const SizedBox(height: Sp.lg),
      Text(t?.name ?? s.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: big ? Fs.x3 : Fs.x2, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -1, color: C.text)),
      const SizedBox(height: Sp.xs),
      Text(t == null ? phaseLabel(f) : '${s.name} · ${phaseLabel(f)}', textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: _label(c))),
      SizedBox(height: big ? Sp.x3 : Sp.xl),
      Center(child: RepaintBoundary(child: FocusClock(maxWidth: max(120, w), dots: (w / 12).floor().clamp(12, 44), face: focusFace(AppState.instance), tint: f.phase == FocusPhase.work ? c : null))),
      SizedBox(height: big ? Sp.x2 : Sp.xl),
      Row(mainAxisSize: MainAxisSize.min, children: [
        RoundGlass(icon: f.stopwatch ? Ic.timer : Ic.clock, tip: f.stopwatch ? tr('Use Pomodoro', 'Usar Pomodoro') : tr('Use the stopwatch', 'Usar el cronómetro'), visible: !f.running, onTap: () {
          if (f.elapsed >= 60) f.stop();
          f.setMode(!f.stopwatch);
        }),
        const SizedBox(width: Sp.xl),
        PlayButton(f: f, color: phaseColor(f, Tq.of(context))),
        const SizedBox(width: Sp.xl),
        RoundGlass(icon: Ic.skipForward, tip: tr('Skip', 'Saltar'), visible: !f.stopwatch && !locked && f.phase != FocusPhase.work, onTap: f.skip),
      ]),
    ]);
  }

  Widget _side(Subject s, EdgeInsets pad) {
    final n = _reading == null ? null : Vault.instance.notes[_reading];
    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : Mo.slow,
      reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
      switchInCurve: Mo.enter,
      switchOutCurve: Mo.exit,
      layoutBuilder: (now, old) => Stack(alignment: Alignment.topCenter, children: [...old, ?now]),
      child: n == null
          ? EdgeFade(key: const ValueKey('list'), bottom: 0, child: ListView(padding: pad, children: _materials(s)))
          : Padding(
              key: ValueKey(n.id),
              padding: pad,
              child: _Box(
                padding: EdgeInsets.fromLTRB(_inset(context), Sp.md, _inset(context), 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    IconBtn(Ic.chevronLeft, tip: tr('Back to the material', 'Volver al material'), fill: C.s6, onTap: () => setState(() => _reading = null)),
                    const SizedBox(width: Sp.md),
                    Expanded(child: Text(n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, letterSpacing: -.2, color: C.text))),
                    IconBtn(Ic.squarePen, tip: tr('Edit in Notes', 'Editar en Notas'), fill: C.s6, onTap: () {
                      Nav.instance.go(Dest.notes);
                      NoteNav.instance.openNote(n.id);
                    }),
                  ]),
                  const SizedBox(height: Sp.sm),
                  Expanded(
                    child: EdgeFade(
                      top: 20,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(top: Sp.sm, bottom: Sp.xl),
                        child: MarkdownBody(
                          data: prepRich(_readable(n.body)),
                          softLineBreak: true,
                          styleSheet: mdStyle(context),
                          builders: {'pre': RichBlockBuilder(styleSheet: mdStyle(context)), 'math': InlineMathBuilder(), ...InkBuilder.both()},
                          inlineSyntaxes: [InlineMathSyntax(), GapSyntax(), MarkSyntax()],
                          imageBuilder: (uri, title, alt) => noteImage(context, uri, title, alt),
                          onTapLink: (_, href, _) {
                            if (href != null) openExternal(href);
                          },
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
    );
  }

  Widget? _cardsBox(Subject s) {
    final c = pigment(Color(s.color));
    final t = _topic;
    final now = DateTime.now();
    final all = [for (final x in StudyCards.of(s)) if (t == null || x.topicId == t.id) x];
    if (all.isEmpty) return null;
    final due = [for (final x in all) if (x.isNew || x.due(now)) x];
    return _Box(
          child: Row(children: [
            Icon(Ic.cards, size: 20, color: C.ink(c)),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(all.length == 1 ? tr('1 card', '1 tarjeta') : tr('${all.length} cards', '${all.length} tarjetas'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
                Text(due.isEmpty ? tr('None due today', 'Hoy no toca ninguna') : tr('${due.length} due today', '${due.length} para hoy'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ]),
            ),
            const SizedBox(width: Sp.sm),
            Btn(due.isEmpty ? tr('Practise', 'Practicar') : tr('Review', 'Repasar'), onTap: () => StudyCards.open(CardRound(due.isEmpty ? ([...all]..shuffle()) : due, title: s.name, subjectId: s.id))),
          ]),
        );
  }

  List<StudyItem> _itemsOf(Subject s) {
    final t = _topic;
    return [for (final i in s.items) if (t != null && i.topicId == t.id) i, for (final i in s.items) if (t == null || i.topicId == null) i];
  }

  Widget _materialHead(Subject s, List<StudyItem> items) {
    final t = _topic;
    return _SectionHead(tr('Material', 'Material'), meta: items.isEmpty ? null : '${items.length}', trailing: _More(tr('Add', 'Añadir'), () => _pickStudyFiles(context, s, topicId: t?.id)));
  }

  List<Widget> _materialRows(Subject s, List<StudyItem> items) {
    final t = _topic;
    return [
              for (final i in items.take(20))
                _Line(
                  onTap: () => i.kind == 'note' && Vault.instance.notes.containsKey(i.ref) ? setState(() => _reading = i.ref) : openStudyItem(context, i),
                  builder: (h) => _ItemFace(i, s: s, showTopic: t == null),
                ),
    ];
  }

  Widget _materialBox(Subject s, List<StudyItem> items) => items.isEmpty
      ? _Box.list([_Empty(touchUI(context) ? tr('Add PDFs, photos or notes to have them here.', 'Añade PDFs, fotos o apuntes para tenerlos aquí.') : tr('Drop PDFs, photos or notes here to have them at hand.', 'Suelta aquí PDFs, fotos o apuntes para tenerlos a mano.'))])
      : _Box.list(_materialRows(s, items));

  Widget _doubts(Subject s, Topic t, {bool fill = false}) => _Box(
          padding: EdgeInsets.symmetric(horizontal: _inset(context), vertical: Sp.md),
          child: TextField(
            controller: _note,
            expands: fill,
            minLines: fill ? null : 3,
            maxLines: null,
            textAlignVertical: TextAlignVertical.top,
            onChanged: (v) {
              t.note = v;
              saveSoon('topic:${t.id}', () => Vault.instance.saveSubject(s));
            },
            cursorColor: C.text,
            style: TextStyle(fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w500, color: C.text2),
            decoration: InputDecoration(
              hintText: tr('Write down what doesn\'t add up. It stays with the topic.', 'Apunta lo que no te cuadre. Se queda en el tema.'),
              hintMaxLines: 3,
              hintStyle: TextStyle(color: C.faint, fontWeight: FontWeight.w500),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: Sp.xs),
            ),
          ),
        );

  List<Widget> _materials(Subject s) {
    final cards = _cardsBox(s), items = _itemsOf(s), t = _topic;
    return [
      if (cards != null) ...[cards, SizedBox(height: _gap(context))],
      _materialHead(s, items),
      _materialBox(s, items),
      if (t != null) ...[
        SizedBox(height: _gap(context)),
        _SectionHead(tr('Doubts and notes', 'Dudas y apuntes')),
        _doubts(s, t),
      ],
    ];
  }

  Widget _end(Subject s, double side) {
    final c = pigment(Color(s.color));
    final t = _topic;
    final today = dateOnly(DateTime.now());
    final week = [for (var i = 0; i < 7; i++) s.log[dayKey(addDays(today, -i))] ?? 0].fold<int>(0, (a, b) => a + b);
    final ex = s.nextExam;
    final due = [for (final x in StudyCards.today(subjectId: s.id)) if (t == null || x.topicId == t.id) x];
    var o = 0;
    TextSpan grey(String x) => TextSpan(text: x, style: SentenceText.grey);
    InlineSpan fact(IconData i, String x) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: i, text: x, tint: C.ink(c), order: o++));
    final dots = (_minutes / 5).ceil().clamp(0, 60);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: side, vertical: Sp.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (dots > 0) ...[
              Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
                for (var i = 0; i < dots; i++)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: reduceMotion ? Duration.zero : Duration(milliseconds: 260 + i * 30),
                    curve: Mo.pop,
                    builder: (_, v, _) => Transform.scale(scale: v, child: Container(width: 14, height: 14, decoration: BoxDecoration(color: dotInk(c), shape: BoxShape.circle))),
                  ),
              ]),
              const SizedBox(height: Sp.xl),
            ],
            Text(_minutes == 0 ? tr('A short one', 'Un ratito') : tr('Well done', 'Bien hecho'), style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.15, color: C.text)),
            const SizedBox(height: Sp.md),
            SentenceText(_minutes == 0
                ? [grey(tr('Less than a minute doesn\'t count as time, but the topic can still move forward.', 'Menos de un minuto no suma tiempo, pero el tema sí puede avanzar.'))]
                : [
                    fact(Ic.clock, studyTime(_minutes)),
                    grey(tr(' of ${t?.name ?? s.name}. This week you have ', ' de ${t?.name ?? s.name}. Esta semana llevas ')),
                    fact(Ic.chartColumn, studyTime(week)),
                    if (ex != null) ...[grey(tr(' and the exam is ', ' y el examen es ')), fact(Ic.exam, _inDays(max(0, _daysTo(ex.date))))],
                    grey('.'),
                  ]),
            if (t != null) ...[
              const SizedBox(height: Sp.xl),
              Text(tr('How is it now?', '¿Cómo lo llevas ahora?'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted)),
              const SizedBox(height: Sp.md),
              Row(children: [
                for (var i = 1; i < 4; i++) ...[
                  if (i > 1) const SizedBox(width: Sp.sm),
                  Expanded(
                    child: Hover(
                      onTap: () {
                        haptic();
                        setState(() => _status = i);
                      },
                      r: R.lg,
                      scale: .97,
                      color: _status == i ? _tint(c, C.light ? .22 : .28) : (pageFill(context) ?? C.fill),
                      builder: (h) => SizedBox(
                        height: 76,
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          _TopicDot(status: i, color: c, size: 20),
                          const SizedBox(height: Sp.sm),
                          FittedBox(fit: BoxFit.scaleDown, child: Text(topicStates[i], maxLines: 1, style: TextStyle(fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w600, color: _status == i || h ? C.text : C.muted))),
                        ]),
                      ),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: Sp.md),
              Text(tr('It comes back to review ${_inDays(Topic.reviewDays[_status ?? 1])}.', 'Vuelve para repasar ${_inDays(Topic.reviewDays[_status ?? 1])}.'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
            ],
            const SizedBox(height: Sp.xl),
            Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
              Btn(tr('Save and close', 'Guardar y salir'), primary: true, pill: true, onTap: _done),
              if (due.isNotEmpty)
                Btn(due.length == 1 ? tr('Review 1 card', 'Repasar 1 tarjeta') : tr('Review ${due.length} cards', 'Repasar ${due.length} tarjetas'), icon: Ic.cards, pill: true, fill: pageFill(context), onTap: () {
                  _done();
                  StudyCards.open(CardRound(due, title: s.name, subjectId: s.id));
                }),
            ]),
          ]),
        ),
      ),
    );
  }
}

String _readable(String body) {
  final code = RegExp(r'^\s*```');
  var inside = false;
  final out = <String>[];
  for (final l in body.replaceFirst(RegExp(r'^\s*(#[^\s#]+[ \t]*)+\n+'), '').split('\n')) {
    if (code.hasMatch(l)) inside = !inside;
    final m = inside ? null : RegExp(r'^(\s*(?:[-*+]|\d+\.)?\s*)(\S.*?) :::? (\S.*)$').firstMatch(l);
    if (m == null) {
      out.add(l);
    } else {
      out.addAll(['${m[1]}**${m[2]}**  ', m[3]!, '']);
    }
  }
  return out.join('\n');
}

Future<void> _pickStudyFiles(BuildContext context, Subject s, {String? topicId}) async {
  final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true);
  if (r == null) return;
  final got = addStudyFiles(s, [for (final f in r.files) if (f.bytes != null) (f.name, f.bytes!)], topicId: topicId);
  if (context.mounted) _tellAdded(context, s, got, topicId: topicId);
}

Future<void> openStudyItem(BuildContext context, StudyItem i) async {
  switch (i.kind) {
    case 'file':
      final b = await _Bytes.of(i);
      if (!context.mounted) return;
      if (b == null) {
        toast(context, tr('The file is no longer saved', 'El archivo ya no está guardado'));
        return;
      }
      openBytes(context, i.title, b);
    case 'book':
      openBook(i.ref);
    case 'sketch':
      CanvasNav.open = i.ref;
      Nav.instance.go(Dest.canvas);
    case 'link':
      if (!await openExternal(i.ref) && context.mounted) toast(context, tr('Couldn\'t open the link', 'No se pudo abrir el enlace'));
    case 'note':
      if (!Vault.instance.notes.containsKey(i.ref)) {
        toast(context, tr('The note no longer exists', 'La nota ya no existe'));
        return;
      }
      Nav.instance.go(Dest.notes);
      NoteNav.instance.openNote(i.ref);
  }
}

class _ItemFace extends StatelessWidget {
  const _ItemFace(this.i, {required this.s, this.showTopic = false, this.trailing});
  final StudyItem i;
  final Subject s;
  final bool showTopic;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final thing = _Thing(i), icon = thing.icon;
    final c = pigment(Color(s.color));
    final topic = !showTopic || i.topicId == null ? null : s.topics.where((t) => t.id == i.topicId).firstOrNull;
    final sub = [
      thing.sub,
      if (topic != null) topic.name,
    ].join(' · ');
    return Row(children: [
      SizedBox(width: 24, height: 32, child: Icon(icon, size: 18, color: _label(c, .25))),
      const SizedBox(width: Sp.md),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(thing.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.text, fontWeight: FontWeight.w600, fontSize: Fs.md)),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.faint, fontWeight: FontWeight.w500, fontSize: Fs.xs)),
        ]),
      ),
      ?trailing,
    ]);
  }
}

String subjectContext(Subject s) {
  String day(DateTime d) => DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(d);
  final today = dateOnly(DateTime.now());
  final next = [for (final e in s.exams) if (!e.date.isBefore(today)) e]..sort((a, b) => a.date.compareTo(b.date));
  final graded = [for (final e in s.exams) if (e.grade != null) e];
  return [
    tr('Subject: ${s.name}.', 'Asignatura: ${s.name}.'),
    if (s.teacher.isNotEmpty) tr('Teacher: ${s.teacher}.', 'Profesor: ${s.teacher}.'),
    if (s.about.isNotEmpty) tr('Description: ${s.about}.', 'Descripción: ${s.about}.'),
    if (s.topics.isNotEmpty) tr('Topics (status): ${s.topics.map((t) => '${t.name} (${topicStates[t.status.clamp(0, 3)].toLowerCase()})').join('; ')}.', 'Temas (estado): ${s.topics.map((t) => '${t.name} (${topicStates[t.status.clamp(0, 3)].toLowerCase()})').join('; ')}.'),
    for (final e in next.take(4)) tr('Coming up: ${e.title} (${Exam.label(e.kind)}) on ${day(e.date)}, ${(_ready(s, e) * 100).round()} % ready.', 'Próximo: ${e.title} (${Exam.label(e.kind)}) el ${day(e.date)}, ${(_ready(s, e) * 100).round()} % preparado.'),
    if (graded.isNotEmpty) tr('Grades: ${graded.map((e) => '${e.title} ${gradeText(e.grade!)}').join('; ')}. Average ${gradeText(s.average!)}.', 'Notas: ${graded.map((e) => '${e.title} ${gradeText(e.grade!)}').join('; ')}. Media ${gradeText(s.average!)}.'),
    if (s.goal != null) tr('I want to get a ${gradeText(s.goal!)}.', 'Quiero sacar un ${gradeText(s.goal!)}.'),
    if (s.items.isNotEmpty) tr('Materials: ${s.items.take(20).map((i) => i.title).join('; ')}.', 'Materiales: ${s.items.take(20).map((i) => i.title).join('; ')}.'),
  ].join(' ');
}
