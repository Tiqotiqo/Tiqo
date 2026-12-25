part of 'study_view.dart';

class _Peek extends StatelessWidget {
  const _Peek({required this.p, required this.thing, required this.write, required this.onClose});
  final _SubjectPageState p;
  final _Thing thing;
  final bool write;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = thing, i = t.item;
    final where = switch (t.kind) {
      'cards' => _Where(Ic.cards, tr('The cards are written in the notes of ${p.s.name}', 'Las tarjetas están escritas en los apuntes de ${p.s.name}'), action: t.deck.isEmpty ? null : tr('Open its note', 'Abrir su apunte'), onTap: () => p.peekNote(t.deck.first.note)),
      'note' => _Where(Ic.notebook, tr('In the Vault', 'En la Bóveda') + (t.note!.folder.isEmpty ? '' : ' · ${t.note!.folder}'), action: tr('Open in the Vault', 'Abrir en la Bóveda'), onTap: () => p.toVault(t.note!)),
      _ => i!.ref.startsWith('disk:') ? _Where(Ic.folder, i.ref.substring(5)) : _Where(subjectIcon(p.s), [p.s.name, ?p.s.topics.where((x) => x.id == i.topicId).firstOrNull?.name].join(' · ')),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: switch (t.kind) {
          'cards' => _DeckPeek(p: p, topicId: t.topicId, onClose: onClose),
          'note' => _NotePeek(key: ValueKey(i!.ref), n: t.note!, write: write, onClose: onClose),
          'audio' => _plain(context, i!, _audio(i)),
          _ => _FilePeek(key: ValueKey(i!.ref), i: i, onClose: onClose),
        },
      ),
      where,
    ]);
  }

  Widget _plain(BuildContext context, StudyItem i, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _PeekHead(onClose: onClose, title: Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _PeekHead.style)),
        Expanded(child: child),
      ]);

  Widget _audio(StudyItem i) => Center(child: SingleChildScrollView(padding: const EdgeInsets.all(Sp.xl), child: AudioBlock(VoiceRef(i.ref, 0, const []))));
}

class _PeekHead extends StatelessWidget {
  const _PeekHead({required this.title, required this.onClose, this.actions = const []});
  final Widget title;
  final VoidCallback onClose;
  final List<Widget> actions;

  static TextStyle get style => TextStyle(fontSize: Fs.lg, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -.2, color: C.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.sm),
        child: SizedBox(
          height: touchUI(context) ? 44 : 36,
          child: Row(children: [
            _small(context) ? MRound(Ic.chevronLeft, size: 36, tip: tr('Close', 'Cerrar'), onTap: onClose) : IconBtn(Ic.close, size: 32, iconSize: 16, tip: tr('Close (Esc)', 'Cerrar (Esc)'), onTap: onClose),
            const SizedBox(width: Sp.sm),
            Expanded(child: title),
            for (final a in actions) ...[const SizedBox(width: Sp.xs), a],
          ]),
        ),
      );
}

class _Where extends StatelessWidget {
  const _Where(this.icon, this.text, {this.action, this.onTap});
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.sm, Sp.sm),
          child: SizedBox(
            height: touchUI(context) ? 40 : 32,
            child: Row(children: [
              Icon(icon, size: 14, color: C.faint),
              const SizedBox(width: Sp.sm),
              Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.muted))),
              if (action != null) ...[const SizedBox(width: Sp.sm), Btn(action!, dense: true, ghost: true, onTap: onTap)],
            ]),
          ),
        ),
      );
}

class _FilePeek extends StatefulWidget {
  const _FilePeek({super.key, required this.i, required this.onClose});
  final StudyItem i;
  final VoidCallback onClose;

  @override
  State<_FilePeek> createState() => _FilePeekState();
}

class _FilePeekState extends State<_FilePeek> {
  late Uint8List? _bytes = _Bytes.peek(widget.i);
  bool _lost = false;

  @override
  void initState() {
    super.initState();
    if (_bytes != null) return;
    _Bytes.of(widget.i).then((b) {
      if (mounted) setState(() => b == null ? _lost = true : _bytes = b);
    });
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.i;
    if (_bytes case final b?) return FileViewer(name: i.title, bytes: b, path: i.ref.startsWith('disk:') ? i.ref.substring(5) : null, onBack: widget.onClose, backTip: tr('Close (Esc)', 'Cerrar (Esc)'));
    return Column(children: [
      _PeekHead(onClose: widget.onClose, title: Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _PeekHead.style)),
      Expanded(child: Center(child: _lost ? _Empty(tr('The file is not where it was. Add it again from its new place.', 'El archivo ya no está donde estaba. Añádelo otra vez desde su sitio nuevo.')) : const SizedBox.shrink())),
    ]);
  }
}

class _NotePeek extends StatefulWidget {
  const _NotePeek({super.key, required this.n, required this.write, required this.onClose});
  final Note n;
  final bool write;
  final VoidCallback onClose;

  @override
  State<_NotePeek> createState() => _NotePeekState();
}

class _NotePeekState extends State<_NotePeek> {
  late final _title = TextEditingController(text: widget.n.title);
  late final _body = TextEditingController(text: widget.n.body);
  final _focus = FocusNode();
  late bool _write = widget.write || widget.n.body.trim().isEmpty;
  String get _key => 'n:${widget.n.id}:peek';

  @override
  void initState() {
    super.initState();
    if (_write) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focus.requestFocus() : null);
  }

  @override
  void didUpdateWidget(_NotePeek old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _body.text != widget.n.body) _body.text = widget.n.body;
  }

  @override
  void dispose() {
    closeSaves(_key);
    _title.dispose();
    _body.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _save() => saveSoon(_key, () {
        final n = Vault.instance.notes[widget.n.id];
        if (n != null) Vault.instance.updateNote(n, (n) => n.body = _body.text);
      });

  void _edit(bool on) {
    setState(() => _write = on);
    on ? _focus.requestFocus() : flushSaves(_key);
  }

  static final _box = RegExp(r'^(\s*(?:[-*+]|\d+[.)]) \[)([ xX])\]', multiLine: true);

  void _check(int i) {
    final m = _box.allMatches(_body.text).elementAtOrNull(i);
    if (m == null) return;
    haptic();
    _body.text = _body.text.replaceRange(m.start, m.end, '${m[1]}${m[2] == ' ' ? 'x' : ' '}]');
    _save();
    flushSaves(_key);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final small = _small(context);
    InputDecoration bare(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: C.faint),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          isDense: true,
          contentPadding: EdgeInsets.zero,
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _PeekHead(
        onClose: widget.onClose,
        title: TextField(
          controller: _title,
          style: _PeekHead.style,
          cursorColor: C.text,
          decoration: bare(tr('Untitled', 'Sin título')),
          onSubmitted: (_) => _edit(true),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          onChanged: (x) => saveSoon('$_key:t', () => Vault.instance.notes.containsKey(widget.n.id) ? _renameNote(widget.n, x.trim()) : null),
        ),
        actions: [Btn(_write ? tr('Done', 'Listo') : tr('Write', 'Escribir'), icon: _write ? Ic.check : Ic.squarePen, dense: true, onTap: () => _edit(!_write))],
      ),
      Expanded(
        child: _write
            ? TextField(
                controller: _body,
                focusNode: _focus,
                expands: true,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                keyboardType: TextInputType.multiline,
                inputFormatters: const [_ListFormatter()],
                cursorColor: C.text,
                style: TextStyle(fontSize: small ? Fs.lg : Fs.base, height: 1.55, fontWeight: FontWeight.w500, color: C.text),
                decoration: bare(tr('Write here. A line like "question :: answer" becomes a card.', 'Escribe aquí. Una línea «pregunta :: respuesta» se convierte en tarjeta.')).copyWith(hintMaxLines: 3, contentPadding: const EdgeInsets.fromLTRB(Sp.xl, Sp.sm, Sp.xl, Sp.xl)),
                onChanged: (_) => _save(),
              )
            : EdgeFade(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.sm, Sp.xl, Sp.x2),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: () => _edit(true),
                    child: NoteMd(_body.text, folder: widget.n.folder, trail: {widget.n.title.toLowerCase()}, onCheck: _check),
                  ),
                ),
              ),
      ),
    ]);
  }
}

class _ListFormatter extends TextInputFormatter {
  const _ListFormatter();
  static final _mark = RegExp(r'^(\s*)([-*+] \[[ xX]\] |[-*+] |(\d+)\. |> )');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final at = v.selection.baseOffset;
    if (!v.selection.isCollapsed || at < 1 || v.text.length != old.text.length + 1 || v.text[at - 1] != '\n') return v;
    final from = at < 2 ? 0 : v.text.lastIndexOf('\n', at - 2) + 1, line = v.text.substring(from, at - 1);
    final m = _mark.firstMatch(line);
    if (m == null) return v;
    if (line.trim() == m[0]!.trim()) return TextEditingValue(text: v.text.replaceRange(from, at, ''), selection: TextSelection.collapsed(offset: from));
    final mark = m[3] != null ? '${int.parse(m[3]!) + 1}. ' : m[2]!.replaceFirst(RegExp('[xX]'), ' ');
    final add = '${m[1]}$mark';
    return TextEditingValue(text: v.text.replaceRange(at, at, add), selection: TextSelection.collapsed(offset: at + add.length));
  }
}

class _DeckPeek extends StatefulWidget {
  const _DeckPeek({required this.p, required this.topicId, required this.onClose});
  final _SubjectPageState p;
  final String? topicId;
  final VoidCallback onClose;

  @override
  State<_DeckPeek> createState() => _DeckPeekState();
}

class _DeckPeekState extends State<_DeckPeek> {
  final _q = TextEditingController(), _a = TextEditingController();
  final _qf = FocusNode(), _af = FocusNode();

  @override
  void dispose() {
    _q.dispose();
    _a.dispose();
    _qf.dispose();
    _af.dispose();
    super.dispose();
  }

  void _add() {
    final q = _q.text.trim(), a = _a.text.trim();
    if (q.isEmpty) return _qf.requestFocus();
    if (a.isEmpty) return _af.requestFocus();
    StudyCards.add(widget.p.s, q, a, topicId: widget.topicId);
    haptic();
    _q.clear();
    _a.clear();
    _qf.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.p.s, now = DateTime.now();
    final deck = _thingsIn(s, widget.topicId).where((t) => t.item == null).firstOrNull?.deck ?? const <DeckCard>[];
    final due = [for (final c in deck) if (c.isNew || c.due(now)) c];
    void go(List<DeckCard> cards) => StudyCards.open(CardRound(cards, title: s.topics.where((t) => t.id == widget.topicId).firstOrNull?.name ?? s.name, subjectId: s.id));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _PeekHead(
        onClose: widget.onClose,
        title: Text(deck.isEmpty ? tr('Cards', 'Tarjetas') : _Thing.deck(deck, widget.topicId).title, style: _PeekHead.style),
        actions: [if (deck.isNotEmpty) Btn(due.isEmpty ? tr('Practise', 'Practicar') : tr('Review ${due.length}', 'Repasar ${due.length}'), icon: IcF.play, dense: true, primary: true, onTap: () => go(due.isEmpty ? ([...deck]..shuffle()) : due))],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.sm, Sp.xl, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(controller: _q, focus: _qf, autofocus: deck.isEmpty, hint: tr('Question', 'Pregunta'), onSubmit: (_) => _af.requestFocus()),
          const SizedBox(height: Sp.sm),
          Row(children: [
            Expanded(child: Field(controller: _a, focus: _af, hint: tr('Answer', 'Respuesta'), onSubmit: (_) => _add())),
            const SizedBox(width: Sp.sm),
            Btn(tr('Add', 'Añadir'), icon: Ic.plus, onTap: _add),
          ]),
        ]),
      ),
      const SizedBox(height: Sp.md),
      Expanded(
        child: deck.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(Sp.xl), child: Text(tr('Write a question and its answer. Tiqo will ask you just before you forget it.', 'Escribe una pregunta y su respuesta. Tiqo te la preguntará justo antes de que se te olvide.'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w500, color: C.muted))))
            : EdgeFade(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.sm, Sp.xl, Sp.xl),
                  itemCount: deck.length,
                  separatorBuilder: (_, _) => Divider(height: Sp.xl, color: C.lineSoft),
                  itemBuilder: (_, i) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_CardRow._plain(deck[i].card.question), style: TextStyle(fontSize: Fs.md, height: 1.4, fontWeight: FontWeight.w600, color: C.text)),
                    const SizedBox(height: 2),
                    Text(_CardRow._plain(deck[i].card.answer), style: TextStyle(fontSize: Fs.md, height: 1.4, fontWeight: FontWeight.w500, color: C.muted)),
                  ]),
                ),
              ),
      ),
    ]);
  }
}
