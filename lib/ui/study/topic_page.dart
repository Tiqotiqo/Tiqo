part of 'study_view.dart';

class _TopicPage extends StatefulWidget {
  const _TopicPage({required this.p, required this.t});
  final _SubjectPageState p;
  final Topic t;

  @override
  State<_TopicPage> createState() => _TopicPageState();
}

class _TopicPageState extends State<_TopicPage> {
  late final _note = TextEditingController(text: widget.t.note);
  final _noteFocus = FocusNode();
  final _task = TextEditingController();
  bool _showDone = false;

  _SubjectPageState get p => widget.p;
  Topic get t => widget.t;
  Subject get s => p.s;

  @override
  void didUpdateWidget(_TopicPage old) {
    super.didUpdateWidget(old);
    if (!_noteFocus.hasFocus && _note.text != t.note) _note.text = t.note;
  }

  @override
  void dispose() {
    closeSaves('topic:${t.id}');
    _note.dispose();
    _noteFocus.dispose();
    _task.dispose();
    super.dispose();
  }

  ({String say, String action, IconData icon, VoidCallback go}) _now(List<_Thing> things) {
    final now = DateTime.now(), st = t.status.clamp(0, 3);
    final deck = things.where((x) => x.item == null).firstOrNull?.deck ?? const <DeckCard>[];
    final due = [for (final c in deck) if (c.isNew || c.due(now)) c];
    final exam = ([for (final e in s.exams) if (e.grade == null && calDays(now, e.date) >= 0 && calDays(now, e.date) <= 30 && (e.topicIds.isEmpty || e.topicIds.contains(t.id))) e]..sort((a, b) => a.date.compareTo(b.date))).firstOrNull;
    final when = exam == null ? '' : tr(' ${exam.title} is ${inDaysText(calDays(now, exam.date))}.', ' ${exam.title} es ${inDaysText(calDays(now, exam.date))}.');
    final study = (action: tr('Study it', 'Estudiarlo'), icon: IcF.play, go: () => p.study(t));
    if (st == 0) {
      final first = things.where((x) => const {'doc', 'note', 'photo', 'book'}.contains(x.kind) && !x.lost).firstOrNull;
      return (say: (first == null ? tr('You haven\'t started it yet.', 'Aún no lo has empezado.') : tr('Start by reading ${first.title}.', 'Empieza por leer ${first.title}.')) + when, action: study.action, icon: study.icon, go: study.go);
    }
    if (due.isNotEmpty) {
      return (
        say: (due.length == 1 ? tr('1 card is waiting for you.', 'Te espera 1 tarjeta.') : tr('${due.length} cards are waiting for you.', 'Te esperan ${due.length} tarjetas.')) + when,
        action: tr('Review them', 'Repasarlas'),
        icon: Ic.cards,
        go: () => StudyCards.open(CardRound(due, title: t.name, subjectId: s.id)),
      );
    }
    final last = t.last == null ? null : calDays(t.last!, now);
    if (t.dueForReview(now)) return (say: tr('You last went over it $last days ago: a quick review makes it stick.', 'Lo miraste hace $last días: un repaso corto y se queda.') + when, action: tr('Review it', 'Repasarlo'), icon: study.icon, go: study.go);
    if (exam != null && st < 3) return (say: tr('It needs one last push.', 'Le falta un empujón.') + when, action: study.action, icon: study.icon, go: study.go);
    final back = last == null ? null : Topic.reviewDays[st] - last;
    return (
      say: back == null ? tr('Up to date.', 'Al día.') : tr('Up to date. The next review is ${inDaysText(max(1, back))}.', 'Al día. El próximo repaso, ${inDaysText(max(1, back))}.'),
      action: tr('Go over it anyway', 'Darle otra vuelta'),
      icon: study.icon,
      go: study.go,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(s.color)), small = _small(context);
    final things = _thingsIn(s, t.id);
    final at = s.topics.indexOf(t);
    final byKind = AppState.instance.setting<String>('studyThings', 'mine') == 'kind';
    return ListView(padding: p._pad, children: [
      SizedBox(
        height: touchUI(context) ? 40 : 32,
        child: Row(children: [
          Transform.translate(offset: const Offset(-Sp.md, 0), child: Btn(tr('Topics', 'Temas'), icon: Ic.chevronLeft, dense: true, ghost: true, onTap: () => p.openTopic(null))),
          const Spacer(),
          if (s.topics.length > 1) ...[
            Text(tr('${at + 1} of ${s.topics.length}', '${at + 1} de ${s.topics.length}'), style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: Sp.sm),
            IconBtn(Ic.chevronLeft, tip: tr('Previous topic', 'Tema anterior'), onTap: at > 0 ? () => p.openTopic(s.topics[at - 1].id) : null),
            IconBtn(Ic.chevronRight, tip: tr('Next topic', 'Tema siguiente'), onTap: at < s.topics.length - 1 ? () => p.openTopic(s.topics[at + 1].id) : null),
          ],
          Builder(builder: (b) => IconBtn(Ic.ellipsis, tip: tr('Topic options', 'Opciones del tema'), onTap: () => p.topicMenu(t, p._below(b)))),
        ]),
      ),
      const SizedBox(height: Sp.sm),
      Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: small ? Fs.x2 : Fs.x3, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -.8, color: C.text)),
      const SizedBox(height: Sp.md),
      _states(c, small),
      const SizedBox(height: Sp.lg),
      _next(c, things, small),
      const SizedBox(height: Sp.lg),
      TextField(
        controller: _note,
        focusNode: _noteFocus,
        maxLines: null,
        cursorColor: C.text,
        onChanged: (v) {
          t.note = v;
          saveSoon('topic:${t.id}', () => Vault.instance.saveSubject(s));
        },
        style: TextStyle(fontSize: Fs.md, height: 1.5, fontWeight: FontWeight.w500, color: C.text2),
        decoration: InputDecoration(
          hintText: tr('What is covered, doubts, book pages…', 'Qué entra, dudas, páginas del libro…'),
          hintStyle: TextStyle(color: C.faint, fontWeight: FontWeight.w500),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: Sp.xs),
        ),
      ),
      const SizedBox(height: Sp.lg),
      if (things.isEmpty)
        _FillHere(p: p, topicId: t.id, title: tr('Everything about ${t.name} goes here', 'Aquí cabe todo lo de ${t.name}'))
      else ...[
        _SectionHead(
          tr('Inside', 'Dentro'),
          meta: p._pageW < 560 ? '${things.length}' : _inside(things),
          trailing: things.length < 3
              ? null
              : SegTabs<bool>(
                  dense: true,
                  items: [(false, tr('My order', 'Mi orden'), null), (true, tr('By type', 'Por tipo'), null)],
                  value: byKind,
                  onChanged: (v) => AppState.instance.setSetting('studyThings', v ? 'kind' : 'mine'),
                ),
        ),
        if (byKind && things.length > 2) ...[
          for (final (k, label) in _thingKinds)
            if (things.any((x) => x.kind == k)) ...[
              Padding(padding: const EdgeInsets.only(bottom: Sp.sm), child: Text(label, style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w600, color: C.muted))),
              _ThingBoard(p: p, topicId: t.id, sortable: false, things: [for (final x in things) if (x.kind == k) x]),
              const SizedBox(height: Sp.xl),
            ],
          Align(alignment: Alignment.centerLeft, child: Builder(builder: (b) => Btn(tr('Add', 'Añadir'), icon: Ic.plus, pill: true, onTap: () => p.addMenu(p._below(b), topicId: t.id)))),
        ] else
          _ThingBoard(p: p, topicId: t.id, things: things, add: true),
      ],
      SizedBox(height: _gap(context)),
      _tasks(),
    ]);
  }

  Widget _tasks() {
    final all = [for (final x in _tasksOf(s)) if (_TaskSpot.topic(s, x) == t.id) x];
    final open = [for (final x in all) if (x.shownOpen) x]..sort((a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)));
    final done = [for (final x in all) if (x.isDone && !x.shownOpen) x]..sort((a, b) => (b.completedAt ?? b.updatedAt).compareTo(a.completedAt ?? a.updatedAt));
    final left = open.where((x) => x.isOpen).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SectionHead(
        tr('Tasks', 'Tareas'),
        meta: left == 0 ? null : '$left',
        trailing: done.isEmpty ? null : _More(_showDone ? tr('Hide done', 'Ocultar hechas') : tr('${done.length} done', done.length == 1 ? '1 hecha' : '${done.length} hechas'), () => setState(() => _showDone = !_showDone)),
      ),
      Field(
        key: const ValueKey('topic-task'),
        controller: _task,
        fill: pageFill(context),
        dense: true,
        icon: Ic.plus,
        hint: _small(context) ? tr('New task', 'Nueva tarea') : tr('Something to do for ${t.name}: exercises 3 and 4 on Friday…', 'Algo que hacer de ${t.name}: ejercicios 3 y 4 el viernes…'),
        onSubmit: (x) {
          if (x.trim().isEmpty) return;
          _newTask(s, x, at: 't:${t.id}');
          haptic();
          _task.clear();
        },
      ),
      if (open.isNotEmpty) ...[const SizedBox(height: Sp.sm), p._tasksBox(open)],
      if (_showDone && done.isNotEmpty) ...[
        const SizedBox(height: Sp.lg),
        Text(tr('Done', 'Hechas'), style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w600, color: C.muted)),
        const SizedBox(height: Sp.sm),
        p._tasksBox(done),
      ],
    ]);
  }

  Widget _states(Color c, bool small) {
    final st = t.status.clamp(0, 3);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const SizedBox(width: Sp.xs + 2),
          Semantics(
            selected: i == st,
            button: true,
            child: Hover(
              onTap: () {
                haptic();
                if (i != st) p.setTopicStatus(t, i);
              },
              r: R.pill,
              scale: .97,
              color: i == st ? _tint(c, .3) : (small ? M.card : C.fill),
              padding: EdgeInsets.symmetric(horizontal: small ? Sp.sm + 2 : Sp.md),
              builder: (h) => SizedBox(
                height: touchUI(context) ? 40 : 32,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _TopicDot(status: i, color: c, size: 12),
                  SizedBox(width: small ? Sp.xs + 2 : Sp.sm),
                  Text(topicStates[i], style: TextStyle(fontSize: small ? Fs.xs : Fs.sm, height: 1.25, fontWeight: FontWeight.w600, color: i == st || h ? C.text : C.muted)),
                ]),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _next(Color c, List<_Thing> things, bool small) {
    final now = _now(things);
    final btn = Btn(now.action, icon: now.icon, primary: true, pill: true, onTap: now.go);
    final did = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(t.exercises == 0 ? tr('Exercises', 'Ejercicios') : tr('${t.exercisesOk} of ${t.exercises} exercises right', '${t.exercisesOk} de ${t.exercises} ejercicios bien'), style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: const [FontFeature.tabularFigures()])),
      const SizedBox(width: Sp.sm),
      IconBtn(Ic.check, size: touchUI(context) ? 40 : 26, iconSize: 14, tip: tr('One right', 'Uno bien'), onTap: () => p.exercise(t, true)),
      IconBtn(Ic.close, size: touchUI(context) ? 40 : 26, iconSize: 13, tip: tr('One wrong', 'Uno mal'), onTap: () => p.exercise(t, false)),
    ]);
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(now.say, style: TextStyle(fontSize: Fs.lg, height: 1.35, fontWeight: FontWeight.w600, color: C.text)),
      const SizedBox(height: Sp.xs),
      did,
    ]);
    return Panel(
      r: R.xl,
      color: _tint(c, .08, _paper),
      padding: EdgeInsets.all(_inset(context)),
      child: small ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, const SizedBox(height: Sp.md), btn]) : Row(children: [Expanded(child: text), const SizedBox(width: Sp.xl), btn]),
    );
  }
}

class _FillHere extends StatelessWidget {
  const _FillHere({required this.p, required this.title, this.topicId});
  final _SubjectPageState p;
  final String? topicId;
  final String title;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context), c = pigment(Color(p.s.color));
    final ways = [
      ('file', Ic.upload, tr('Files and PDFs', 'Archivos y PDF')),
      ('photo', Ic.imagePlus, tr('Photos of the book', 'Fotos del libro')),
      ('write', Ic.squarePen, tr('Write a note', 'Escribir un apunte')),
      ('card', Ic.cards, tr('Cards', 'Tarjetas')),
      ('link', Ic.link, tr('A link', 'Un enlace')),
      ('own', Ic.layers, tr('Something I have', 'Algo que ya tengo')),
    ];
    return _Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: TextStyle(fontSize: Fs.xl, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text)),
        const SizedBox(height: Sp.xs),
        Text(touch ? tr('Add the first thing. You can sort it later.', 'Mete lo primero que tengas. Ya lo ordenarás.') : tr('Drop files here, paste with Ctrl V, or pick where to start.', 'Suelta archivos aquí, pega con Ctrl V o elige por dónde empezar.'), style: TextStyle(fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w500, color: C.muted)),
        const SizedBox(height: Sp.lg),
        LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth >= 620 ? 3 : 2;
          final w = ((box.maxWidth - Sp.sm * (cols - 1)) / cols).floorToDouble();
          return Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
            for (final (k, icon, label) in ways)
              SizedBox(
                width: w,
                child: Hover(
                  onTap: () => p.addThing(k, topicId: topicId),
                  r: R.md,
                  color: C.fill,
                  scale: .985,
                  padding: EdgeInsets.symmetric(horizontal: _small(context) ? Sp.md : Sp.lg),
                  builder: (h) => SizedBox(
                    height: 52,
                    child: Row(children: [
                      Icon(icon, size: 18, color: _label(c, .25)),
                      const SizedBox(width: Sp.md),
                      Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w600, color: C.text))),
                    ]),
                  ),
                ),
              ),
          ]);
        }),
      ]),
    );
  }
}

extension _Items on _SubjectPageState {
  Widget _items() {
    final cards = StudyCards.of(s), c = pigment(Color(s.color));
    final groups = [
      for (final t in s.topics) (t.id as String?, t.name, _thingsIn(s, t.id, cards: cards)),
      (null as String?, s.topics.isEmpty ? tr('All', 'Todo') : tr('No topic', 'Sin tema'), _thingsIn(s, null, cards: cards)),
    ];
    final all = [for (final g in groups) ...g.$3];
    if (all.isEmpty) return ListView(padding: _pad, children: [_FillHere(p: this, title: tr('The materials of ${s.name}', 'Los materiales de ${s.name}'))]);
    final kinds = [for (final k in _thingKinds) if (all.any((t) => t.kind == k.$1)) k];
    final pick = kinds.any((k) => k.$1 == _itemFilter) ? _itemFilter : 'all';
    return ListView(padding: _pad, children: [
      Row(children: [
        Expanded(
          child: _Filters([
            _Filter(tr('All', 'Todo'), on: pick == 'all', count: all.length, onTap: () => refresh(() => _itemFilter = 'all')),
            for (final (k, l) in kinds) _Filter(l, on: pick == k, count: all.where((t) => t.kind == k).length, onTap: () => refresh(() => _itemFilter = k)),
          ], color: c),
        ),
        const SizedBox(width: Sp.sm),
        Builder(builder: (b) => Btn(tr('Add', 'Añadir'), icon: Ic.plus, pill: true, onTap: () => addMenu(_below(b)))),
      ]),
      for (final (id, name, things) in groups)
        if (things.any((t) => pick == 'all' || t.kind == pick)) ...[
          SizedBox(height: _gap(context)),
          KeyedSubtree(
            key: _rowKeys['items:${id ?? ''}'] ??= GlobalKey(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _SectionHead(name, meta: '${things.where((t) => pick == 'all' || t.kind == pick).length}', trailing: id == null ? null : _More(tr('Open topic', 'Abrir tema'), () => openTopic(id))),
              _Box(child: _ThingBoard(p: this, topicId: id, sortable: pick == 'all', things: [for (final t in things) if (pick == 'all' || t.kind == pick) t])),
            ]),
          ),
        ],
    ]);
  }
}
