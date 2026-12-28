part of 'study_view.dart';

abstract final class StudyCards {
  static int get perDay => AppState.instance.setting<int>('cardsPerDay', 20);

  static List<DeckCard> of(Subject s) => [for (final c in Deck.all(Vault.instance)) if (c.subject?.id == s.id) c];

  static List<DeckCard> today({String? subjectId}) => Deck.today(Deck.all(Vault.instance), DateTime.now(), subjectId: subjectId, newPerDay: perDay);

  static void start([Subject? s]) => open(CardRound(today(subjectId: s?.id), title: s?.name ?? '', subjectId: s?.id));

  static void open(CardRound r) {
    if (r.cards.isEmpty) return;
    if (Nav.instance.dest != Dest.study) Nav.instance.go(Dest.study);
    StudyNav.round.value = r;
  }

  static CardRound? more(CardRound r) {
    final fresh = [for (final c in Deck.all(Vault.instance)) if (c.isNew && (r.subjectId == null || c.subject?.id == r.subjectId)) c];
    return fresh.isEmpty ? null : CardRound(fresh.take(10).toList(), title: r.title, subjectId: r.subjectId);
  }

  static Note add(Subject s, String question, String answer, {String? topicId}) => _write(s, topicId, (b) => appendCard(b, question, answer));

  static Note addGap(Subject s, String sentence, {String? topicId}) => _write(s, topicId, (b) => appendGap(b, sentence));

  static Note _write(Subject s, String? topicId, String Function(String) put) {
    final v = Vault.instance;
    final notes = [for (final i in s.items) if (i.kind == 'note' && i.topicId == topicId) ?v.notes[i.ref]];
    var n = notes.where((n) => Deck.of(n).isNotEmpty).firstOrNull ?? (topicId == null ? null : notes.firstOrNull);
    if (n == null) {
      final t = s.topics.where((t) => t.id == topicId).firstOrNull;
      n = v.newNote(title: t == null ? tr('${s.name} cards', 'Tarjetas de ${s.name}') : t.name, folder: 'Estudios/${s.name}', body: '#${_slug(s)}\n');
      s.items.add(StudyItem(id: v.newId(), kind: 'note', title: n.title, ref: n.id, topicId: topicId));
      v.saveSubject(s);
    }
    v.updateNote(n, (n) => n.body = put(n.body));
    return n;
  }
}

class _CardsTab extends StatefulWidget {
  const _CardsTab(this.p);
  final _SubjectPageState p;
  @override
  State<_CardsTab> createState() => _CardsTabState();
}

class _CardsTabState extends State<_CardsTab> {
  final _q = TextEditingController();
  final _a = TextEditingController();
  final _g = GapController();
  final _gf = FocusNode();
  bool _gaps = AppState.instance.setting<bool>('cardGaps', false);
  final _qf = FocusNode();
  final _af = FocusNode();
  String? _topic;

  _SubjectPageState get p => widget.p;
  Subject get s => p.s;

  @override
  void initState() {
    super.initState();
    _topic = p._cardTopic;
    p._cardTopic = null;
    p._cardFocus = _gaps ? _gf : _qf;
    _g.addListener(_typed);
    _q.addListener(_typed);
    _a.addListener(_typed);
  }

  void _typed() => setState(() {});

  @override
  void dispose() {
    if (p._cardFocus == _qf || p._cardFocus == _gf) p._cardFocus = null;
    for (final x in [_q, _a, _g]) {
      x.dispose();
    }
    _qf.dispose();
    _af.dispose();
    _gf.dispose();
    super.dispose();
  }

  void _kind(bool gaps) {
    if (gaps == _gaps) return;
    AppState.instance.setSettingQuiet('cardGaps', gaps);
    setState(() => _gaps = gaps);
    p._cardFocus = gaps ? _gf : _qf;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (gaps ? _gf : _qf).requestFocus();
    });
  }

  void _hide() {
    if (_g.toggle()) haptic();
    _gf.requestFocus();
  }

  void _add() {
    if (_gaps) {
      if (_g.holes.isNotEmpty && parseCards('', _g.text).isNotEmpty) {
        StudyCards.addGap(s, _g.text, topicId: _topic);
        _g.clear();
      }
      return _gf.requestFocus();
    }
    final q = _q.text.trim(), a = _a.text.trim();
    if (q.isEmpty) return _qf.requestFocus();
    if (a.isEmpty) return _af.requestFocus();
    StudyCards.add(s, q, a, topicId: _topic);
    _q.clear();
    _a.clear();
    _qf.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final cards = StudyCards.of(s);
    final today = StudyCards.today(subjectId: s.id);
    final tough = Deck.tough(cards);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final groups = <(String, String), List<DeckCard>>{};
    for (final c in cards) {
      (groups[(c.topic?.id ?? '', c.note.id)] ??= []).add(c);
    }
    final order = {for (final (i, t) in s.topics.indexed) t.id: i};
    final keys = groups.keys.toList()..sort((a, b) => (order[a.$1] ?? 999) - (order[b.$1] ?? 999));
    return ListView(
      padding: p._pad,
      children: [
        if (cards.isEmpty) ...[
          _CardsIntro(composer: _composer(narrow), question: _gaps ? _g : _q, answer: _gaps ? null : _a, color: pigment(Color(s.color)), narrow: narrow),
          SizedBox(height: _gap(context)),
          _SectionHead(tr('Or bring what you already have', 'O trae lo que ya tienes')),
          _Box.list([
            _way(Ic.notebook, tr('Take them from a note', 'Sacarlas de una nota'), tr('Pick one and choose which lines become a card.', 'Elige una y decide qué líneas se convierten en tarjeta.'), _fromNote),
            _way(Ic.clipboard, tr('Paste several', 'Pegar varias'), tr('A list from the web, a chat or a spreadsheet: one per line.', 'Una lista de internet, de un chat o de una hoja de cálculo: una por línea.'), () => _many()),
            _way(Ic.sparkle, tr('Ask Tiqo for them', 'Pedírselas a Tiqo'), aiReady(AppState.instance) ? tr('He writes them from your notes on this subject.', 'Las escribe a partir de tus apuntes de esta asignatura.') : tr('You need to connect an AI first.', 'Antes hay que conectar una IA.'), () => p._ai(tr('Make between 5 and 12 flashcards from my notes on ${s.name} and save them in the subject.', 'Saca entre 5 y 12 tarjetas de mis apuntes de ${s.name} y guárdalas en la asignatura.'))),
          ]),
        ] else ...[
          _talk(cards, today, now),
          const SizedBox(height: Sp.lg),
          Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
            if (today.isNotEmpty) Btn(today.length == 1 ? tr('Review 1 card', 'Repasar 1 tarjeta') : tr('Review ${today.length} cards', 'Repasar ${today.length} tarjetas'), icon: Ic.cards, primary: narrow, pill: true, fill: pageFill(context), onTap: () => StudyCards.start(s)),
            if (mockReady(mockPool(cards))) Btn(tr('Mock exam', 'Examen de prueba'), icon: Ic.exam, pill: true, fill: pageFill(context), onTap: () => Mocks.open(s)),
            if (tough.isNotEmpty) Btn(tough.length == 1 ? tr('The one you miss most', 'La que más fallas') : tr('The ${min(tough.length, 20)} you miss most', 'Las ${min(tough.length, 20)} que más fallas'), icon: Ic.target, pill: true, fill: pageFill(context), onTap: () => StudyCards.open(CardRound(tough.take(20).toList(), title: s.name, subjectId: s.id))),
            if (today.length < cards.length) Btn(tr('Practise all ${cards.length}', 'Practicar las ${cards.length}'), pill: true, fill: pageFill(context), onTap: () => StudyCards.open(CardRound([...cards]..shuffle(), title: s.name, subjectId: s.id))),
            Builder(builder: (b) => Btn(StudyCards.perDay >= 999 ? tr('No daily limit', 'Sin tope diario') : tr('${StudyCards.perDay} new a day', '${StudyCards.perDay} nuevas al día'), icon: Ic.slidersHorizontal, pill: true, fill: pageFill(context), onTap: () => _limit(b))),
          ]),
          const SizedBox(height: Sp.lg),
          _composer(narrow),
          if (cards.any((c) => !c.isNew)) ...[const SizedBox(height: Sp.lg), _ahead(cards, now, narrow)],
          for (final k in keys) ...[
            SizedBox(height: _gap(context)),
            _SectionHead(
              s.topics.where((t) => t.id == k.$1).firstOrNull?.name ?? groups[k]!.first.note.title,
              meta: '${groups[k]!.length}',
              trailing: _More(tr('Open note', 'Abrir nota'), () => _openNote(groups[k]!.first.note)),
            ),
            _Box.list([for (final c in groups[k]!) _CardRow(key: ValueKey(c.card.id), c: c, now: now, narrow: narrow, onEdit: () => _edit(c), onMenu: (b) => _menu(b, c))]),
          ],
          const SizedBox(height: Sp.lg),
          Text(tr('Any line written as "question :: answer" in this subject\'s notes becomes a card. With ":::" it is asked both ways, and {{braces}} hide a word in a sentence.', 'Cualquier línea «pregunta :: respuesta» en las notas de esta asignatura es una tarjeta. Con «:::» se pregunta en los dos sentidos, y {{entre llaves}} se tapa una palabra de la frase.'), style: TextStyle(fontSize: Fs.xs, height: 1.45, fontWeight: FontWeight.w500, color: C.faint)),
        ],
      ],
    );
  }

  Widget _talk(List<DeckCard> cards, List<DeckCard> today, DateTime now) {
    TextSpan grey(String t) => TextSpan(text: t, style: SentenceText.grey);
    var o = 0;
    InlineSpan fact(IconData i, String t, [VoidCallback? tap]) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: i, text: t, tint: C.text2, order: o++, onTap: tap));
    final solid = cards.where((c) => (c.memory?.level ?? 0) >= 3).length;
    final fresh = cards.where((c) => c.isNew).length;
    final exam = cards.map((c) => c.examDay(now)).nonNulls.toList()..sort();
    final next = [for (final c in cards) if (c.memory != null && !c.due(now)) calDays(now, c.memory!.due)]..sort();
    return SentenceText([
      if (today.isNotEmpty) ...[
        grey(tr('Today ', 'Hoy ')),
        fact(Ic.cards, today.length == 1 ? tr('1 card', '1 tarjeta') : tr('${today.length} cards', '${today.length} tarjetas'), () => StudyCards.start(s)),
        grey(tr(', about ', ', unos ')),
        fact(Ic.clock, '${max(1, (today.length * 12 / 60).round())} min'),
        grey('. '),
      ] else ...[
        grey(tr('Nothing for today. ', 'Para hoy, nada. ')),
        if (next.isNotEmpty) ...[grey(tr('The next ones come back ', 'Las próximas vuelven ')), fact(Ic.calendar, _inDays(next.first)), grey('. ')],
      ],
      grey(tr('You know ', 'Te sabes ')),
      fact(Ic.circleCheck, tr('$solid of ${cards.length}', '$solid de ${cards.length}')),
      grey(fresh == 0 ? '.' : tr(' and $fresh ${fresh == 1 ? 'is' : 'are'} still new.', ' y $fresh ${fresh == 1 ? 'sigue nueva' : 'siguen nuevas'}.')),
      if (exam.isNotEmpty && calDays(now, exam.first) > 1) ...[
        grey(tr(' They all come back before the exam, ', ' Todas vuelven antes del examen, ')),
        fact(Ic.exam, _inDays(calDays(now, exam.first)), () => p.go('exams')),
        grey('.'),
      ],
    ]);
  }

  Widget _ahead(List<DeckCard> cards, DateTime now, bool narrow) {
    final n = List.filled(14, 0);
    for (final c in cards) {
      if (c.memory == null) continue;
      final d = max(0, calDays(now, c.memory!.due));
      if (d < 14) n[d]++;
    }
    final top = n.reduce(max);
    final c = pigment(Color(s.color));
    return _Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('What is coming back', 'Lo que va a volver'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.text)),
        const SizedBox(height: Sp.lg),
        DotChart(
          series: [n],
          colors: [c],
          rest: Color.lerp(dotInk(c), _paper, .35),
          height: 110,
          highlight: 0,
          peakLabel: top == 0 ? null : '$top',
          labels: [for (var i = 0; i < 14; i++) i == 0 ? tr('Today', 'Hoy') : (narrow && i.isOdd ? '' : weekdayShort[addDays(now, i).weekday - 1])],
          tips: [for (var i = 0; i < 14; i++) '${toBeginningOfSentenceCase(DateFormat('EEEE d', Lang.code).format(addDays(now, i)))} · ${n[i]} ${n[i] == 1 ? tr('card', 'tarjeta') : tr('cards', 'tarjetas')}'],
        ),
      ]),
    );
  }

  Widget _composer(bool narrow) {
    final t = s.topics.where((t) => t.id == _topic).firstOrNull;
    Widget box(TextEditingController c, FocusNode f, String hint, bool last, {bool bold = false}) => Focus(
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent && (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) && !HardwareKeyboard.instance.isShiftPressed) {
              last ? _add() : _af.requestFocus();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: TextField(
            controller: c,
            focusNode: f,
            minLines: 1,
            maxLines: 5,
            keyboardType: TextInputType.multiline,
            cursorColor: C.text,
            style: TextStyle(fontSize: Fs.base, height: 1.4, fontWeight: last && !bold ? FontWeight.w500 : FontWeight.w600, color: C.text),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: C.faint, fontWeight: FontWeight.w500),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 9),
            ),
          ),
        );
    _g.color = pigment(Color(s.color));
    final made = _gaps ? parseCards('', _g.text).where((c) => c.gap).length : 0;
    final ready = _gaps ? made > 0 : _q.text.trim().isNotEmpty && _a.text.trim().isNotEmpty;
    final q = box(_q, _qf, tr('Question', 'Pregunta'), false);
    final a = box(_a, _af, tr('Answer', 'Respuesta'), true);
    final kinds = SegTabs<bool>(
      items: [(false, tr('Question', 'Pregunta'), null), (true, tr('Fill the gap', 'Rellenar huecos'), null)],
      value: _gaps,
      onChanged: _kind,
    );
    return _Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        narrow ? kinds : Row(children: [kinds]),
        const SizedBox(height: Sp.sm),
        if (_gaps)
          CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.keyH, control: true): _hide, const SingleActivator(LogicalKeyboardKey.keyH, meta: true): _hide},
            child: box(_g, _gf, tr('Write a sentence and hide what you want to be asked', 'Escribe una frase y tapa lo que quieras que te pregunte'), true, bold: true),
          )
        else if (narrow) ...[
          q,
          Divider(height: 1, color: C.line),
          a,
        ] else
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: q),
              Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: Sp.sm), color: C.line),
              Expanded(child: a),
            ]),
          ),
        const SizedBox(height: Sp.sm),
        Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: s.topics.isEmpty
                  ? const SizedBox.shrink()
                  : Builder(
                      builder: (b) => Btn(t?.name ?? tr('No topic', 'Sin tema'), icon: Ic.listChecks, onTap: () async {
                        final r = await menuAt<String>(b, p._below(b), [MenuOpt('', tr('No topic', 'Sin tema'), selected: _topic == null), for (final t in s.topics) MenuOpt(t.id, t.name, selected: _topic == t.id)]);
                        if (r != null && mounted) setState(() => _topic = r.isEmpty ? null : r);
                      }),
                    ),
            ),
          ),
          const SizedBox(width: Sp.sm),
          if (!_gaps && StudyCards.of(s).isNotEmpty) ...[narrow ? IconBtn(Ic.clipboard, tip: tr('Paste several', 'Pegar varias'), fill: C.fill, onTap: () => _many()) : Btn(tr('Paste several', 'Pegar varias'), icon: Ic.clipboard, onTap: () => _many()), const SizedBox(width: Sp.sm)],
          if (_gaps) ...[Tooltip(message: tr('Hide the word or the selection (Ctrl+H)', 'Tapar la palabra o lo seleccionado (Ctrl+H)'), waitDuration: const Duration(milliseconds: 400), child: Btn(tr('Hide', 'Tapar'), icon: Ic.eyeOff, onTap: _g.text.trim().isEmpty ? null : _hide)), const SizedBox(width: Sp.sm)],
          Btn(made > 1 ? tr('Add $made cards', 'Añadir $made tarjetas') : (narrow && _gaps ? tr('Add', 'Añadir') : tr('Add card', 'Añadir tarjeta')), icon: Ic.plus, onTap: ready ? _add : null),
        ]),
      ]),
    );
  }

  Widget _way(IconData icon, String title, String sub, VoidCallback tap) => _Line(
        onTap: tap,
        v: Sp.md,
        builder: (h) => Row(children: [
          SizedBox(width: 24, child: Icon(icon, size: 20, color: _label(pigment(Color(s.color)), .25))),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w600, color: C.text)),
              Text(sub, style: TextStyle(fontSize: Fs.sm, height: 1.35, fontWeight: FontWeight.w500, color: C.muted)),
            ]),
          ),
          const SizedBox(width: Sp.sm),
          Icon(Ic.chevronRight, size: 16, color: h ? C.text2 : C.dim),
        ]),
      );

  Future<void> _many({String? text, Note? from}) async {
    final got = await _pasteCards(context, s, text: text, from: from);
    if (got == null || got.isEmpty || !mounted) return;
    final v = Vault.instance;
    final before = {for (final n in v.notes.values) n.id: n.body};
    late Note n;
    for (final c in got) {
      n = StudyCards.add(s, c.question, c.answer, topicId: _topic);
    }
    final old = before[n.id] ?? '#${_slug(s)}\n', after = n.body;
    toast(context, got.length == 1 ? tr('1 card added', '1 tarjeta añadida') : tr('${got.length} cards added', '${got.length} tarjetas añadidas'), onUndo: () {
      final live = v.notes[n.id];
      if (live != null && live.body == after) v.updateNote(live, (n) => n.body = old);
    });
  }

  Future<void> _fromNote() async {
    final v = Vault.instance;
    final own = {for (final i in s.items) if (i.kind == 'note') i.ref};
    bool mine(Note n) => own.contains(n.id) || n.folder == 'Estudios/${s.name}' || n.folder.startsWith('Estudios/${s.name}/');
    final notes = [for (final n in v.notes.values) if (n.body.trim().isNotEmpty) n]..sort((a, b) => mine(a) != mine(b) ? (mine(a) ? -1 : 1) : b.updated.compareTo(a.updated));
    if (notes.isEmpty) return toast(context, tr('You have no notes yet. Try pasting a list.', 'Aún no tienes notas. Prueba a pegar una lista.'), bad: true);
    final id = await pickSq<String>(context, tr('Which note?', '¿De qué nota?'), [for (final n in notes.take(200)) (n.id, n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title)], icon: Ic.notebook);
    final n = id == null ? null : v.notes[id];
    if (n == null || !mounted) return;
    await _many(text: [for (final c in pastedCards(n.body, fromNote: true)) '${c.question} :: ${c.answer}'].join('\n'), from: n);
  }

  Future<void> _limit(BuildContext b) async {
    final r = await menuAt<int>(b, p._below(b), [
      for (final n in const [5, 10, 20, 40, 999]) MenuOpt(n, n == 999 ? tr('No limit', 'Sin tope') : tr('$n new cards a day', '$n tarjetas nuevas al día'), selected: StudyCards.perDay == n),
    ]);
    if (r != null) AppState.instance.setSetting('cardsPerDay', r);
  }

  void _openNote(Note n) => p.peekNote(n);

  Future<void> _menu(BuildContext b, DeckCard c) async {
    final r = await menuAt<String>(b, p._below(b), [
      MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil),
      MenuOpt('note', tr('Open its note', 'Abrir su nota'), icon: Ic.notebook),
      if (!c.isNew) MenuOpt('reset', tr('Start over', 'Empezar de cero'), icon: Ic.rotateCcw),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'edit':
        _edit(c);
      case 'note':
        _openNote(c.note);
      case 'reset':
        final id = c.memoryId!, old = Vault.instance.memory(id);
        Vault.instance.setMemory(id, null);
        toast(context, tr('The card is new again', 'La tarjeta vuelve a ser nueva'), onUndo: () => Vault.instance.setMemory(id, old));
      case 'delete':
        _delete(c);
    }
  }

  void _delete(DeckCard c) {
    final n = c.note;
    final before = n.body, after = replaceCard(before, c.card, null, '');
    Vault.instance.updateNote(n, (n) => n.body = after);
    toast(context, tr('Card deleted', 'Tarjeta borrada'), many: (n) => n == 1 ? tr('Card deleted', 'Tarjeta borrada') : tr('$n cards deleted', '$n tarjetas borradas'), onUndo: () {
      final live = Vault.instance.notes[n.id];
      if (live != null && live.body == after) Vault.instance.updateNote(live, (n) => n.body = before);
    });
  }

  Future<void> _edit(DeckCard c) async {
    final body = c.note.body;
    final gap = c.card.gap;
    final q = gap ? GapController(text: c.card.source, color: _CardRow._colorOf(c)) : TextEditingController(text: c.card.reversed ? c.card.back : c.card.front);
    final a = TextEditingController(text: c.card.reversed ? c.card.front : c.card.back);
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: Sp.lg, bottom: Sp.sm), child: Text(t, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)));
    final ok = await showSqDialog<bool>(
      context,
      width: 480,
      scroll: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Edit card', 'Editar tarjeta'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4)),
          label(gap ? tr('Sentence', 'Frase') : tr('Question', 'Pregunta')),
          Field(controller: q, maxLines: null),
          if (gap) ...[
            const SizedBox(height: Sp.md),
            Align(alignment: Alignment.centerLeft, child: Btn(tr('Hide or show the word', 'Tapar o destapar la palabra'), icon: Ic.eyeOff, onTap: () => (q as GapController).toggle())),
          ] else ...[
            label(tr('Answer', 'Respuesta')),
            Field(controller: a, maxLines: null),
          ],
          const SizedBox(height: Sp.xl),
          dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
        ]),
      ),
    );
    if (ok != true || q.text.trim().isEmpty || a.text.trim().isEmpty) return;
    final n = Vault.instance.notes[c.note.id];
    if (n == null || n.body != body) return;
    Vault.instance.updateNote(n, (n) => n.body = replaceCard(n.body, c.card, q.text, a.text));
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow({super.key, required this.c, required this.now, required this.narrow, required this.onEdit, required this.onMenu});
  final DeckCard c;
  final DateTime now;
  final bool narrow;
  final VoidCallback onEdit;
  final ValueChanged<BuildContext> onMenu;

  static Color _colorOf(DeckCard c) => c.subject == null ? C.text2 : pigment(Color(c.subject!.color));
  static String _plain(String s) => s.replaceAll(RegExp(r'[*_`$]'), '').replaceAll('\n', ' ');

  @override
  Widget build(BuildContext context) {
    final q = Text(_plain(c.card.question), maxLines: narrow ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w600, color: C.text));
    final a = Text(_plain(c.card.answer), maxLines: narrow ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w500, color: C.muted));
    final when = c.isNew ? tr('new', 'nueva') : (c.due(now) ? tr('today', 'hoy') : _inDays(calDays(now, c.memory!.due)));
    return Builder(
      builder: (row) => GestureDetector(
        onSecondaryTapUp: (_) => onMenu(row),
        onLongPress: touchUI(context) ? () => onMenu(row) : null,
        child: _Line(
          onTap: onEdit,
          v: Sp.sm + 2,
          builder: (h) => Row(children: [
            if (narrow) Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [q, a])) else ...[Expanded(flex: 4, child: q), const SizedBox(width: Sp.xl), Expanded(flex: 5, child: a)],
            const SizedBox(width: Sp.md),
            if (narrow)
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [CardStrength(c.memory, color: _colorOf(c)), Text(when, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint))])
            else ...[
              CardStrength(c.memory, color: _colorOf(c)),
              SizedBox(
                width: 84,
                height: 28,
                child: Stack(alignment: Alignment.centerRight, children: [
                  AnimatedOpacity(duration: Mo.fast, opacity: h ? 0 : 1, child: Text(when, textAlign: TextAlign.end, maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: c.due(now) ? C.text2 : C.faint, fontFeatures: const [FontFeature.tabularFigures()]))),
                  AnimatedOpacity(duration: Mo.fast, opacity: h ? 1 : 0, child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: 28, iconSize: 16, tip: tr('Options', 'Opciones'), onTap: () => onMenu(b)))),
                ]),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
